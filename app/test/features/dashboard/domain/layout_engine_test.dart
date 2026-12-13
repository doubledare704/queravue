import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/dashboard/domain/dashboard_models.dart';
import 'package:queravue/features/dashboard/domain/layout_engine.dart';

DashboardTile _tile(String id, int x, int y, int w, int h) => DashboardTile(
  id: id,
  title: id,
  layout: TileLayout(x: x, y: y, w: w, h: h),
);

void main() {
  group('LayoutEngine.clamp', () {
    final cases = [
      (
        name: 'in-bounds unchanged',
        input: const TileLayout(x: 2, y: 1, w: 4, h: 3),
        expected: const TileLayout(x: 2, y: 1, w: 4, h: 3),
      ),
      (
        name: 'negative origin clamped to zero',
        input: const TileLayout(x: -3, y: -2, w: 4, h: 3),
        expected: const TileLayout(x: 0, y: 0, w: 4, h: 3),
      ),
      (
        name: 'undersized tile clamped to 2x2',
        input: const TileLayout(x: 1, y: 1, w: 0, h: 1),
        expected: const TileLayout(x: 1, y: 1, w: 2, h: 2),
      ),
      (
        name: 'oversized width clamped to 12 and x shifted to 0',
        input: const TileLayout(x: 5, y: 0, w: 20, h: 4),
        expected: const TileLayout(x: 0, y: 0, w: 12, h: 4),
      ),
      (
        name: 'right overflow shifts x left',
        input: const TileLayout(x: 10, y: 2, w: 4, h: 3),
        expected: const TileLayout(x: 8, y: 2, w: 4, h: 3),
      ),
    ];

    for (final c in cases) {
      test(c.name, () {
        expect(LayoutEngine.clamp(c.input), c.expected);
      });
    }
  });

  group('LayoutEngine snapping', () {
    const colWidth = 100.0;

    test('snapMove rounds to nearest cell and clamps to bounds', () {
      const origin = TileLayout(x: 2, y: 1, w: 4, h: 3);
      expect(
        LayoutEngine.snapMove(
          origin: origin,
          pixelDelta: const Offset(149, 79),
          columnWidth: colWidth,
        ),
        const TileLayout(x: 3, y: 2, w: 4, h: 3),
      );
      expect(
        LayoutEngine.snapMove(
          origin: origin,
          pixelDelta: const Offset(-500, -500),
          columnWidth: colWidth,
        ),
        const TileLayout(x: 0, y: 0, w: 4, h: 3),
      );
      expect(
        LayoutEngine.snapMove(
          origin: origin,
          pixelDelta: const Offset(2000, 0),
          columnWidth: colWidth,
        ),
        const TileLayout(x: 8, y: 1, w: 4, h: 3),
      );
    });

    test('snapResize rounds size and enforces min 2x2 and max width 12-x', () {
      const origin = TileLayout(x: 8, y: 0, w: 3, h: 3);
      expect(
        LayoutEngine.snapResize(
          origin: origin,
          pixelDelta: const Offset(400, 160),
          columnWidth: colWidth,
        ),
        const TileLayout(x: 8, y: 0, w: 4, h: 5),
      );
      expect(
        LayoutEngine.snapResize(
          origin: origin,
          pixelDelta: const Offset(-500, -500),
          columnWidth: colWidth,
        ),
        const TileLayout(x: 8, y: 0, w: 2, h: 2),
      );
    });
  });

  group('LayoutEngine collision resolution', () {
    test('moveTile pushes colliding tiles down in cascade', () {
      final tiles = [
        _tile('a', 0, 0, 4, 2),
        _tile('b', 4, 0, 4, 2),
        _tile('c', 4, 2, 4, 2),
      ];

      final moved = LayoutEngine.moveTile(tiles, 'a', x: 4, y: 0);
      expect(LayoutEngine.isValid(moved), isTrue);
      expect(moved[0].layout, const TileLayout(x: 4, y: 0, w: 4, h: 2));
      expect(moved[1].layout, const TileLayout(x: 4, y: 2, w: 4, h: 2));
      expect(moved[2].layout, const TileLayout(x: 4, y: 4, w: 4, h: 2));
    });

    test('resizeTile pushes colliding neighbor down without moving anchor', () {
      final tiles = [_tile('a', 0, 0, 4, 2), _tile('b', 4, 0, 4, 2)];

      final resized = LayoutEngine.resizeTile(tiles, 'a', w: 6, h: 3);
      expect(LayoutEngine.isValid(resized), isTrue);
      expect(resized[0].layout, const TileLayout(x: 0, y: 0, w: 6, h: 3));
      expect(resized[1].layout, const TileLayout(x: 4, y: 3, w: 4, h: 2));
    });

    test('addTile resolves collisions and clamps out-of-bounds layout', () {
      final tiles = [_tile('a', 0, 0, 4, 2)];
      final added = LayoutEngine.addTile(tiles, _tile('b', 2, 0, 12, 1));
      expect(LayoutEngine.isValid(added), isTrue);
      expect(added.firstWhere((t) => t.id == 'b').layout.x, 0);
      expect(added.firstWhere((t) => t.id == 'b').layout.w, 12);
      expect(added.firstWhere((t) => t.id == 'b').layout.h, 2);
      expect(added.firstWhere((t) => t.id == 'a').layout.y, 2);
    });

    test('removeTile drops only the target tile', () {
      final tiles = [_tile('a', 0, 0, 4, 2), _tile('b', 4, 0, 4, 2)];
      final removed = LayoutEngine.removeTile(tiles, 'a');
      expect(removed.map((t) => t.id), ['b']);
      expect(LayoutEngine.removeTile(tiles, 'missing'), same(tiles));
    });

    test('nextAvailableLayout finds first gap before appending to bottom', () {
      final tiles = [_tile('a', 0, 0, 4, 2), _tile('b', 8, 0, 4, 2)];
      expect(
        LayoutEngine.nextAvailableLayout(tiles, w: 4, h: 2),
        const TileLayout(x: 4, y: 0, w: 4, h: 2),
      );
      expect(
        LayoutEngine.nextAvailableLayout(tiles, w: 6, h: 2),
        const TileLayout(x: 0, y: 2, w: 6, h: 2),
      );
    });
  });

  group('LayoutHistory', () {
    test('tracks undo and redo across add, move, resize, remove', () {
      var history = LayoutHistory.initial([_tile('a', 0, 0, 4, 2)]);
      expect(history.canUndo, isFalse);
      expect(history.canRedo, isFalse);

      history = history.add(_tile('b', 4, 0, 4, 2));
      history = history.move('a', x: 4, y: 0);
      history = history.resize('a', w: 6, h: 3);
      history = history.remove('b');

      expect(history.current.map((t) => t.id), ['a']);
      expect(
        history.current.single.layout,
        const TileLayout(x: 4, y: 0, w: 6, h: 3),
      );
      expect(history.canUndo, isTrue);

      history = history.undo();
      expect(history.current.length, 2);
      expect(history.canRedo, isTrue);

      history = history.undo();
      expect(
        history.current[0].layout,
        const TileLayout(x: 4, y: 0, w: 4, h: 2),
      );

      history = history.redo();
      expect(
        history.current[0].layout,
        const TileLayout(x: 4, y: 0, w: 6, h: 3),
      );

      // New edit clears redo stack.
      history = history.move('a', x: 0, y: 0);
      expect(history.canRedo, isFalse);
    });

    test('caps history depth at maxEntries', () {
      var history = LayoutHistory.initial([
        _tile('a', 0, 0, 4, 2),
      ], maxEntries: 3);
      for (var i = 1; i <= 5; i++) {
        history = history.move('a', x: i, y: 0);
      }
      expect(history.undoStack.length, 3);
      expect(history.current.single.layout.x, 5);
      history = history.undo().undo().undo();
      expect(history.canUndo, isFalse);
      expect(history.current.single.layout.x, 2);
    });
  });

  test('property: random move/resize/add/remove/undo/redo stays valid', () {
    final rng = math.Random(20261213);
    var history = LayoutHistory.initial([
      _tile('t0', 0, 0, 4, 3),
      _tile('t1', 4, 0, 4, 3),
    ]);
    var nextId = 2;

    for (var step = 0; step < 600; step++) {
      final op = rng.nextInt(6);
      final tiles = history.current;

      switch (op) {
        case 0: // add
          if (tiles.length < DashboardLimits.maxTiles) {
            final id = 't${nextId++}';
            final x = rng.nextInt(20) - 4;
            final y = rng.nextInt(20) - 4;
            final w = rng.nextInt(16);
            final h = rng.nextInt(8);
            history = history.add(_tile(id, x, y, w, h));
          }
        case 1: // move
          if (tiles.isNotEmpty) {
            final target = tiles[rng.nextInt(tiles.length)];
            history = history.move(
              target.id,
              x: rng.nextInt(20) - 4,
              y: rng.nextInt(20) - 4,
            );
          }
        case 2: // resize
          if (tiles.isNotEmpty) {
            final target = tiles[rng.nextInt(tiles.length)];
            history = history.resize(
              target.id,
              w: rng.nextInt(16),
              h: rng.nextInt(8),
            );
          }
        case 3: // remove
          if (tiles.isNotEmpty) {
            final target = tiles[rng.nextInt(tiles.length)];
            history = history.remove(target.id);
          }
        case 4: // undo
          history = history.undo();
        case 5: // redo
          history = history.redo();
      }

      expect(
        LayoutEngine.isValid(history.current),
        isTrue,
        reason: 'Invariant violated at step $step (op=$op)',
      );
    }
  });
}
