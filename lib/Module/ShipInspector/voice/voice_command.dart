import '../../Findings/model/finding_record.dart';
import '../model/part_catalog.dart';

/// A command parsed from a spoken (or typed) phrase.
sealed class VoiceCommand {
  const VoiceCommand();
}

/// "show main engine": select and zoom to a part (on the ship or in the
/// engine room).
class VoiceSelectPart extends VoiceCommand {
  const VoiceSelectPart(this.query);
  final String query;
}

class VoiceEnterEngineRoom extends VoiceCommand {
  const VoiceEnterEngineRoom();
}

/// "back to ship" / "exit engine room".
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

/// "list findings": show the selected part's findings and read them aloud.
class VoiceListFindings extends VoiceCommand {
  const VoiceListFindings();
}

/// "add finding <dictation>": saves a finding against the selected part.
/// [dictation] is empty when the user said only "add finding"; the voice
/// sheet then listens again for the description.
class VoiceAddFinding extends VoiceCommand {
  const VoiceAddFinding([this.dictation = '', this.severity]);
  final String dictation;

  /// Severity spoken with the dictation ("high severity ..."), if any.
  final FindingSeverity? severity;
}

class VoiceUnknown extends VoiceCommand {
  const VoiceUnknown(this.transcript);
  final String transcript;
}

/// Turns a free-form transcript into a [VoiceCommand].
class VoiceCommandParser {
  static const List<String> _verbs = <String>[
    'show me ',
    'show ',
    'select ',
    'find ',
    'go to ',
    'open ',
    'zoom to ',
    'zoom in on ',
    'focus on ',
    'search for ',
    'search ',
    'inspect ',
  ];

  static final RegExp _addFinding = RegExp(
    r'^(?:please\s+)?(?:add|new|log|create|record|report)\s+(?:a\s+|new\s+)?(?:finding|defect)s?\b[\s,:.-]*(.*)$',
  );

  static final RegExp _listFindings = RegExp(
    r'\b(?:list|show|read|what are|tell me|any)\b.*\bfindings?\b|\bfindings?\s+list\b|^findings?$',
  );

  static VoiceCommand parse(String transcript) {
    final String raw = transcript.trim();
    final String t = raw.toLowerCase().replaceAll(RegExp(r'[.!?]+$'), '').trim();
    if (t.isEmpty) return VoiceUnknown(raw);

    // "add finding ..." keeps the user's own wording (from [raw]).
    final RegExpMatch? add = _addFinding.firstMatch(t);
    if (add != null) {
      final String rest = raw
          .replaceAll(RegExp(r'[.!?]+$'), '')
          .trim()
          .substring(t.length - add.group(1)!.length)
          .trim();
      return parseDictation(rest);
    }
    if (_listFindings.hasMatch(t)) return const VoiceListFindings();

    if (RegExp(r'\b(?:back to (?:the )?ship|return to (?:the )?ship|go back|exit|leave)\b')
            .hasMatch(t) ||
        (t.contains('engine room') && t.contains('back'))) {
      return const VoiceExitEngineRoom();
    }
    if (t.contains('reset')) return const VoiceResetView();
    if (RegExp(r'\b(?:clear|deselect|unselect)\b').hasMatch(t)) {
      return const VoiceClearSelection();
    }
    if (RegExp(r'\b(?:part list|parts list|list parts|all parts)\b').hasMatch(t)) {
      return const VoicePartList();
    }
    if (RegExp(r'\b(?:record|inspection|inspect this|checklist)\b').hasMatch(t)) {
      return const VoiceRecordInspection();
    }
    if (RegExp(r'^(?:(?:go|enter|open|show)(?: me)?(?: the)? )?(?:into )?(?:the )?engine room$')
        .hasMatch(t)) {
      return const VoiceEnterEngineRoom();
    }

    String query = t;
    for (final String v in _verbs) {
      if (query.startsWith(v)) {
        query = query.substring(v.length);
        break;
      }
    }
    query = query.replaceFirst(RegExp(r'^the '), '').trim();
    if (query.isEmpty) return VoiceUnknown(raw);
    return VoiceSelectPart(query);
  }

  /// Splits "high severity, oil leak at the flange" into severity + text.
  static VoiceAddFinding parseDictation(String text) {
    String rest = text.trim();
    FindingSeverity? severity;
    final RegExp sev = RegExp(
      r'\b(?:severity\s+(low|medium|high)|(low|medium|high)\s+severity|(low|medium|high)\s+priority)\b[\s,:.-]*',
      caseSensitive: false,
    );
    final RegExpMatch? m = sev.firstMatch(rest);
    if (m != null) {
      final String word = (m.group(1) ?? m.group(2) ?? m.group(3))!.toLowerCase();
      severity = switch (word) {
        'low' => FindingSeverity.low,
        'high' => FindingSeverity.high,
        _ => FindingSeverity.medium,
      };
      rest = (rest.substring(0, m.start) + rest.substring(m.end)).trim();
    }
    rest = rest.replaceFirst(RegExp(r'^(?:that|saying|:|-)\s*', caseSensitive: false), '').trim();
    if (rest.isNotEmpty) rest = rest[0].toUpperCase() + rest.substring(1);
    return VoiceAddFinding(rest, severity);
  }
}

/// Finds the part a spoken name refers to. Speech gives "auxiliary engine
/// one" or "air compressor 2" while the catalogue says "Auxiliary Engine 1"
/// / "Air comp. 2", so both sides are normalised (number words, short
/// forms) and every spoken word must match the start of a word in the name.
class VoicePartMatcher {
  static const Map<String, String> _words = {
    'one': '1', 'two': '2', 'to': '2', 'too': '2', 'three': '3', 'four': '4',
    'for': '4', 'five': '5', 'six': '6', 'seven': '7', 'eight': '8',
    'nine': '9', 'ten': '10', 'first': '1', 'second': '2', 'third': '3',
    'auxiliary': 'aux', 'compressor': 'comp', 'compressors': 'comp',
    'generator': 'aux', 'number': '', 'no': '', 'the': '', 'a': '', 'of': '',
  };

  static List<String> _tokens(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
      .replaceAllMapped(RegExp(r'([a-z])(\d)'), (m) => '${m[1]} ${m[2]}')
      .split(RegExp(r'\s+'))
      .map((w) => _words[w] ?? w)
      .where((w) => w.isNotEmpty)
      .toList();

  /// Best match for [query], or null. Prefers names that match more of the
  /// spoken words exactly, then shorter names ("Main Engine" over
  /// "Main Engine Room Fan").
  static PartInfo? match(PartCatalog catalog, String query) {
    final List<String> q = _tokens(query);
    if (q.isEmpty) return null;
    PartInfo? best;
    int bestScore = -1;
    for (final PartInfo p in catalog.allParts) {
      for (final String label in {p.name, p.tagLabel}) {
        final List<String> name = _tokens(label);
        int score = 0;
        bool all = true;
        for (final String w in q) {
          if (name.contains(w)) {
            score += 3;
          } else if (name.any((n) => n.startsWith(w) || (w.length > 3 && w.startsWith(n)))) {
            score += 1;
          } else {
            all = false;
            break;
          }
        }
        if (!all) continue;
        score = score * 100 - name.length;
        if (score > bestScore) {
          bestScore = score;
          best = p;
        }
      }
    }
    if (best != null) return best;
    // Fall back to the catalogue's plain substring search.
    final List<PartInfo> loose = catalog.search(query);
    return loose.isEmpty ? null : loose.first;
  }
}
