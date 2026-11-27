import 'dart:convert';

import 'package:flutter/services.dart';

import '../apiService.dart';

/// Server-side logic for the mock auth endpoints (demo/login, demo/logout).
/// Users come from `assets/data/mock_users.json`.
/// Responses use the same shape as the reference project's real API:
///   { StatusCode: 0, EXMessage: "", Token: "...", User: {...} }
class MockAuthBackend {
  MockAuthBackend(this._bundle);

  static const String usersAsset = 'assets/data/mock_users.json';

  final AssetBundle _bundle;

  /// POST demo/login   body: { email, password }
  Future<ApiResponse> login(Map<String, dynamic> body) async {
    final String raw = await _bundle.loadString(usersAsset);
    final List<Map<String, dynamic>> users =
        (jsonDecode(raw)['users'] as List).cast<Map<String, dynamic>>();

    final String email = body['email']?.toString().trim().toLowerCase() ?? '';
    final String password = body['password']?.toString() ?? '';

    Map<String, dynamic>? match;
    for (final Map<String, dynamic> u in users) {
      if (u['email'].toString().toLowerCase() == email &&
          u['password'] == password) {
        match = u;
        break;
      }
    }

    if (match == null) {
      return {'StatusCode': 401, 'EXMessage': 'Invalid email or password'};
    }

    // Never send the password back.
    final Map<String, dynamic> user = Map.of(match)..remove('password');
    return {
      'StatusCode': 0,
      'EXMessage': '',
      'Token': _fakeToken(user['id'].toString()),
      'User': user,
    };
  }

  /// POST demo/logout
  Future<ApiResponse> logout(Map<String, dynamic> body) async {
    return {'StatusCode': 0, 'EXMessage': 'Logged out'};
  }

  String _fakeToken(String userId) {
    final String payload = '$userId:${DateTime.now().millisecondsSinceEpoch}';
    return 'mock.${base64Url.encode(utf8.encode(payload))}';
  }
}
