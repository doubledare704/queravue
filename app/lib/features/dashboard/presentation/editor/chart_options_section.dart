import 'package:flutter/material.dart';

import '../../../../core_client/gen/queravue/v1/query.pb.dart' as q;
import '../../domain/chart_suggestions.dart';
import '../../domain/dashboard_models.dart';

class ChartOptionsSection extends StatelessWidget {
  const ChartOptionsSection({
    super.key,
    required this.spec,
    required this.columns,
    required this.onChanged,
    this.enabled = true,
  });

  final TileChartSpec spec;
  final List<q.Column> columns;
  final ValueChanged<TileChartSpec> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final analyzed = analyzeResultColumns(columns);
    final duplicates = duplicateColumnLabels(columns);
    final mappingErrors = validateChartSpecColumns(spec, columns);
    final cs = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (duplicates.isNotEmpty)
          Container(
            key: const Key('tile-duplicate-columns-hint'),
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: cs.tertiaryContainer.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final entry in duplicates.entries)
                  Text(
                    duplicateColumnMessage(entry.key, entry.value),
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: cs.onTertiaryContainer),
                  ),
              ],
            ),
          ),
        if (mappingErrors.isNotEmpty)
          Container(
            key: const Key('tile-mapping-errors'),
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: cs.errorContainer.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final err in mappingErrors)
                  Text(
                    err,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: cs.onErrorContainer),
                  ),
              ],
            ),
          ),
        switch (spec) {
          final LineChartSpec line => _LineOptions(
            spec: line,
            analyzed: analyzed,
            enabled: enabled,
            onChanged: onChanged,
          ),
          final BarChartSpec bar => _BarOptions(
            spec: bar,
            analyzed: analyzed,
            enabled: enabled,
            onChanged: onChanged,
          ),
          final PieChartSpec pie => _PieOptions(
            spec: pie,
            analyzed: analyzed,
            enabled: enabled,
            onChanged: onChanged,
          ),
          final KpiChartSpec kpi => _KpiOptions(
            spec: kpi,
            analyzed: analyzed,
            enabled: enabled,
            onChanged: onChanged,
          ),
          final TableChartSpec table => _TableOptions(
            spec: table,
            analyzed: analyzed,
            enabled: enabled,
            onChanged: onChanged,
          ),
        },
      ],
    );
  }
}

class _LineOptions extends StatelessWidget {
  const _LineOptions({
    required this.spec,
    required this.analyzed,
    required this.enabled,
    required this.onChanged,
  });

  final LineChartSpec spec;
  final List<ResultColumnInfo> analyzed;
  final bool enabled;
  final ValueChanged<TileChartSpec> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _ColumnPickerField(
        fieldKey: const Key('tile-line-x-column'),
        label: 'X axis column',
        value: spec.xColumn,
        analyzed: analyzed,
        enabled: enabled,
        onChanged: (v) => onChanged(spec.copyWith(xColumn: v)),
      ),
      const SizedBox(height: 8),
      _MultiColumnPickerField(
        fieldKey: const Key('tile-line-y-columns'),
        label: 'Y value columns',
        selected: spec.yColumns,
        analyzed: analyzed,
        enabled: enabled,
        onChanged: (v) => onChanged(spec.copyWith(yColumns: v)),
      ),
      const SizedBox(height: 8),
      _ColumnPickerField(
        fieldKey: const Key('tile-line-series-column'),
        label: 'Series split column (optional)',
        value: spec.seriesColumn,
        analyzed: analyzed,
        allowEmpty: true,
        enabled: enabled,
        onChanged: (v) => onChanged(spec.copyWith(seriesColumn: v)),
      ),
      SwitchListTile(
        key: const Key('tile-line-area'),
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: const Text('Fill area under line'),
        value: spec.area,
        onChanged: enabled ? (v) => onChanged(spec.copyWith(area: v)) : null,
      ),
    ],
  );
}

class _BarOptions extends StatelessWidget {
  const _BarOptions({
    required this.spec,
    required this.analyzed,
    required this.enabled,
    required this.onChanged,
  });

  final BarChartSpec spec;
  final List<ResultColumnInfo> analyzed;
  final bool enabled;
  final ValueChanged<TileChartSpec> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _ColumnPickerField(
        fieldKey: const Key('tile-bar-category-column'),
        label: 'Category column',
        value: spec.categoryColumn,
        analyzed: analyzed,
        enabled: enabled,
        onChanged: (v) => onChanged(spec.copyWith(categoryColumn: v)),
      ),
      const SizedBox(height: 8),
      _MultiColumnPickerField(
        fieldKey: const Key('tile-bar-value-columns'),
        label: 'Value columns',
        selected: spec.valueColumns,
        analyzed: analyzed,
        enabled: enabled,
        onChanged: (v) => onChanged(spec.copyWith(valueColumns: v)),
      ),
      const SizedBox(height: 8),
      _ColumnPickerField(
        fieldKey: const Key('tile-bar-series-column'),
        label: 'Series split column (optional)',
        value: spec.seriesColumn,
        analyzed: analyzed,
        allowEmpty: true,
        enabled: enabled,
        onChanged: (v) => onChanged(spec.copyWith(seriesColumn: v)),
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: SegmentedButton<BarOrientation>(
              key: const Key('tile-bar-orientation'),
              segments: const [
                ButtonSegment(
                  value: BarOrientation.vertical,
                  label: Text('Vertical'),
                ),
                ButtonSegment(
                  value: BarOrientation.horizontal,
                  label: Text('Horizontal'),
                ),
              ],
              selected: {spec.orientation},
              onSelectionChanged: enabled
                  ? (v) => onChanged(spec.copyWith(orientation: v.first))
                  : null,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SegmentedButton<BarMode>(
              key: const Key('tile-bar-mode'),
              segments: const [
                ButtonSegment(value: BarMode.grouped, label: Text('Grouped')),
                ButtonSegment(value: BarMode.stacked, label: Text('Stacked')),
              ],
              selected: {spec.mode},
              onSelectionChanged: enabled
                  ? (v) => onChanged(spec.copyWith(mode: v.first))
                  : null,
            ),
          ),
        ],
      ),
    ],
  );
}

class _PieOptions extends StatelessWidget {
  const _PieOptions({
    required this.spec,
    required this.analyzed,
    required this.enabled,
    required this.onChanged,
  });

  final PieChartSpec spec;
  final List<ResultColumnInfo> analyzed;
  final bool enabled;
  final ValueChanged<TileChartSpec> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _ColumnPickerField(
        fieldKey: const Key('tile-pie-label-column'),
        label: 'Slice label column',
        value: spec.labelColumn,
        analyzed: analyzed,
        enabled: enabled,
        onChanged: (v) => onChanged(spec.copyWith(labelColumn: v)),
      ),
      const SizedBox(height: 8),
      _ColumnPickerField(
        fieldKey: const Key('tile-pie-value-column'),
        label: 'Slice value column',
        value: spec.valueColumn,
        analyzed: analyzed,
        enabled: enabled,
        onChanged: (v) => onChanged(spec.copyWith(valueColumn: v)),
      ),
      SwitchListTile(
        key: const Key('tile-pie-donut'),
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: const Text('Donut ring'),
        value: spec.donut,
        onChanged: enabled ? (v) => onChanged(spec.copyWith(donut: v)) : null,
      ),
    ],
  );
}

class _KpiOptions extends StatelessWidget {
  const _KpiOptions({
    required this.spec,
    required this.analyzed,
    required this.enabled,
    required this.onChanged,
  });

  final KpiChartSpec spec;
  final List<ResultColumnInfo> analyzed;
  final bool enabled;
  final ValueChanged<TileChartSpec> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _ColumnPickerField(
        fieldKey: const Key('tile-kpi-value-column'),
        label: 'Value column',
        value: spec.valueColumn,
        analyzed: analyzed,
        enabled: enabled,
        onChanged: (v) => onChanged(spec.copyWith(valueColumn: v)),
      ),
      const SizedBox(height: 8),
      _ControlledTextField(
        key: const Key('tile-kpi-unit'),
        value: spec.unit,
        label: 'Unit (e.g. ms, %)',
        enabled: enabled,
        onChanged: (v) => onChanged(spec.copyWith(unit: v)),
      ),
      SwitchListTile(
        key: const Key('tile-kpi-delta'),
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: const Text('Show delta vs previous refresh'),
        value: spec.showDelta,
        onChanged: enabled
            ? (v) => onChanged(spec.copyWith(showDelta: v))
            : null,
      ),
      SwitchListTile(
        key: const Key('tile-kpi-sparkline'),
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: const Text('Show sparkline'),
        value: spec.showSparkline,
        onChanged: enabled
            ? (v) => onChanged(spec.copyWith(showSparkline: v))
            : null,
      ),
      Row(
        children: [
          Expanded(
            child: Text(
              'Thresholds',
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ),
          TextButton.icon(
            key: const Key('tile-kpi-add-threshold'),
            onPressed:
                enabled &&
                    spec.thresholds.length < DashboardLimits.maxThresholds
                ? () => onChanged(
                    spec.copyWith(
                      thresholds: [
                        ...spec.thresholds,
                        const KpiThreshold(
                          atLeast: 0,
                          tone: ThresholdTone.warning,
                        ),
                      ],
                    ),
                  )
                : null,
            icon: const Icon(Icons.add, size: 16),
            label: const Text('Add threshold'),
          ),
        ],
      ),
      for (var i = 0; i < spec.thresholds.length; i++)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            children: [
              Expanded(
                child: _ControlledTextField(
                  key: Key('tile-kpi-threshold-value-$i'),
                  value: _formatThresholdNumber(spec.thresholds[i].atLeast),
                  label: 'At least',
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  enabled: enabled,
                  onChanged: (raw) {
                    final parsed = double.tryParse(raw.trim());
                    if (parsed == null || !parsed.isFinite) return;
                    final next = [...spec.thresholds];
                    next[i] = next[i].copyWith(atLeast: parsed);
                    onChanged(spec.copyWith(thresholds: next));
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Tone',
                    isDense: true,
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<ThresholdTone>(
                      key: Key('tile-kpi-threshold-tone-$i'),
                      isDense: true,
                      isExpanded: true,
                      value: spec.thresholds[i].tone,
                      items: [
                        for (final tone in ThresholdTone.values)
                          DropdownMenuItem(
                            value: tone,
                            child: Text(tone.label),
                          ),
                      ],
                      onChanged: enabled
                          ? (tone) {
                              if (tone == null) return;
                              final next = [...spec.thresholds];
                              next[i] = next[i].copyWith(tone: tone);
                              onChanged(spec.copyWith(thresholds: next));
                            }
                          : null,
                    ),
                  ),
                ),
              ),
              IconButton(
                key: Key('tile-kpi-threshold-remove-$i'),
                tooltip: 'Remove threshold',
                icon: const Icon(Icons.close, size: 18),
                onPressed: enabled
                    ? () {
                        final next = [...spec.thresholds]..removeAt(i);
                        onChanged(spec.copyWith(thresholds: next));
                      }
                    : null,
              ),
            ],
          ),
        ),
    ],
  );

  String _formatThresholdNumber(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();
}

class _TableOptions extends StatelessWidget {
  const _TableOptions({
    required this.spec,
    required this.analyzed,
    required this.enabled,
    required this.onChanged,
  });

  final TableChartSpec spec;
  final List<ResultColumnInfo> analyzed;
  final bool enabled;
  final ValueChanged<TileChartSpec> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _MultiColumnPickerField(
        fieldKey: const Key('tile-table-columns'),
        label: 'Visible columns (leave empty for all)',
        selected: spec.columns,
        analyzed: analyzed,
        enabled: enabled,
        onChanged: (v) => onChanged(spec.copyWith(columns: v)),
      ),
    ],
  );
}

class _ColumnPickerField extends StatelessWidget {
  const _ColumnPickerField({
    required this.fieldKey,
    required this.label,
    required this.value,
    required this.analyzed,
    required this.onChanged,
    this.allowEmpty = false,
    this.enabled = true,
  });

  final Key fieldKey;
  final String label;
  final String value;
  final List<ResultColumnInfo> analyzed;
  final ValueChanged<String> onChanged;
  final bool allowEmpty;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (analyzed.isEmpty) {
      return _ControlledTextField(
        key: fieldKey,
        value: value,
        label: label,
        enabled: enabled,
        onChanged: onChanged,
      );
    }

    final unique = _uniqueColumns(analyzed);
    final mappableNames = {
      for (final col in unique)
        if (col.isMappable) col.name,
    };
    final selected = value.isEmpty
        ? (allowEmpty ? '' : null)
        : (mappableNames.contains(value) ? value : null);
    final cs = Theme.of(context).colorScheme;

    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          key: fieldKey,
          isDense: true,
          isExpanded: true,
          value: selected,
          hint: Text(
            value.isEmpty ? 'Select column' : '$value (unavailable)',
            overflow: TextOverflow.ellipsis,
          ),
          items: [
            if (allowEmpty)
              const DropdownMenuItem<String>(value: '', child: Text('None')),
            for (final col in unique)
              DropdownMenuItem<String>(
                value: col.isMappable ? col.name : '__dup__:${col.index}',
                enabled: col.isMappable,
                child: Text(
                  col.isDuplicate
                      ? '${col.name.isEmpty ? '(unnamed)' : col.name} (duplicate ×${col.occurrenceCount})'
                      : col.name.isEmpty
                      ? '(unnamed)'
                      : col.name,
                  overflow: TextOverflow.ellipsis,
                  style: col.isMappable ? null : TextStyle(color: cs.outline),
                ),
              ),
          ],
          onChanged: enabled
              ? (next) {
                  if (next == null || next.startsWith('__dup__:')) return;
                  onChanged(next);
                }
              : null,
        ),
      ),
    );
  }
}

class _MultiColumnPickerField extends StatelessWidget {
  const _MultiColumnPickerField({
    required this.fieldKey,
    required this.label,
    required this.selected,
    required this.analyzed,
    required this.onChanged,
    this.enabled = true,
  });

  final Key fieldKey;
  final String label;
  final List<String> selected;
  final List<ResultColumnInfo> analyzed;
  final ValueChanged<List<String>> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (analyzed.isEmpty) {
      return _ControlledTextField(
        key: fieldKey,
        value: selected.join(', '),
        label: '$label (comma-separated)',
        enabled: enabled,
        onChanged: (raw) => onChanged([
          for (final part in raw.split(','))
            if (part.trim().isNotEmpty) part.trim(),
        ]),
      );
    }

    final unique = _uniqueColumns(analyzed);
    return Column(
      key: fieldKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final col in unique)
              Tooltip(
                message: col.isDuplicate
                    ? duplicateColumnMessage(col.name, col.occurrenceCount)
                    : col.name.isEmpty
                    ? 'Unnamed columns cannot be mapped; add an alias.'
                    : col.typeName,
                child: FilterChip(
                  key: Key(
                    'tile-col-chip-${col.isMappable ? col.name : 'dup-${col.index}'}',
                  ),
                  label: Text(
                    col.isDuplicate
                        ? '${col.name} (×${col.occurrenceCount})'
                        : col.name.isEmpty
                        ? '(unnamed)'
                        : col.name,
                  ),
                  selected: col.isMappable && selected.contains(col.name),
                  onSelected: enabled && col.isMappable
                      ? (picked) {
                          final next = [...selected];
                          if (picked) {
                            if (!next.contains(col.name)) next.add(col.name);
                          } else {
                            next.remove(col.name);
                          }
                          onChanged(next);
                        }
                      : null,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

List<ResultColumnInfo> _uniqueColumns(List<ResultColumnInfo> columns) {
  final seen = <String>{};
  final out = <ResultColumnInfo>[];
  for (final col in columns) {
    if (col.name.isEmpty || seen.add(col.name)) {
      out.add(col);
    }
  }
  return out;
}

class _ControlledTextField extends StatefulWidget {
  const _ControlledTextField({
    super.key,
    required this.value,
    required this.label,
    required this.onChanged,
    this.keyboardType,
    this.enabled = true,
  });

  final String value;
  final String label;
  final ValueChanged<String> onChanged;
  final TextInputType? keyboardType;
  final bool enabled;

  @override
  State<_ControlledTextField> createState() => _ControlledTextFieldState();
}

class _ControlledTextFieldState extends State<_ControlledTextField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.value,
  );

  @override
  void didUpdateWidget(_ControlledTextField old) {
    super.didUpdateWidget(old);
    if (widget.value != _controller.text && widget.value != old.value) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _controller,
    enabled: widget.enabled,
    keyboardType: widget.keyboardType,
    onChanged: widget.onChanged,
    decoration: InputDecoration(
      labelText: widget.label,
      isDense: true,
      border: const OutlineInputBorder(),
    ),
  );
}
