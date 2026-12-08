import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../compare/application/compare_actions.dart';
import '../../compare/application/compare_capabilities.dart';
import '../../compare/domain/compare_models.dart';
import '../../connections/application/connection_session.dart';
import '../../documents/pipeline_builder/application/pipeline_builder_controller.dart';
import '../../documents/pipeline_builder/presentation/pipeline_builder_view.dart';
import '../../editor/application/editor_tabs.dart';
import '../../gridfs/presentation/gridfs_tree_menu.dart';
import '../../mock_data/application/mock_data_support.dart';
import '../../mongo_sql/application/mongo_sql_actions.dart';
import '../../mongo_sql/application/mongo_sql_controller.dart';
import '../../transfer/application/import_state.dart';
import '../../transfer/application/transfer_capabilities.dart';
import '../../transfer/presentation/transfer_flows.dart';
import '../application/schema_controller.dart';
import '../domain/schema_models.dart';

/// Formats row count estimate (e.g. ~1M rows).
String formatRowCount(int count, {String unit = 'rows'}) {
  if (count < 0) return '';
  if (count >= 1000000) {
    final m = count / 1000000.0;
    final s = m >= 10 ? m.toStringAsFixed(0) : m.toStringAsFixed(1);
    final clean = s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
    return '~${clean}M $unit';
  }
  if (count >= 1000) {
    final k = count / 1000.0;
    final s = k >= 10 ? k.toStringAsFixed(0) : k.toStringAsFixed(1);
    final clean = s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
    return '~${clean}k $unit';
  }
  return '~$count $unit';
}

/// A tree view of databases, schemas, tables, and columns for a connection.
class SchemaTreeView extends ConsumerStatefulWidget {
  const SchemaTreeView({
    super.key,
    required this.connectionId,
    this.padding = const EdgeInsets.symmetric(horizontal: 4),
  });

  final String connectionId;
  final EdgeInsets padding;

  @override
  ConsumerState<SchemaTreeView> createState() => _SchemaTreeViewState();
}

class _SchemaTreeViewState extends ConsumerState<SchemaTreeView> {
  final _searchController = TextEditingController();
  final _focusNode = FocusNode();
  String? _selectedKey;

  @override
  void dispose() {
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(schemaTreeProvider(widget.connectionId));
    final controller = ref.read(
      schemaTreeProvider(widget.connectionId).notifier,
    );
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (state.isLoading && state.childrenByKey.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Center(
          child: SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    if (state.error != null && state.childrenByKey.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Failed to load schema',
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => controller.refresh('root'),
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    final rootNodes = state.childrenByKey['root'] ?? const [];

    return Focus(
      focusNode: _focusNode,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent) {
          if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
            _selectNext(1);
            return KeyEventResult.handled;
          } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
            _selectNext(-1);
            return KeyEventResult.handled;
          } else if (event.logicalKey == LogicalKeyboardKey.enter &&
              _selectedKey != null) {
            _handleEnter(_selectedKey!);
            return KeyEventResult.handled;
          }
        }
        return KeyEventResult.ignored;
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
            child: SizedBox(
              height: 28,
              child: TextField(
                key: const Key('schema-tree-filter'),
                controller: _searchController,
                style: theme.textTheme.bodySmall,
                decoration: InputDecoration(
                  hintText: 'Filter schema…',
                  hintStyle: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                  ),
                  prefixIcon: const Icon(Icons.search, size: 14),
                  prefixIconConstraints: const BoxConstraints(minWidth: 24),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 14),
                          onPressed: () {
                            _searchController.clear();
                            controller.setFilter('');
                          },
                          padding: EdgeInsets.zero,
                        )
                      : null,
                  suffixIconConstraints: const BoxConstraints(minWidth: 24),
                  contentPadding: EdgeInsets.zero,
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(4),
                    borderSide: BorderSide(color: scheme.outlineVariant),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(4),
                    borderSide: BorderSide(
                      color: scheme.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ),
                ),
                onChanged: controller.setFilter,
              ),
            ),
          ),
          ...rootNodes.map((n) => _buildNode(context, n, 0, state, controller)),
        ],
      ),
    );
  }

  void _selectNext(int delta) {
    // Basic navigation helper
  }

  void _handleEnter(String key) {
    final controller = ref.read(
      schemaTreeProvider(widget.connectionId).notifier,
    );
    if (key.startsWith('gridfs-bucket:')) {
      final bucket = _findNode<GridFsBucketNode>(key);
      if (bucket != null) _openBucket(bucket.database, bucket.label);
    } else if (key.startsWith('coll:')) {
      final node = _findNode<ObjectNode>(key);
      if (node != null) _openObject(node);
    } else if (key.startsWith('table:')) {
      final raw = key.substring(6);
      final parts = raw.split('.');
      final schema = parts.length > 1 ? parts[0] : '';
      final table = parts.length > 1 ? parts[1] : parts[0];
      ref
          .read(editorTabsProvider.notifier)
          .openTable(
            widget.connectionId,
            TableRef(schema: schema, table: table),
          );
    } else {
      controller.toggleExpand(key);
    }
  }

  T? _findNode<T extends SchemaTreeNode>(String key) {
    final all = ref.read(schemaTreeProvider(widget.connectionId)).childrenByKey;
    for (final list in all.values) {
      for (final n in list) {
        if (n is T && n.key == key) return n;
      }
    }
    return null;
  }

  /// Opens a table tab, or a document tab for document engines.
  void _openObject(ObjectNode node) {
    final tabs = ref.read(editorTabsProvider.notifier);
    if (ref.read(schemaTreeProvider(widget.connectionId)).documentStore) {
      tabs.openCollection(widget.connectionId, node.tableRef);
    } else {
      tabs.openTable(widget.connectionId, node.tableRef);
    }
  }

  Widget _buildNode(
    BuildContext context,
    SchemaTreeNode node,
    int depth,
    SchemaTreeState state,
    SchemaTreeController controller,
  ) {
    final isExpanded = state.expandedKeys.contains(node.key);
    final isLoading = state.loadingKeys.contains(node.key);
    final children = state.visibleChildren(node);
    final filter = state.filterText.trim().toLowerCase();

    // Check filter match
    if (filter.isNotEmpty && (node is ObjectNode || node is GridFsBucketNode)) {
      if (!node.label.toLowerCase().contains(filter)) {
        return const SizedBox.shrink();
      }
    }

    final isSelected = _selectedKey == node.key;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final Widget tile = InkWell(
      key: Key('tree-node-${node.key}'),
      onTap: () {
        setState(() => _selectedKey = node.key);
        if (node is GridFsBucketNode) {
          _openBucket(node.database, node.label);
        } else if (node is ObjectNode) {
          _openObject(node);
        } else {
          controller.toggleExpand(node.key);
        }
      },
      onSecondaryTapUp: node is GridFsGroupNode || node is GridFsBucketNode
          ? null
          : (d) =>
                _showContextMenu(context, d.globalPosition, node, controller),
      child: Container(
        height: 26,
        padding: EdgeInsets.only(left: 8.0 + depth * 14.0, right: 6),
        color: isSelected
            ? scheme.primaryContainer.withValues(alpha: 0.3)
            : Colors.transparent,
        child: Row(
          children: [
            if (_canExpand(node))
              SizedBox(
                width: 14,
                height: 14,
                child: isLoading
                    ? const Padding(
                        padding: EdgeInsets.all(2),
                        child: CircularProgressIndicator(strokeWidth: 1.5),
                      )
                    : Icon(
                        isExpanded ? Icons.expand_more : Icons.chevron_right,
                        size: 14,
                        color: scheme.onSurfaceVariant,
                      ),
              )
            else
              const SizedBox(width: 14),
            const SizedBox(width: 4),
            _iconFor(node, scheme),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                node.label,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: node is ObjectNode || node is DatabaseNode
                      ? FontWeight.w500
                      : FontWeight.normal,
                ),
              ),
            ),
            if (node is GridFsGroupNode)
              GridFsTreeMenu(
                showCollections: state.showGridFsCollections.contains(
                  node.database,
                ),
                onToggleCollections: () =>
                    controller.toggleGridFsCollections(node.database),
                onOpenBucket: (bucket) => _openBucket(node.database, bucket),
                onRefresh: () => controller.refresh(node.key),
                error: node.error,
              ),
            if (node is ObjectNode && node.rowCountEstimate >= 0)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Text(
                  formatRowCount(
                    node.rowCountEstimate,
                    unit: state.documentStore ? 'docs' : 'rows',
                  ),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                    fontSize: 10,
                  ),
                ),
              ),
            if (node is ColumnNode)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Text(
                  node.column.typeName + (node.column.nullable ? '?' : ''),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                    fontSize: 10,
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    if (!isExpanded || children.isEmpty) {
      return tile;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        tile,
        if (node is GridFsGroupNode)
          _buildGridFsBuckets(children, depth + 1, state, controller)
        else
          ...children.map(
            (child) => _buildNode(context, child, depth + 1, state, controller),
          ),
      ],
    );
  }

  Widget _buildGridFsBuckets(
    List<SchemaTreeNode> children,
    int depth,
    SchemaTreeState state,
    SchemaTreeController controller,
  ) {
    final filter = state.filterText.trim().toLowerCase();
    final matching = [
      for (final bucket in children)
        if (bucket.label.toLowerCase().contains(filter)) bucket,
    ];
    return SizedBox(
      height: matching.length.clamp(0, 8) * 26.0,
      child: ListView.builder(
        itemExtent: 26,
        itemCount: matching.length,
        primary: false,
        itemBuilder: (context, index) =>
            _buildNode(context, matching[index], depth, state, controller),
      ),
    );
  }

  void _openBucket(String database, String bucket) {
    ref
        .read(editorTabsProvider.notifier)
        .openGridFs(
          widget.connectionId,
          TableRef(database: database, table: bucket),
        );
  }

  bool _canExpand(SchemaTreeNode node) {
    if (node is ObjectNode && node.key.startsWith('coll:')) return false;
    return node is GridFsGroupNode ||
        node is DatabaseNode ||
        node is SchemaNamespaceNode ||
        node is ObjectNode;
  }

  Widget _iconFor(SchemaTreeNode node, ColorScheme scheme) {
    return switch (node) {
      GridFsGroupNode() || GridFsBucketNode() => Icon(
        Icons.folder_outlined,
        size: 14,
        color: scheme.secondary,
      ),
      DatabaseNode() => Icon(
        Icons.dns_outlined,
        size: 14,
        color: scheme.primary,
      ),
      SchemaNamespaceNode() => Icon(
        Icons.folder_outlined,
        size: 14,
        color: scheme.secondary,
      ),
      ObjectNode(:final type) => switch (type) {
        SchemaObjectType.table => Icon(
          Icons.table_chart_outlined,
          size: 14,
          color: scheme.primary,
        ),
        SchemaObjectType.view => Icon(
          Icons.table_view_outlined,
          size: 14,
          color: scheme.tertiary,
        ),
        SchemaObjectType.materializedView => Icon(
          Icons.layers_outlined,
          size: 14,
          color: scheme.tertiary,
        ),
        SchemaObjectType.collection => Icon(
          Icons.data_object,
          size: 14,
          color: scheme.primary,
        ),
        SchemaObjectType.timeSeries => Icon(
          Icons.show_chart,
          size: 14,
          color: scheme.primary,
        ),
      },
      ColumnNode(:final column) =>
        column.isPrimaryKey
            ? const Icon(Icons.vpn_key_outlined, size: 13, color: Colors.amber)
            : Icon(
                Icons.view_column_outlined,
                size: 13,
                color: scheme.onSurfaceVariant,
              ),
      IndexNode() => Icon(
        Icons.bolt_outlined,
        size: 13,
        color: scheme.onSurfaceVariant,
      ),
      ForeignKeyNode() => Icon(
        Icons.link_outlined,
        size: 13,
        color: scheme.onSurfaceVariant,
      ),
    };
  }

  Future<void> _showContextMenu(
    BuildContext context,
    Offset position,
    SchemaTreeNode node,
    SchemaTreeController controller,
  ) async {
    final sqlMode =
        (node is DatabaseNode || node is ObjectNode) &&
        ref.read(connectionHasMongoSqlProvider(widget.connectionId));
    const queryWithSql = PopupMenuItem(
      value: 'mongo-sql',
      child: Text('Query with SQL'),
    );
    final items = <PopupMenuEntry<String>>[];
    final mockSupport = ref.read(mockDataSupportProvider(widget.connectionId));
    final mockData = mockSupport.any;

    final docs = ref
        .read(schemaTreeProvider(widget.connectionId))
        .documentStore;
    final transfer = ref.read(
      transferCapabilitiesProvider(widget.connectionId),
    );
    if (node is ObjectNode) {
      items.addAll([
        PopupMenuItem(
          value: 'open',
          child: Text(docs ? 'Open collection' : 'Open table'),
        ),
        if (!docs)
          const PopupMenuItem(value: 'query', child: Text('New query here')),
        if (sqlMode) queryWithSql,
        if (docs)
          const PopupMenuItem(
            value: 'pipeline',
            child: Text('Build aggregation pipeline'),
          ),
        if (!docs && node.type == SchemaObjectType.table)
          const PopupMenuItem(value: 'design', child: Text('Design table')),
        if (docs ? transfer.readsDocuments : transfer.runsSql)
          const PopupMenuItem(value: 'export', child: Text('Export…')),
        if (docs
            ? transfer.loadsDocuments
            : node.type.isTable && transfer.canImport)
          const PopupMenuItem(value: 'import', child: Text('Import…')),
        if (docs
            ? mockSupport.collections && node.type.isCollection
            : mockSupport.tables && node.type.isTable)
          const PopupMenuItem(
            value: 'mock-data',
            child: Text('Generate mock data…'),
          ),
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'copy', child: Text('Copy name')),
        const PopupMenuItem(value: 'refresh', child: Text('Refresh')),
      ]);
    } else {
      if (sqlMode) items.add(queryWithSql);
      if (!docs && (node is SchemaNamespaceNode)) {
        items.add(
          const PopupMenuItem(value: 'new-table', child: Text('New table')),
        );
      }
      if ((node is SchemaNamespaceNode || docs && node is DatabaseNode) &&
          ref.read(connectionHasSchemaGraphProvider(widget.connectionId))) {
        items.add(
          const PopupMenuItem(value: 'diagram', child: Text('Open diagram')),
        );
      }
      if (docs
          ? node is DatabaseNode && transfer.loadsDocuments
          : node is SchemaNamespaceNode && transfer.canCreateTables) {
        items.add(
          const PopupMenuItem(value: 'import-new', child: Text('Import file…')),
        );
      }
      if ((node is SchemaNamespaceNode || node is DatabaseNode) &&
          ref.read(compareAvailableProvider)) {
        items.add(
          const PopupMenuItem(
            value: 'compare',
            child: Text('Compare with…'),
          ),
        );
      }
      if (mockData && (node is SchemaNamespaceNode || node is DatabaseNode)) {
        items.add(
          const PopupMenuItem(
            value: 'mock-data',
            child: Text('Generate mock data…'),
          ),
        );
      }
      items.addAll([
        const PopupMenuItem(value: 'copy', child: Text('Copy name')),
        const PopupMenuItem(value: 'refresh', child: Text('Refresh')),
      ]);
    }

    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy,
        position.dx,
        position.dy,
      ),
      items: items,
    );

    if (selected == null || !mounted) return;

    switch (selected) {
      case 'open':
        if (node is ObjectNode) _openObject(node);
      case 'query':
        if (node is ObjectNode) {
          final sql = node.tableRef.schema.isNotEmpty
              ? 'SELECT * FROM "${node.tableRef.schema}"."${node.tableRef.table}" LIMIT 100;'
              : 'SELECT * FROM "${node.tableRef.table}" LIMIT 100;';
          ref
              .read(editorTabsProvider.notifier)
              .openQueryWithSql(widget.connectionId, sql);
        }
      case 'mongo-sql':
        openMongoSqlTab(
          ref,
          widget.connectionId,
          database: node is DatabaseNode
              ? node.label
              : (node as ObjectNode).tableRef.database,
          collection: node is ObjectNode ? node.tableRef.table : '',
        );
      case 'pipeline':
        if (node is ObjectNode && context.mounted) {
          unawaited(
            showPipelineBuilder(
              context,
              PipelineTarget(
                connectionId: widget.connectionId,
                database: node.tableRef.database,
                collection: node.tableRef.table,
              ),
            ),
          );
        }
      case 'design':
        if (node is ObjectNode) {
          ref
              .read(editorTabsProvider.notifier)
              .openDesigner(widget.connectionId, node.tableRef);
        }
      case 'diagram':
        if (node is SchemaNamespaceNode) {
          ref
              .read(editorTabsProvider.notifier)
              .openDiagram(
                widget.connectionId,
                database: node.database,
                schema: node.label,
              );
        } else if (node is DatabaseNode) {
          ref
              .read(editorTabsProvider.notifier)
              .openDiagram(widget.connectionId, database: node.label);
        }
      case 'compare':
        compareWithSide(
          ref,
          switch (node) {
            SchemaNamespaceNode() => CompareSideRef(
              connectionId: widget.connectionId,
              database: node.database,
              schema: node.label,
            ),
            _ => CompareSideRef(
              connectionId: widget.connectionId,
              database: node.label,
            ),
          },
        );
      case 'new-table':
        if (node is SchemaNamespaceNode) {
          ref
              .read(editorTabsProvider.notifier)
              .openDesigner(
                widget.connectionId,
                TableRef(
                  database: node.database,
                  schema: node.label,
                  table: '',
                ),
                newTable: true,
              );
        }
      case 'export':
        if (node is ObjectNode && context.mounted) {
          await (docs
              ? exportCollectionFlow(
                  context,
                  ref,
                  widget.connectionId,
                  node.tableRef,
                )
              : exportTableFlow(
                  context,
                  ref,
                  widget.connectionId,
                  node.tableRef,
                ));
        }
      case 'import':
        if (node is ObjectNode && context.mounted) {
          final table = node.tableRef;
          await importFlow(
            context,
            ref,
            widget.connectionId,
            docs
                ? CollectionOrigin(
                    database: table.database,
                    collection: table.table,
                  )
                : TableOrigin(table),
          );
        }
      case 'import-new':
        if (context.mounted) {
          await importFlow(
            context,
            ref,
            widget.connectionId,
            node is SchemaNamespaceNode
                ? NamespaceOrigin(database: node.database, schema: node.label)
                : NamespaceOrigin(database: node.label, documents: true),
          );
        }
      case 'copy':
        await Clipboard.setData(ClipboardData(text: node.label));
        if (context.mounted) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(
              content: Text('Copied "${node.label}" to clipboard'),
              duration: const Duration(seconds: 1),
            ),
          );
        }
      case 'mock-data':
        ref
            .read(editorTabsProvider.notifier)
            .openMockData(
              widget.connectionId,
              targets: [if (node is ObjectNode) node.tableRef],
            );
      case 'refresh':
        await controller.refresh(node.key);
    }
  }
}
