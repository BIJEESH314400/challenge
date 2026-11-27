import 'dart:convert';
import 'dart:typed_data';

import 'package:challenge/core/services/secure_storage_service.dart';
import 'package:flutter/services.dart';

/// In-memory secure storage so tests don't touch the platform plugin.
class FakeStorage extends SecureStorageService {
  FakeStorage([Map<String, String>? data]) : data = data ?? {};
  final Map<String, String> data;

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;

  @override
  Future<void> delete(String key) async => data.remove(key);
}

/// Asset bundle that returns fixed JSON, so MockApiService works in tests
/// without loading real asset files.
/// [files] maps an asset path to its content; anything else gets [json].
class FakeBundle extends CachingAssetBundle {
  FakeBundle(this.json, {this.files = const {}});
  final String json;
  final Map<String, String> files;

  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(
      Uint8List.fromList(utf8.encode(files[key] ?? json)));
}

const String testUsersJson = '''
{
  "users": [
    {"id": "U-1", "name": "Test Inspector", "email": "inspector@nordicfleet.io",
     "password": "Inspect#2026", "role": "inspector"},
    {"id": "U-2", "name": "Test Supervisor", "email": "boss@nordicfleet.io",
     "password": "Supervise#2026", "role": "supervisor"}
  ]
}
''';
