import '../../../core/constants/api_constants.dart';
import '../../../core/models/user_model.dart';
import '../../../core/network/api_client.dart';
import '../services/auth_service.dart';
import 'auth_repository.dart';

/// Real [AuthRepository] backed by [AuthService] which calls the NestJS backend.
class RealAuthRepository implements AuthRepository {
  final AuthService _authService = AuthService();

  @override
  Future<UserModel> login({
    required String email,
    required String password,
    required String role,
  }) async {
    return _authService.login(email: email, password: password, role: role);
  }

  @override
  Future<UserModel> loginOffline() {
    throw UnimplementedError('Offline login is not supported');
  }

  @override
  Future<UserModel> register({
    required String name,
    required String email,
    required String password,
    required String role,
  }) {
    throw UnimplementedError('Self-registration is not supported');
  }

  @override
  Future<void> forgotPassword({required String email}) async {
    await ApiClient().post(
      ApiConstants.forgotPassword,
      data: {'email': email},
    );
  }

  @override
  Future<void> logout() async {
    await _authService.logout();
  }

  @override
  Future<UserModel?> restoreSession() async {
    final ok = await _authService.tryRestoreSession();
    if (!ok) return null;
    return _authService.currentUser;
  }
}
