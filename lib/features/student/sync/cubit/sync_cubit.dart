import 'package:flutter_bloc/flutter_bloc.dart';
import '../repositories/student_sync_repository.dart';
import 'sync_state.dart';

export 'sync_state.dart';

class SyncCubit extends Cubit<SyncState> {
  final StudentSyncRepository _repository;
  DateTime? _lastLoadedAt;

  // No TTL - rely on cache-first loading with background refresh

  SyncCubit(this._repository) : super(const SyncState());

  Future<void> loadIfNeeded() async {
    // Skip if already loaded (state has data)
    if (state.status == SyncStatus.loaded && state.items.isNotEmpty) {
      return;
    }

    final cached = _repository.getCached();
    if (cached != null) {
      if (state.status != SyncStatus.loaded) {
        emit(state.copyWith(
          status: SyncStatus.loaded,
          items: cached,
          errorMessage: null,
        ));
      }
      _silentRefresh();
      return;
    }

    await loadSyncStatus();
  }

  Future<void> loadSyncStatus() async {
    emit(state.copyWith(status: SyncStatus.loading));
    try {
      final items = await _repository.fetchSyncStatus();
      emit(SyncState(status: SyncStatus.loaded, items: items));
      _lastLoadedAt = DateTime.now();
    } catch (e) {
      emit(
        state.copyWith(
          status: SyncStatus.error,
          errorMessage: 'Unable to load sync status.',
        ),
      );
    }
  }

  Future<void> triggerSync() async {
    final items = await _repository.triggerSync();
    emit(SyncState(status: SyncStatus.loaded, items: items));
    _lastLoadedAt = DateTime.now();
  }

  Future<void> _silentRefresh() async {
    try {
      final items = await _repository.fetchSyncStatus();
      if (!isClosed) {
        emit(SyncState(status: SyncStatus.loaded, items: items));
        _lastLoadedAt = DateTime.now();
      }
    } catch (_) {}
  }
}
