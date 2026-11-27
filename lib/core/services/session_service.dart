import 'dart:convert';

import '../config/config.dart';
import '../model/user_model.dart';
import 'secure_storage_service.dart';

/// Single source of truth for "who is logged in".
/// - keeps the current user in memory (fast checks for the route guard)
/// - persists token + user in secure storage (auto-login after restart)
class SessionService {
  SessionService(this._storage);

  final SecureStorageService _storage;

  String? _token;
  UserModel? _currentUser;

  UserModel? get currentUser => _currentUser;
  String? get token => _token;
  bool get isLoggedIn => _token != null && _currentUser != null;

  Future<void> saveSession({
    required String token,
    required UserModel user,
  }) async {
    await _storage.write(Config.keyToken, token);
    await _storage.write(Config.keyUser, jsonEncode(user.toJson()));
    _token = token;
    _currentUser = user;
  }

  /// Called by the splash. Returns the user if a valid session was saved.
  Future<UserModel?> restoreSession() async {
    try {
      final String? token = await _storage.read(Config.keyToken);
      final String? userJson = await _storage.read(Config.keyUser);
      if (token == null || token.isEmpty || userJson == null) {
        await clearSession();
        return null;
      }
      _token = token;
      _currentUser = UserModel.fromJson(
        jsonDecode(userJson) as Map<String, dynamic>,
      );
      return _currentUser;
    } catch (_) {
      // Corrupted data -> start clean, user logs in again.
      await clearSession();
      return null;
    }
  }

  Future<void> clearSession() async {
    _token = null;
    _currentUser = null;
    try {
      await _storage.delete(Config.keyToken);
      await _storage.delete(Config.keyUser);
    } catch (_) {
      // Nothing more we can do; memory is already cleared.
    }
  }
}
