import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/models/user_model.dart';
import '../../../core/routes/route_names.dart';
import '../repositories/auth_repository.dart';
import '../services/auth_service.dart';
import 'auth_state.dart';

export 'auth_state.dart';

class AuthCubit extends Cubit<AuthState> {
  final AuthRepository _repository;

  AuthCubit({required AuthRepository repository})
      : _repository = repository,
        super(const AuthState());

  UserModel? get currentUser => state.user;
  String? get currentRole => state.role;

  Future<bool> tryRestoreSession() async {
    try {
      final user = await _repository.restoreSession();
      if (user == null) return false;
      final role = AuthService().currentRole ?? user.role.name;
      emit(AuthState(
        status: AuthStatus.authenticated,
        user: user,
        role: role,
      ));
      return true;
    } catch (_) {
      return false;
    }
  }

  String homeRouteForRole(String? role) {
    switch (role) {
      case 'teacher':
        return RouteNames.teacherDashboard;
      case 'parent':
        return RouteNames.parentHome;
      case 'student':
      default:
        return RouteNames.studentDashboard;
    }
  }

  Future<void> login({
    required String email,
    required String password,
    required String role,
  }) async {
    emit(state.copyWith(status: AuthStatus.loading));
    try {
      final user = await _repository.login(
        email: email,
        password: password,
        role: role,
      );
      AuthService().syncSession(user: user, role: role);
      emit(AuthState(
        status: AuthStatus.authenticated,
        user: user,
        role: role,
      ));
    } catch (e) {
      emit(state.copyWith(
        status: AuthStatus.failure,
        errorMessage: e.toString(),
      ));
      rethrow;
    }
  }

  Future<void> loginOffline() async {
    emit(state.copyWith(status: AuthStatus.loading));
    try {
      final user = await _repository.loginOffline();
      AuthService().syncSession(user: user, role: 'student');
      emit(AuthState(
        status: AuthStatus.authenticated,
        user: user,
        role: 'student',
      ));
    } catch (e) {
      emit(state.copyWith(
        status: AuthStatus.failure,
        errorMessage: e.toString(),
      ));
    }
  }

  Future<void> register({
    required String name,
    required String email,
    required String password,
    required String role,
  }) async {
    emit(state.copyWith(status: AuthStatus.loading));
    try {
      final user = await _repository.register(
        name: name,
        email: email,
        password: password,
        role: role,
      );
      AuthService().syncSession(user: user, role: role);
      emit(AuthState(
        status: AuthStatus.authenticated,
        user: user,
        role: role,
      ));
    } catch (e) {
      emit(state.copyWith(
        status: AuthStatus.failure,
        errorMessage: e.toString(),
      ));
    }
  }

  Future<void> forgotPassword({required String email}) =>
      _repository.forgotPassword(email: email);

  Future<void> logout() async {
    await _repository.logout();
    emit(const AuthState(status: AuthStatus.unauthenticated));
  }

  void updateUser(UserModel user) {
    final role = state.role ?? user.role.name;
    AuthService().syncSession(user: user, role: role);
    emit(state.copyWith(user: user));
  }
}
