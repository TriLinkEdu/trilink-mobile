import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../models/exam_model.dart';
import '../repositories/student_exams_repository.dart';

// ── State ──

enum ExamListStatus { initial, loading, loaded, error }

class ExamListState extends Equatable {
  final ExamListStatus status;
  final List<ExamModel> exams;
  final String? errorMessage;

  const ExamListState({
    this.status = ExamListStatus.initial,
    this.exams = const [],
    this.errorMessage,
  });

  ExamListState copyWith({
    ExamListStatus? status,
    List<ExamModel>? exams,
    String? errorMessage,
  }) {
    return ExamListState(
      status: status ?? this.status,
      exams: exams ?? this.exams,
      errorMessage: errorMessage,
    );
  }

  @override
  List<Object?> get props => [status, exams, errorMessage];
}

// ── Cubit ──

class ExamListCubit extends Cubit<ExamListState> {
  final StudentExamsRepository _repository;
  DateTime? _lastLoadedAt;

  // No TTL - rely on cache-first loading with background refresh

  ExamListCubit(this._repository) : super(const ExamListState());

  Future<void> loadIfNeeded() async {
    // Skip if already loaded (state has data)
    if (state.status == ExamListStatus.loaded && state.exams.isNotEmpty) {
      return;
    }

    final cached = _repository.getCached();
    if (cached != null) {
      if (state.status != ExamListStatus.loaded) {
        emit(ExamListState(status: ExamListStatus.loaded, exams: cached));
      }
      unawaited(_silentRefresh());
      return;
    }

    await loadExams();
  }

  Future<void> loadExams() async {
    emit(state.copyWith(status: ExamListStatus.loading));
    try {
      final exams = await _repository.fetchAvailableExams();
      emit(ExamListState(status: ExamListStatus.loaded, exams: exams));
      _lastLoadedAt = DateTime.now();
    } catch (e) {
      emit(
        state.copyWith(
          status: ExamListStatus.error,
          errorMessage: 'Unable to load exams: $e',
        ),
      );
    }
  }

  Future<void> _silentRefresh() async {
    try {
      final exams = await _repository.fetchAvailableExams();
      if (!isClosed) {
        emit(ExamListState(status: ExamListStatus.loaded, exams: exams));
        _lastLoadedAt = DateTime.now();
      }
    } catch (_) {}
  }
}
