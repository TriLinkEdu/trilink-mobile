import '../../../core/network/api_client.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/models/user_model.dart';
import '../../../core/services/socket_service.dart';

class AuthService {
  static final AuthService _instance = AuthService._internal();
  factory AuthService() => _instance;
  AuthService._internal();

  final ApiClient _api = ApiClient();
  final StorageService _storage = StorageService();

  UserModel? _currentUser;
  String? _currentRole;

  UserModel? get currentUser => _currentUser;
  String? get currentRole => _currentRole;

  bool get isStudent => _currentRole == 'student';
  bool get isTeacher => _currentRole == 'teacher';
  bool get isParent => _currentRole == 'parent';

  void setCurrentRole(String role) => _currentRole = role;

  Future<UserModel> login({
    required String email,
    required String password,
    String? role,
  }) async {
    try {
      final data = await _api.post(
        ApiConstants.login,
        data: {
          'email': email,
          'password': password,
          if (role != null && role.isNotEmpty) 'role': role,
        },
      );

      await _storage.saveTokens(
        accessToken: data['accessToken'] as String,
        refreshToken: data['refreshToken'] as String,
      );

      final userJson = data['user'] as Map<String, dynamic>;
      final serverRole = userJson['role'] as String?;
      final resolvedRole = (serverRole != null && serverRole.isNotEmpty)
          ? serverRole
          : (role ?? 'student');
      await _storage.saveUser(userJson);
      await _storage.saveRole(resolvedRole);

      _currentUser = UserModel.fromJson(userJson);
      _currentRole = resolvedRole;

      // Fetch complete user profile after login
      try {
        await fetchMe();
      } catch (_) {
        // Continue with login data if fetchMe fails
      }

      // Connect WebSocket for real-time chat
      unawaited(_connectSocket());

      return _currentUser!;
    } catch (e) {
      rethrow;
    }
  }

  /// Connect SocketService after a successful login.
  Future<void> _connectSocket() async {
    try {
      final token = await _storage.accessToken;
      if (token != null && token.isNotEmpty) {
        await SocketService().connect(token);
      }
    } catch (_) {
      // Non-fatal — chat will work in REST-only mode
    }
  }

  Future<UserModel> fetchMe() async {
    try {
      final data = await _api.get(ApiConstants.me);
      _currentUser = UserModel.fromJson(data);
      await _storage.saveUser(data);
      return _currentUser!;
    } catch (e) {
      if (_currentUser != null) {
        return _currentUser!;
      }
      final saved = await _storage.getUser();
      if (saved != null) {
        _currentUser = UserModel.fromJson(saved);
        return _currentUser!;
      }
      rethrow;
    }
  }

  Future<void> refreshTokens() async {
    final rt = await _storage.refreshToken;
    if (rt == null) return;

    try {
      final data = await _api.post(
        ApiConstants.refresh,
        data: {'refreshToken': rt},
      );

      await _storage.saveTokens(
        accessToken: data['accessToken'] as String,
        refreshToken: data['refreshToken'] as String,
      );

      if (data['user'] != null) {
        final userJson = data['user'] as Map<String, dynamic>;
        _currentUser = UserModel.fromJson(userJson);
        await _storage.saveUser(userJson);
      }
    } catch (_) {
      rethrow;
    }
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) => _api.changePassword(currentPassword, newPassword);

  Future<void> logout() async {
    SocketService().setPresence('offline');
    SocketService().disconnect();
    _currentUser = null;
    _currentRole = null;
    await _storage.clearAll();
  }

  Future<bool> tryRestoreSession() async {
    final hasTokens = await _storage.hasTokens;
    final savedUser = await _storage.getUser();
    if (savedUser != null) {
      _currentUser = UserModel.fromJson(savedUser);
      _currentRole = await _storage.getRole();

      // Fetch fresh user data if we have tokens
      if (hasTokens) {
        try {
          await fetchMe();
        } catch (_) {
          // Continue with cached data if fetchMe fails
        }
        // Reconnect WebSocket
        unawaited(_connectSocket());
      }

      return true;
    }
    if (!hasTokens) return false;
    return false;
  }
}

// Helper to fire-and-forget async calls
void unawaited(Future<void> future) {
  future.catchError((_) {});
}
