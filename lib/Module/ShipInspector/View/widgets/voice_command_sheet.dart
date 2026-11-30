import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/services/voice_service.dart';
import '../../../../core/utils/appColor/appColor.dart';
import '../../../../theme/app_theme.dart';
import '../../voice/voice_command.dart';

/// Assistant-style voice sheet: tap the mic, speak, the words appear live
/// and the command runs by itself when you stop talking. No record / pause /
/// send buttons. Typing (keyboard icon) and "Try saying" chips still work.
/// Speech recognition is optional: if [voiceService] is unavailable or
/// fails, typing a command still works.
///
/// Two looks, chosen by [VoiceCommandSheet.style]:
///
/// "Voice Control" (default): title + status pill, a status card (small
/// waveform, status or the words heard, error), "Try saying" command tiles
/// with icons, then [⌨]  ( 🎤 )  [✕].
///
/// "Wave" (dark panel):
///   ▁▃▅▇█▇▅▃▁   glowing waveform (moves with the voice)
///   Listening…  "show main engine"
///   Try saying: [show main engine] [list findings] …
///   [⌨ type]        ( 🎤 glowing mic )        [✕ close]
///   ─────────── listening-time progress line ───────────
/// The two looks of the voice panel. Both behave the same.
enum VoicePanelStyle {
  /// "Voice Control": status pill, status card, command tiles with icons.
  control,

  /// Dark panel with a large glowing waveform and a glowing mic.
  wave,
}

class VoiceCommandSheet extends StatefulWidget {
  /// Which look the app uses. Change this one line to switch designs.
  static VoicePanelStyle style = VoicePanelStyle.control;

  const VoiceCommandSheet({
    super.key,
    this.voiceService,
    this.speech,
    this.selectedPartName,
    required this.onCommand,
  });

  final VoiceService? voiceService;

  /// Spoken prompts ("Go ahead, describe the finding").
  final SpeechOutput? speech;

  /// Name of the selected part, if any: "add finding" then asks for the
  /// description and saves it against this part.
  final String? selectedPartName;
  final ValueChanged<VoiceCommand> onCommand;

  static Future<void> show(
    BuildContext context, {
    VoiceService? voiceService,
    SpeechOutput? speech,
    String? selectedPartName,
    required ValueChanged<VoiceCommand> onCommand,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      // Always the dark "assistant" panel, in light and dark mode.
      backgroundColor: _VoiceColors.panel,
      builder: (_) => Theme(
        data: AppTheme.darkTheme,
        child: VoiceCommandSheet(
          voiceService: voiceService,
          speech: speech,
          selectedPartName: selectedPartName,
          onCommand: onCommand,
        ),
      ),
    );
  }

  @override
  State<VoiceCommandSheet> createState() => _VoiceCommandSheetState();
}

class _VoiceCommandSheetState extends State<VoiceCommandSheet> {
  final TextEditingController _textController = TextEditingController();
  VoiceService? _service;
  bool _listening = false;
  bool _available = false;
  String? _error;
  bool _dispatched = false;

  /// Words heard in the current listening session.
  String _live = '';

  /// After "add finding": the next utterance is the finding's description.
  bool _dictating = false;

  /// Typing instead of speaking.
  bool _typing = false;

  /// Incremented for every listening session; results and status updates
  /// from an older session (arriving late after stop()) are ignored.
  int _session = 0;

  /// Latest microphone level (0..1), drives the waveform.
  double _level = 0;

  /// When the current listening session started (for the progress line).
  DateTime? _listenStart;

  Duration get _timeout => Duration(seconds: _dictating ? 30 : 10);

  String get _transcript => _live.trim();

  static const List<String> _suggestions = <String>[
    'show main engine',
    'list findings',
    'add finding',
    'reset view',
    'back to ship',
  ];

  @override
  void initState() {
    super.initState();
    _service = widget.voiceService;
    _init();
  }

  @override
  void dispose() {
    _session++; // the closing sheet must ignore the "stopped" report
    _service?.stop();
    _textController.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final VoiceService? service = _service;
    if (service == null) {
      setState(() {
        _error = VoiceErrors.unavailable;
        _typing = true;
      });
      return;
    }
    final bool ok = await service.initialize(
      onError: (e) {
        if (mounted) setState(() => _error = e);
      },
    );
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _error = _error ?? VoiceErrors.unavailable;
        _typing = true;
      });
      return;
    }
    setState(() => _available = true);
    _startListening();
  }

  // ---------------------------------------------------------------- listening

  void _setListening(bool on) {
    if (on && !_listening) _listenStart = DateTime.now();
    _listening = on;
    if (!on) _level = 0;
  }

  Future<void> _startListening() async {
    final VoiceService? service = _service;
    if (service == null || !mounted || _dispatched) return;
    final int session = ++_session;
    bool current() => mounted && session == _session && !_dispatched;
    setState(() {
      _live = '';
      _error = null;
      _setListening(true); // optimistic; the recognizer's status confirms it
    });
    try {
      // Returns once the recognizer has STARTED; the state shown below
      // follows onListeningChanged, not this future.
      await service.listen(
        onResult: (words, isFinal) {
          if (!current()) return;
          setState(() => _live = words);
          // Like an assistant: run as soon as the user stops talking.
          if (isFinal && _transcript.isNotEmpty) _dispatch(_transcript);
        },
        onError: (e) {
          if (current()) setState(() => _error = e);
        },
        onListeningChanged: (on) {
          if (current()) setState(() => _setListening(on));
        },
        onSoundLevel: (level) {
          if (current()) setState(() => _level = level);
        },
        timeout: _timeout,
      );
    } catch (_) {
      if (current()) {
        setState(() {
          _setListening(false);
          _error = VoiceErrors.describe('error_busy');
        });
      }
    }
  }

  /// The big mic / dots button: start listening, or stop and run what was
  /// heard so far.
  Future<void> _onMicTap() async {
    if (!_available || _dispatched) return;
    if (!_listening) {
      _startListening();
      return;
    }
    final String heard = _transcript;
    _session++; // a late final result must not run it a second time
    setState(() => _setListening(false));
    await _service?.stop();
    if (heard.isNotEmpty) _dispatch(heard);
  }

  /// Close: discard everything without running anything.
  Future<void> _discard() async {
    _session++;
    _dispatched = true;
    await _service?.stop();
    if (mounted) Navigator.of(context).pop();
  }

  /// Send a typed command.
  void _send() {
    final String text = _textController.text.trim();
    if (text.isEmpty) {
      setState(
        () => _error = _dictating
            ? 'Describe the finding first.'
            : 'Say a command first, e.g. "show main engine".',
      );
      return;
    }
    _session++; // ignore anything the recognizer still reports
    _service?.stop();
    _dispatch(text);
  }

  /// Switch between speaking and typing.
  void _toggleTyping() {
    final bool toTyping = !_typing;
    if (toTyping && _listening) {
      _session++;
      _service?.stop();
    }
    setState(() {
      _typing = toTyping;
      _error = null;
      if (toTyping) _setListening(false);
    });
    if (!toTyping) _startListening();
  }

  /// Tapping a "Try saying" chip runs that command, like saying it.
  void _runSuggestion(String command) {
    if (_dispatched) return;
    _session++; // ignore anything the recognizer still reports
    _service?.stop();
    setState(() {
      _error = null;
      _live = '';
    });
    _dispatch(command);
  }

  // ---------------------------------------------------------------- commands

  void _dispatch(String transcript) {
    if (_dispatched) return;
    if (_dictating) {
      _finish(VoiceCommandParser.parseDictation(transcript));
      return;
    }
    final VoiceCommand command = VoiceCommandParser.parse(transcript);
    if (command is VoiceAddFinding &&
        command.dictation.isEmpty &&
        widget.selectedPartName != null) {
      _startDictation();
      return;
    }
    _finish(command);
  }

  void _finish(VoiceCommand command) {
    _dispatched = true;
    Navigator.of(context).pop();
    widget.onCommand(command);
  }

  /// "add finding" with no description yet: ask for it and listen again.
  Future<void> _startDictation() async {
    if (_dictating) return; // a duplicate final result
    _dictating = true; // set before any await: late results are dictation
    _session++; // ...and the "add finding" session is closed
    setState(() {
      _live = '';
      _setListening(false);
    });
    _textController.clear();
    await _service?.stop();
    if (!mounted) return;
    // Say the prompt fully before opening the mic, so the recognizer
    // doesn't hear the app's own voice.
    await widget.speech?.speakAndWait('Go ahead, describe the finding.');
    if (!_available || _typing) return;
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (mounted && !_dispatched) _startListening();
  }

  // ---------------------------------------------------------------- UI

  /// Space under the panel: above the keyboard when it is open, otherwise
  /// above Android's navigation bar (tablets / gesture bar), plus a margin.
  double get _bottomGap =>
      math.max(
        MediaQuery.viewInsetsOf(context).bottom,
        MediaQuery.viewPaddingOf(context).bottom,
      ) +
      16;

  String get _placeholder {
    if (_listening) {
      return _dictating ? 'Listening… describe the finding' : 'Listening…';
    }
    if (!_available) return 'Voice unavailable';
    return _dictating ? 'Tap the mic to describe the finding' : 'Tap the mic to speak';
  }

  @override
  Widget build(BuildContext context) =>
      VoiceCommandSheet.style == VoicePanelStyle.control
          ? _controlStyle()
          : _waveStyle();

  // ------------------------------------------------- "Voice Control" design

  static const List<(String, IconData)> _commandTiles = <(String, IconData)>[
    ('show main engine', Icons.precision_manufacturing_outlined),
    ('list findings', Icons.list_alt_rounded),
    ('add finding', Icons.add_circle_outline_rounded),
    ('reset view', Icons.center_focus_strong_outlined),
    ('back to ship', Icons.directions_boat_outlined),
  ];

  Widget _controlStyle() {
    final String transcript = _transcript;
    final _PanelStatus status = !_available
        ? _PanelStatus.unavailable
        : _listening
            ? _PanelStatus.listening
            : _PanelStatus.ready;

    // Scrolls on very small screens instead of overflowing.
    return SingleChildScrollView(
      child: Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        _bottomGap,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header: icon, title, status pill.
          Row(
            children: [
              const Icon(Icons.graphic_eq_rounded,
                  size: 22, color: AppColors.cyanBright),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Voice Control',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    if (_dictating)
                      Text(
                        'New finding · ${widget.selectedPartName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.cyanBright,
                        ),
                      ),
                  ],
                ),
              ),
              _StatusPill(status: status),
            ],
          ),
          const SizedBox(height: 14),

          // Status card: small waveform, status / what was heard, error.
          Container(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            ),
            child: Column(
              children: [
                _Waveform(
                  level: _level,
                  active: _listening,
                  bars: 13,
                  height: 26,
                ),
                const SizedBox(height: 8),
                if (transcript.isEmpty)
                  Text(
                    _placeholder,
                    key: const Key('voice_transcript'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  )
                else ...[
                  Text(
                    _listening ? 'Listening…' : 'Heard',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: _VoiceColors.muted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('"', style: _cardHeardStyle),
                      Flexible(
                        child: Text(
                          transcript,
                          key: const Key('voice_transcript'),
                          textAlign: TextAlign.center,
                          style: _cardHeardStyle,
                        ),
                      ),
                      const Text('"', style: _cardHeardStyle),
                    ],
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  _ErrorPill(message: _error!),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // "Try saying" command tiles (or the dictation example).
          Text(
            _dictating ? 'Example' : 'Try saying',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: _VoiceColors.muted,
            ),
          ),
          const SizedBox(height: 8),
          if (_dictating)
            const Text(
              '"high severity, oil leak at the fuel pump flange"',
              style: TextStyle(fontSize: 13.5, color: Colors.white70),
            )
          else
            _CommandGrid(
              tiles: _commandTiles,
              onTap: _runSuggestion,
            ),
          const SizedBox(height: 16),

          // Keyboard | mic | close  (or the text field when typing).
          if (_typing)
            _TypeBar(
              controller: _textController,
              dictating: _dictating,
              onSend: _send,
              onSpeak: _available ? _toggleTyping : null,
            )
          else
            Row(
              children: [
                _CircleButton(
                  semantics: 'Type a command',
                  icon: Icons.keyboard_alt_outlined,
                  onTap: _toggleTyping,
                ),
                Expanded(
                  child: Center(
                    child: _ControlMic(
                      listening: _listening,
                      enabled: _available,
                      onTap: _onMicTap,
                    ),
                  ),
                ),
                _CircleButton(
                  semantics: 'Close',
                  icon: Icons.close_rounded,
                  onTap: _discard,
                ),
              ],
            ),
        ],
      ),
      ),
    );
  }

  static const TextStyle _cardHeardStyle = TextStyle(
    fontSize: 19,
    height: 1.3,
    fontWeight: FontWeight.w700,
    color: Colors.white,
  );

  // ------------------------------------------------------ "wave" design

  Widget _waveStyle() {
    final String transcript = _transcript;

    return DecoratedBox(
      // Soft blue glow behind the waveform.
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.55),
          radius: 1.1,
          colors: [Color(0xFF12304A), _VoiceColors.panel],
        ),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          _bottomGap,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_dictating) ...[
              Text(
                'New finding · ${widget.selectedPartName}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.cyanBright,
                ),
              ),
              const SizedBox(height: 6),
            ],

            _Waveform(level: _level, active: _listening),
            const SizedBox(height: 10),

            // "Listening…" + what was heard, or just the status.
            if (transcript.isEmpty)
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Center(
                  child: Text(
                    _placeholder,
                    key: const Key('voice_transcript'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 16,
                      color: _VoiceColors.muted,
                    ),
                  ),
                ),
              )
            else ...[
              Text(
                _listening ? 'Listening…' : 'Heard',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13.5, color: _VoiceColors.muted),
              ),
              const SizedBox(height: 2),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('"', style: _heardStyle),
                  Flexible(
                    child: Text(
                      transcript,
                      key: const Key('voice_transcript'),
                      textAlign: TextAlign.center,
                      style: _heardStyle,
                    ),
                  ),
                  const Text('"', style: _heardStyle),
                ],
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 6),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: Color(0xFFF87171)),
              ),
            ],

            const SizedBox(height: 14),
            Text(
              _dictating ? 'Example' : 'Try saying',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, color: _VoiceColors.muted),
            ),
            const SizedBox(height: 6),
            if (_dictating)
              const Text(
                '"high severity, oil leak at the fuel pump flange"',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Colors.white70),
              )
            else
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                children: [
                  for (final String s in _suggestions)
                    _SuggestionChip(label: s, onTap: () => _runSuggestion(s)),
                ],
              ),
            const SizedBox(height: 14),

            if (_typing)
              _TypeBar(
                controller: _textController,
                dictating: _dictating,
                onSend: _send,
                onSpeak: _available ? _toggleTyping : null,
              )
            else
              Row(
                children: [
                  _SideButton(
                    semantics: 'Type a command',
                    icon: Icons.keyboard_alt_outlined,
                    onTap: _toggleTyping,
                  ),
                  Expanded(
                    child: Center(
                      child: _GlowMic(
                        listening: _listening,
                        enabled: _available,
                        onTap: _onMicTap,
                      ),
                    ),
                  ),
                  _SideButton(
                    semantics: 'Close',
                    icon: Icons.close_rounded,
                    onTap: _discard,
                  ),
                ],
              ),
            const SizedBox(height: 14),
            _ListenProgress(
              active: _listening,
              startedAt: _listenStart,
              timeout: _timeout,
            ),
          ],
        ),
      ),
    );
  }

  static const TextStyle _heardStyle = TextStyle(
    fontSize: 22,
    height: 1.3,
    fontWeight: FontWeight.w700,
    color: Colors.white,
  );
}

/// Colours of the dark voice panel.
class _VoiceColors {
  static const Color panel = Color(0xFF0B1620);
  static const Color muted = Color(0xFF9FB3C8);
  static const List<Color> wave = <Color>[
    Color(0xFF22D3EE),
    Color(0xFF3B82F6),
    Color(0xFF8B5CF6),
    Color(0xFF3B82F6),
    Color(0xFF22D3EE),
  ];
}

/// Symmetric glowing waveform: tall in the middle, moves with the voice.
/// Nearly flat while not listening.
class _Waveform extends StatefulWidget {
  const _Waveform({
    required this.level,
    required this.active,
    this.bars = 27,
    this.height = 64,
  });

  final double level;
  final bool active;

  /// Number of bars and total height (the "Voice Control" card uses a
  /// smaller version).
  final int bars;
  final double height;

  @override
  State<_Waveform> createState() => _WaveformState();
}

class _WaveformState extends State<_Waveform>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _c.repeat();
  }

  @override
  void didUpdateWidget(_Waveform old) {
    super.didUpdateWidget(old);
    if (widget.active && !_c.isAnimating) _c.repeat();
    if (!widget.active && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double level = widget.level.clamp(0.0, 1.0);
    return SizedBox(
      height: widget.height,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final double amp = widget.active ? 0.35 + 0.65 * level : 0.06;
          final int bars = widget.bars;
          final double centre = (bars - 1) / 2;
          final double maxH = widget.height - 8;
          return ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (rect) =>
                const LinearGradient(colors: _VoiceColors.wave)
                    .createShader(rect),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (int i = 0; i < bars; i++) ...[
                  if (i > 0) const SizedBox(width: 3),
                  Builder(builder: (_) {
                    final double d = (i - centre) / (bars / 3.2);
                    final double envelope = math.exp(-d * d);
                    final double wave = 0.45 +
                        0.55 *
                            (0.5 +
                                0.5 *
                                    math.sin(2 * math.pi * _c.value * 1.5 +
                                        i * 0.8));
                    final double h = 4 + maxH * envelope * wave * amp;
                    return Container(
                      width: 3.5,
                      height: h,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(2),
                        boxShadow: widget.active
                            ? const [
                                BoxShadow(
                                  color: Color(0x6638BDF8),
                                  blurRadius: 6,
                                ),
                              ]
                            : null,
                      ),
                    );
                  }),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Big glowing mic. While listening it pulses (tap = stop and run what was
/// heard); otherwise tap to start listening.
class _GlowMic extends StatefulWidget {
  const _GlowMic({
    required this.listening,
    required this.enabled,
    required this.onTap,
  });

  final bool listening;
  final bool enabled;
  final VoidCallback onTap;

  @override
  State<_GlowMic> createState() => _GlowMicState();
}

class _GlowMicState extends State<_GlowMic>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  @override
  void initState() {
    super.initState();
    if (widget.listening) _c.repeat();
  }

  @override
  void didUpdateWidget(_GlowMic old) {
    super.didUpdateWidget(old);
    if (widget.listening && !_c.isAnimating) _c.repeat();
    if (!widget.listening && _c.isAnimating) {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool on = widget.enabled;
    return Semantics(
      button: true,
      enabled: on,
      label: widget.listening ? 'Listening' : 'Start listening',
      hint: widget.listening ? 'Tap to stop' : null,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: on ? widget.onTap : null,
        child: SizedBox(
          width: 112,
          height: 112,
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, child) {
              final double t = _c.value;
              return Stack(
                alignment: Alignment.center,
                children: [
                  if (widget.listening)
                    for (final double offset in const [0.0, 0.5])
                      Builder(builder: (_) {
                        final double p = (t + offset) % 1.0;
                        return Container(
                          width: 72 + 40 * p,
                          height: 72 + 40 * p,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.cyanBright
                                  .withValues(alpha: 0.45 * (1 - p)),
                              width: 2,
                            ),
                          ),
                        );
                      }),
                  child!,
                ],
              );
            },
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: on
                    ? const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF38BDF8), Color(0xFF2563EB)],
                      )
                    : null,
                color: on ? null : const Color(0xFF334155),
                boxShadow: on
                    ? const [
                        BoxShadow(
                          color: Color(0x8038BDF8),
                          blurRadius: 24,
                          spreadRadius: 2,
                        ),
                      ]
                    : null,
              ),
              child: const Icon(Icons.mic_rounded, size: 32, color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}

/// Thin gradient line at the bottom: fills up while listening (time left
/// before the recognizer stops), dim otherwise.
class _ListenProgress extends StatefulWidget {
  const _ListenProgress({
    required this.active,
    required this.startedAt,
    required this.timeout,
  });

  final bool active;
  final DateTime? startedAt;
  final Duration timeout;

  @override
  State<_ListenProgress> createState() => _ListenProgressState();
}

class _ListenProgressState extends State<_ListenProgress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _c.repeat();
  }

  @override
  void didUpdateWidget(_ListenProgress old) {
    super.didUpdateWidget(old);
    if (widget.active && !_c.isAnimating) _c.repeat();
    if (!widget.active && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        double fraction = 0;
        final DateTime? start = widget.startedAt;
        if (widget.active && start != null) {
          fraction = DateTime.now().difference(start).inMilliseconds /
              widget.timeout.inMilliseconds;
        }
        return Container(
          height: 4,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(2),
          ),
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: fraction.clamp(0.0, 1.0),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(2),
                gradient: const LinearGradient(
                  colors: [Color(0xFF38BDF8), Color(0xFF3B82F6), Color(0xFF22C55E)],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

enum _PanelStatus { ready, listening, unavailable }

/// "● Ready" / "● Listening" / "● Unavailable" pill.
class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final _PanelStatus status;

  @override
  Widget build(BuildContext context) {
    final (String label, Color dot) = switch (status) {
      _PanelStatus.ready => ('Ready', const Color(0xFF38BDF8)),
      _PanelStatus.listening => ('Listening', const Color(0xFF22C55E)),
      _PanelStatus.unavailable => ('Unavailable', const Color(0xFF94A3B8)),
    };
    return Container(
      key: const Key('voice_status_pill'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: dot,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: dot.withValues(alpha: 0.6), blurRadius: 6)],
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

/// Red rounded message inside the status card.
class _ErrorPill extends StatelessWidget {
  const _ErrorPill({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0x26DC2626),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFB42318)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_rounded, size: 16, color: Color(0xFFEF4444)),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Two-column grid of command tiles; an odd last tile spans the full width.
class _CommandGrid extends StatelessWidget {
  const _CommandGrid({required this.tiles, required this.onTap});

  final List<(String, IconData)> tiles;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final List<Widget> rows = <Widget>[];
    for (int i = 0; i < tiles.length; i += 2) {
      if (i > 0) rows.add(const SizedBox(height: 8));
      final bool pair = i + 1 < tiles.length;
      rows.add(Row(
        children: [
          Expanded(
            child: _CommandTile(
              label: tiles[i].$1,
              icon: tiles[i].$2,
              centered: !pair,
              onTap: () => onTap(tiles[i].$1),
            ),
          ),
          if (pair) ...[
            const SizedBox(width: 8),
            Expanded(
              child: _CommandTile(
                label: tiles[i + 1].$1,
                icon: tiles[i + 1].$2,
                onTap: () => onTap(tiles[i + 1].$1),
              ),
            ),
          ],
        ],
      ));
    }
    return Column(children: rows);
  }
}

class _CommandTile extends StatelessWidget {
  const _CommandTile({
    required this.label,
    required this.icon,
    required this.onTap,
    this.centered = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Run "$label"',
      excludeSemantics: true,
      child: Material(
        color: Colors.white.withValues(alpha: 0.04),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 48,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisAlignment:
                    centered ? MainAxisAlignment.center : MainAxisAlignment.start,
                children: [
                  Icon(icon, size: 18, color: AppColors.cyanBright),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Filled round button (keyboard / close) for the "Voice Control" design.
class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.semantics,
    required this.icon,
    required this.onTap,
  });

  final String semantics;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semantics,
      excludeSemantics: true,
      child: Material(
        color: Colors.white.withValues(alpha: 0.06),
        shape: CircleBorder(
          side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 52,
            height: 52,
            child: Icon(icon, size: 22, color: const Color(0xFFCBD5E1)),
          ),
        ),
      ),
    );
  }
}

/// Solid cyan mic with a dark ring; a soft pulse while listening.
class _ControlMic extends StatefulWidget {
  const _ControlMic({
    required this.listening,
    required this.enabled,
    required this.onTap,
  });

  final bool listening;
  final bool enabled;
  final VoidCallback onTap;

  @override
  State<_ControlMic> createState() => _ControlMicState();
}

class _ControlMicState extends State<_ControlMic>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void initState() {
    super.initState();
    if (widget.listening) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(_ControlMic old) {
    super.didUpdateWidget(old);
    if (widget.listening && !_c.isAnimating) _c.repeat(reverse: true);
    if (!widget.listening && _c.isAnimating) {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool on = widget.enabled;
    return Semantics(
      button: true,
      enabled: on,
      label: widget.listening ? 'Listening' : 'Start listening',
      hint: widget.listening ? 'Tap to stop' : null,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: on ? widget.onTap : null,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, child) => Container(
            width: 72,
            height: 72,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF0E2A3C),
              border: Border.all(
                color: AppColors.cyanBright
                    .withValues(alpha: 0.25 + 0.5 * _c.value),
                width: 2,
              ),
              boxShadow: on
                  ? [
                      BoxShadow(
                        color: AppColors.cyanBright
                            .withValues(alpha: 0.25 + 0.35 * _c.value),
                        blurRadius: 14 + 12 * _c.value,
                      ),
                    ]
                  : null,
            ),
            child: child,
          ),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: on ? AppColors.cyanBright : const Color(0xFF334155),
            ),
            child: const Icon(
              Icons.mic_rounded,
              size: 28,
              color: AppColors.darkBackground,
            ),
          ),
        ),
      ),
    );
  }
}

/// Small round icon button beside the mic (48 dp).
class _SideButton extends StatelessWidget {
  const _SideButton({
    required this.semantics,
    required this.icon,
    required this.onTap,
  });

  final String semantics;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: semantics,
      excludeSemantics: true,
      child: IconButton(
        onPressed: onTap,
        icon: Icon(icon, color: scheme.onSurfaceVariant),
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
          side: BorderSide(color: scheme.outline),
        ),
      ),
    );
  }
}

/// Rounded "Try saying" chip (48 dp touch target).
class _SuggestionChip extends StatelessWidget {
  const _SuggestionChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Run "$label"',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: ShapeDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              shape: StadiumBorder(
                side: BorderSide(color: Colors.white.withValues(alpha: 0.18)),
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Typing instead of speaking: mic (back to voice), text field, send.
class _TypeBar extends StatelessWidget {
  const _TypeBar({
    required this.controller,
    required this.dictating,
    required this.onSend,
    required this.onSpeak,
  });

  final TextEditingController controller;
  final bool dictating;
  final VoidCallback onSend;

  /// null when speech recognition is unavailable.
  final VoidCallback? onSpeak;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        if (onSpeak != null) ...[
          _SideButton(
            semantics: 'Speak instead',
            icon: Icons.mic_none_rounded,
            onTap: onSpeak!,
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: TextField(
            controller: controller,
            autofocus: true,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => onSend(),
            decoration: InputDecoration(
              hintText: dictating
                  ? 'Type the finding'
                  : 'Type a command, e.g. "show main engine"',
            ),
          ),
        ),
        const SizedBox(width: 8),
        Semantics(
          button: true,
          label: 'Send',
          excludeSemantics: true,
          child: Material(
            color: isDark ? AppColors.cyanBright : AppColors.marinePrimary,
            shape: const CircleBorder(),
            child: InkWell(
              onTap: onSend,
              customBorder: const CircleBorder(),
              child: SizedBox(
                width: 48,
                height: 48,
                child: Icon(
                  Icons.send_rounded,
                  size: 20,
                  color: isDark ? AppColors.darkBackground : Colors.white,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
