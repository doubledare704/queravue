import 'dart:math' as math;

// Largest-Triangle-Three-Buckets: keeps the first and last point and, per
// bucket, the point forming the largest triangle with its neighbours.
List<int> lttbIndices(List<double> xs, List<double> ys, int threshold) {
  final n = xs.length;
  if (threshold >= n || threshold < 3) return List<int>.generate(n, (i) => i);
  final out = <int>[0];
  final every = (n - 2) / (threshold - 2);
  var a = 0;
  for (var i = 0; i < threshold - 2; i++) {
    final avgStart = ((i + 1) * every).floor() + 1;
    final avgEnd = math.min(((i + 2) * every).floor() + 1, n);
    var avgX = 0.0, avgY = 0.0;
    for (var j = avgStart; j < avgEnd; j++) {
      avgX += xs[j];
      avgY += ys[j];
    }
    final count = math.max(1, avgEnd - avgStart);
    avgX /= count;
    avgY /= count;
    final rangeStart = (i * every).floor() + 1;
    final rangeEnd = math.min(((i + 1) * every).floor() + 1, n - 1);
    var maxArea = -1.0;
    var next = rangeStart;
    for (var j = rangeStart; j < rangeEnd; j++) {
      final area = ((xs[a] - avgX) * (ys[j] - ys[a]) - (xs[a] - xs[j]) * (avgY - ys[a])).abs();
      if (area > maxArea) {
        maxArea = area;
        next = j;
      }
    }
    out.add(next);
    a = next;
  }
  out.add(n - 1);
  return out;
}
