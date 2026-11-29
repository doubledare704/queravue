/// The part of a document the core needs to complete at a cursor: the
/// statement around it. [start] is the offset of the window in the document.
class StatementWindow {
  const StatementWindow(this.text, this.start);

  final String text;
  final int start;
}

const _maxWindow = 20000;
final _dollarTag = RegExp(r'\$(?:[A-Za-z_][A-Za-z_0-9]*)?\$');

/// Statement around [cursor] for SQL: bounded by semicolons that are outside
/// quotes and comments. Only an approximation of the core's splitter; a wrong
/// guess costs worse completions, never a wrong edit.
StatementWindow sqlStatementWindow(
  String doc,
  int cursor, {
  bool bounded = true,
}) => _statementWindow(doc, cursor, bounded: bounded, shell: false);

StatementWindow shellStatementWindow(String doc, int cursor) =>
    _statementWindow(doc, cursor, bounded: false, shell: true);

StatementWindow _statementWindow(
  String doc,
  int cursor, {
  required bool bounded,
  required bool shell,
}) {
  var start = 0;
  var end = doc.length;
  (int, int)? previous;
  int? firstToken;
  var i = 0;
  while (i < doc.length) {
    final c = doc.codeUnitAt(i);
    if (doc.startsWith(shell ? '//' : '--', i)) {
      i = _skipLine(doc, i);
      continue;
    }
    if (c == 0x2F && i + 1 < doc.length && doc.codeUnitAt(i + 1) == 0x2A) {
      final close = doc.indexOf('*/', i + 2);
      i = close < 0 ? doc.length : close + 2;
      continue;
    }
    if (!bounded &&
        c != 0x3B &&
        firstToken == null &&
        doc[i].trim().isNotEmpty) {
      firstToken = i;
    }
    if (c == 0x27 || c == 0x22 || c == 0x60) {
      i = _skipQuoted(doc, i, c, shell: shell);
      continue;
    }
    if (!bounded && !shell && c == 0x24) {
      final tag = _dollarTag.matchAsPrefix(doc, i)?.group(0);
      if (tag != null) {
        final close = doc.indexOf(tag, i + tag.length);
        i = close < 0 ? doc.length : close + tag.length;
        continue;
      }
    }
    if (c == 0x3B) {
      if (i < cursor) {
        if (!bounded && firstToken != null) previous = (start, i);
        firstToken = null;
        start = i + 1;
      } else {
        end = i;
        break;
      }
    }
    i++;
  }
  if (!bounded &&
      previous != null &&
      (cursor == start || firstToken == null || cursor < firstToken)) {
    (start, end) = previous;
  }
  return bounded
      ? _bounded(doc, start, end, cursor)
      : StatementWindow(doc.substring(start, end), start);
}

/// The text around [cursor], at most 20,000 code units.
StatementWindow plainWindow(String doc, int cursor) =>
    _bounded(doc, 0, doc.length, cursor);

StatementWindow _bounded(String doc, int start, int end, int cursor) {
  if (end - start > _maxWindow) {
    final from = (cursor - _maxWindow ~/ 2).clamp(start, end).toInt();
    final to = (from + _maxWindow).clamp(start, end).toInt();
    return StatementWindow(doc.substring(from, to), from);
  }
  return StatementWindow(doc.substring(start, end), start);
}

int _skipQuoted(String doc, int from, int quote, {required bool shell}) {
  var i = from + 1;
  while (i < doc.length) {
    final c = doc.codeUnitAt(i);
    if (c == 0x5C && (shell || quote != 0x60)) {
      i += 2;
      continue;
    }
    if (c == quote) {
      if (!shell && i + 1 < doc.length && doc.codeUnitAt(i + 1) == quote) {
        i += 2;
        continue;
      }
      return i + 1;
    }
    i++;
  }
  return doc.length;
}

int _skipLine(String doc, int from) {
  final nl = doc.indexOf('\n', from);
  return nl < 0 ? doc.length : nl + 1;
}
