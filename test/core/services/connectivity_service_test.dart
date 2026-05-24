import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:trilink_mobile/core/services/connectivity_service.dart';
import 'package:trilink_mobile/core/services/sync_queue_service.dart';
import 'package:trilink_mobile/core/widgets/offline_banner.dart';

class _FakeSyncQueue implements SyncQueueService {
  int flushCallCount = 0;

  @override
  Future<void> flush() async => flushCallCount++;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

const _offline = [ConnectivityResult.none];
const _wifi = [ConnectivityResult.wifi];

void main() {
  late _FakeSyncQueue syncQueue;
  late ConnectivityService service;

  setUp(() {
    syncQueue = _FakeSyncQueue();
    service = ConnectivityService(syncQueue: syncQueue);
    OfflineBanner.isOnline.value = true;
  });

  tearDown(() {
    service.dispose();
  });

  group('ConnectivityService', () {
    test('marks OfflineBanner offline when ConnectivityResult.none', () {
      service.handleResultsForTesting(_offline);
      expect(OfflineBanner.isOnline.value, isFalse);
    });

    test('marks OfflineBanner online when wifi', () {
      service.handleResultsForTesting(_offline);
      service.handleResultsForTesting(_wifi);
      expect(OfflineBanner.isOnline.value, isTrue);
    });

    test('calls flush exactly once when transitioning offline → online', () {
      service.handleResultsForTesting(_offline);
      expect(OfflineBanner.isOnline.value, isFalse);

      service.handleResultsForTesting(_wifi);
      expect(syncQueue.flushCallCount, 1);
    });

    test('does NOT call flush when already online', () {
      service.handleResultsForTesting(_wifi);
      service.handleResultsForTesting(_wifi);
      expect(syncQueue.flushCallCount, 0);
    });

    test('calls flush again after second offline→online transition', () {
      service.handleResultsForTesting(_offline);
      service.handleResultsForTesting(_wifi);
      service.handleResultsForTesting(_offline);
      service.handleResultsForTesting(_wifi);
      expect(syncQueue.flushCallCount, 2);
    });
  });
}
