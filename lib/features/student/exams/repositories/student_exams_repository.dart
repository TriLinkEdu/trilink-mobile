import '../models/exam_model.dart';

abstract class StudentExamsRepository {
  Future<List<ExamModel>> fetchAvailableExams();
  Future<ExamModel> fetchExamQuestions(String examId);
  Future<ExamResultModel> submitExam(String examId, Map<String, int> answers);
  Future<ExamAttemptModel> startAttempt(String examId, String studentId);

  /// [answers] maps question id to the chosen option's text, or the typed text.
  Future<ExamAttemptModel> submitAttempt(
    String attemptId,
    Map<String, String> answers,
  );

  List<ExamModel>? getCached() => null;
  void clearCache() {}
}
