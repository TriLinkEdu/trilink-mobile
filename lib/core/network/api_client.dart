import 'package:dio/dio.dart';
import '../constants/api_constants.dart';
import '../services/storage_service.dart';
import '../services/socket_service.dart';
import '../services/sync_queue_service.dart';
import '../services/telemetry_service.dart';
import 'api_exceptions.dart';

/// When true, all network calls short-circuit to a connection error so that
/// `_tryOr` fallbacks in [ApiService] kick in immediately. Used by tests and
/// when running fully offline.
bool testMode = false;

class ApiClient {
  static ApiClient? _instance;

  factory ApiClient({
    StorageService? storageService,
    SyncQueueService? syncQueue,
    TelemetryService? telemetry,
  }) {
    _instance ??= ApiClient._internal(storageService, syncQueue, telemetry);
    return _instance!;
  }

  late final Dio dio;
  final StorageService _storage;
  final SyncQueueService? _syncQueue;
  final TelemetryService? _telemetry;
  bool _isRefreshing = false;
  bool get testMode => !ApiConstants.useRealApi;

  ApiClient._internal(
    StorageService? storageService,
    this._syncQueue,
    this._telemetry,
  ) : _storage = storageService ?? StorageService() {
    dio = Dio(
      BaseOptions(
        baseUrl: ApiConstants.baseUrl,
        // Keep login and data calls resilient on slower networks.
        connectTimeout: const Duration(seconds: 30),
        sendTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 45),
        headers: {'Content-Type': 'application/json'},
      ),
    );

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: _onRequest,
        onResponse: _onResponse,
        onError: _onError,
      ),
    );
  }

  Future<void> _onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final token = await _storage.accessToken;
    if (token != null) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    options.extra['startTime'] = DateTime.now().millisecondsSinceEpoch;
    handler.next(options);
  }

  void _onResponse(Response response, ResponseInterceptorHandler handler) {
    final startTime = response.requestOptions.extra['startTime'] as int?;
    if (startTime != null) {
      final duration = DateTime.now().millisecondsSinceEpoch - startTime;
      _telemetry?.recordNetworkHit(response.requestOptions.path, duration);
    }
    handler.next(response);
  }

  Future<void> _onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    if (err.response?.statusCode == 401 && !_isRefreshing) {
      _isRefreshing = true;
      try {
        final rt = await _storage.refreshToken;
        if (rt != null) {
          final res = await Dio(
            BaseOptions(baseUrl: ApiConstants.baseUrl),
          ).post(ApiConstants.refresh, data: {'refreshToken': rt});
          final data = res.data as Map<String, dynamic>;
          await _storage.saveTokens(
            accessToken: data['accessToken'] as String,
            refreshToken: data['refreshToken'] as String,
          );
          if (data['user'] != null) {
            await _storage.saveUser(data['user'] as Map<String, dynamic>);
          }
          _isRefreshing = false;
          // Reconnect socket with the new token
          SocketService().connect(data['accessToken'] as String);
          final opts = err.requestOptions;
          opts.headers['Authorization'] = 'Bearer ${data['accessToken']}';
          final retry = await dio.fetch(opts);
          return handler.resolve(retry);
        }
      } catch (_) {
        _isRefreshing = false;
        await _storage.clearAll();
      }
    }

    // Measure latency even on errors
    final startTime = err.requestOptions.extra['startTime'] as int?;
    if (startTime != null) {
      final duration = DateTime.now().millisecondsSinceEpoch - startTime;
      _telemetry?.recordNetworkHit(err.requestOptions.path, duration);
    }

    // Queue failed mutations for offline sync (Optimistic UI).
    // IMPORTANT: Exclude real-time endpoints (AI chat, auth) that require
    // a live server response — they must NOT be silently resolved as success.
    final isRealTimeEndpoint = _isRealTimeOnlyPath(err.requestOptions.path);
    final isReplay =
        err.requestOptions.extra[SyncQueueService.replayFlag] == true;
    if (!isReplay &&
        _isNetworkError(err) &&
        _isMutation(err.requestOptions.method) &&
        !isRealTimeEndpoint) {
      await _syncQueue?.enqueue(
        path: err.requestOptions.path,
        method: err.requestOptions.method,
        data: err.requestOptions.data,
      );

      // Return a mock success response so UI proceeds optimistically
      return handler.resolve(
        Response(
          requestOptions: err.requestOptions,
          statusCode: 202, // Accepted for background processing
          data: {'status': 'queued_offline'},
        ),
      );
    }

    handler.next(err);
  }

  bool _isNetworkError(DioException err) {
    return err.type == DioExceptionType.connectionTimeout ||
        err.type == DioExceptionType.sendTimeout ||
        err.type == DioExceptionType.receiveTimeout ||
        err.type == DioExceptionType.connectionError ||
        err.type == DioExceptionType.unknown;
  }

  bool _isMutation(String method) {
    final m = method.toUpperCase();
    return m == 'POST' || m == 'PUT' || m == 'PATCH' || m == 'DELETE';
  }

  /// Paths that require a real-time server response and must NEVER be resolved
  /// as a fake offline-queue success. Failures on these paths must propagate
  /// as actual errors so the UI can show the correct error state.
  bool _isRealTimeOnlyPath(String path) {
    return path.contains('/ai/') ||
           path.contains('/auth/') ||
           path.contains('/login') ||
           path.contains('/refresh');
  }

  /// Changing the password revokes existing refresh tokens, so the fresh pair
  /// returned by the server has to replace the stored one.
  Future<void> changePassword(
    String currentPassword,
    String newPassword,
  ) async {
    final data = await post(
      ApiConstants.changePassword,
      data: {'currentPassword': currentPassword, 'newPassword': newPassword},
    );
    final access = data['accessToken'];
    final refresh = data['refreshToken'];
    if (access is String && refresh is String) {
      await _storage.saveTokens(accessToken: access, refreshToken: refresh);
    }
  }

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    if (testMode) {
      // Simulate immediate connection failure to trigger fallbacks quickly.
      throw DioException(
        requestOptions: RequestOptions(path: path),
        type: DioExceptionType.connectionError,
      );
    }
    try {
      final res = await dio.get(path, queryParameters: queryParameters);
      return _extractData(res);
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  Future<List<dynamic>> getList(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    if (testMode) {
      throw DioException(
        requestOptions: RequestOptions(path: path),
        type: DioExceptionType.connectionError,
      );
    }
    try {
      final res = await dio.get(path, queryParameters: queryParameters);
      if (res.data is List) return res.data as List<dynamic>;
      // Handle wrapped responses: {"data":[...]}, {"messages":[...]},
      // {"items":[...]}, {"results":[...]}
      if (res.data is Map<String, dynamic>) {
        for (final key in ['data', 'messages', 'items', 'results']) {
          final payload = res.data[key];
          if (payload is List) return payload;
        }
      }
      return [];
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  Future<Map<String, dynamic>> post(String path, {dynamic data}) async {
    if (testMode) {
      throw DioException(
        requestOptions: RequestOptions(path: path),
        type: DioExceptionType.connectionError,
      );
    }
    try {
      final res = await dio.post(path, data: data);
      return _extractData(res);
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  Future<Map<String, dynamic>> patch(String path, {dynamic data}) async {
    if (testMode) {
      throw DioException(
        requestOptions: RequestOptions(path: path),
        type: DioExceptionType.connectionError,
      );
    }
    try {
      final res = await dio.patch(path, data: data);
      return _extractData(res);
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  Future<Map<String, dynamic>> put(String path, {dynamic data}) async {
    if (testMode) {
      throw DioException(
        requestOptions: RequestOptions(path: path),
        type: DioExceptionType.connectionError,
      );
    }
    try {
      final res = await dio.put(path, data: data);
      return _extractData(res);
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  Future<Map<String, dynamic>> delete(String path, {dynamic data}) async {
    if (testMode) {
      throw DioException(
        requestOptions: RequestOptions(path: path),
        type: DioExceptionType.connectionError,
      );
    }
    try {
      final res = await dio.delete(path, data: data);
      return _extractData(res);
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  Future<Map<String, dynamic>> uploadFile(
    String path,
    String filePath, {
    String fieldName = 'file',
    Map<String, dynamic>? additionalData,
  }) async {
    if (testMode) {
      throw DioException(
        requestOptions: RequestOptions(path: path),
        type: DioExceptionType.connectionError,
      );
    }
    try {
      final formData = FormData.fromMap({
        fieldName: await MultipartFile.fromFile(filePath),
        ...?additionalData,
      });

      final res = await dio.post(
        path,
        data: formData,
        options: Options(headers: {'Content-Type': 'multipart/form-data'}),
      );
      return _extractData(res);
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  Map<String, dynamic> _extractData(Response res) {
    if (res.data is Map<String, dynamic>) {
      return res.data as Map<String, dynamic>;
    }
    return {'data': res.data};
  }

  ApiException _handleDioError(DioException e) {
    if (e.type == DioExceptionType.connectionError) {
      return NetworkException();
    }
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return ApiException(
        message: 'Connection is slow and request timed out. Please try again.',
      );
    }
    final statusCode = e.response?.statusCode;
    final data = e.response?.data;
    String message = 'Something went wrong';
    if (data is Map<String, dynamic>) {
      final raw = data['message'];
      if (raw is String) {
        message = raw;
      } else if (raw is List) {
        message = raw.join(', ');
      }
    }
    if (statusCode == 401) return UnauthorizedException(message: message);
    return ApiException(message: message, statusCode: statusCode);
  }
}
