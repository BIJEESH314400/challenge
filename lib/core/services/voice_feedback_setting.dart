import 'package:flutter/foundation.dart';

import '../config/config.dart';
import 'secure_storage_service.dart';

/// "Voice feedback" switch on the Profile screen: when off, the app does not
/// speak (no spoken confirmations, no findings read aloud). Voice commands
/// still work. On by default; saved across app restarts.
class VoiceFeedbackSetting extends ValueNotifier<bool> {
  VoiceFeedbackSetting(this._storage) : super(true) {
    _load();
  }

  final SecureStorageService _storage;

  bool get enabled => value;

  Future<void> setEnabled(bool on) async {
    value = on;
    try {
      await _storage.write(Config.keyVoiceFeedback, on.toString());
    } catch (e) {
      debugPrint('VoiceFeedbackSetting: failed to save: $e');
    }
  }

  Future<void> _load() async {
    try {
      final String? stored = await _storage.read(Config.keyVoiceFeedback);
      if (stored != null) value = stored == 'true';
    } catch (e) {
      debugPrint('VoiceFeedbackSetting: failed to load: $e');
    }
  }
}
