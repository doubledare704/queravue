import 'package:queravue/core_client/gen/queravue/v1/dashboard.pb.dart' as pb;
import 'package:queravue/core_client/gen/queravue/v1/query.pb.dart' as q;

pb.ChartData dataFor(List<String> names, List<List<Object?>> rows) =>
    pb.ChartData(
      columns: names.map((name) => q.Column(name: name)),
      rows: rows.map(
        (row) => q.Row(
          values: row.map(
            (v) => switch (v) {
              num() => q.Value(doubleValue: v.toDouble()),
              String() => q.Value(textValue: v),
              q.Value() => v,
              _ => q.Value(),
            },
          ),
        ),
      ),
    );
pb.ChartSpec line({bool area = false, bool multi = false}) => pb.ChartSpec(
  line: pb.LineChart(
    xColumn: 'x',
    yColumns: ['East', if (multi) 'West'],
    area: area,
  ),
);
pb.ChartSpec bar({
  bool horizontal = false,
  bool multi = false,
  bool stacked = false,
}) => pb.ChartSpec(
  bar: pb.BarChart(
    categoryColumn: 'x',
    valueColumns: ['East', if (multi) 'West'],
    orientation: horizontal
        ? pb.BarOrientation.BAR_ORIENTATION_HORIZONTAL
        : pb.BarOrientation.BAR_ORIENTATION_VERTICAL,
    mode: stacked ? pb.BarMode.BAR_MODE_STACKED : pb.BarMode.BAR_MODE_GROUPED,
  ),
);
