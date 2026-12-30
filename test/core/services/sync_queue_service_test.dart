import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:trilink_mobile/core/network/api_client.dart';
import 'package:trilink_mobile/core/services/local_cache_service.dart';
import 'package:trilink_mobile/core/services/storage_service.dart';
import 'package:trilink_mobile/core/services/sync_queue_service.dart';

class _Offline implements HttpClientAdapter {
  int attempts = 0;
  bool offline = true;

  @override
  Future<ResponseBody> fetch(options, requestStream, cancelFuture) async {
    attempts++;
    if (offline) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }
    return ResponseBody.fromString('{}', 200);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test(
    'writes made offline survive a failed replay and are sent once',
    () async {
      final dir = await Directory.systemTemp.createTemp('queue');
      Hive.init(dir.path);
      final storage = StorageService(await Hive.openBox('queue'));
      final queue = SyncQueueService(cacheService: LocalCacheService(storage));
      final client = ApiClient(storageService: storage, syncQueue: queue);
      final network = _Offline();
      client.dio.httpClientAdapter = network;
      GetIt.instance.registerSingleton<ApiClient>(client);

      await client.dio.post('/feedback', data: {'message': 'hi'});
      await queue.flush();
      network.offline = false;
      await queue.flush();
      await queue.flush();

      expect(network.attempts, 3);
      await Hive.close();
      await dir.delete(recursive: true);
    },
  );
}
