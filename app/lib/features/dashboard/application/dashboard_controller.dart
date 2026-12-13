import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/dashboard_repository.dart';
import '../domain/dashboard_models.dart';

enum DashboardPhase { initial, loading, ready, failed }

@immutable
class DashboardConflict {
  const DashboardConflict({required this.currentHash, required this.message});

  final String currentHash;
  final String message;

  bool get deletedOnDisk => currentHash.isEmpty;

  @override
  bool operator ==(Object other) =>
      other is DashboardConflict &&
      other.currentHash == currentHash &&
      other.message == message;

  @override
  int get hashCode => Object.hash(currentHash, message);
}

sealed class DashboardSaveOutcome {
  const DashboardSaveOutcome();
}

final class DashboardSaveSaved extends DashboardSaveOutcome {
  const DashboardSaveSaved({required this.hash, required this.mtime});

  final String hash;
  final DateTime mtime;
}

final class DashboardSaveConflict extends DashboardSaveOutcome {
  const DashboardSaveConflict(this.conflict);

  final DashboardConflict conflict;
}

final class DashboardSaveFailed extends DashboardSaveOutcome {
  const DashboardSaveFailed(this.failure);

  final DashboardFailure failure;
}

@immutable
class DashboardState {
  const DashboardState({
    this.phase = DashboardPhase.ready,
    this.rootId = '',
    this.path = '',
    this.dashboard = const Dashboard.empty(),
    this.savedDashboard,
    this.savedHash = '',
    this.savedMtime,
    this.readOnly = false,
    this.readOnlyBannerDismissed = false,
    this.saving = false,
    this.loadError,
    this.saveError,
    this.conflict,
    this.dirty = false,
  });

  final DashboardPhase phase;
  final String rootId;
  final String path;
  final Dashboard dashboard;
  final Dashboard? savedDashboard;
  final String savedHash;
  final DateTime? savedMtime;
  final bool readOnly;
  final bool readOnlyBannerDismissed;
  final bool saving;
  final DashboardFailure? loadError;
  final DashboardFailure? saveError;
  final DashboardConflict? conflict;
  final bool dirty;

  bool get isDirty =>
      savedDashboard != null ? dashboard != savedDashboard : dirty;

  bool get showReadOnlyBanner => readOnly && !readOnlyBannerDismissed;
  bool get hasConflict => conflict != null;
  bool get canEdit => phase == DashboardPhase.ready && !readOnly;
  bool get canSave => phase == DashboardPhase.ready && !readOnly && !saving;
  bool get isNew => savedDashboard == null && savedHash.isEmpty;

  DashboardTile? tileById(String tileId) {
    for (final tile in dashboard.tiles) {
      if (tile.id == tileId) return tile;
    }
    return null;
  }

  DashboardState copyWith({
    DashboardPhase? phase,
    String? rootId,
    String? path,
    Dashboard? dashboard,
    Dashboard? savedDashboard,
    bool clearSavedDashboard = false,
    String? savedHash,
    DateTime? savedMtime,
    bool clearSavedMtime = false,
    bool? readOnly,
    bool? readOnlyBannerDismissed,
    bool? saving,
    DashboardFailure? loadError,
    bool clearLoadError = false,
    DashboardFailure? saveError,
    bool clearSaveError = false,
    DashboardConflict? conflict,
    bool clearConflict = false,
    bool? dirty,
  }) => DashboardState(
    phase: phase ?? this.phase,
    rootId: rootId ?? this.rootId,
    path: path ?? this.path,
    dashboard: dashboard ?? this.dashboard,
    savedDashboard: clearSavedDashboard
        ? null
        : (savedDashboard ?? this.savedDashboard),
    savedHash: savedHash ?? this.savedHash,
    savedMtime: clearSavedMtime ? null : (savedMtime ?? this.savedMtime),
    readOnly: readOnly ?? this.readOnly,
    readOnlyBannerDismissed:
        readOnlyBannerDismissed ?? this.readOnlyBannerDismissed,
    saving: saving ?? this.saving,
    loadError: clearLoadError ? null : (loadError ?? this.loadError),
    saveError: clearSaveError ? null : (saveError ?? this.saveError),
    conflict: clearConflict ? null : (conflict ?? this.conflict),
    dirty: dirty ?? this.dirty,
  );
}

final dashboardControllerProvider =
    NotifierProvider.family<DashboardController, DashboardState, String>(
      DashboardController.new,
    );

class DashboardController extends Notifier<DashboardState> {
  DashboardController(this.dashboardId);

  final String dashboardId;
  int _generation = 0;
  int _tileSeq = 0;

  DashboardRepository get _repo => ref.read(dashboardRepositoryProvider);

  @override
  DashboardState build() => const DashboardState();

  void initNew({
    String rootId = '',
    String path = '',
    String title = '',
    String description = '',
    int refreshIntervalSeconds = 0,
  }) {
    _generation++;
    state = DashboardState(
      phase: DashboardPhase.ready,
      rootId: rootId,
      path: path,
      dashboard: Dashboard(
        title: title,
        description: description,
        refreshIntervalSeconds: refreshIntervalSeconds,
      ),
    );
  }

  Future<bool> load(String rootId, String path) async {
    final generation = ++_generation;
    state = state.copyWith(
      phase: DashboardPhase.loading,
      rootId: rootId,
      path: path,
      clearLoadError: true,
      clearSaveError: true,
      clearConflict: true,
    );
    try {
      final loaded = await _repo.loadDashboard(rootId, path);
      if (!ref.mounted || generation != _generation) return false;
      state = DashboardState(
        phase: DashboardPhase.ready,
        rootId: rootId,
        path: path,
        dashboard: loaded.dashboard,
        savedDashboard: loaded.dashboard,
        savedHash: loaded.hash,
        savedMtime: loaded.mtime,
        readOnly: loaded.readOnly,
        dirty: false,
      );
      return true;
    } on DashboardFailure catch (e) {
      if (!ref.mounted || generation != _generation) return false;
      state = state.copyWith(phase: DashboardPhase.failed, loadError: e);
      return false;
    } catch (e) {
      if (!ref.mounted || generation != _generation) return false;
      state = state.copyWith(
        phase: DashboardPhase.failed,
        loadError: DashboardFailure(DashboardErrorKind.unspecified, '$e'),
      );
      return false;
    }
  }

  Future<DashboardSaveOutcome> save({
    String? rootId,
    String? path,
    bool force = false,
  }) async {
    if (state.readOnly) {
      const failure = DashboardFailure(
        DashboardErrorKind.unsupportedVersion,
        'This dashboard opened read-only because its format version is newer than core supports.',
      );
      state = state.copyWith(saveError: failure);
      return const DashboardSaveFailed(failure);
    }
    if (state.saving) {
      const failure = DashboardFailure(
        DashboardErrorKind.invalid,
        'A save is already in progress.',
      );
      return const DashboardSaveFailed(failure);
    }
    final targetRoot = rootId ?? state.rootId;
    final targetPath = path ?? state.path;
    if (targetRoot.isEmpty || targetPath.isEmpty) {
      const failure = DashboardFailure(
        DashboardErrorKind.invalid,
        'Choose a workspace path to save this dashboard.',
      );
      state = state.copyWith(saveError: failure);
      return const DashboardSaveFailed(failure);
    }

    final sameFile = targetRoot == state.rootId && targetPath == state.path;
    final expectedHash = sameFile ? state.savedHash : '';
    final snapshot = state.dashboard;

    state = state.copyWith(
      saving: true,
      clearSaveError: true,
      clearConflict: true,
    );
    try {
      final saved = await _repo.saveDashboard(
        rootId: targetRoot,
        path: targetPath,
        dashboard: snapshot,
        expectedHash: expectedHash,
        force: force,
      );
      if (!ref.mounted) {
        return DashboardSaveSaved(hash: saved.hash, mtime: saved.mtime);
      }
      state = state.copyWith(
        saving: false,
        rootId: targetRoot,
        path: targetPath,
        savedDashboard: snapshot,
        savedHash: saved.hash,
        savedMtime: saved.mtime,
        dirty: state.dashboard != snapshot,
        clearSaveError: true,
        clearConflict: true,
      );
      return DashboardSaveSaved(hash: saved.hash, mtime: saved.mtime);
    } on DashboardFailure catch (e) {
      if (!ref.mounted) return DashboardSaveFailed(e);
      if (e.isConflict) {
        final conflict = DashboardConflict(
          currentHash: e.currentHash,
          message: e.message,
        );
        state = state.copyWith(
          saving: false,
          rootId: targetRoot,
          path: targetPath,
          conflict: conflict,
          clearSaveError: true,
        );
        return DashboardSaveConflict(conflict);
      }
      state = state.copyWith(saving: false, saveError: e);
      return DashboardSaveFailed(e);
    } catch (e) {
      final failure = DashboardFailure(DashboardErrorKind.unspecified, '$e');
      if (ref.mounted) {
        state = state.copyWith(saving: false, saveError: failure);
      }
      return DashboardSaveFailed(failure);
    }
  }

  Future<bool> reload() async {
    if (state.rootId.isEmpty || state.path.isEmpty) return false;
    return load(state.rootId, state.path);
  }

  Future<DashboardSaveOutcome> keepMine() async {
    final conflict = state.conflict;
    if (conflict == null) {
      const failure = DashboardFailure(
        DashboardErrorKind.invalid,
        'There is no conflict to resolve.',
      );
      return const DashboardSaveFailed(failure);
    }
    state = state.copyWith(
      savedHash: conflict.currentHash,
      clearConflict: true,
    );
    return save(force: true);
  }

  void dismissReadOnlyBanner() {
    if (!state.readOnly || state.readOnlyBannerDismissed) return;
    state = state.copyWith(readOnlyBannerDismissed: true);
  }

  void setTitle(String title) {
    if (!state.canEdit || state.dashboard.title == title) return;
    state = state.copyWith(
      dashboard: state.dashboard.copyWith(title: title),
      dirty: true,
      clearSaveError: true,
    );
  }

  void setDescription(String description) {
    if (!state.canEdit || state.dashboard.description == description) return;
    state = state.copyWith(
      dashboard: state.dashboard.copyWith(description: description),
      dirty: true,
      clearSaveError: true,
    );
  }

  void setRefreshInterval(int seconds) {
    if (!state.canEdit || state.dashboard.refreshIntervalSeconds == seconds) {
      return;
    }
    state = state.copyWith(
      dashboard: state.dashboard.copyWith(refreshIntervalSeconds: seconds),
      dirty: true,
      clearSaveError: true,
    );
  }

  DashboardTile? addTile(DashboardTile tile) {
    if (!state.canEdit) return null;
    if (state.dashboard.tiles.length >= DashboardLimits.maxTiles) {
      state = state.copyWith(
        saveError: const DashboardFailure(
          DashboardErrorKind.invalid,
          'A dashboard can have at most ${DashboardLimits.maxTiles} tiles.',
        ),
      );
      return null;
    }
    final existingIds = {for (final t in state.dashboard.tiles) t.id};
    final id = tile.id.trim().isEmpty ? _nextTileId(existingIds) : tile.id;
    if (existingIds.contains(id)) {
      state = state.copyWith(
        saveError: DashboardFailure(
          DashboardErrorKind.invalid,
          'Tile id "$id" already exists.',
        ),
      );
      return null;
    }
    final added = tile.copyWith(id: id);
    state = state.copyWith(
      dashboard: state.dashboard.copyWith(
        tiles: [...state.dashboard.tiles, added],
      ),
      dirty: true,
      clearSaveError: true,
    );
    return added;
  }

  bool updateTile(DashboardTile tile) {
    if (!state.canEdit) return false;
    final tiles = state.dashboard.tiles;
    final index = tiles.indexWhere((t) => t.id == tile.id);
    if (index < 0) return false;
    final updated = [...tiles]..[index] = tile;
    state = state.copyWith(
      dashboard: state.dashboard.copyWith(tiles: updated),
      dirty: true,
      clearSaveError: true,
    );
    return true;
  }

  DashboardTile? upsertTile(DashboardTile tile) {
    if (!state.canEdit) return null;
    if (tile.id.isNotEmpty && state.tileById(tile.id) != null) {
      return updateTile(tile) ? tile : null;
    }
    return addTile(tile);
  }

  bool removeTile(String tileId) {
    if (!state.canEdit) return false;
    final tiles = state.dashboard.tiles;
    final next = [
      for (final t in tiles)
        if (t.id != tileId) t,
    ];
    if (next.length == tiles.length) return false;
    state = state.copyWith(
      dashboard: state.dashboard.copyWith(tiles: next),
      dirty: true,
      clearSaveError: true,
    );
    return true;
  }

  void setTiles(List<DashboardTile> tiles) {
    if (!state.canEdit || listEquals(tiles, state.dashboard.tiles)) return;
    state = state.copyWith(
      dashboard: state.dashboard.copyWith(tiles: tiles),
      dirty: true,
      clearSaveError: true,
    );
  }

  TileLayout nextTileLayout({
    int w = DashboardLimits.defaultTileWidth,
    int h = DashboardLimits.defaultTileHeight,
  }) {
    final width = w.clamp(
      DashboardLimits.minTileWidth,
      DashboardLimits.gridColumns,
    );
    final height = h < DashboardLimits.minTileHeight
        ? DashboardLimits.minTileHeight
        : h;
    var maxBottom = 0;
    for (final t in state.dashboard.tiles) {
      if (t.layout.bottom > maxBottom) maxBottom = t.layout.bottom;
    }
    return TileLayout(x: 0, y: maxBottom, w: width, h: height);
  }

  Future<bool> createFromStarter({
    required String starterId,
    required String connectionId,
    required String rootId,
    String folder = '',
  }) async {
    state = state.copyWith(
      phase: DashboardPhase.loading,
      clearLoadError: true,
      clearSaveError: true,
      clearConflict: true,
    );
    try {
      final created = await _repo.createFromStarter(
        starterId: starterId,
        connectionId: connectionId,
        rootId: rootId,
        folder: folder,
      );
      if (!ref.mounted) return false;
      return await load(rootId, created.dashboardPath);
    } on DashboardFailure catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(phase: DashboardPhase.failed, loadError: e);
      return false;
    } catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(
        phase: DashboardPhase.failed,
        loadError: DashboardFailure(DashboardErrorKind.unspecified, '$e'),
      );
      return false;
    }
  }

  String _nextTileId(Set<String> existing) {
    while (true) {
      final candidate = 'tile-${++_tileSeq}';
      if (!existing.contains(candidate)) return candidate;
    }
  }
}
