// Requirement 11: the voice sheet must show the real listening state, ignore
// late results from an old session, and run the "add finding" dictation.
//
// The fake recognizer behaves like speech_to_text: listen() returns as soon
// as listening has STARTED, and status / results arrive later via callbacks.
import 'package:challenge/Module/ShipInspector/View/widgets/voice_command_sheet.dart';
import 'package:challenge/Module/ShipInspector/voice/voice_command.dart';
import 'package:challenge/core/services/voice_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeVoice implements VoiceService {
  bool initResult = true;
  String? initError;
  int listenCalls = 0;
  int stopCalls = 0;

  void Function(String, bool)? _onResult;
  void Function(bool)? _onListening;
  void Function(String)? _onError;

  // Callbacks of the FIRST session, to simulate a late result after stop().
  void Function(String, bool)? firstOnResult;

  @override
  Future<bool> initialize({void Function(String error)? onError}) async {
    if (!initResult && initError != null) onError?.call(initError!);
    return initResult;
  }

  @override
  Future<void> listen({
    required void Function(String words, bool isFinal) onResult,
    void Function(String error)? onError,
    void Function(bool listening)? onListeningChanged,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    listenCalls++;
    firstOnResult ??= onResult;
    _onResult = onResult;
    _onListening = onListeningChanged;
    _onError = onError;
    // Like speech_to_text: returns now; the mic opens a moment later.
    Future<void>.microtask(() => _onListening?.call(true));
  }

  void say(String words, {bool isFinal = true}) => _onResult?.call(words, isFinal);
  void micClosed() => _onListening?.call(false);
  void error(String message) => _onError?.call(message);

  @override
  Future<void> stop() async {
    stopCalls++;
    _onListening?.call(false);
  }

  @override
  bool get isListening => false;
}

class FakeSpeech extends SpeechOutput {
  final List<String> said = [];
  @override
  Future<void> speak(String text) async => said.add(text);
  @override
  Future<void> stop() async {}
}

void main() {
  late FakeVoice voice;
  late FakeSpeech speech;
  late List<VoiceCommand> commands;

  setUp(() {
    voice = FakeVoice();
    speech = FakeSpeech();
    commands = [];
  });

  Future<void> open(WidgetTester tester, {String? selected}) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () => VoiceCommandSheet.show(
                context,
                voiceService: voice,
                speech: speech,
                selectedPartName: selected,
                onCommand: commands.add,
              ),
              child: const Text('mic'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('mic'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows "Listening" while the recognizer is on, not just until '
      'listen() returns', (tester) async {
    await open(tester);
    expect(voice.listenCalls, 1);
    // listen() has long returned, the mic is still open.
    expect(find.textContaining('Listening…'), findsOneWidget);
    expect(find.byIcon(Icons.mic_rounded), findsWidgets);

    voice.micClosed(); // silence / timeout
    await tester.pump();
    expect(find.textContaining('Listening…'), findsNothing);
    expect(find.text('Tap the mic to speak again'), findsOneWidget);
  });

  testWidgets('tapping the mic while listening stops it', (tester) async {
    await open(tester);
    await tester.tap(find.bySemanticsLabel('Stop listening'));
    await tester.pump();
    expect(voice.stopCalls, 1);
    expect(find.text('Tap the mic to speak again'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Start listening'));
    await tester.pump();
    expect(voice.listenCalls, 2);
  });

  testWidgets('a final result runs the command and closes the sheet',
      (tester) async {
    await open(tester);
    voice.say('show main', isFinal: false);
    await tester.pump();
    expect(find.text('show main'), findsOneWidget); // live transcript
    voice.say('show main engine');
    await tester.pumpAndSettle();
    expect(commands.single, isA<VoiceSelectPart>());
    expect((commands.single as VoiceSelectPart).query, 'main engine');
    expect(find.byType(VoiceCommandSheet), findsNothing);
  });

  testWidgets('"add finding" asks for the description, ignores a late '
      'duplicate, then saves the dictation', (tester) async {
    await open(tester, selected: 'Main Engine');
    voice.say('add finding');
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 300)); // pause before the mic reopens
    await tester.pump();

    expect(speech.said, contains('Go ahead, describe the finding.'));
    expect(find.text('New finding · Main Engine'), findsOneWidget);
    expect(voice.listenCalls, 2); // listening again for the dictation
    expect(commands, isEmpty);

    // Late duplicate from the first session: must not be taken as dictation.
    voice.firstOnResult!('add finding', true);
    await tester.pump();
    expect(commands, isEmpty);

    voice.say('high severity oil leak at the fuel pump');
    await tester.pumpAndSettle();
    final VoiceAddFinding cmd = commands.single as VoiceAddFinding;
    expect(cmd.dictation, 'Oil leak at the fuel pump');
    expect(cmd.severity?.label, 'High');
  });

  testWidgets('denied microphone permission shows the clear message',
      (tester) async {
    voice
      ..initResult = false
      ..initError = VoiceErrors.permissionDenied;
    await open(tester);
    expect(find.text(VoiceErrors.permissionDenied), findsOneWidget);
    expect(find.text('Voice unavailable'), findsOneWidget);
    expect(voice.listenCalls, 0);
  });

  testWidgets('recognizer errors are shown and the mic state resets',
      (tester) async {
    await open(tester);
    voice.error(VoiceErrors.describe('error_no_match'));
    voice.micClosed();
    await tester.pump();
    expect(find.text("Didn't catch that. Tap the mic and try again."), findsOneWidget);
    expect(find.text('Tap the mic to speak again'), findsOneWidget);
  });
}
