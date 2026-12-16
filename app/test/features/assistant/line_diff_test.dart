import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/assistant/domain/line_diff.dart';

String _show(String a, String b) => lineDiff(a, b)
    .map(
      (l) => switch (l.kind) {
        DiffKind.same => ' ${l.text}',
        DiffKind.removed => '-${l.text}',
        DiffKind.added => '+${l.text}',
      },
    )
    .join('|');

void main() {
  test('keeps unchanged lines and marks the changed ones', () {
    expect(_show('a\nb\nc', 'a\nB\nc'), ' a|-b|+B| c');
  });

  test('empty before is all additions, identical text has no changes', () {
    expect(_show('', 'x\ny'), '+x|+y');
    expect(_show('x\ny', 'x\ny'), ' x| y');
  });

  test('handles inserts and deletes between common lines', () {
    expect(_show('a\nc', 'a\nb\nc'), ' a|+b| c');
    expect(_show('a\nb\nc', 'a\nc'), ' a|-b| c');
  });
}
