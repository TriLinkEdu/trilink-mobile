import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/models/curriculum_models.dart';
import '../repositories/student_curriculum_repository.dart';

part 'course_list_state.dart';

class CourseListCubit extends Cubit<CourseListState> {
  final StudentCurriculumRepository _repository;
  DateTime? _lastCoursesLoadedAt;
  final Map<String, DateTime?> _lastTopicsLoadedAt = {};

  // No TTL - rely on cache-first loading with background refresh

  CourseListCubit(this._repository) : super(const CourseListState());

  Future<void> loadCoursesIfNeeded() async {
    // Skip if already loaded (state has data)
    if (state.status == CourseListStatus.loaded && state.subjects.isNotEmpty) {
      return;
    }

    final cached = _repository.getCached();
    if (cached != null) {
      if (state.status != CourseListStatus.loaded) {
        emit(CourseListState(
          status: CourseListStatus.loaded,
          subjects: cached,
        ));
      }
      _silentRefreshCourses();
      return;
    }

    await loadCourses();
  }

  Future<void> loadTopicsIfNeeded(String subjectId) async {
    // Skip if already loaded (state has data)
    if (state.topicsStatus == CourseListStatus.loaded && state.topics.isNotEmpty) {
      return;
    }
    await loadTopics(subjectId);
  }

  Future<void> loadCourses() async {
    emit(state.copyWith(status: CourseListStatus.loading));
    try {
      final subjects = await _repository.fetchSubjects();
      emit(
        CourseListState(status: CourseListStatus.loaded, subjects: subjects),
      );
      _lastCoursesLoadedAt = DateTime.now();
    } catch (e) {
      emit(
        state.copyWith(
          status: CourseListStatus.error,
          errorMessage: 'Unable to load courses: $e',
        ),
      );
    }
  }

  Future<void> _silentRefreshCourses() async {
    try {
      final subjects = await _repository.fetchSubjects();
      if (!isClosed) {
        emit(CourseListState(
          status: CourseListStatus.loaded,
          subjects: subjects,
        ));
        _lastCoursesLoadedAt = DateTime.now();
      }
    } catch (_) {}
  }

  Future<void> loadTopics(String subjectId) async {
    emit(state.copyWith(topicsStatus: CourseListStatus.loading));
    try {
      final topics = await _repository.fetchTopics(subjectId);
      emit(
        state.copyWith(topicsStatus: CourseListStatus.loaded, topics: topics),
      );
      _lastTopicsLoadedAt[subjectId] = DateTime.now();
    } catch (e) {
      emit(
        state.copyWith(
          topicsStatus: CourseListStatus.error,
          errorMessage: 'Unable to load topics: $e',
        ),
      );
    }
  }
}
