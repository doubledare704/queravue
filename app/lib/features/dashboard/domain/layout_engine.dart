import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';

import 'dashboard_models.dart';

abstract final class LayoutEngine {
  static const int columns = DashboardLimits.gridColumns;
  static const double rowHeight = 80.0;
  static const int minWidth = DashboardLimits.minTileWidth;
  static const int minHeight = DashboardLimits.minTileHeight;

  static TileLayout clamp(TileLayout layout) {
    final w = layout.w.clamp(minWidth, columns);
    final h = math.max(minHeight, layout.h);
    final x = layout.x.clamp(0, columns - w);
    final y = math.max(0, layout.y);
    return TileLayout(x: x, y: y, w: w, h: h);
  }

  static bool isInBounds(TileLayout layout) =>
      layout.x >= 0 &&
      layout.y >= 0 &&
      layout.w >= minWidth &&
      layout.h >= minHeight &&
      layout.right <= columns;

  static bool overlaps(TileLayout a, TileLayout b) =>
      a.x < b.right && a.right > b.x && a.y < b.bottom && a.bottom > b.y;

  static bool isValid(List<DashboardTile> tiles) {
    for (var i = 0; i < tiles.length; i++) {
      final a = tiles[i].layout;
      if (!isInBounds(a)) return false;
      for (var j = i + 1; j < tiles.length; j++) {
        if (overlaps(a, tiles[j].layout)) return false;
      }
    }
    return true;
  }

  static int totalRows(List<DashboardTile> tiles) {
    var maxBottom = 0;
    for (final tile in tiles) {
      if (tile.layout.bottom > maxBottom) {
        maxBottom = tile.layout.bottom;
      }
    }
    return maxBottom;
  }

  static TileLayout snapMove({
    required TileLayout origin,
    required Offset pixelDelta,
    required double columnWidth,
    double cellHeight = rowHeight,
  }) {
    final dx = columnWidth > 0 ? (pixelDelta.dx / columnWidth).round() : 0;
    final dy = cellHeight > 0 ? (pixelDelta.dy / cellHeight).round() : 0;
    return clamp(origin.copyWith(x: origin.x + dx, y: origin.y + dy));
  }

  static TileLayout snapResize({
    required TileLayout origin,
    required Offset pixelDelta,
    required double columnWidth,
    double cellHeight = rowHeight,
  }) {
    final clampedOrigin = clamp(origin);
    final dw = columnWidth > 0 ? (pixelDelta.dx / columnWidth).round() : 0;
    final dh = cellHeight > 0 ? (pixelDelta.dy / cellHeight).round() : 0;
    return _clampSizeAtOrigin(
      clampedOrigin,
      w: clampedOrigin.w + dw,
      h: clampedOrigin.h + dh,
    );
  }

  static List<DashboardTile> normalize(List<DashboardTile> tiles) =>
      _resolve(tiles);

  static List<DashboardTile> addTile(
    List<DashboardTile> tiles,
    DashboardTile tile,
  ) {
    final clamped = tile.copyWith(layout: clamp(tile.layout));
    return _resolve([...tiles, clamped], anchorId: clamped.id);
  }

  static List<DashboardTile> moveTile(
    List<DashboardTile> tiles,
    String tileId, {
    required int x,
    required int y,
  }) {
    final index = tiles.indexWhere((t) => t.id == tileId);
    if (index < 0) return tiles;
    final target = tiles[index];
    final nextLayout = clamp(target.layout.copyWith(x: x, y: y));
    if (nextLayout == target.layout && isValid(tiles)) return tiles;
    final updated = [...tiles]..[index] = target.copyWith(layout: nextLayout);
    return _resolve(updated, anchorId: tileId);
  }

  static List<DashboardTile> resizeTile(
    List<DashboardTile> tiles,
    String tileId, {
    required int w,
    required int h,
  }) {
    final index = tiles.indexWhere((t) => t.id == tileId);
    if (index < 0) return tiles;
    final target = tiles[index];
    final nextLayout = _clampSizeAtOrigin(clamp(target.layout), w: w, h: h);
    if (nextLayout == target.layout && isValid(tiles)) return tiles;
    final updated = [...tiles]..[index] = target.copyWith(layout: nextLayout);
    return _resolve(updated, anchorId: tileId);
  }

  static List<DashboardTile> removeTile(
    List<DashboardTile> tiles,
    String tileId,
  ) {
    final next = [
      for (final tile in tiles)
        if (tile.id != tileId) tile,
    ];
    if (next.length == tiles.length) return tiles;
    return List<DashboardTile>.unmodifiable(next);
  }

  static TileLayout nextAvailableLayout(
    List<DashboardTile> tiles, {
    int w = DashboardLimits.defaultTileWidth,
    int h = DashboardLimits.defaultTileHeight,
  }) {
    final width = w.clamp(minWidth, columns);
    final height = math.max(minHeight, h);
    final maxY = totalRows(tiles);
    for (var y = 0; y <= maxY; y++) {
      for (var x = 0; x <= columns - width; x++) {
        final candidate = TileLayout(x: x, y: y, w: width, h: height);
        final hitsExisting = tiles.any((t) => overlaps(candidate, t.layout));
        if (!hitsExisting) return candidate;
      }
    }
    return TileLayout(x: 0, y: maxY, w: width, h: height);
  }

  static TileLayout _clampSizeAtOrigin(
    TileLayout origin, {
    required int w,
    required int h,
  }) {
    final clampedW = w.clamp(minWidth, columns - origin.x);
    final clampedH = math.max(minHeight, h);
    return TileLayout(x: origin.x, y: origin.y, w: clampedW, h: clampedH);
  }

  static List<DashboardTile> _resolve(
    List<DashboardTile> tiles, {
    String? anchorId,
  }) {
    if (tiles.isEmpty) return const [];

    final indexed = [
      for (var i = 0; i < tiles.length; i++)
        (index: i, tile: tiles[i].copyWith(layout: clamp(tiles[i].layout))),
    ];

    final placed = <({int index, DashboardTile tile})>[];
    final rest = <({int index, DashboardTile tile})>[];
    for (final entry in indexed) {
      if (anchorId != null && entry.tile.id == anchorId) {
        placed.add(entry);
      } else {
        rest.add(entry);
      }
    }

    rest.sort((a, b) {
      final byY = a.tile.layout.y.compareTo(b.tile.layout.y);
      if (byY != 0) return byY;
      final byX = a.tile.layout.x.compareTo(b.tile.layout.x);
      if (byX != 0) return byX;
      return a.index.compareTo(b.index);
    });

    for (var entry in rest) {
      // Pushing down to max overlapping bottom strictly increases y, guaranteeing termination.
      while (true) {
        var maxBottom = -1;
        for (final other in placed) {
          if (overlaps(entry.tile.layout, other.tile.layout) &&
              other.tile.layout.bottom > maxBottom) {
            maxBottom = other.tile.layout.bottom;
          }
        }
        if (maxBottom < 0) break;
        entry = (
          index: entry.index,
          tile: entry.tile.copyWith(
            layout: entry.tile.layout.copyWith(y: maxBottom),
          ),
        );
      }
      placed.add(entry);
    }

    placed.sort((a, b) => a.index.compareTo(b.index));
    return List<DashboardTile>.unmodifiable([
      for (final entry in placed) entry.tile,
    ]);
  }
}

@immutable
class LayoutHistory {
  LayoutHistory({
    List<DashboardTile> current = const [],
    List<List<DashboardTile>> undoStack = const [],
    List<List<DashboardTile>> redoStack = const [],
    this.maxEntries = 100,
  }) : current = List<DashboardTile>.unmodifiable(current),
       undoStack = List<List<DashboardTile>>.unmodifiable(undoStack),
       redoStack = List<List<DashboardTile>>.unmodifiable(redoStack);

  factory LayoutHistory.initial(
    List<DashboardTile> tiles, {
    int maxEntries = 100,
  }) => LayoutHistory(
    current: LayoutEngine.normalize(tiles),
    maxEntries: maxEntries,
  );

  final List<DashboardTile> current;
  final List<List<DashboardTile>> undoStack;
  final List<List<DashboardTile>> redoStack;
  final int maxEntries;

  bool get canUndo => undoStack.isNotEmpty;
  bool get canRedo => redoStack.isNotEmpty;

  LayoutHistory apply(List<DashboardTile> next) {
    final normalized = LayoutEngine.isValid(next)
        ? List<DashboardTile>.unmodifiable(next)
        : LayoutEngine.normalize(next);
    if (listEquals(normalized, current)) return this;
    final nextUndo = [...undoStack, current];
    if (nextUndo.length > maxEntries) {
      nextUndo.removeRange(0, nextUndo.length - maxEntries);
    }
    return LayoutHistory(
      current: normalized,
      undoStack: nextUndo,
      maxEntries: maxEntries,
    );
  }

  LayoutHistory add(DashboardTile tile) =>
      apply(LayoutEngine.addTile(current, tile));

  LayoutHistory move(String tileId, {required int x, required int y}) =>
      apply(LayoutEngine.moveTile(current, tileId, x: x, y: y));

  LayoutHistory resize(String tileId, {required int w, required int h}) =>
      apply(LayoutEngine.resizeTile(current, tileId, w: w, h: h));

  LayoutHistory remove(String tileId) =>
      apply(LayoutEngine.removeTile(current, tileId));

  LayoutHistory undo() {
    if (!canUndo) return this;
    final previous = undoStack.last;
    return LayoutHistory(
      current: previous,
      undoStack: undoStack.sublist(0, undoStack.length - 1),
      redoStack: [...redoStack, current],
      maxEntries: maxEntries,
    );
  }

  LayoutHistory redo() {
    if (!canRedo) return this;
    final next = redoStack.last;
    return LayoutHistory(
      current: next,
      undoStack: [...undoStack, current],
      redoStack: redoStack.sublist(0, redoStack.length - 1),
      maxEntries: maxEntries,
    );
  }

  LayoutHistory sync(List<DashboardTile> tiles, {bool clearHistory = false}) {
    final normalized = LayoutEngine.normalize(tiles);
    if (clearHistory) {
      return LayoutHistory(current: normalized, maxEntries: maxEntries);
    }
    if (listEquals(normalized, current)) return this;
    return LayoutHistory(
      current: normalized,
      undoStack: undoStack,
      redoStack: redoStack,
      maxEntries: maxEntries,
    );
  }
}
