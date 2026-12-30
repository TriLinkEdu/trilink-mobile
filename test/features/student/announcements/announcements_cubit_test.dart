import 'package:flutter_test/flutter_test.dart';

import 'package:trilink_mobile/features/student/announcements/cubit/announcements_cubit.dart';
import 'package:trilink_mobile/features/student/announcements/models/announcement_model.dart';
import 'package:trilink_mobile/features/student/announcements/repositories/student_announcements_repository.dart';

class _FakeRepo implements StudentAnnouncementsRepository {
  List<AnnouncementModel>? _cache;
  List<AnnouncementModel>? _response;
  Object? _error;

  void respondWith(List<AnnouncementModel> data) {
    _response = data;
    _error = null;
  }

  void throwWith(Object e) {
    _error = e;
    _response = null;
  }

  void setCache(List<AnnouncementModel>? data) => _cache = data;

  @override
  Future<List<AnnouncementModel>> fetchAnnouncements() async {
    if (_error != null) throw _error!;
    return _response ?? const [];
  }

  @override
  List<AnnouncementModel>? getCached() => _cache;

  @override
  void clearCache() => _cache = null;
}

final _stubAnnouncement = AnnouncementModel(
  id: '1',
  title: 'Test Announcement',
  body: 'Body text',
  authorName: 'Teacher A',
  authorRole: 'Teacher',
  createdAt: DateTime(2025, 1, 1),
);

void main() {
  group('AnnouncementsCubit', () {
    test('initial state is correct', () {
      final cubit = AnnouncementsCubit(_FakeRepo());
      expect(cubit.state.status, AnnouncementsStatus.initial);
      expect(cubit.state.announcements, isEmpty);
      expect(cubit.state.errorMessage, isNull);
    });

    test('loadAnnouncements: loading → loaded on success', () async {
      final repo = _FakeRepo()..respondWith([_stubAnnouncement]);
      final cubit = AnnouncementsCubit(repo);

      final statuses = <AnnouncementsStatus>[];
      cubit.stream.listen((s) => statuses.add(s.status));
      await cubit.loadAnnouncements();
      await pumpEventQueue();

      expect(statuses, [
        AnnouncementsStatus.loading,
        AnnouncementsStatus.loaded,
      ]);
      expect(cubit.state.announcements, [_stubAnnouncement]);
    });

    test('loadAnnouncements: loading → error on failure', () async {
      final repo = _FakeRepo()..throwWith(Exception('network down'));
      final cubit = AnnouncementsCubit(repo);

      final statuses = <AnnouncementsStatus>[];
      cubit.stream.listen((s) => statuses.add(s.status));
      await cubit.loadAnnouncements();
      await pumpEventQueue();

      expect(statuses, [
        AnnouncementsStatus.loading,
        AnnouncementsStatus.error,
      ]);
      expect(cubit.state.errorMessage, isNotNull);
    });

    test('loadIfNeeded uses cache and skips loading state', () async {
      final repo = _FakeRepo()
        ..setCache([_stubAnnouncement])
        ..respondWith([_stubAnnouncement]);
      final cubit = AnnouncementsCubit(repo);

      final statuses = <AnnouncementsStatus>[];
      cubit.stream.listen((s) => statuses.add(s.status));
      await cubit.loadIfNeeded();
      await pumpEventQueue();

      expect(statuses, [AnnouncementsStatus.loaded]);
      expect(cubit.state.announcements, [_stubAnnouncement]);
    });

    test('loadIfNeeded triggers full load when no cache', () async {
      final repo = _FakeRepo()..respondWith([_stubAnnouncement]);
      final cubit = AnnouncementsCubit(repo);

      final statuses = <AnnouncementsStatus>[];
      cubit.stream.listen((s) => statuses.add(s.status));
      await cubit.loadIfNeeded();
      await pumpEventQueue();

      expect(statuses, [
        AnnouncementsStatus.loading,
        AnnouncementsStatus.loaded,
      ]);
      expect(cubit.state.announcements, [_stubAnnouncement]);
    });
  });
}
