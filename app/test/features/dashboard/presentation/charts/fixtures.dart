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
              bool() => q.Value(boolValue: v),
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

pb.ChartSpec pie({
  String labelColumn = 'label',
  String valueColumn = 'value',
  bool donut = false,
}) => pb.ChartSpec(
  pie: pb.PieChart(
    labelColumn: labelColumn,
    valueColumn: valueColumn,
    donut: donut,
  ),
);

pb.ChartSpec kpi({
  String valueColumn = 'value',
  String unit = '',
  bool showDelta = false,
  bool showSparkline = false,
  List<pb.KpiThreshold> thresholds = const [],
}) => pb.ChartSpec(
  kpi: pb.KpiChart(
    valueColumn: valueColumn,
    unit: unit,
    showDelta: showDelta,
    showSparkline: showSparkline,
    thresholds: thresholds,
  ),
);

pb.ChartSpec table({List<String> columns = const []}) =>
    pb.ChartSpec(table: pb.TableChart(columns: columns));
