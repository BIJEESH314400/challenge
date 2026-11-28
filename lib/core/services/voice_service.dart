import 'package:speech_to_text/speech_to_text.dart';

/// Abstraction over the platform's speech recognizer so the UI can be tested
/// with a fake implementation.
abstract class VoiceService {
  /// Returns true if speech recognition is available on this device.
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

  @override
  Future<bool> initialize({void Function(String error)? onError}) async {
    try {
      return await _speech.initialize(
        onError: (e) => onError?.call(e.errorMsg),
        onStatus: (_) {},
      );
    } catch (e) {
      onError?.call(e.toString());
      return false;
    }
  }

  @override
  Future<void> listen({
    required void Function(String words, bool isFinal) onResult,
    void Function(String error)? onError,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    await _speech.listen(
      onResult: (result) =>
          onResult(result.recognizedWords, result.finalResult),
      listenFor: timeout,
      pauseFor: const Duration(seconds: 3),
      partialResults: true,
      onSoundLevelChange: (_) {},
    );
  }

  @override
  Future<void> stop() async {
    await _speech.stop();
  }

  @override
  bool get isListening => _speech.isListening;
}
