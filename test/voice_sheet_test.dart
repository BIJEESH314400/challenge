// Requirement 11: the Assistant-style voice sheet must show the real
// listening state and the live words, run a command by itself when the user
// stops talking (or taps the dots), ignore late results from an old session,
// support typing and "Try saying" chips, and run the "add finding" dictation.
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
  void Function(double)? _onLevel;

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
    void Function(double level)? onSoundLevel,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    listenCalls++;
    firstOnResult ??= onResult;
    _onResult = onResult;
    _onListening = onListeningChanged;
    _onError = onError;
    _onLevel = onSoundLevel;
    // Like speech_to_text: returns now; the mic opens a moment later.
    Future<void>.microtask(() => _onListening?.call(true));
  }

  void say(String words, {bool isFinal = true}) =>
      _onResult?.call(words, isFinal);
  void level(double v) => _onLevel?.call(v);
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
    await tester.pumpWidget(
      MaterialApp(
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
      ),
    );
    await tester.tap(find.text('mic'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  String transcript(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const Key('voice_transcript'))).data!;

  Future<void> close(WidgetTester tester) async {
    // Close the sheet so the recording timer is cancelled before the test ends.
    if (find.byType(VoiceCommandSheet).evaluate().isNotEmpty) {
      await tester.tap(find.bySemanticsLabel('Close'));
      await tester.pumpAndSettle();
    }
  }

  testWidgets('listening: dots and live words; a mic button once the '
      'recognizer stops by itself', (tester) async {
    await open(tester);
    expect(voice.listenCalls, 1);
    expect(transcript(tester), 'Listening…');
    expect(find.bySemanticsLabel('Listening'), findsOneWidget);

    voice.level(0.7); // the dots react to the voice level
    voice.say('show main', isFinal: false);
    await tester.pump();
    expect(transcript(tester), 'show main'); // live words

    voice.micClosed(); // silence / timeout without a final result
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.bySemanticsLabel('Start listening'), findsOneWidget);
    expect(find.bySemanticsLabel('Listening'), findsNothing);
    await close(tester);
  });

  testWidgets('a final result runs the command by itself (no Send button)', (
    tester,
  ) async {
    await open(tester);
    voice.say('show main engine');
    await tester.pumpAndSettle();
    expect((commands.single as VoiceSelectPart).query, 'main engine');
    expect(find.byType(VoiceCommandSheet), findsNothing);
  });

  testWidgets('tapping the dots stops listening and runs what was heard; a '
      'late final result does not run it twice', (tester) async {
    await open(tester);
    voice.say('list findings', isFinal: false);
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Listening'));
    await tester.pumpAndSettle();
    expect(voice.stopCalls, greaterThanOrEqualTo(1));
    expect(commands.single, isA<VoiceListFindings>());

    voice.firstOnResult!('list findings', true);
    await tester.pump();
    expect(commands, hasLength(1));
  });

  testWidgets('tapping the mic after it stopped listens again', (tester) async {
    await open(tester);
    voice.micClosed();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.bySemanticsLabel('Start listening'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(voice.listenCalls, 2);
    voice.say('reset view');
    await tester.pumpAndSettle();
    expect(commands.single, isA<VoiceResetView>());
  });

  testWidgets('a "Try saying" chip runs that command', (tester) async {
    await open(tester);
    await tester.tap(find.text('back to ship'));
    await tester.pumpAndSettle();
    expect(commands.single, isA<VoiceExitEngineRoom>());
  });

  testWidgets('typing: Send with nothing typed shows a hint and keeps the '
      'sheet open', (tester) async {
    await open(tester);
    await tester.tap(find.bySemanticsLabel('Type a command'));
    await tester.pump();
    expect(find.byType(TextField), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Send'));
    await tester.pump();
    expect(find.textContaining('Say a command first'), findsOneWidget);
    expect(commands, isEmpty);

    await tester.enterText(find.byType(TextField), 'list findings');
    await tester.tap(find.bySemanticsLabel('Send'));
    await tester.pumpAndSettle();
    expect(commands.single, isA<VoiceListFindings>());
  });

  testWidgets('Close discards and closes without running anything', (
    tester,
  ) async {
    await open(tester);
    voice.say('reset view', isFinal: false);
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(VoiceCommandSheet), findsNothing);
    expect(commands, isEmpty);
    expect(voice.stopCalls, greaterThanOrEqualTo(1));
  });

  testWidgets('"add finding" asks for the description, ignores a late '
      'duplicate, then saves the dictation', (tester) async {
    await open(tester, selected: 'Main Engine');
    voice.say('add finding');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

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

  testWidgets('denied microphone permission: clear message, typing instead', (
    tester,
  ) async {
    voice
      ..initResult = false
      ..initError = VoiceErrors.permissionDenied;
    await open(tester);
    expect(find.text(VoiceErrors.permissionDenied), findsOneWidget);
    expect(transcript(tester), 'Voice unavailable');
    expect(voice.listenCalls, 0);
    expect(find.byType(TextField), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'reset view');
    await tester.tap(find.bySemanticsLabel('Send'));
    await tester.pumpAndSettle();
    expect(commands.single, isA<VoiceResetView>());
  });

  testWidgets('recognizer errors are shown and the mic is offered again', (
    tester,
  ) async {
    await open(tester);
    voice.error(VoiceErrors.describe('error_no_match'));
    voice.micClosed();
    await tester.pump();
    expect(
      find.text("Didn't catch that. Tap the mic and try again."),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Start listening'), findsOneWidget);
    await close(tester);
  });

  testWidgets('"Voice Control" design: status pill shows Ready / Listening',
      (tester) async {
    await open(tester);
    expect(find.text('Voice Control'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('voice_status_pill')),
        matching: find.text('Listening'),
      ),
      findsOneWidget,
    );
    voice.micClosed();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.descendant(
        of: find.byKey(const Key('voice_status_pill')),
        matching: find.text('Ready'),
      ),
      findsOneWidget,
    );
    await close(tester);
  });

  testWidgets('the "wave" design still works: words, chips and the mic',
      (tester) async {
    VoiceCommandSheet.style = VoicePanelStyle.wave;
    addTearDown(() => VoiceCommandSheet.style = VoicePanelStyle.control);
    await open(tester);
    expect(find.text('Voice Control'), findsNothing);
    expect(find.bySemanticsLabel('Listening'), findsOneWidget);
    voice.say('show main', isFinal: false);
    await tester.pump();
    expect(transcript(tester), 'show main');
    await tester.tap(find.text('back to ship'));
    await tester.pumpAndSettle();
    expect(commands.single, isA<VoiceExitEngineRoom>());
  });
}
