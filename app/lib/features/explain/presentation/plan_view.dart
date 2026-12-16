import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core_client/gen/queravue/v1/explain.pb.dart';
import '../../diagram/data/export_target.dart';
import '../../diagram/presentation/diagram_canvas.dart';
import '../../diagram/presentation/diagram_export.dart';
import '../domain/plan_scene.dart';
import 'plan_tree.dart';

class PlanView extends ConsumerStatefulWidget {
  const PlanView({super.key, required this.scene});

  final PlanScene scene;

  @override
  ConsumerState<PlanView> createState() => _PlanViewState();
}

class _PlanViewState extends ConsumerState<PlanView> {
  final _canvas = GlobalKey<DiagramCanvasState>();
  final _scroll = ScrollController();
  int _section = 0;
  String _selected = 'root';
  bool _graph = false;
  Offset? _fitCenter;

  PlanScene get _scene => widget.scene;
  PlanSection get _current => _scene.sections[_section];
  bool get _raw => _section == _scene.sections.length;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _showSection(int index) {
    setState(() {
      _section = index;
      _selected = 'root';
      _fitCenter = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _showFinding(PlanFinding finding) {
    final location = _scene.locate(finding);
    if (location == null) return;
    final (index, key) = location;
    final needsFit = _graph && _section != index;
    setState(() {
      _section = index;
      _selected = key;
      _fitCenter = needsFit ? _current.rects[key]!.center : null;
    });
    if (needsFit) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _section != index || _selected != key) return;
      if (_graph) {
        _canvas.currentState?.centerOn(_current.rects[key]!.center);
      } else if (_scroll.hasClients) {
        final row = _current.rows.indexWhere((row) => row.key == key);
        _scroll.jumpTo(
          (row * planRowHeight).clamp(0, _scroll.position.maxScrollExtent),
        );
      }
    });
  }

  Future<void> _export(ExportFormat format) async {
    final section = _current;
    final colors = Theme.of(context).colorScheme;
    final target = ref.read(exportTargetProvider);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final path = await target.chooseLocation(
        'query-plan.${format.extension}',
        format,
      );
      if (path == null || !mounted) return;
      final bytes = switch (format) {
        ExportFormat.svg => utf8.encode(
          diagramToSvg(
            graph: section.graph,
            rects: section.rects,
            colors: colors,
            title: section.title,
          ),
        ),
        ExportFormat.png => (await diagramToPng(
          graph: section.graph,
          rects: section.rects,
          colors: colors,
        )).bytes,
      };
      await target.write(path, bytes);
      if (mounted) {
        messenger?.showSnackBar(
          const SnackBar(content: Text('Plan graph exported.')),
        );
      }
    } catch (error) {
      if (mounted) {
        messenger?.showSnackBar(
          SnackBar(content: Text('Export failed: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = _scene.plan;
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        children: [
          if (plan.warnings.isNotEmpty)
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: constraints.maxHeight * 0.24,
              ),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final warning in plan.warnings)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.warning_amber),
                      title: Text(warning),
                    ),
                ],
              ),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final (index, section) in _scene.sections.indexed)
                  _sectionChip(section.title, index),
                _sectionChip('Raw', _scene.sections.length),
              ],
            ),
          ),
          const Divider(height: 1),
          if (_raw)
            Expanded(child: _RawPlan(plan: plan))
          else ...[
            _viewToolbar(plan),
            Expanded(child: _body(constraints.maxWidth)),
          ],
        ],
      ),
    );
  }

  Widget _sectionChip(String title, int index) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: ChoiceChip(
      label: Text(title),
      selected: _section == index,
      onSelected: (_) => _showSection(index),
    ),
  );

  Widget _viewToolbar(Plan plan) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    child: Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, label: Text('Tree')),
            ButtonSegment(value: true, label: Text('Graph')),
          ],
          selected: {_graph},
          onSelectionChanged: (selection) => setState(() {
            _graph = selection.single;
            _fitCenter = null;
          }),
        ),
        if (_graph) ...[
          IconButton(
            tooltip: 'Zoom in',
            onPressed: () => _canvas.currentState?.zoomBy(1.25),
            icon: const Icon(Icons.zoom_in),
          ),
          IconButton(
            tooltip: 'Zoom out',
            onPressed: () => _canvas.currentState?.zoomBy(0.8),
            icon: const Icon(Icons.zoom_out),
          ),
          IconButton(
            tooltip: 'Fit graph',
            onPressed: () => _canvas.currentState?.fit(),
            icon: const Icon(Icons.fit_screen),
          ),
          PopupMenuButton<ExportFormat>(
            tooltip: 'Export graph',
            icon: const Icon(Icons.file_download_outlined),
            onSelected: _export,
            itemBuilder: (_) => [
              for (final format in ExportFormat.values)
                PopupMenuItem(
                  value: format,
                  child: Text('Export ${format.label}'),
                ),
            ],
          ),
        ],
        if (plan.hasPlanningMs())
          Text('Planning ${planNumber(plan.planningMs)} ms'),
        if (plan.hasExecutionMs())
          Text('Execution ${planNumber(plan.executionMs)} ms'),
      ],
    ),
  );

  void _moveGraphSelection(int delta) {
    final current = _current;
    final index = current.rows.indexWhere((row) => row.key == _selected);
    final next =
        current.rows[(index + delta).clamp(0, current.rows.length - 1)].key;
    setState(() => _selected = next);
    _canvas.currentState?.centerOn(current.rects[next]!.center);
  }

  Widget _graphView(PlanSection section) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
          _moveGraphSelection(-1),
      const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
          _moveGraphSelection(1),
    },
    child: DiagramCanvas(
      key: _canvas,
      graph: section.graph,
      rects: section.rects,
      selected: _selected,
      fitKey: section,
      fitCenter: _fitCenter,
      onSelect: (key) {
        if (key != null) setState(() => _selected = key);
      },
      onMoveTable: (_, _) {},
      onOpenTable: (_) {},
    ),
  );

  Widget _body(double width) {
    final current = _current;
    final selected = current.rows
        .firstWhere((row) => row.key == _selected)
        .node;
    final graph = _graph
        ? _graphView(current)
        : PlanTree(
            section: current,
            scroll: _scroll,
            selected: _selected,
            onSelect: (key) => setState(() => _selected = key),
          );
    final details = ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (_scene.plan.findings.isNotEmpty) ...[
          Text('Findings', style: Theme.of(context).textTheme.titleMedium),
          for (final finding in _scene.plan.findings)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.warning_amber, size: 18),
              title: Text(finding.message),
              onTap: _scene.locate(finding) == null
                  ? null
                  : () => _showFinding(finding),
            ),
          const Divider(),
        ],
        RepaintBoundary(
          child: PlanDetails(node: selected, shareLabel: current.shareLabel),
        ),
      ],
    );
    return width < 600
        ? Column(
            children: [
              Expanded(flex: 3, child: graph),
              const Divider(height: 1),
              Expanded(flex: 2, child: details),
            ],
          )
        : Row(
            children: [
              Expanded(child: graph),
              const VerticalDivider(width: 1),
              SizedBox(width: 270, child: details),
            ],
          );
  }
}

class _RawPlan extends StatelessWidget {
  const _RawPlan({required this.plan});

  final Plan plan;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TextButton.icon(
        onPressed: plan.raw.isEmpty
            ? null
            : () => Clipboard.setData(ClipboardData(text: plan.raw)),
        icon: const Icon(Icons.copy),
        label: const Text('Copy raw plan'),
      ),
      Expanded(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: SelectableText(
            plan.raw.isEmpty ? 'No raw plan returned.' : plan.raw,
            style: const TextStyle(fontFamily: 'monospace'),
          ),
        ),
      ),
    ],
  );
}
