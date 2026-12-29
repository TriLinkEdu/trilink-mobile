import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_flutter/hive_flutter.dart';

const _boxName = 'session';
const _legacyBoxName = 'settings';
const _keyName = 'session_box_key';

/// Opens the local store that holds tokens and the signed-in user, encrypted
/// with a key kept in the platform keystore.
Future<Box<dynamic>> openSessionBox({
  FlutterSecureStorage keystore = const FlutterSecureStorage(),
}) async {
  String? key;
  try {
    key = await keystore.read(key: _keyName);
  } catch (_) {
    // The keystore entry cannot be decrypted, so neither can the box.
    await keystore.deleteAll();
  }
  if (key == null) {
    await Hive.deleteBoxFromDisk(_boxName);
    key = base64Encode(Hive.generateSecureKey());
    await keystore.write(key: _keyName, value: key);
  }

  final box = await Hive.openBox<dynamic>(
    _boxName,
    encryptionCipher: HiveAesCipher(base64Decode(key)),
  );

  // Earlier builds stored the same data unencrypted.
  if (await Hive.boxExists(_legacyBoxName)) {
    final legacy = await Hive.openBox<dynamic>(_legacyBoxName);
    if (box.isEmpty) await box.putAll(legacy.toMap());
    await legacy.deleteFromDisk();
  }
  return box;
}
