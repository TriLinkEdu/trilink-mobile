import '../../../core/network/api_client.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/models/user_model.dart';
import '../../student/chat/repositories/real_student_chat_repository.dart';
import '../../../core/network/chat_realtime_service.dart';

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

  /// Keep the singleton session in sync with [AuthCubit] (and other callers)
  /// so teacher/parent screens that still read [AuthService] see the same user.
  void syncSession({required UserModel user, required String role}) {
    _currentUser = user;
    _currentRole = role;
  }

  Future<UserModel> login({
    required String email,
    required String password,
    required String role,
  }) async {
    try {
      final data = await _api.post(ApiConstants.login, data: {
        'email': email,
        'password': password,
        'role': role,
      });

      await _storage.saveTokens(
        accessToken: data['accessToken'] as String,
        refreshToken: data['refreshToken'] as String,
      );

      final userJson = data['user'] as Map<String, dynamic>;
      await _storage.saveUser(userJson);
      await _storage.saveRole(role);

      _currentUser = UserModel.fromJson(userJson);
      _currentRole = role;

      // Fetch complete user profile after login
      try {
        await fetchMe();
      } catch (_) {
        // Continue with login payload if /me fails
      }

      return _currentUser!;
    } catch (e) {
      rethrow;
    }
  }

  Future<UserModel> fetchMe() async {
    try {
      final data = await _api.get(ApiConstants.me);
      _currentUser = UserModel.fromJson(data);
      await _storage.saveUser(data);
      return _currentUser!;
    } catch (e) {
      if (_currentUser != null) return _currentUser!;
      final saved = await _storage.getUser();
      if (saved != null) {
        _currentUser = UserModel.fromJson(saved);
        return _currentUser!;
      }
      // Never invent a fake teacher/student identity on failure.
      rethrow;
    }
  }

  Future<void> refreshTokens() async {
    final rt = await _storage.refreshToken;
    if (rt == null) return;

    try {
      final data = await _api.post(ApiConstants.refresh, data: {
        'refreshToken': rt,
      });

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
  }) async {
    await _api.changePassword(currentPassword, newPassword);
  }

  Future<void> logout() async {
    _currentUser = null;
    _currentRole = null;
    await _storage.clearAll();
    // Drop in-memory chat data so the next user on this device never sees the
    // previous user's conversations/messages (the caches are static/global).
    RealStudentChatRepository.clearCaches();
    ChatRealtimeService().disconnect();
  }

  Future<bool> tryRestoreSession() async {
    final hasTokens = await _storage.hasTokens;
    final savedUser = await _storage.getUser();
    if (savedUser == null) return false;

    _currentUser = UserModel.fromJson(savedUser);
    _currentRole = await _storage.getRole();

    if (hasTokens) {
      try {
        await fetchMe();
      } catch (_) {
        // Keep cached identity if /me is temporarily unavailable.
      }
    }

    return _currentUser != null;
  }
}
