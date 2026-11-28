import '../../Findings/model/finding_record.dart';

/// Builds the sentence read aloud for "list findings".
class FindingsSpeech {
  static const List<String> _months = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July',
    'August', 'September', 'October', 'November', 'December',
  ];

  static String _date(DateTime d) => '${_months[d.month - 1]} ${d.day}';

  /// [findings] newest first. Reads at most [max] of them.
  static String describe(
    String partName,
    List<FindingRecord> findings, {
    int max = 5,
  }) {
    if (findings.isEmpty) return '$partName has no findings.';
    final int open = findings.where((FindingRecord f) => f.isOpen).length;
    final StringBuffer b = StringBuffer(
      '$partName has ${_count(findings.length, 'finding')}, $open open. ',
    );
    int i = 0;
    for (final FindingRecord f in findings.take(max)) {
      i++;
      b.write('$i. ${f.severity.label} severity, ${f.status.label.toLowerCase()}: '
          '${_sentence(f.description)} '
          'Reported by ${f.inspectorName} on ${_date(f.createdAt.toLocal())}. ');
    }
    if (findings.length > max) {
      b.write('And ${findings.length - max} more on screen.');
    }
    return b.toString().trim();
  }

  static String _count(int n, String noun) => '$n $noun${n == 1 ? '' : 's'}';

  static String _sentence(String s) {
    final String t = s.trim();
    if (t.isEmpty) return '';
    return RegExp(r'[.!?]$').hasMatch(t) ? t : '$t.';
  }

  /// "list findings" with no part selected: the open findings across the
  /// vessel, newest first.
  static String describeOpen(List<FindingRecord> open, {int max = 3}) {
    if (open.isEmpty) return 'There are no open findings.';
    final StringBuffer b = StringBuffer(
      'There ${open.length == 1 ? 'is' : 'are'} ${_count(open.length, 'open finding')}. ',
    );
    if (open.length > max) b.write('The newest $max: ');
    int i = 0;
    for (final FindingRecord f in open.take(max)) {
      i++;
      b.write('$i. ${f.partName}, ${f.severity.label.toLowerCase()} severity: '
          '${_sentence(f.description)} ');
    }
    b.write('Select a part to hear all of its findings.');
    return b.toString().trim();
  }
}
