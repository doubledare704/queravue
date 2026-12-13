class ChartScale {
  const ChartScale.linear(this.min, this.max, this.start, this.end);
  ChartScale.time(DateTime from, DateTime to, double start, double end)
    : this.linear(
        from.millisecondsSinceEpoch.toDouble(),
        to.millisecondsSinceEpoch.toDouble(),
        start,
        end,
      );
  ChartScale.band(int count, double start, double end)
    : this.linear(-.5, count - .5, start, end);
  final double min, max, start, end;
  double map(double v) => max == min
      ? (start + end) / 2
      : start + (v - min) / (max - min) * (end - start);
  double invert(double pixel) =>
      end == start ? min : min + (pixel - start) / (end - start) * (max - min);
  double get bandwidth => (map(1) - map(0)).abs();
}
