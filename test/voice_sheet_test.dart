// Requirement 11: the voice sheet (recorder style: timer, waveform, mic,
// Delete / Pause / Send) must show the real listening state, keep words
// across Pause/Resume, send on demand, ignore late results from an old
// session, and run the "add finding" dictation.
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
      await tester.tap(find.bySemanticsLabel('Delete and close'));
      await tester.pumpAndSettle();
    }
  }

  testWidgets('recorder bar: timer, waveform and Pause while the recognizer '
      'is on; Resume once it stops by itself', (tester) async {
    await open(tester);
    expect(voice.listenCalls, 1);
    expect(find.byKey(const Key('voice_clock')), findsOneWidget);
    expect(find.text('Pause'), findsOneWidget);
    expect(transcript(tester), 'Listening…');
    expect(find.bySemanticsLabel('Listening'), findsOneWidget);

    voice.level(0.7); // waveform gets a sample
    voice.micClosed(); // silence / timeout
    await tester.pump();
    expect(find.text('Resume'), findsOneWidget);
    expect(transcript(tester), 'Tap Resume to speak again');
    await close(tester);
  });

  testWidgets('Pause keeps the words, Resume adds to them, and the joined '
      'command runs', (tester) async {
    await open(tester);
    voice.say('show main', isFinal: false);
    await tester.pump();
    expect(transcript(tester), 'show main');

    await tester.tap(find.bySemanticsLabel('Pause listening'));
    await tester.pump();
    expect(voice.stopCalls, 1);
    expect(find.text('Resume'), findsOneWidget);
    // The stopped session's final result is kept, not run.
    voice.say('show main');
    await tester.pump();
    expect(commands, isEmpty);
    expect(transcript(tester), 'show main');

    await tester.tap(find.bySemanticsLabel('Resume listening'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(voice.listenCalls, 2);
    voice.say('engine');
    await tester.pumpAndSettle();
    expect((commands.single as VoiceSelectPart).query, 'main engine');
    expect(find.byType(VoiceCommandSheet), findsNothing);
  });

  testWidgets('Send runs what was heard so far without waiting for silence', (
    tester,
  ) async {
    await open(tester);
    voice.say('list findings', isFinal: false);
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Send'));
    await tester.pumpAndSettle();
    expect(commands.single, isA<VoiceListFindings>());
    // A late final result must not run it twice.
    voice.firstOnResult!('list findings', true);
    await tester.pump();
    expect(commands, hasLength(1));
  });

  testWidgets('Send with nothing said shows a hint and keeps the sheet open', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.bySemanticsLabel('Send'));
    await tester.pump();
    expect(find.textContaining('Say a command first'), findsOneWidget);
    expect(commands, isEmpty);
    await close(tester);
  });

  testWidgets('Delete discards and closes without running anything', (
    tester,
  ) async {
    await open(tester);
    voice.say('reset view', isFinal: false);
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Delete and close'));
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

  testWidgets('recognizer errors are shown and Resume is offered', (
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
    expect(find.text('Resume'), findsOneWidget);
    await close(tester);
  });
}
