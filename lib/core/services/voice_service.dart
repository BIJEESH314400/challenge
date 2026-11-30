import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// User-facing text for speech recognizer error codes.
class VoiceErrors {
  static const String permissionDenied =
      'Microphone permission was denied. Allow microphone access for '
      'Inspectra Marine in Settings to use voice commands.';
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

  /// Starts listening and returns once the recognizer has started (not
  /// when it stops). [onResult] fires for partial and final results;
  /// [onListeningChanged] reports when the microphone is actually on or off,
  /// which is what the UI must show.
  Future<void> listen({
    required void Function(String words, bool isFinal) onResult,
    void Function(String error)? onError,
    void Function(bool listening)? onListeningChanged,
    void Function(double level)? onSoundLevel,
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
  // speech_to_text keeps the callbacks from its FIRST initialize() call, so
  // they forward to whichever sheet is listening now.
  void Function(String error)? _activeOnError;
  void Function(bool listening)? _activeOnListening;
  String? _localeId;

  static const List<String> _phrases = [
    'show main engine', 'list findings', 'add finding', 'reset view',
    'back to ship', 'engine room', 'auxiliary engine', 'shaft line',
    'main switchboard', 'ballast pump', 'fire pump', 'cooling pump',
    'air compressor', 'boiler', 'crane', 'container', 'anchor windlass',
    'high severity', 'medium severity', 'low severity',
  ];

  @override
  Future<bool> initialize({void Function(String error)? onError}) async {
    try {
      final bool ok = await _speech.initialize(
        onError: (e) {
          final String message = VoiceErrors.describe(e.errorMsg);
          (_activeOnError ?? onError)?.call(message);
        },
        onStatus: (status) {
          // 'listening' when the mic opens; 'notListening' / 'done' when it
          // closes (silence, timeout, stop or error).
          _activeOnListening?.call(status == SpeechToText.listeningStatus);
        },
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
    void Function(bool listening)? onListeningChanged,
    void Function(double level)? onSoundLevel,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    _activeOnError = onError;
    _activeOnListening = onListeningChanged;
    _localeId ??= await _englishLocale();
    await _speech.listen(
      onResult: (result) =>
          onResult(result.recognizedWords, result.finalResult),
      // Raw level is roughly -2..10 dB on Android: map it to 0..1 for the
      // waveform.
      onSoundLevelChange: onSoundLevel == null
          ? null
          : (db) => onSoundLevel(((db + 2) / 12).clamp(0.0, 1.0).toDouble()),
      listenOptions: SpeechListenOptions(
        partialResults: true,
        cancelOnError: true,
        listenFor: timeout,
        pauseFor: const Duration(seconds: 3),
        localeId: _localeId,
        // Biases the recognizer towards the app's vocabulary.
        contextualPhrases: _phrases,
      ),
    );
  }

  /// The commands are English. Use the phone's own English variant if it is
  /// set to one (en_IN, en_GB...); otherwise (phone in Malayalam, Hindi...)
  /// still recognise English, preferring Indian English when installed.
  Future<String?> _englishLocale() async {
    try {
      final LocaleName? system = await _speech.systemLocale();
      if (system != null && system.localeId.toLowerCase().startsWith('en')) {
        return system.localeId;
      }
      final List<LocaleName> all = await _speech.locales();
      String? pick(String id) {
        for (final LocaleName l in all) {
          if (l.localeId.replaceAll('-', '_').toLowerCase() == id) return l.localeId;
        }
        return null;
      }
      return pick('en_in') ?? pick('en_us') ?? pick('en_gb') ?? 'en_US';
    } catch (_) {
      return null; // recognizer default
    }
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

  /// Speaks [text] and completes when it has been said (used before opening
  /// the microphone, so the recognizer doesn't hear the app's own prompt).
  Future<void> speakAndWait(String text) => speak(text);

  Future<void> stop();
}

/// Real implementation backed by the `flutter_tts` package. Failures are
/// swallowed: spoken feedback is a convenience, the UI shows the same text.
class FlutterTtsSpeechOutput extends SpeechOutput {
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
  Future<void> speakAndWait(String text) async {
    if (text.trim().isEmpty) return;
    try {
      await _configure();
      await _tts.stop();
      await _tts.awaitSpeakCompletion(true);
      await _tts.speak(text).timeout(const Duration(seconds: 8), onTimeout: () => null);
    } catch (_) {
    } finally {
      try {
        await _tts.awaitSpeakCompletion(false);
      } catch (_) {}
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
