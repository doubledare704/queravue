import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/gen/queravue/v1/dashboard.pb.dart' as pb;
import 'package:queravue/core_client/gen/queravue/v1/query.pb.dart' as q;
import 'package:queravue/features/dashboard/domain/dashboard_models.dart';
import 'package:queravue/features/dashboard/domain/layout_engine.dart';
import 'package:queravue/features/dashboard/presentation/charts/dashboard_chart.dart';
import 'package:queravue/features/dashboard/presentation/grid/dashboard_grid_canvas.dart';

DashboardTile _kpiTile(
  String id, {
  required int x,
  required int y,
  required int w,
  required int h,
}) => DashboardTile(
  id: id,
  title: 'Tile $id',
  chart: KpiChartSpec(valueColumn: 'v'),
  layout: TileLayout(x: x, y: y, w: w, h: h),
);

TileRunState _kpiRunState(double value) => TileRunState(
  phase: TileRunPhase.ready,
  data: pb.ChartData(
    columns: [q.Column(name: 'v', kind: q.ValueKind.VALUE_KIND_FLOAT)],
    rows: [
      q.Row(values: [q.Value(doubleValue: value)]),
    ],
  ),
);

class _GridHarness extends StatefulWidget {
  const _GridHarness({required this.initialTiles, this.tileStates = const {}});

  final List<DashboardTile> initialTiles;
  final Map<String, TileRunState> tileStates;

  @override
  State<_GridHarness> createState() => _GridHarnessState();
}

class _GridHarnessState extends State<_GridHarness> {
  late LayoutHistory _history;
  bool _editMode = true;
  String? _selectedId;

  @override
  void initState() {
    super.initState();
    _history = LayoutHistory.initial(widget.initialTiles);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: SizedBox(
        width: 1200,
        height: 800,
        child: DashboardGridCanvas(
          tiles: _history.current,
          tileStates: widget.tileStates,
          editMode: _editMode,
          selectedTileId: _selectedId,
          onSelectTile: (id) => setState(() => _selectedId = id),
          onMoveTile: (id, x, y) =>
              setState(() => _history = _history.move(id, x: x, y: y)),
          onResizeTile: (id, w, h) =>
              setState(() => _history = _history.resize(id, w: w, h: h)),
          onEditTile: (_) {},
          onRemoveTile: (id) => setState(() => _history = _history.remove(id)),
          canUndo: _history.canUndo,
          canRedo: _history.canRedo,
          onUndo: () => setState(() => _history = _history.undo()),
          onRedo: () => setState(() => _history = _history.redo()),
          onEditModeChanged: (next) => setState(() => _editMode = next),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'renders each tile in its own RepaintBoundary via DashboardChart',
    (t) async {
      await t.pumpWidget(
        _GridHarness(
          initialTiles: [
            _kpiTile('a', x: 0, y: 0, w: 4, h: 2),
            _kpiTile('b', x: 4, y: 0, w: 4, h: 2),
          ],
          tileStates: {'a': _kpiRunState(42), 'b': _kpiRunState(99)},
        ),
      );

      expect(find.byType(DashboardChart), findsNWidgets(2));
      expect(find.byKey(const Key('tile-repaint-a')), findsOneWidget);
      expect(find.byKey(const Key('tile-repaint-b')), findsOneWidget);
      expect(find.text('42'), findsOneWidget);
      expect(find.text('99'), findsOneWidget);
    },
  );

  testWidgets('a refresh of one tile repaints only that tile', (t) async {
    final tiles = [
      for (final (i, id) in ['a', 'b', 'c', 'd'].indexed)
        _kpiTile(id, x: i * 3, y: 0, w: 3, h: 2),
    ];
    Future<void> show(double a) => t.pumpWidget(
      _GridHarness(
        initialTiles: tiles,
        tileStates: {
          'a': _kpiRunState(a),
          for (final id in ['b', 'c', 'd']) id: _kpiRunState(7),
        },
      ),
    );
    List<(RenderRepaintBoundary, int)> paints(String id) => find
        .descendant(
          of: find.byKey(Key('tile-repaint-$id')),
          matching: find.byType(RepaintBoundary),
          matchRoot: true,
        )
        .evaluate()
        .map((e) => e.renderObject! as RenderRepaintBoundary)
        .map(
          (b) => (b, b.debugSymmetricPaintCount + b.debugAsymmetricPaintCount),
        )
        .toList();

    await show(1);
    final before = {
      for (final id in ['a', 'b', 'c', 'd']) id: paints(id),
    };
    await show(2);

    expect(find.text('2'), findsOneWidget);
    expect(paints('a'), isNot(before['a']), reason: 'tile a repainted');
    for (final id in ['b', 'c', 'd']) {
      expect(paints(id), before[id], reason: 'tile $id was not repainted');
    }
  });

  testWidgets(
    'drag to move shows snap preview, snaps, and pushes colliding tile down',
    (t) async {
      t.view.physicalSize = const Size(1200, 800);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);

      await t.pumpWidget(
        _GridHarness(
          initialTiles: [
            _kpiTile('a', x: 0, y: 0, w: 4, h: 2),
            _kpiTile('b', x: 4, y: 0, w: 4, h: 2),
          ],
        ),
      );

      final handle = find.byKey(const Key('tile-drag-handle-a'));
      final start = t.getCenter(handle);
      final gesture = await t.startGesture(start);
      // 4 columns right = 400px (1200 / 12 = 100px per column).
      await gesture.moveBy(const Offset(20, 0));
      await gesture.moveBy(const Offset(380, 0));
      await t.pump();

      expect(find.byKey(const Key('grid-snap-preview')), findsOneWidget);

      await gesture.up();
      await t.pumpAndSettle();

      expect(find.byKey(const Key('grid-snap-preview')), findsNothing);
      final tileARect = t.getRect(find.byKey(const Key('grid-tile-a')));
      final tileBRect = t.getRect(find.byKey(const Key('grid-tile-b')));
      expect(tileARect.left, 400);
      expect(tileARect.top, 40); // Below 40px toolbar.
      expect(tileBRect.left, 400);
      expect(tileBRect.top, 40 + 160); // Pushed down by 2 rows (160px).
    },
  );

  testWidgets(
    'corner drag to resize shows snap preview and pushes colliding tile down',
    (t) async {
      t.view.physicalSize = const Size(1200, 800);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);

      await t.pumpWidget(
        _GridHarness(
          initialTiles: [
            _kpiTile('a', x: 0, y: 0, w: 4, h: 2),
            _kpiTile('b', x: 4, y: 0, w: 4, h: 2),
          ],
        ),
      );

      final handle = find.byKey(const Key('tile-resize-handle-a'));
      final gesture = await t.startGesture(t.getCenter(handle));
      await gesture.moveBy(const Offset(20, 0));
      await gesture.moveBy(const Offset(180, 80)); // +2 cols, +1 row -> 6x3
      await t.pump();

      expect(find.byKey(const Key('grid-snap-preview')), findsOneWidget);

      await gesture.up();
      await t.pumpAndSettle();

      final tileARect = t.getRect(find.byKey(const Key('grid-tile-a')));
      final tileBRect = t.getRect(find.byKey(const Key('grid-tile-b')));
      expect(tileARect.width, 600);
      expect(tileARect.height, 240);
      expect(tileBRect.top, 40 + 240);
    },
  );

  testWidgets('keyboard move and Shift+arrow resize update tile layout', (
    t,
  ) async {
    t.view.physicalSize = const Size(1200, 800);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);

    await t.pumpWidget(
      _GridHarness(initialTiles: [_kpiTile('a', x: 0, y: 0, w: 4, h: 2)]),
    );

    await t.tap(find.byKey(const Key('tile-repaint-a')));
    await t.pump();

    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pump();

    var rect = t.getRect(find.byKey(const Key('grid-tile-a')));
    expect(rect.left, 100);
    expect(rect.top, 40 + 80);

    await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await t.pump();

    rect = t.getRect(find.byKey(const Key('grid-tile-a')));
    expect(rect.width, 500);
    expect(rect.height, 240);
  });

  testWidgets('undo and redo controls revert and reapply layout edits', (
    t,
  ) async {
    t.view.physicalSize = const Size(1200, 800);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);

    await t.pumpWidget(
      _GridHarness(initialTiles: [_kpiTile('a', x: 0, y: 0, w: 4, h: 2)]),
    );

    expect(
      t.widget<IconButton>(find.byKey(const Key('grid-undo-button'))).onPressed,
      isNull,
    );

    await t.tap(find.byKey(const Key('tile-repaint-a')));
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pump();

    expect(t.getRect(find.byKey(const Key('grid-tile-a'))).left, 100);

    await t.tap(find.byKey(const Key('grid-undo-button')));
    await t.pump();
    expect(t.getRect(find.byKey(const Key('grid-tile-a'))).left, 0);

    await t.tap(find.byKey(const Key('grid-redo-button')));
    await t.pump();
    expect(t.getRect(find.byKey(const Key('grid-tile-a'))).left, 100);
  });

  testWidgets('view mode hides edit handles and ignores keyboard edits', (
    t,
  ) async {
    t.view.physicalSize = const Size(1200, 800);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);

    await t.pumpWidget(
      _GridHarness(initialTiles: [_kpiTile('a', x: 0, y: 0, w: 4, h: 2)]),
    );

    expect(find.byKey(const Key('tile-drag-handle-a')), findsOneWidget);
    expect(find.byKey(const Key('tile-resize-handle-a')), findsOneWidget);
    expect(find.byKey(const Key('tile-edit-button-a')), findsOneWidget);
    expect(find.byKey(const Key('tile-remove-button-a')), findsOneWidget);
    expect(find.byKey(const Key('grid-undo-button')), findsOneWidget);

    await t.tap(find.byKey(const Key('grid-edit-mode-toggle')));
    await t.pumpAndSettle();

    expect(find.byKey(const Key('tile-drag-handle-a')), findsNothing);
    expect(find.byKey(const Key('tile-resize-handle-a')), findsNothing);
    expect(find.byKey(const Key('tile-edit-button-a')), findsNothing);
    expect(find.byKey(const Key('tile-remove-button-a')), findsNothing);
    expect(find.byKey(const Key('grid-undo-button')), findsNothing);

    await t.tap(find.byKey(const Key('tile-repaint-a')));
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pump();
    expect(t.getRect(find.byKey(const Key('grid-tile-a'))).left, 0);
  });
}
