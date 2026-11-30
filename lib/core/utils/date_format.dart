/// Small date formatter (avoids adding the intl package for two formats).
class AppDateFormat {
  AppDateFormat._();

  static const List<String> _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  static String _two(int n) => n.toString().padLeft(2, '0');

  /// 24 Nov 2026
  static String date(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

  /// 26 Nov, 21:10
  static String dayTime(DateTime d) =>
      '${d.day} ${_months[d.month - 1]}, ${_two(d.hour)}:${_two(d.minute)}';

  /// 10:42
  static String time(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';

  /// 27 Nov 2026, 10:42
  static String dateTime(DateTime d) => '${date(d)}, ${_two(d.hour)}:${_two(d.minute)}';
}
