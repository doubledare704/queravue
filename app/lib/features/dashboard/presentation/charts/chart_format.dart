abstract final class ChartFormat {
  static String number(num value, {String unit = '', bool compact = false}) {
    if (!value.isFinite) return '—';
    const suffixes = ['', 'k', 'M', 'G', 'T', 'P', 'E'];
    var index = 0;
    var n = value.toDouble();
    if (compact && n != 0) {
      while (n.abs() >= 1000 && index < suffixes.length - 1) {
        n /= 1000;
        index++;
      }
      n = double.parse(n.toStringAsPrecision(4));
      if (n.abs() >= 1000 && index < suffixes.length - 1) {
        n /= 1000;
        index++;
      }
    }
    final suffix = suffixes[index];
    final raw = n.toString();
    final parts = raw.replaceFirst(RegExp(r'\.0$'), '').split('.');
    if (!raw.contains('e')) {
      parts[0] = parts.first.replaceAllMapped(
        RegExp(r'\d(?=(\d{3})+$)'),
        (m) => '${m[0]},',
      );
    }
    return '${parts.join('.')}$suffix${unit.isEmpty ? '' : ' $unit'}';
  }

  static String reading(num value) {
    final n = value.toDouble();
    if (!n.isFinite || n == n.roundToDouble()) return number(n);
    return number(
      double.parse(
        n.abs() >= 1 ? n.toStringAsFixed(2) : n.toStringAsPrecision(3),
      ),
    );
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
