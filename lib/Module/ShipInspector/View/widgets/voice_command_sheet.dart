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

  @override
  void initState() {
    super.initState();
    _service = widget.voiceService;
    _init();
  }

  @override
  void dispose() {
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
    final bool ok = await service.initialize(onError: (e) {
      if (mounted) setState(() => _error = e);
    });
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
    if (service == null || !mounted) return;
    setState(() {
      _listening = true;
      _transcript = '';
      _error = null;
    });
    await service.listen(
      onResult: (words, isFinal) {
        if (!mounted) return;
        setState(() => _transcript = words);
        if (isFinal && words.trim().isNotEmpty) {
          _dispatch(words);
        }
      },
      onError: (e) {
        if (mounted) setState(() => _error = e);
      },
      timeout: Duration(seconds: _dictating ? 30 : 10),
    );
    if (mounted) setState(() => _listening = false);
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
    await _service?.stop();
    if (!mounted) return;
    setState(() {
      _dictating = true;
      _transcript = '';
      _listening = false;
    });
    _textController.clear();
    await widget.speech?.speak('Go ahead, describe the finding.');
    if (!_available) return;
    // Let the spoken prompt finish so the recognizer doesn't hear it.
    await Future<void>.delayed(const Duration(milliseconds: 1800));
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
            child: GestureDetector(
              onTap: _available && !_listening ? _startListening : null,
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
                  color: _listening ? Colors.white : scheme.onPrimaryContainer,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _listening
                ? (_dictating ? 'Listening… describe the finding' : 'Listening…')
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
            Text(
              _error!,
              style: const TextStyle(color: AppColors.fail),
            ),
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
              FilledButton(
                onPressed: _runText,
                child: const Text('Run'),
              ),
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
