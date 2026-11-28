/// A command parsed from a spoken (or typed) phrase.
sealed class VoiceCommand {
  const VoiceCommand();
}

class VoiceSelectPart extends VoiceCommand {
  const VoiceSelectPart(this.query);
  final String query;
}

class VoiceEnterEngineRoom extends VoiceCommand {
  const VoiceEnterEngineRoom();
}

class VoiceExitEngineRoom extends VoiceCommand {
  const VoiceExitEngineRoom();
}

class VoiceResetView extends VoiceCommand {
  const VoiceResetView();
}

class VoiceClearSelection extends VoiceCommand {
  const VoiceClearSelection();
}

class VoicePartList extends VoiceCommand {
  const VoicePartList();
}

class VoiceRecordInspection extends VoiceCommand {
  const VoiceRecordInspection();
}

class VoiceAddFinding extends VoiceCommand {
  const VoiceAddFinding();
}

class VoiceUnknown extends VoiceCommand {
  const VoiceUnknown(this.transcript);
  final String transcript;
}

/// Turns a free-form transcript into a [VoiceCommand].
class VoiceCommandParser {
  static const List<String> _verbs = <String>[
    'select ',
    'find ',
    'go to ',
    'show ',
    'open ',
    'zoom to ',
    'search ',
  ];

  static VoiceCommand parse(String transcript) {
    final String raw = transcript.trim();
    final String t = raw.toLowerCase();
    if (t.isEmpty) return VoiceUnknown(raw);

    if (t.contains('engine room') &&
        (t.contains('exit') || t.contains('back') || t.contains('leave') ||
            t.contains('return'))) {
      return VoiceExitEngineRoom();
    }
    if (t.contains('engine room')) return VoiceEnterEngineRoom();
    if (t.contains('reset')) return VoiceResetView();
    if (t.contains('clear') || t.contains('deselect')) {
      return VoiceClearSelection();
    }
    if (t.contains('part list') || t.contains('parts')) {
      return VoicePartList();
    }
    if (t.contains('record') || t.contains('inspection')) {
      return VoiceRecordInspection();
    }
    if (t.contains('finding') || t.contains('defect')) {
      return VoiceAddFinding();
    }

    String query = t;
    for (final String v in _verbs) {
      if (query.startsWith(v)) {
        query = query.substring(v.length);
        break;
      }
    }
    return VoiceSelectPart(query.trim());
  }
}
