import 'package:get_it/get_it.dart';
import '../../../core/services/sync_queue_service.dart';
import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/models/user_model.dart';
import '../../../core/routes/route_names.dart';
import '../../../core/services/chat_socket_service.dart';
import '../../../core/services/socket_service.dart';
import '../repositories/auth_repository.dart';
import '../services/auth_service.dart' show AuthService;
import 'auth_state.dart';

export 'auth_state.dart';

class AuthCubit extends Cubit<AuthState> {
  final AuthRepository _repository;
  final ChatSocketService? _chatSocket;
  final List<void Function()> _onLogout;

  AuthCubit({
    required AuthRepository repository,
    ChatSocketService? chatSocketService,
    List<void Function()> onLogout = const [],
  })  : _repository = repository,
        _chatSocket = chatSocketService,
        _onLogout = onLogout,
        super(const AuthState());

  UserModel? get currentUser => state.user;
  String? get currentRole => state.role;

  Future<bool> tryRestoreSession() async {
    try {
      final user = await _repository.restoreSession();
      if (user == null) return false;
      emit(AuthState(
        status: AuthStatus.authenticated,
        user: user,
        role: AuthService().currentRole ?? user.role.name,
      ));
      unawaited(_chatSocket?.connect());
      return true;
    } catch (_) {
      return false;
    }
  }

  String homeRouteForRole(String? role) => switch (role) {
        'teacher' => RouteNames.teacherDashboard,
        'parent' => RouteNames.parentHome,
        _ => RouteNames.studentDashboard,
      };

  Future<void> login({
    required String email,
    required String password,
    required String role,
  }) async {
    emit(state.copyWith(status: AuthStatus.loading));
    try {
      final user = await _repository.login(email: email, password: password, role: role);
      emit(AuthState(
        status: AuthStatus.authenticated,
        user: user,
        role: role,
      ));
      unawaited(_chatSocket?.connect());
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
    _chatSocket?.disconnect();
    SocketService().disconnect();
    for (final cb in _onLogout) { cb(); }
    if (GetIt.instance.isRegistered<SyncQueueService>()) {
      await GetIt.instance<SyncQueueService>().clear();
    }
    await _repository.logout();
    emit(const AuthState(status: AuthStatus.unauthenticated));
  }

  void updateUser(UserModel user) {
    emit(state.copyWith(user: user));
  }
}
