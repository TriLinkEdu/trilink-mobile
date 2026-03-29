import 'package:flutter_bloc/flutter_bloc.dart';
import '../repositories/student_courses_repository.dart';
import 'course_resource_detail_state.dart';

export 'course_resource_detail_state.dart';

class CourseResourceDetailCubit extends Cubit<CourseResourceDetailState> {
  final StudentCoursesRepository _repository;
  final String resourceId;
  DateTime? _lastLoadedAt;


  CourseResourceDetailCubit(this._repository, this.resourceId)
    : super(const CourseResourceDetailState());

  Future<void> loadIfNeeded() async {
    // Skip if already loaded (state has data)
    if (state.status == CourseResourceDetailStatus.loaded && state.resource != null) {
      return;
    }

    final cached = _repository.getCached();
    if (cached != null) {
      final found = cached.where((r) => r.id == resourceId).toList();
      final resource = found.isNotEmpty ? found.first : null;
      if (resource != null && state.status != CourseResourceDetailStatus.loaded) {
        emit(state.copyWith(
          status: CourseResourceDetailStatus.loaded,
          resource: resource,
          errorMessage: null,
        ));
      }
      _silentRefresh();
      return;
    }

    await loadResource();
  }

  Future<void> _silentRefresh() async {
    try {
      final resource = await _repository.fetchResourceById(resourceId);
      if (!isClosed && resource != null) {
        emit(state.copyWith(
          status: CourseResourceDetailStatus.loaded,
          resource: resource,
          errorMessage: null,
        ));
        _lastLoadedAt = DateTime.now();
      }
    } catch (_) {}
  }

  Future<void> loadResource() async {
    emit(state.copyWith(status: CourseResourceDetailStatus.loading));
    try {
      final resource = await _repository.fetchResourceById(resourceId);
      if (resource != null) {
        emit(
          CourseResourceDetailState(
            status: CourseResourceDetailStatus.loaded,
            resource: resource,
          ),
        );
      } else {
        emit(
          state.copyWith(
            status: CourseResourceDetailStatus.error,
            errorMessage: 'Resource not found',
          ),
        );
      }
    } catch (e) {
      emit(
        state.copyWith(
          status: CourseResourceDetailStatus.error,
          errorMessage: e.toString(),
        ),
      );
    }
  }
}
