enum DiffKind { same, removed, added }

typedef DiffLine = ({DiffKind kind, String text});

const _maxCells = 4000000;

List<DiffLine> lineDiff(String before, String after) {
  final a = before.isEmpty ? <String>[] : before.split('\n');
  final b = after.isEmpty ? <String>[] : after.split('\n');
  var start = 0;
  while (start < a.length && start < b.length && a[start] == b[start]) {
    start++;
  }
  var endA = a.length;
  var endB = b.length;
  while (endA > start && endB > start && a[endA - 1] == b[endB - 1]) {
    endA--;
    endB--;
  }
  final midA = a.sublist(start, endA);
  final midB = b.sublist(start, endB);
  return [
    for (final line in a.take(start)) (kind: DiffKind.same, text: line),
    ..._middle(midA, midB),
    for (final line in a.skip(endA)) (kind: DiffKind.same, text: line),
  ];
}

List<DiffLine> _middle(List<String> a, List<String> b) {
  if ((a.length + 1) * (b.length + 1) > _maxCells) {
    return [
      for (final l in a) (kind: DiffKind.removed, text: l),
      for (final l in b) (kind: DiffKind.added, text: l),
    ];
  }
  final width = b.length + 1;
  final lcs = List.filled((a.length + 1) * width, 0);
  for (var i = a.length - 1; i >= 0; i--) {
    for (var j = b.length - 1; j >= 0; j--) {
      lcs[i * width + j] = a[i] == b[j]
          ? lcs[(i + 1) * width + j + 1] + 1
          : lcs[(i + 1) * width + j] >= lcs[i * width + j + 1]
          ? lcs[(i + 1) * width + j]
          : lcs[i * width + j + 1];
    }
  }
  final out = <DiffLine>[];
  var i = 0;
  var j = 0;
  while (i < a.length && j < b.length) {
    if (a[i] == b[j]) {
      out.add((kind: DiffKind.same, text: a[i]));
      i++;
      j++;
    } else if (lcs[(i + 1) * width + j] >= lcs[i * width + j + 1]) {
      out.add((kind: DiffKind.removed, text: a[i++]));
    } else {
      out.add((kind: DiffKind.added, text: b[j++]));
    }
  }
  while (i < a.length) {
    out.add((kind: DiffKind.removed, text: a[i++]));
  }
  while (j < b.length) {
    out.add((kind: DiffKind.added, text: b[j++]));
  }
  return out;
}
