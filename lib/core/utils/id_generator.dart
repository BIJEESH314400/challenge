import 'dart:math';

/// Unique ids for locally created rows/files, e.g. "INS-lq2x8k3-4f9a".
/// Time-based (sortable) + random suffix, so two saves in the same
/// millisecond still differ. No extra package needed.
class IdGenerator {
  IdGenerator._();

  static final Random _random = Random();

  static String newId([String prefix = 'ID']) {
    final String time = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final String rand =
        _random.nextInt(0x10000).toRadixString(16).padLeft(4, '0');
    return '$prefix-$time-$rand';
  }
}
