import 'package:flutter_bloc/flutter_bloc.dart';
import '../repositories/student_courses_repository.dart';
import 'course_resources_state.dart';

export 'course_resources_state.dart';

class CourseResourcesCubit extends Cubit<CourseResourcesState> {
  final StudentCoursesRepository _repository;
  DateTime? _lastLoadedAt;
  String? _lastSubjectId;

  CourseResourcesCubit(this._repository) : super(const CourseResourcesState());

  Future<void> loadIfNeeded({String? subjectId}) async {
    // Skip if already loaded (state has data)
    if (state.status == CourseResourcesStatus.loaded && state.resources.isNotEmpty) {
      return;
    }

    final cached = _repository.getCached();
    if (cached != null) {
      if (state.status != CourseResourcesStatus.loaded) {
        emit(state.copyWith(
          status: CourseResourcesStatus.loaded,
          resources: cached,
          errorMessage: null,
        ));
      }
      _silentRefresh();
      return;
    }

    await loadResources(subjectId: subjectId);
  }

  Future<void> loadResources({String? subjectId}) async {
    emit(state.copyWith(status: CourseResourcesStatus.loading));
    try {
      final resources = subjectId == null || subjectId.isEmpty
          ? await _repository.fetchCourseResources()
          : await _repository.fetchResourcesBySubject(subjectId);
      emit(
        CourseResourcesState(
          status: CourseResourcesStatus.loaded,
          resources: resources,
        ),
      );
      _lastLoadedAt = DateTime.now();
      _lastSubjectId = subjectId;
    } catch (e) {
      emit(
        state.copyWith(
          status: CourseResourcesStatus.error,
          errorMessage: 'Unable to load resources: $e',
        ),
      );
    }
  }

  Future<void> _silentRefresh() async {
    try {
      final resources = (_lastSubjectId == null || _lastSubjectId!.isEmpty)
          ? await _repository.fetchCourseResources()
          : await _repository.fetchResourcesBySubject(_lastSubjectId!);
      if (!isClosed) {
        emit(state.copyWith(status: CourseResourcesStatus.loaded, resources: resources));
        _lastLoadedAt = DateTime.now();
      }
    } catch (_) {}
  }
}
