import 'package:flutter_bloc/flutter_bloc.dart';
import '../models/exam_model.dart';
import '../repositories/student_exams_repository.dart';
import 'exam_attempt_state.dart';

export 'exam_attempt_state.dart';

class ExamAttemptCubit extends Cubit<ExamAttemptState> {
  final StudentExamsRepository _repository;
  String? _lastRequestedExamId;
  DateTime? _lastExamLoadedAt;

  // No TTL - rely on cache-first loading with background refresh

  ExamAttemptCubit(this._repository) : super(const ExamAttemptState());

  Future<void> loadExamIfNeeded(String? examId) async {
    // Skip if already loaded for this exam (state has data)
    if (state.status == ExamAttemptStatus.loaded && state.exam?.id == examId) {
      return;
    }
    await loadExam(examId);
  }

  Future<void> loadExam(String? examId) async {
    _lastRequestedExamId = examId;
    emit(state.copyWith(status: ExamAttemptStatus.loading));
    try {
      ExamModel exam;
      if (examId != null) {
        exam = await _repository.fetchExamQuestions(examId);
      } else {
        final exams = await _repository.fetchAvailableExams();
        if (exams.isEmpty) throw Exception('No exams available');
        exam = await _repository.fetchExamQuestions(exams.first.id);
      }
      emit(
        state.copyWith(
          status: ExamAttemptStatus.loaded,
          exam: exam,
          errorMessage: null,
        ),
      );
      _lastExamLoadedAt = DateTime.now();
    } catch (e) {
      emit(
        state.copyWith(
          status: ExamAttemptStatus.error,
          errorMessage: 'Unable to load exam.',
        ),
      );
    }
  }

  Future<void> retryLoadExam() => loadExam(_lastRequestedExamId);

  Future<void> startAttempt(String examId, String studentId) async {
    try {
      final attempt = await _repository.startAttempt(examId, studentId);
      emit(state.copyWith(attemptId: attempt.id));
    } catch (e) {
      emit(state.copyWith(submissionErrorMessage: 'Unable to track attempt.'));
    }
  }

  /// Returns true once the server has accepted the answers. Scores stay
  /// hidden until the teacher releases them, so none is computed here.
  Future<bool> submitCurrentExam(Map<String, String> answers) async {
    final exam = state.exam;
    if (exam == null) return false;

    emit(
      state.copyWith(
        submissionStatus: ExamSubmissionStatus.submitting,
        submissionErrorMessage: null,
      ),
    );

    try {
      final attemptId = state.attemptId;
      if (attemptId == null || attemptId.isEmpty) {
        throw StateError('Exam attempt is not initialized.');
      }

      await _repository.submitAttempt(attemptId, answers);
      emit(state.copyWith(submissionStatus: ExamSubmissionStatus.success));
      return true;
    } catch (e) {
      emit(
        state.copyWith(
          submissionStatus: ExamSubmissionStatus.error,
          submissionErrorMessage: 'Failed to submit exam.',
        ),
      );
      return false;
    }
  }

  void clearSubmissionStatus() {
    emit(
      state.copyWith(
        submissionStatus: ExamSubmissionStatus.idle,
        submissionErrorMessage: null,
      ),
    );
  }
}
