import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// User-facing text for speech recognizer error codes.
class VoiceErrors {
  static const String permissionDenied =
      'Microphone permission was denied. Allow microphone access for '
      'MarineInspect in Settings to use voice commands.';
  static const String unavailable =
      'Speech recognition is not available on this device.';

  /// Maps a speech_to_text error code ("error_permission", ...) to a clear
  /// message. Unknown codes fall back to a generic one.
  static String describe(String code) {
    final String c = code.toLowerCase();
    if (c.contains('permission')) return permissionDenied;
    if (c.contains('no_match')) return "Didn't catch that. Tap the mic and try again.";
    if (c.contains('speech_timeout')) return 'No speech heard. Tap the mic and try again.';
    if (c.contains('network')) return 'Speech recognition needs a network connection.';
    if (c.contains('busy')) return 'The speech recognizer is busy. Try again in a moment.';
    if (c.contains('audio')) return "Couldn't use the microphone. Is another app using it?";
    return 'Voice recognition failed ($code). Try again or type the command.';
  }
}

/// Abstraction over the platform's speech recognizer so the UI can be tested
/// with a fake implementation.
abstract class VoiceService {
  /// Returns true if speech recognition is available on this device.
  /// On failure [onError] gets a user-facing message (see [VoiceErrors]).
  Future<bool> initialize({void Function(String error)? onError});

  /// Starts listening. [onResult] fires for partial and final results.
  Future<void> listen({
    required void Function(String words, bool isFinal) onResult,
    void Function(String error)? onError,
    Duration timeout = const Duration(seconds: 10),
  });

  Future<void> stop();

  bool get isListening;
}

/// Real implementation backed by the `speech_to_text` package.
class SpeechToTextVoiceService implements VoiceService {
  SpeechToTextVoiceService([SpeechToText? speech])
      : _speech = speech ?? SpeechToText();

  final SpeechToText _speech;
  void Function(String error)? _activeOnError;

  @override
  Future<bool> initialize({void Function(String error)? onError}) async {
    try {
      final bool ok = await _speech.initialize(
        onError: (e) {
          final String message = VoiceErrors.describe(e.errorMsg);
          (_activeOnError ?? onError)?.call(message);
        },
        onStatus: (_) {},
      );
      if (ok) return true;
      // initialize() returns false both when the user denies the mic and
      // when the device has no recognizer: tell them which one it is.
      final bool permitted = await _speech.hasPermission;
      onError?.call(
        permitted ? VoiceErrors.unavailable : VoiceErrors.permissionDenied,
      );
      return false;
    } catch (e) {
      onError?.call(VoiceErrors.describe(e.toString()));
      return false;
    }
  }

  @override
  Future<void> listen({
    required void Function(String words, bool isFinal) onResult,
    void Function(String error)? onError,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    _activeOnError = onError;
    await _speech.listen(
      onResult: (result) =>
          onResult(result.recognizedWords, result.finalResult),
      listenFor: timeout,
      pauseFor: const Duration(seconds: 3),
      listenOptions: SpeechListenOptions(partialResults: true),
    );
  }

  @override
  Future<void> stop() async {
    await _speech.stop();
  }

  @override
  bool get isListening => _speech.isListening;
}

/// Text-to-speech, used to read findings aloud and confirm voice commands.
abstract class SpeechOutput {
  Future<void> speak(String text);
  Future<void> stop();
}

/// Real implementation backed by the `flutter_tts` package. Failures are
/// swallowed: spoken feedback is a convenience, the UI shows the same text.
class FlutterTtsSpeechOutput implements SpeechOutput {
  FlutterTtsSpeechOutput([FlutterTts? tts]) : _tts = tts ?? FlutterTts();

  final FlutterTts _tts;
  bool _configured = false;

  Future<void> _configure() async {
    if (_configured) return;
    _configured = true;
    try {
      await _tts.setLanguage('en-US');
      await _tts.setSpeechRate(0.5);
      await _tts.awaitSpeakCompletion(false);
    } catch (_) {}
  }

  @override
  Future<void> speak(String text) async {
    if (text.trim().isEmpty) return;
    try {
      await _configure();
      await _tts.stop();
      await _tts.speak(text);
    } catch (_) {}
  }

  @override
  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
