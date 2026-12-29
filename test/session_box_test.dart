import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:trilink_mobile/core/services/session_box.dart';

void main() {
  late Directory directory;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('trilink-session');
    Hive.init(directory.path);
    FlutterSecureStorage.setMockInitialValues({});
  });

  tearDown(() async {
    await Hive.close();
    directory.deleteSync(recursive: true);
  });

  String onDisk() => String.fromCharCodes(
    File('${directory.path}/session.hive').readAsBytesSync(),
  );

  test('stores values encrypted and reads them back after reopening', () async {
    var box = await openSessionBox();
    await box.put('refresh_token', 'plain-token-value');
    await box.close();

    expect(onDisk(), isNot(contains('plain-token-value')));
    box = await openSessionBox();
    expect(box.get('refresh_token'), 'plain-token-value');
  });

  test('moves data out of the old unencrypted box', () async {
    final legacy = await Hive.openBox<dynamic>('settings');
    await legacy.put('refresh_token', 'carried-over');
    await legacy.close();

    final box = await openSessionBox();

    expect(box.get('refresh_token'), 'carried-over');
    expect(await Hive.boxExists('settings'), isFalse);
  });

  test('starts empty when the key has been lost', () async {
    final box = await openSessionBox();
    await box.put('refresh_token', 'unreadable-later');
    await box.close();
    FlutterSecureStorage.setMockInitialValues({});

    expect((await openSessionBox()).isEmpty, isTrue);
  });
}
