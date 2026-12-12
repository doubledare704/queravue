abstract final class ChartFormat {
  static String number(num value, {String unit = '', bool compact = false}) {
    if (!value.isFinite) return '—';
    var suffix = '';
    var n = value.toDouble();
    if (compact) {
      for (final s in ['k', 'M', 'G', 'T', 'P', 'E']) {
        if (n.abs() < 1000) break;
        n /= 1000;
        suffix = s;
      }
    }
    final raw = compact && n != 0
        ? double.parse(n.toStringAsPrecision(4)).toString()
        : n.toString();
    final parts = raw.replaceFirst(RegExp(r'\.0$'), '').split('.');
    if (!raw.contains('e')) {
      parts[0] = parts.first.replaceAllMapped(
        RegExp(r'\d(?=(\d{3})+$)'),
        (m) => '${m[0]},',
      );
    }
    return '${parts.join('.')}$suffix${unit.isEmpty ? '' : ' $unit'}';
  }

  static String _two(int v) => v.toString().padLeft(2, '0');
  static String duration(Duration d) {
    final a = d.abs();
    return '${d.isNegative ? '-' : ''}${_two(a.inHours)}:${_two(a.inMinutes % 60)}:${_two(a.inSeconds % 60)}${_fraction(a.inMilliseconds % 1000)}';
  }

  static String _fraction(int ms) =>
      ms == 0 ? '' : '.${ms.toString().padLeft(3, '0')}';
  static String time(
    double ms, {
    bool dateOnly = false,
    bool clockOnly = false,
  }) {
    final t = DateTime.fromMillisecondsSinceEpoch(ms.round());
    final date = '${t.year}-${_two(t.month)}-${_two(t.day)}';
    if (dateOnly) return date;
    final clock =
        '${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}${_fraction(t.millisecond)}';
    return clockOnly ? clock : '$date $clock ${t.timeZoneName}';
  }
}
