import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core_client/gen/queravue/v1/dashboard.pb.dart' as pb;
import '../../../../core_client/gen/queravue/v1/query.pb.dart' as q;
import '../../../connections/application/connections_controller.dart';
import '../../../connections/domain/models.dart';
import '../../application/tile_runner.dart';
import '../../domain/chart_suggestions.dart';
import '../../domain/dashboard_models.dart';
import '../charts/chart_format.dart';
import '../charts/dashboard_chart.dart';
import 'chart_options_section.dart';
import 'saved_query_picker.dart';

const _accumulateNeedsOneRow =
    'Accumulate needs a preview that returns exactly one row.';

Future<DashboardTile?> showTileEditorDialog(
  BuildContext context, {
  DashboardTile? initialTile,
  required String rootId,
  String dashboardId = 'preview',
  String defaultConnection = '',
  pb.ChartData? initialPreviewData,
  bool readOnly = false,
}) => showDialog<DashboardTile>(
  context: context,
  barrierDismissible: false,
  builder: (context) => Dialog(
    key: const Key('tile-editor-dialog'),
    child: SizedBox(
      width: 960,
      height: 680,
      child: TileEditor(
        initialTile: initialTile,
        rootId: rootId,
        dashboardId: dashboardId,
        defaultConnection: defaultConnection,
        initialPreviewData: initialPreviewData,
        readOnly: readOnly,
        onSave: (tile) => Navigator.of(context).pop(tile),
        onCancel: () => Navigator.of(context).pop(),
      ),
    ),
  ),
);

class TileEditor extends ConsumerStatefulWidget {
  const TileEditor({
    super.key,
    this.initialTile,
    required this.rootId,
    this.dashboardId = 'tile-editor-preview',
    this.defaultConnection = '',
    this.initialPreviewData,
    required this.onSave,
    this.onCancel,
    this.readOnly = false,
  });

  final DashboardTile? initialTile;
  final String rootId;
  final String dashboardId;
  final String defaultConnection;
  final pb.ChartData? initialPreviewData;
  final ValueChanged<DashboardTile> onSave;
  final VoidCallback? onCancel;
  final bool readOnly;

  @override
  ConsumerState<TileEditor> createState() => _TileEditorState();
}

class _TileEditorState extends ConsumerState<TileEditor> {
  late DashboardTile _draft;
  late bool _inlineMode;
  late String _savedQueryPath;
  late String _inlineSql;
  late bool _autoSuggestOnPreview;
  late final TextEditingController _titleController;
  late final TextEditingController _sqlController;
  late final TextEditingController _maxPointsController;

  TileChartSpec? _cachedSpecForProto;
  pb.ChartSpec? _cachedProtoSpec;
  pb.ChartData? _localInitialData;
  TileRunner? _runner;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialTile;
    _draft =
        initial ??
        DashboardTile(
          id: '',
          source: TileSource(
            connection: widget.defaultConnection,
            query: const SavedQuerySource(''),
          ),
          chart: const TableChartSpec(),
        );
    final query = _draft.source.query;
    _inlineMode = query is! SavedQuerySource;
    _savedQueryPath = query is SavedQuerySource ? query.path : '';
    _inlineSql = query is InlineQuerySource ? query.sql : '';
    _autoSuggestOnPreview = initial == null;
    _localInitialData = widget.initialPreviewData;

    _titleController = TextEditingController(text: _draft.title);
    _sqlController = TextEditingController(text: _inlineSql);
    _maxPointsController = TextEditingController(
      text: _draft.accumulate.maxPoints > 0
          ? '${_draft.accumulate.maxPoints}'
          : '',
    );

    _runner = ref.read(tileRunnerProvider(widget.dashboardId).notifier);
    if (initial == null) {
      Future.microtask(() {
        if (mounted) _runner?.clearPreview();
      });
    }
  }

  @override
  void dispose() {
    try {
      _runner?.cancelPreview();
    } catch (_) {}
    _titleController.dispose();
    _sqlController.dispose();
    _maxPointsController.dispose();
    super.dispose();
  }

  pb.ChartSpec _protoFor(TileChartSpec spec) {
    if (_cachedSpecForProto == spec && _cachedProtoSpec != null) {
      return _cachedProtoSpec!;
    }
    _cachedSpecForProto = spec;
    return _cachedProtoSpec = spec.toProto();
  }

  void _setSourceMode(bool inline) {
    if (_inlineMode == inline || widget.readOnly) return;
    setState(() {
      _inlineMode = inline;
      final nextQuery = inline
          ? InlineQuerySource(_inlineSql)
          : SavedQuerySource(_savedQueryPath);
      _draft = _draft.copyWith(
        source: _draft.source.copyWith(query: nextQuery),
      );
    });
  }

  void _onChartTypeSelected(ChartType type) {
    if (widget.readOnly || _draft.chart.type == type) return;
    final data = _activePreviewData();
    setState(() {
      _autoSuggestOnPreview = false;
      _draft = _draft.copyWith(
        chart: defaultSpecForType(
          type,
          data?.columns ?? const <q.Column>[],
          data: data,
        ),
      );
    });
  }

  void _onChartSpecChanged(TileChartSpec next) {
    if (widget.readOnly) return;
    setState(() {
      _autoSuggestOnPreview = false;
      _draft = _draft.copyWith(chart: next);
    });
  }

  pb.ChartData? _activePreviewData() {
    final preview = ref.read(tileRunnerProvider(widget.dashboardId)).preview;
    return preview.data ?? _localInitialData;
  }

  Future<void> _runPreview() async {
    _localInitialData = null;
    final data = await ref
        .read(tileRunnerProvider(widget.dashboardId).notifier)
        .runPreview(
          source: _draft.source,
          rootId: widget.rootId,
          tileId: _draft.id.isEmpty ? 'preview' : _draft.id,
        );
    if (!mounted || data == null) return;
    if (_autoSuggestOnPreview) {
      final suggestion = suggestChart(data);
      setState(() {
        _draft = _draft.copyWith(chart: suggestion.spec);
      });
    }
  }

  void _cancelPreview() {
    setState(() => _localInitialData = null);
    ref.read(tileRunnerProvider(widget.dashboardId).notifier).clearPreview();
  }

  String? _saveBlocker(pb.ChartData? previewData) {
    if (widget.readOnly) return 'Dashboard is read-only.';
    if (_draft.source.connection.trim().isEmpty) {
      return 'Select a connection.';
    }
    if (!(_draft.source.query?.isConfigured ?? false)) {
      return _inlineMode ? 'Enter a SQL query.' : 'Select a saved .sql query.';
    }
    if (_draft.accumulate.enabled) {
      final raw = _maxPointsController.text.trim();
      if (raw.isNotEmpty) {
        final parsed = int.tryParse(raw);
        if (parsed == null ||
            parsed < 1 ||
            parsed > DashboardLimits.maxAccumulatePoints) {
          return 'Max points must be between 1 and ${DashboardLimits.maxAccumulatePoints}.';
        }
      }
    }
    if (_draft.accumulate.enabled &&
        previewData != null &&
        previewData.rows.length != 1) {
      return _accumulateNeedsOneRow;
    }
    if (previewData != null) {
      final issues = validateChartSpecColumns(
        _draft.chart,
        previewData.columns,
      );
      if (issues.isNotEmpty) return issues.first;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final connections =
        ref.watch(connectionsControllerProvider).value ??
        const <ConnectionProfile>[];
    final engines = ref.watch(enginesProvider).value ?? const <EngineSpec>[];
    final preview = ref.watch(
      tileRunnerProvider(widget.dashboardId).select((s) => s.preview),
    );
    final previewData = preview.data ?? _localInitialData;
    final resolvedConnection = resolveConnectionProfile(
      connections,
      _draft.source.connection,
    );
    final missingConnection =
        _draft.source.connection.isNotEmpty && resolvedConnection == null;
    final unsupportedEngine =
        resolvedConnection != null &&
        !connectionSupportsTiles(resolvedConnection, engines);
    final suggestion = previewData != null ? suggestChart(previewData) : null;
    final blocker = _saveBlocker(previewData);

    return Column(
      key: const Key('tile-editor'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _HeaderBar(
          isNew: widget.initialTile?.id.isEmpty ?? true,
          readOnly: widget.readOnly,
          onCancel: widget.onCancel,
        ),
        const Divider(height: 1),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 780;
              final configPane = _buildConfigPane(
                context: context,
                connections: connections,
                resolvedConnection: resolvedConnection,
                missingConnection: missingConnection,
                unsupportedEngine: unsupportedEngine,
                previewData: previewData,
                suggestion: suggestion,
              );
              final previewPane = _buildPreviewPane(
                context: context,
                preview: preview,
                previewData: previewData,
              );
              if (wide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 5,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: configPane,
                      ),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(
                      flex: 4,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: previewPane,
                      ),
                    ),
                  ],
                );
              }
              return SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    configPane,
                    const SizedBox(height: 16),
                    const Divider(height: 1),
                    const SizedBox(height: 12),
                    SizedBox(height: 320, child: previewPane),
                  ],
                ),
              );
            },
          ),
        ),
        const Divider(height: 1),
        _FooterBar(
          blocker: blocker,
          readOnly: widget.readOnly,
          onCancel: widget.onCancel,
          onSave: blocker == null ? () => widget.onSave(_draft) : null,
        ),
      ],
    );
  }

  Widget _buildConfigPane({
    required BuildContext context,
    required List<ConnectionProfile> connections,
    required ConnectionProfile? resolvedConnection,
    required bool missingConnection,
    required bool unsupportedEngine,
    required pb.ChartData? previewData,
    required ChartSuggestion? suggestion,
  }) {
    final cs = Theme.of(context).colorScheme;
    final enabled = !widget.readOnly;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('tile-editor-title'),
          controller: _titleController,
          enabled: enabled,
          decoration: const InputDecoration(
            labelText: 'Tile title',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          onChanged: (v) => setState(() => _draft = _draft.copyWith(title: v)),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Connection',
                  isDense: true,
                  border: OutlineInputBorder(),
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    key: const Key('tile-editor-connection'),
                    isDense: true,
                    isExpanded: true,
                    value: resolvedConnection?.id,
                    hint: Text(
                      missingConnection
                          ? 'Connection not found (${_draft.source.connection})'
                          : 'Select connection',
                      overflow: TextOverflow.ellipsis,
                    ),
                    items: [
                      for (final c in connections)
                        DropdownMenuItem<String>(
                          value: c.id,
                          child: Text(
                            c.production ? '${c.name} · production' : c.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: enabled
                        ? (id) {
                            if (id == null) return;
                            setState(() {
                              _draft = _draft.copyWith(
                                source: _draft.source.copyWith(connection: id),
                              );
                            });
                          }
                        : null,
                  ),
                ),
              ),
            ),
            if (resolvedConnection?.production ?? false) ...[
              const SizedBox(width: 8),
              Chip(
                key: const Key('tile-connection-production'),
                label: const Text('Production'),
                visualDensity: VisualDensity.compact,
                backgroundColor: cs.errorContainer,
                labelStyle: TextStyle(color: cs.onErrorContainer, fontSize: 12),
              ),
            ],
          ],
        ),
        if (missingConnection)
          Container(
            key: const Key('tile-connection-missing'),
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: cs.errorContainer.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              'Connection not found: "${_draft.source.connection}". '
              'Pick another connection or save to keep this reference.',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: cs.onErrorContainer),
            ),
          ),
        if (unsupportedEngine)
          Container(
            key: const Key('tile-connection-unsupported'),
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: cs.tertiaryContainer.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              'This engine cannot back a dashboard tile. Tiles run SQL queries or SQL Mode on MongoDB.',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: cs.onTertiaryContainer),
            ),
          ),
        const SizedBox(height: 14),
        SegmentedButton<bool>(
          key: const Key('tile-source-mode'),
          segments: const [
            ButtonSegment(value: false, label: Text('Saved query')),
            ButtonSegment(value: true, label: Text('Inline SQL')),
          ],
          selected: {_inlineMode},
          onSelectionChanged: enabled ? (v) => _setSourceMode(v.first) : null,
        ),
        const SizedBox(height: 8),
        if (_inlineMode)
          TextField(
            key: const Key('tile-inline-sql'),
            controller: _sqlController,
            enabled: enabled,
            minLines: 3,
            maxLines: 6,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            decoration: const InputDecoration(
              labelText: 'SQL query',
              hintText: 'SELECT ...',
              border: OutlineInputBorder(),
              alignLabelWithHint: true,
            ),
            onChanged: (v) {
              _inlineSql = v;
              setState(() {
                _draft = _draft.copyWith(
                  source: _draft.source.copyWith(query: InlineQuerySource(v)),
                );
              });
            },
          )
        else
          SavedQueryPicker(
            rootId: widget.rootId,
            selectedPath: _savedQueryPath,
            enabled: enabled,
            onSelected: (selection) {
              _savedQueryPath = selection.path;
              setState(() {
                var nextConnection = _draft.source.connection;
                if (nextConnection.isEmpty &&
                    selection.meta.connection.isNotEmpty) {
                  nextConnection =
                      resolveConnectionProfile(
                        connections,
                        selection.meta.connection,
                      )?.id ??
                      selection.meta.connection;
                }
                var nextTitle = _draft.title;
                if (nextTitle.isEmpty && selection.meta.title.isNotEmpty) {
                  nextTitle = selection.meta.title;
                  _titleController.text = nextTitle;
                }
                _draft = _draft.copyWith(
                  title: nextTitle,
                  source: _draft.source.copyWith(
                    connection: nextConnection,
                    query: SavedQuerySource(selection.path),
                  ),
                );
              });
            },
          ),
        const SizedBox(height: 16),
        Text('Chart type', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 6),
        SegmentedButton<ChartType>(
          key: const Key('tile-chart-type'),
          segments: [
            for (final type in ChartType.values)
              ButtonSegment(value: type, label: Text(type.label)),
          ],
          selected: {_draft.chart.type},
          onSelectionChanged: enabled
              ? (v) => _onChartTypeSelected(v.first)
              : null,
        ),
        if (suggestion != null)
          Container(
            key: const Key('tile-chart-suggestion'),
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: cs.secondaryContainer.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                const Icon(Icons.auto_awesome, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Suggested: ${suggestion.spec.type.label} (${suggestion.reason})',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                if (enabled && suggestion.spec != _draft.chart)
                  TextButton(
                    key: const Key('tile-apply-suggestion'),
                    onPressed: () {
                      setState(() {
                        _autoSuggestOnPreview = false;
                        _draft = _draft.copyWith(chart: suggestion.spec);
                      });
                    },
                    child: const Text('Apply'),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        ChartOptionsSection(
          spec: _draft.chart,
          columns: previewData?.columns ?? const <q.Column>[],
          enabled: enabled,
          onChanged: _onChartSpecChanged,
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          key: const Key('tile-accumulate-toggle'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: const Text('Accumulate refreshes as a time series'),
          subtitle: const Text(
            'For one-row queries. History is kept in memory for this session only and is lost when the dashboard closes.',
            key: Key('tile-accumulate-note'),
          ),
          value: _draft.accumulate.enabled,
          onChanged:
              enabled &&
                  (_draft.accumulate.enabled || previewData?.rows.length == 1)
              ? (v) => setState(() {
                  _draft = _draft.copyWith(
                    accumulate: _draft.accumulate.copyWith(enabled: v),
                  );
                })
              : null,
        ),
        if (_draft.accumulate.enabled)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: TextField(
              key: const Key('tile-accumulate-max-points'),
              controller: _maxPointsController,
              enabled: enabled,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Max points (default 120, max 720)',
                isDense: true,
                border: OutlineInputBorder(),
              ),
              onChanged: (raw) {
                final trimmed = raw.trim();
                final parsed = trimmed.isEmpty ? 0 : int.tryParse(trimmed);
                if (parsed == null) return;
                setState(() {
                  _draft = _draft.copyWith(
                    accumulate: _draft.accumulate.copyWith(maxPoints: parsed),
                  );
                });
              },
            ),
          ),
      ],
    );
  }

  Widget _buildPreviewPane({
    required BuildContext context,
    required TileRunState preview,
    required pb.ChartData? previewData,
  }) {
    final cs = Theme.of(context).colorScheme;
    final canRun =
        _draft.source.connection.trim().isNotEmpty &&
        (_draft.source.query?.isConfigured ?? false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Preview',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            if (preview.isRunning)
              OutlinedButton.icon(
                key: const Key('tile-preview-cancel'),
                onPressed: _cancelPreview,
                icon: const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                label: const Text('Cancel'),
              )
            else
              FilledButton.tonalIcon(
                key: const Key('tile-preview-run'),
                onPressed: canRun ? () => unawaited(_runPreview()) : null,
                icon: const Icon(Icons.play_arrow, size: 18),
                label: const Text('Run preview'),
              ),
          ],
        ),
        if (previewData != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '${previewData.rows.length} '
              '${previewData.rows.length == 1 ? 'row' : 'rows'}'
              '${previewData.truncated ? ' (showing the first ${previewData.rows.length}; more rows were cut)' : ''}'
              ' · ${previewData.elapsedMs} ms',
              key: const Key('tile-preview-stats'),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: cs.onSurfaceVariant),
            ),
          ),
        if (preview.error != null)
          Container(
            key: const Key('tile-preview-error'),
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: cs.errorContainer,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  preview.error!.message,
                  style: TextStyle(
                    color: cs.onErrorContainer,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (preview.error!.hint.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      preview.error!.hint,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: cs.onErrorContainer),
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        Expanded(
          child: Container(
            key: const Key('tile-preview-canvas'),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              border: Border.all(color: cs.outlineVariant),
              borderRadius: BorderRadius.circular(8),
            ),
            child: previewData == null
                ? Center(
                    child: Text(
                      preview.isRunning ? 'Running query…' : 'Run the query to preview data and get chart suggestions.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  )
                : _buildPreviewContent(previewData),
          ),
        ),
      ],
    );
  }

  Widget _buildPreviewContent(pb.ChartData data) {
    final spec = _draft.chart;
    if (spec is LineChartSpec || spec is BarChartSpec) {
      return DashboardChart(
        title: _draft.title.isEmpty ? 'Preview' : _draft.title,
        data: data,
        spec: _protoFor(spec),
      );
    }
    return _PreviewSummaryCard(data: data, spec: spec);
  }
}

class _PreviewSummaryCard extends StatelessWidget {
  const _PreviewSummaryCard({required this.data, required this.spec});

  final pb.ChartData data;
  final TileChartSpec spec;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final errors = validateChartSpecColumns(spec, data.columns);
    if (errors.isNotEmpty) {
      return Center(
        key: const Key('tile-preview-summary'),
        child: Text(
          errors.first,
          style: TextStyle(color: cs.error),
          textAlign: TextAlign.center,
        ),
      );
    }

    return Column(
      key: const Key('tile-preview-summary'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${spec.type.label} preview',
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 8),
        Expanded(child: _buildBody(context)),
      ],
    );
  }

  Widget _buildBody(BuildContext context) {
    if (data.rows.isEmpty) {
      return const Center(child: Text('Query returned 0 rows.'));
    }
    switch (spec) {
      case KpiChartSpec(:final valueColumn, :final unit):
        final colIndex = data.columns.indexWhere((c) => c.name == valueColumn);
        if (colIndex < 0) {
          return const Center(child: Text('Select a value column.'));
        }
        final cell = colIndex < data.rows.first.values.length
            ? data.rows.first.values[colIndex]
            : null;
        final text = _formatKpiCell(cell, unit);
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                text,
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(valueColumn, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        );
      case PieChartSpec(:final labelColumn, :final valueColumn, :final donut):
        final li = data.columns.indexWhere((c) => c.name == labelColumn);
        final vi = data.columns.indexWhere((c) => c.name == valueColumn);
        if (li < 0 || vi < 0) {
          return const Center(child: Text('Select label and value columns.'));
        }
        return ListView(
          children: [
            Text(
              donut ? 'Donut slices' : 'Pie slices',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 6),
            for (final row in data.rows.take(8))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        li < row.values.length
                            ? _cellText(row.values[li])
                            : 'NULL',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      vi < row.values.length
                          ? _cellText(row.values[vi])
                          : 'NULL',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
          ],
        );
      case TableChartSpec(:final columns):
        final indices = columns.isEmpty
            ? [for (var i = 0; i < data.columns.length; i++) i]
            : [
                for (final name in columns)
                  data.columns.indexWhere((c) => c.name == name),
              ].where((i) => i >= 0).toList();
        if (indices.isEmpty) {
          return const Center(child: Text('No columns to display.'));
        }
        return ListView(
          children: [
            Text(
              [for (final i in indices) data.columns[i].name].join(' | '),
              style: const TextStyle(fontWeight: FontWeight.w600),
              overflow: TextOverflow.ellipsis,
            ),
            const Divider(height: 10),
            for (final row in data.rows.take(8))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  [
                    for (final i in indices)
                      i < row.values.length ? _cellText(row.values[i]) : 'NULL',
                  ].join(' | '),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        );
      case LineChartSpec() || BarChartSpec():
        return const SizedBox.shrink();
    }
  }

  String _formatKpiCell(q.Value? v, String unit) {
    if (v == null) return '—';
    final num? n = switch (v.whichKind()) {
      q.Value_Kind.intValue => v.intValue.toInt(),
      q.Value_Kind.doubleValue => v.doubleValue,
      q.Value_Kind.decimalValue => double.tryParse(v.decimalValue),
      _ => null,
    };
    if (n != null) return ChartFormat.number(n, unit: unit);
    final text = _cellText(v);
    return unit.isEmpty ? text : '$text $unit';
  }

  String _cellText(q.Value v) => switch (v.whichKind()) {
    q.Value_Kind.textValue => v.textValue,
    q.Value_Kind.intValue => v.intValue.toString(),
    q.Value_Kind.doubleValue => ChartFormat.number(v.doubleValue),
    q.Value_Kind.decimalValue => v.decimalValue,
    q.Value_Kind.boolValue => v.boolValue.toString(),
    q.Value_Kind.uuidValue => v.uuidValue,
    q.Value_Kind.jsonValue => v.jsonValue,
    q.Value_Kind.timestampValue => ChartFormat.time(
      v.timestampValue.toDateTime().millisecondsSinceEpoch.toDouble(),
    ),
    q.Value_Kind.nullValue || q.Value_Kind.notSet => 'NULL',
    q.Value_Kind.bytesValue => '<bytes>',
    q.Value_Kind.arrayValue => '<array>',
  };
}

class _HeaderBar extends StatelessWidget {
  const _HeaderBar({
    required this.isNew,
    required this.readOnly,
    required this.onCancel,
  });

  final bool isNew;
  final bool readOnly;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            readOnly
                ? 'Tile (read-only)'
                : isNew
                ? 'New tile'
                : 'Edit tile',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        if (onCancel != null)
          IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close, size: 18),
            onPressed: onCancel,
          ),
      ],
    ),
  );
}

class _FooterBar extends StatelessWidget {
  const _FooterBar({
    required this.blocker,
    required this.readOnly,
    required this.onCancel,
    required this.onSave,
  });

  final String? blocker;
  final bool readOnly;
  final VoidCallback? onCancel;
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    child: Row(
      children: [
        if (blocker != null)
          Expanded(
            child: Text(
              blocker!,
              key: const Key('tile-editor-blocker'),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: Theme.of(context).colorScheme.error),
              overflow: TextOverflow.ellipsis,
            ),
          )
        else
          const Spacer(),
        if (onCancel != null) ...[
          TextButton(
            key: const Key('tile-editor-cancel'),
            onPressed: onCancel,
            child: const Text('Cancel'),
          ),
          const SizedBox(width: 8),
        ],
        FilledButton(
          key: const Key('tile-editor-save'),
          onPressed: readOnly ? null : onSave,
          child: const Text('Save tile'),
        ),
      ],
    ),
  );
}
