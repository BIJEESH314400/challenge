import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/services/voice_service.dart';
import '../../../../core/utils/appColor/appColor.dart';
import '../../voice/voice_command.dart';

/// Bottom sheet that captures a voice (or typed) command and dispatches it
/// via [onCommand]. Speech recognition is optional: if [voiceService] is
/// unavailable or fails, typing a command still works.
///
/// Layout (voice-recorder style):
///   transcript of what was heard
///   [0:06  ····· live waveform ·····  🎤]
///   [🗑 delete]  [⏸ Pause / ▶ Resume]  [➤ send]
class VoiceCommandSheet extends StatefulWidget {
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
      builder: (_) => VoiceCommandSheet(
        voiceService: voiceService,
        speech: speech,
        selectedPartName: selectedPartName,
        onCommand: onCommand,
      ),
    );
  }

  @override
  State<VoiceCommandSheet> createState() => _VoiceCommandSheetState();
}

class _VoiceCommandSheetState extends State<VoiceCommandSheet> {
  static const int _waveSamples = 36;

  final TextEditingController _textController = TextEditingController();
  VoiceService? _service;
  bool _listening = false;
  bool _available = false;
  String? _error;
  bool _dispatched = false;

  /// Paused by the user: results of the stopped session are kept, not run.
  bool _paused = false;

  /// Words from earlier (paused) sessions + the current session's words.
  String _committed = '';
  String _live = '';

  /// After "add finding": the next utterance is the finding's description.
  bool _dictating = false;

  /// Typing instead of speaking.
  bool _typing = false;

  /// Incremented for every listening session; results and status updates
  /// from an older session (arriving late after stop()) are ignored.
  int _session = 0;

  /// Recording time (runs only while listening) and the live waveform.
  final Stopwatch _elapsed = Stopwatch();
  Timer? _ticker;
  final List<double> _levels = <double>[];

  String get _transcript =>
      [_committed, _live].where((s) => s.trim().isNotEmpty).join(' ').trim();

  @override
  void initState() {
    super.initState();
    _service = widget.voiceService;
    _init();
  }

  @override
  void dispose() {
    _session++; // the closing sheet must ignore the "stopped" report
    _ticker?.cancel();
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
    _listening = on;
    if (on) {
      _elapsed.start();
      _ticker ??= Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (mounted) setState(() {});
      });
    } else {
      _elapsed.stop();
      _ticker?.cancel();
      _ticker = null;
    }
  }

  Future<void> _startListening() async {
    final VoiceService? service = _service;
    if (service == null || !mounted || _dispatched) return;
    final int session = ++_session;
    bool current() => mounted && session == _session && !_dispatched;
    setState(() {
      _paused = false;
      _live = '';
      _error = null;
      _setListening(true); // optimistic; the recognizer's status confirms it
    });
    try {
      // Returns once the recognizer has STARTED; the mic state shown below
      // follows onListeningChanged, not this future.
      await service.listen(
        onResult: (words, isFinal) {
          if (!current()) return;
          setState(() => _live = words);
          if (!isFinal) return;
          if (_paused) {
            // Paused by the user: keep the words for Resume / Send.
            setState(() {
              _committed = _transcript;
              _live = '';
            });
          } else if (_transcript.isNotEmpty) {
            _dispatch(_transcript);
          }
        },
        onError: (e) {
          if (current()) setState(() => _error = e);
        },
        onListeningChanged: (on) {
          if (current()) setState(() => _setListening(on));
        },
        onSoundLevel: (level) {
          if (!current()) return;
          setState(() {
            _levels.add(level);
            if (_levels.length > _waveSamples) _levels.removeAt(0);
          });
        },
        timeout: Duration(seconds: _dictating ? 30 : 10),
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

  /// Pause keeps what was said; Resume listens again and adds to it.
  Future<void> _pauseOrResume() async {
    if (!_available || _dispatched) return;
    if (_listening) {
      setState(() {
        _paused = true;
        _setListening(false);
      });
      await _service?.stop(); // its final result is kept, not run (see above)
    } else {
      setState(() => _committed = _transcript);
      _startListening();
    }
  }

  /// Delete: discard everything and close.
  Future<void> _discard() async {
    _session++;
    _dispatched = true;
    _ticker?.cancel();
    await _service?.stop();
    if (mounted) Navigator.of(context).pop();
  }

  /// Send: run what was heard (or typed) now, without waiting for silence.
  void _send() {
    final String text = _typing ? _textController.text.trim() : _transcript;
    if (text.isEmpty) {
      setState(
        () => _error = _dictating
            ? 'Describe the finding first.'
            : 'Say a command first, e.g. "show main engine".',
      );
      return;
    }
    _session++; // a late final result must not run it a second time
    _service?.stop();
    _dispatch(text);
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
    _ticker?.cancel();
    Navigator.of(context).pop();
    widget.onCommand(command);
  }

  /// "add finding" with no description yet: ask for it and listen again.
  Future<void> _startDictation() async {
    if (_dictating) return; // a duplicate final result
    _dictating = true; // set before any await: late results are dictation
    _session++; // ...and the "add finding" session is closed
    setState(() {
      _committed = '';
      _live = '';
      _levels.clear();
      _elapsed.reset();
      _setListening(false);
    });
    _textController.clear();
    await _service?.stop();
    if (!mounted) return;
    // Say the prompt fully before opening the mic, so the recognizer
    // doesn't hear the app's own voice.
    await widget.speech?.speakAndWait('Go ahead, describe the finding.');
    if (!_available) return;
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (mounted && !_dispatched) _startListening();
  }

  // ---------------------------------------------------------------- UI

  String get _clock {
    final int s = _elapsed.elapsed.inSeconds;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  String get _placeholder {
    if (_listening) {
      return _dictating ? 'Listening… describe the finding' : 'Listening…';
    }
    if (_paused) return 'Paused';
    if (!_available) return 'Voice unavailable';
    return 'Tap Resume to speak again';
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final String transcript = _transcript;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        4,
        16,
        MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header: mode, and the Type / Speak switch.
          Row(
            children: [
              Expanded(
                child: Text(
                  _dictating
                      ? 'New finding · ${widget.selectedPartName}'
                      : 'Voice command',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              if (_available)
                TextButton.icon(
                  onPressed: () => setState(() => _typing = !_typing),
                  icon: Icon(
                    _typing
                        ? Icons.mic_none_rounded
                        : Icons.keyboard_alt_outlined,
                    size: 18,
                  ),
                  label: Text(_typing ? 'Speak' : 'Type'),
                ),
            ],
          ),
          const SizedBox(height: 6),

          if (_typing)
            _TypeBar(
              controller: _textController,
              dictating: _dictating,
              onSend: _send,
            )
          else
            _RecorderBar(
              clock: _clock,
              levels: _levels,
              listening: _listening,
              canResume: _available,
              onDelete: _discard,
              onPauseResume: _pauseOrResume,
              onSend: _send,
            ),

          const SizedBox(height: 18),

          // Status, and what was heard ("show main engine").
          if (transcript.isEmpty)
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Center(
                child: Text(
                  _placeholder,
                  key: const Key('voice_transcript'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
              ),
            )
          else ...[
            Text(
              _statusTitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('"', style: _heardStyle(scheme)),
                Flexible(
                  child: Text(
                    transcript,
                    key: const Key('voice_transcript'),
                    textAlign: TextAlign.center,
                    style: _heardStyle(scheme),
                  ),
                ),
                Text('"', style: _heardStyle(scheme)),
              ],
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: AppColors.fail),
            ),
          ],

          const SizedBox(height: 18),
          Text(
            _dictating ? 'Example' : 'Try saying',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          if (_dictating)
            Text(
              '"high severity, oil leak at the fuel pump flange"',
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            )
          else
            Wrap(
              spacing: 8,
              children: [
                for (final String s in _suggestions)
                  _SuggestionChip(
                    label: s,
                    onTap: () => _runSuggestion(s),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  static const List<String> _suggestions = <String>[
    'show main engine',
    'list findings',
    'add finding',
    'reset view',
    'back to ship',
  ];

  /// Heading above what was heard.
  String get _statusTitle {
    if (_listening) return 'Listening…';
    if (_paused) return 'Paused';
    return 'Heard';
  }

  TextStyle _heardStyle(ColorScheme scheme) => TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: Theme.of(context).brightness == Brightness.dark
            ? AppColors.cyanBright
            : scheme.primary,
      );

  /// Tapping a "Try saying" chip runs that command, like saying it.
  void _runSuggestion(String command) {
    if (_dispatched) return;
    _session++; // ignore anything the recognizer still reports
    _service?.stop();
    setState(() {
      _error = null;
      _committed = '';
      _live = '';
    });
    _dispatch(command);
  }
}

/// Rounded "Try saying" chip (48 dp touch target).
class _SuggestionChip extends StatelessWidget {
  const _SuggestionChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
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
              color: scheme.outline.withValues(alpha: 0.35),
              shape: StadiumBorder(side: BorderSide(color: scheme.outline)),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The dark recorder card: timer, live waveform, mic, then Delete / Pause /
/// Send. All buttons are 48 dp touch targets.
class _RecorderBar extends StatelessWidget {
  const _RecorderBar({
    required this.clock,
    required this.levels,
    required this.listening,
    required this.canResume,
    required this.onDelete,
    required this.onPauseResume,
    required this.onSend,
  });

  final String clock;
  final List<double> levels;
  final bool listening;
  final bool canResume;
  final VoidCallback onDelete;
  final VoidCallback onPauseResume;
  final VoidCallback onSend;

  static const Color _card = Color(0xFF0D1720);
  static const Color _pill = Color(0xFF1E2E3C);
  static const Color _accent = Color(0xFF38BDF8);
  static const Color _send = Color(0xFF22A55B);
  static const Color _delete = Color(0xFF4A1F27);
  static const Color _deleteIcon = Color(0xFFE5484D);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF243444)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                clock,
                key: const Key('voice_clock'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 28,
                  child: CustomPaint(
                    painter: _WavePainter(levels, active: listening),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              _PulsingMic(active: listening),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _RoundButton(
                semantics: 'Delete and close',
                color: _delete,
                onTap: onDelete,
                child: const Icon(
                  Icons.delete_outline_rounded,
                  color: _deleteIcon,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Semantics(
                  button: true,
                  label: listening ? 'Pause listening' : 'Resume listening',
                  excludeSemantics: true,
                  child: Material(
                    color: _pill,
                    borderRadius: BorderRadius.circular(24),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: listening || canResume ? onPauseResume : null,
                      child: SizedBox(
                        height: 48,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              listening
                                  ? Icons.pause_rounded
                                  : Icons.mic_rounded,
                              color: _accent,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              listening ? 'Pause' : 'Resume',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              _RoundButton(
                semantics: 'Send',
                color: _send,
                onTap: onSend,
                child: const Icon(
                  Icons.send_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.semantics,
    required this.color,
    required this.onTap,
    required this.child,
  });

  final String semantics;
  final Color color;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semantics,
      excludeSemantics: true,
      child: Material(
        color: color,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 48, height: 48, child: Center(child: child)),
        ),
      ),
    );
  }
}

/// Blue mic that pulses while listening.
class _PulsingMic extends StatefulWidget {
  const _PulsingMic({required this.active});
  final bool active;

  @override
  State<_PulsingMic> createState() => _PulsingMicState();
}

class _PulsingMicState extends State<_PulsingMic>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(_PulsingMic old) {
    super.didUpdateWidget(old);
    if (widget.active && !_c.isAnimating) _c.repeat(reverse: true);
    if (!widget.active && _c.isAnimating) {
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
    return Semantics(
      label: widget.active ? 'Listening' : 'Not listening',
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) => Transform.scale(
          scale: 1 + 0.18 * _c.value,
          child: Icon(
            Icons.mic_rounded,
            size: 22,
            color: widget.active
                ? _RecorderBar._accent
                : const Color(0xFF6B7C8C),
          ),
        ),
      ),
    );
  }
}

/// Waveform: one slot per recent sound-level sample, newest at the right.
/// Silent / empty slots are small dots, loud ones blue bars.
class _WavePainter extends CustomPainter {
  _WavePainter(this.levels, {required this.active});

  final List<double> levels;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    const double gap = 6;
    final int slots = math.max(1, (size.width / gap).floor());
    final Paint dot = Paint()..color = const Color(0xFF55687A);
    final Paint bar = Paint()
      ..color = active ? _RecorderBar._accent : const Color(0xFF7FA7C4)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3;
    final double cy = size.height / 2;
    for (int i = 0; i < slots; i++) {
      final int fromEnd = slots - 1 - i;
      final double x = size.width - fromEnd * gap - 1.5;
      final double level = fromEnd < levels.length
          ? levels[levels.length - 1 - fromEnd]
          : 0;
      if (level < 0.08) {
        canvas.drawCircle(Offset(x, cy), 1.4, dot);
      } else {
        final double h = 4 + level * (size.height - 4);
        canvas.drawLine(Offset(x, cy - h / 2), Offset(x, cy + h / 2), bar);
      }
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) => true;
}

/// Typing instead of speaking: text field + send.
class _TypeBar extends StatelessWidget {
  const _TypeBar({
    required this.controller,
    required this.dictating,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool dictating;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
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
        _RoundButton(
          semantics: 'Send',
          color: _RecorderBar._send,
          onTap: onSend,
          child: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
        ),
      ],
    );
  }
}
