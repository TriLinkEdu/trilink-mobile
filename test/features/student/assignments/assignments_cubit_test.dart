import 'package:flutter_test/flutter_test.dart';

import 'package:trilink_mobile/features/student/assignments/cubit/assignments_cubit.dart';
import 'package:trilink_mobile/features/student/assignments/models/assignment_model.dart';
import 'package:trilink_mobile/features/student/assignments/repositories/student_assignments_repository.dart';

class _FakeRepo implements StudentAssignmentsRepository {
  List<AssignmentModel>? _cache;
  List<AssignmentModel>? _response;
  Object? _error;

  void respondWith(List<AssignmentModel> data) {
    _response = data;
    _error = null;
  }

  void throwWith(Object e) {
    _error = e;
    _response = null;
  }

  void setCache(List<AssignmentModel>? data) => _cache = data;

  @override
  Future<List<AssignmentModel>> fetchAssignments() async {
    if (_error != null) throw _error!;
    return _response ?? const [];
  }

  @override
  Future<AssignmentModel> fetchAssignmentById(String id) async =>
      throw UnimplementedError();

  @override
  Future<void> submitAssignment(String id, String content) async {}

  @override
  Future<void> submitAssignmentWithFile(
    String id,
    String content, {
    String? filePath,
  }) async {}

  @override
  Future<List<AssignmentModel>> refresh() => fetchAssignments();

  @override
  List<AssignmentModel>? getCached() => _cache;

  @override
  void clearCache() => _cache = null;
}

final _stubAssignment = AssignmentModel(
  id: 'a1',
  title: 'Math HW',
  subject: 'Math',
  description: 'Complete exercises 1-10',
  dueDate: DateTime(2025, 6, 1),
  status: AssignmentStatus.pending,
);

void main() {
  group('AssignmentsCubit', () {
    test('initial state is correct', () {
      final cubit = AssignmentsCubit(_FakeRepo());
      expect(cubit.state.status, AssignmentsStatus.initial);
      expect(cubit.state.assignments, isEmpty);
      expect(cubit.state.activeFilter, isNull);
      expect(cubit.state.isSubmitting, isFalse);
    });

    test('loadAssignments: loading → loaded on success', () async {
      final repo = _FakeRepo()..respondWith([_stubAssignment]);
      final cubit = AssignmentsCubit(repo);

      final statuses = <AssignmentsStatus>[];
      cubit.stream.listen((s) => statuses.add(s.status));
      await cubit.loadAssignments();
      await pumpEventQueue();

      expect(statuses, [AssignmentsStatus.loading, AssignmentsStatus.loaded]);
      expect(cubit.state.assignments, [_stubAssignment]);
    });

    test('loadAssignments: loading → error on failure', () async {
      final repo = _FakeRepo()..throwWith(Exception('timeout'));
      final cubit = AssignmentsCubit(repo);

      final statuses = <AssignmentsStatus>[];
      cubit.stream.listen((s) => statuses.add(s.status));
      await cubit.loadAssignments();
      await pumpEventQueue();

      expect(statuses, [AssignmentsStatus.loading, AssignmentsStatus.error]);
      expect(cubit.state.errorMessage, isNotNull);
    });

    test('filtered getter returns only matching status', () async {
      final repo = _FakeRepo()
        ..respondWith([
          _stubAssignment,
          AssignmentModel(
            id: 'a2',
            title: 'Science Lab',
            subject: 'Science',
            description: 'Lab report',
            dueDate: DateTime(2025, 6, 5),
            status: AssignmentStatus.submitted,
          ),
        ]);
      final cubit = AssignmentsCubit(repo);
      await cubit.loadAssignments();
      await pumpEventQueue();
      cubit.filterByStatus(AssignmentStatus.pending);

      expect(cubit.state.filtered.length, 1);
      expect(cubit.state.filtered.first.id, 'a1');
    });

    test('filterByStatus(null) clears filter', () async {
      final repo = _FakeRepo()..respondWith([_stubAssignment]);
      final cubit = AssignmentsCubit(repo);
      await cubit.loadAssignments();
      await pumpEventQueue();
      cubit.filterByStatus(AssignmentStatus.pending);
      cubit.filterByStatus(null);

      expect(cubit.state.activeFilter, isNull);
      expect(cubit.state.filtered.length, 1);
    });

    test('loadIfNeeded uses cache and skips loading state', () async {
      final repo = _FakeRepo()
        ..setCache([_stubAssignment])
        ..respondWith([_stubAssignment]);
      final cubit = AssignmentsCubit(repo);

      final statuses = <AssignmentsStatus>[];
      cubit.stream.listen((s) => statuses.add(s.status));
      await cubit.loadIfNeeded();
      await pumpEventQueue();

      expect(statuses, [AssignmentsStatus.loaded]);
      expect(cubit.state.assignments, [_stubAssignment]);
    });
  });
}
