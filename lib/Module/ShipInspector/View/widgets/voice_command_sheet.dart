import 'package:flutter/material.dart';

import '../../../../core/services/voice_service.dart';
import '../../../../core/utils/appColor/appColor.dart';
import '../../voice/voice_command.dart';

/// Bottom sheet that captures a voice (or typed) command and dispatches it
/// via [onCommand]. Speech recognition is optional: if [voiceService] is
/// unavailable or fails, the text field remains usable.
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
  final TextEditingController _textController = TextEditingController();
  VoiceService? _service;
  bool _listening = false;
  bool _available = false;
  String _transcript = '';
  String? _error;
  bool _dispatched = false;

  /// After "add finding": the next utterance is the finding's description.
  bool _dictating = false;

  /// Incremented for every listening session; results and status updates
  /// from an older session (arriving late after stop()) are ignored.
  int _session = 0;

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
      setState(() => _error = VoiceErrors.unavailable);
      return;
    }
    final bool ok = await service.initialize(
      onError: (e) {
        if (mounted) setState(() => _error = e);
      },
    );
    if (!mounted) return;
    if (!ok) {
      setState(() => _error = _error ?? VoiceErrors.unavailable);
      return;
    }
    setState(() => _available = true);
    _startListening();
  }

  Future<void> _startListening() async {
    final VoiceService? service = _service;
    if (service == null || !mounted || _dispatched) return;
    final int session = ++_session;
    bool current() => mounted && session == _session && !_dispatched;
    setState(() {
      _listening = true; // optimistic; the recognizer's status confirms it
      _transcript = '';
      _error = null;
    });
    try {
      // Returns once the recognizer has STARTED; the mic state shown below
      // follows onListeningChanged, not this future.
      await service.listen(
        onResult: (words, isFinal) {
          if (!current()) return;
          setState(() => _transcript = words);
          if (isFinal && words.trim().isNotEmpty) _dispatch(words);
        },
        onError: (e) {
          if (current()) setState(() => _error = e);
        },
        onListeningChanged: (on) {
          if (current()) setState(() => _listening = on);
        },
        timeout: Duration(seconds: _dictating ? 30 : 10),
      );
    } catch (_) {
      if (current()) {
        setState(() {
          _listening = false;
          _error = VoiceErrors.describe('error_busy');
        });
      }
    }
  }

  /// Mic button: start listening, or stop if it is already listening.
  Future<void> _toggleMic() async {
    if (!_available) return;
    if (_listening) {
      _session++; // ignore anything the stopped session still reports
      setState(() => _listening = false);
      await _service?.stop();
    } else {
      _startListening();
    }
  }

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
      _transcript = '';
      _listening = false;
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

  void _runText() {
    final String text = _textController.text.trim();
    if (text.isEmpty) return;
    _dispatch(text);
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        8,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.mic_rounded, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _dictating
                      ? 'New finding · ${widget.selectedPartName}'
                      : 'Voice command',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Center(
            child: Semantics(
              button: true,
              label: _listening ? 'Stop listening' : 'Start listening',
              child: GestureDetector(
                onTap: _available ? _toggleMic : null,
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _listening
                        ? AppColors.fail
                        : scheme.primaryContainer,
                  ),
                  child: Icon(
                    _listening ? Icons.mic_rounded : Icons.mic_none_rounded,
                    size: 34,
                    color: _listening
                        ? Colors.white
                        : scheme.onPrimaryContainer,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _listening
                ? (_dictating
                      ? 'Listening… describe the finding (tap to stop)'
                      : 'Listening… (tap to stop)')
                : (_available
                      ? (_dictating
                            ? 'Tap the mic and describe the finding'
                            : 'Tap the mic to speak again')
                      : 'Voice unavailable'),
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
          if (_transcript.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.outline.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _transcript,
                style: TextStyle(color: scheme.onSurface),
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: AppColors.fail)),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _textController,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _runText(),
                  decoration: InputDecoration(
                    hintText: _dictating
                        ? 'Or type the finding'
                        : 'Or type a command, e.g. "show main engine"',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: _runText, child: const Text('Run')),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _dictating
                ? 'Say e.g. "high severity, oil leak at the fuel pump flange".'
                : 'Try: "show main engine", "list findings", "add finding", '
                      '"reset view", "back to ship".',
            style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
