import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../workspace/data/workspace_repository.dart';
import '../../../workspace/domain/workspace_models.dart';

@immutable
class SavedQuerySelection {
  const SavedQuerySelection({required this.path, required this.meta});

  final String path;
  final FileMeta meta;
}

class SavedQueryPicker extends ConsumerStatefulWidget {
  const SavedQueryPicker({
    super.key,
    required this.rootId,
    required this.selectedPath,
    required this.onSelected,
    this.enabled = true,
  });

  final String rootId;
  final String selectedPath;
  final ValueChanged<SavedQuerySelection> onSelected;
  final bool enabled;

  @override
  ConsumerState<SavedQueryPicker> createState() => _SavedQueryPickerState();
}

class _SavedQueryPickerState extends ConsumerState<SavedQueryPicker> {
  final _searchController = TextEditingController();
  final Map<String, List<TreeEntry>> _dirs = {};
  final Set<String> _expanded = {};
  String _effectiveRootId = '';
  bool _loading = false;
  bool _crawledAll = false;
  String? _error;
  String _query = '';

  WorkspaceRepository get _repo => ref.read(workspaceRepositoryProvider);

  @override
  void initState() {
    super.initState();
    unawaited(_loadRoot());
  }

  @override
  void didUpdateWidget(SavedQueryPicker old) {
    super.didUpdateWidget(old);
    if (old.rootId != widget.rootId) {
      _dirs.clear();
      _expanded.clear();
      _crawledAll = false;
      unawaited(_loadRoot());
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadRoot() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      var rootId = widget.rootId;
      if (rootId.isEmpty) {
        final roots = await _repo.roots();
        if (!mounted) return;
        if (roots.isEmpty) {
          setState(() {
            _effectiveRootId = '';
            _loading = false;
          });
          return;
        }
        rootId = roots.first.id;
      }
      final entries = await _listSqlTree(rootId, '');
      if (!mounted) return;
      setState(() {
        _effectiveRootId = rootId;
        _dirs[''] = entries;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<List<TreeEntry>> _listSqlTree(String rootId, String path) async {
    final raw = await _repo.listTree(FilePath(rootId, path));
    return [
      for (final e in raw)
        if (e.isDir || _isSqlEntry(e)) e,
    ];
  }

  Future<void> _toggleDir(String dirPath) async {
    if (_expanded.contains(dirPath)) {
      setState(() => _expanded.remove(dirPath));
      return;
    }
    setState(() => _expanded.add(dirPath));
    if (_effectiveRootId.isEmpty || _dirs.containsKey(dirPath)) return;
    try {
      final entries = await _listSqlTree(_effectiveRootId, dirPath);
      if (!mounted) return;
      setState(() => _dirs[dirPath] = entries);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    }
  }

  Future<void> _onSearchChanged(String raw) async {
    setState(() => _query = raw.trim().toLowerCase());
    if (raw.trim().isEmpty || _crawledAll || _effectiveRootId.isEmpty) return;

    final queue = <String>[''];
    final visited = <String>{};
    var count = 0;
    const maxDirs = 200;
    while (queue.isNotEmpty && count < maxDirs) {
      final current = queue.removeAt(0);
      if (!visited.add(current)) continue;
      count++;
      var entries = _dirs[current];
      if (entries == null) {
        try {
          entries = await _listSqlTree(_effectiveRootId, current);
          if (!mounted) return;
          _dirs[current] = entries;
        } catch (_) {
          continue;
        }
      }
      for (final e in entries) {
        if (e.isDir) {
          queue.add(current.isEmpty ? e.name : '$current/${e.name}');
        }
      }
    }
    if (!mounted) return;
    setState(() => _crawledAll = true);
  }

  List<_PickerRow> _visibleRows() {
    if (_query.isNotEmpty) {
      final matches = <_PickerRow>[];
      final seenDirs = <String>{};
      final allPaths = <({String path, TreeEntry entry})>[];
      void collect(String dirPath) {
        for (final e in _dirs[dirPath] ?? const <TreeEntry>[]) {
          final p = dirPath.isEmpty ? e.name : '$dirPath/${e.name}';
          if (e.isDir) {
            if (seenDirs.add(p)) collect(p);
          } else if (_isSqlEntry(e)) {
            allPaths.add((path: p, entry: e));
          }
        }
      }

      collect('');
      for (final item in allPaths) {
        final haystack = '${item.path} ${item.entry.meta.title}'.toLowerCase();
        if (haystack.contains(_query)) {
          matches.add(
            _PickerRow(
              path: item.path,
              depth: 0,
              entry: item.entry,
              expanded: false,
            ),
          );
        }
      }
      return matches;
    }

    final rows = <_PickerRow>[];
    void walk(String dirPath, int depth) {
      for (final e in _dirs[dirPath] ?? const <TreeEntry>[]) {
        final p = dirPath.isEmpty ? e.name : '$dirPath/${e.name}';
        final expanded = e.isDir && _expanded.contains(p);
        rows.add(
          _PickerRow(path: p, depth: depth, entry: e, expanded: expanded),
        );
        if (expanded) walk(p, depth + 1);
      }
    }

    walk('', 0);
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final rows = _visibleRows();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.selectedPath.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              'Selected: ${widget.selectedPath}',
              key: const Key('tile-saved-query-selected'),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: cs.primary, fontWeight: FontWeight.w500),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        TextField(
          key: const Key('tile-saved-query-search'),
          controller: _searchController,
          enabled: widget.enabled,
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.search, size: 18),
            hintText: 'Search .sql queries',
            border: const OutlineInputBorder(),
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.clear, size: 16),
                    onPressed: () {
                      _searchController.clear();
                      unawaited(_onSearchChanged(''));
                    },
                  ),
          ),
          onChanged: (v) => unawaited(_onSearchChanged(v)),
        ),
        const SizedBox(height: 6),
        Container(
          height: 160,
          decoration: BoxDecoration(
            border: Border.all(color: cs.outlineVariant),
            borderRadius: BorderRadius.circular(6),
          ),
          child: _loading
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
              : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(_error!, style: TextStyle(color: cs.error)),
                  ),
                )
              : rows.isEmpty
              ? Center(
                  child: Text(
                    _query.isEmpty
                        ? 'No .sql files found in this workspace.'
                        : 'No matching .sql files.',
                    key: const Key('tile-saved-query-empty'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                )
              : ListView.builder(
                  key: const Key('tile-saved-query-tree'),
                  itemCount: rows.length,
                  itemExtent: 30,
                  itemBuilder: (_, index) {
                    final row = rows[index];
                    final selected =
                        !row.entry.isDir && row.path == widget.selectedPath;
                    final title = row.entry.meta.title;
                    return InkWell(
                      key: Key('tile-query-row-${row.path}'),
                      onTap: !widget.enabled
                          ? null
                          : () {
                              if (row.entry.isDir) {
                                unawaited(_toggleDir(row.path));
                              } else {
                                widget.onSelected(
                                  SavedQuerySelection(
                                    path: row.path,
                                    meta: row.entry.meta,
                                  ),
                                );
                              }
                            },
                      child: Container(
                        color: selected
                            ? cs.primaryContainer.withValues(alpha: 0.45)
                            : null,
                        padding: EdgeInsets.only(
                          left: 8.0 + row.depth * 14,
                          right: 8,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              row.entry.isDir
                                  ? (row.expanded
                                        ? Icons.folder_open
                                        : Icons.folder)
                                  : Icons.code,
                              size: 16,
                              color: row.entry.isDir
                                  ? cs.primary
                                  : cs.onSurfaceVariant,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                _query.isNotEmpty
                                    ? (title.isEmpty
                                          ? row.path
                                          : '$title (${row.path})')
                                    : (title.isEmpty
                                          ? row.entry.name
                                          : '$title — ${row.entry.name}'),
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: selected
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

bool _isSqlEntry(TreeEntry entry) =>
    !entry.isDir &&
    !entry.name.endsWith('.mongo.js') &&
    (entry.kind == FileKind.sql || entry.name.endsWith('.sql'));

class _PickerRow {
  const _PickerRow({
    required this.path,
    required this.depth,
    required this.entry,
    required this.expanded,
  });

  final String path;
  final int depth;
  final TreeEntry entry;
  final bool expanded;
}
