import 'package:material_ui/material_ui.dart';

import '../../schema/domain/schema_models.dart';
import '../application/import_state.dart';
import 'transfer_widgets.dart';

class ImportMappingTable extends StatelessWidget {
  const ImportMappingTable({
    super.key,
    required this.columns,
    required this.targetKind,
    required this.targetColumns,
    required this.onInclude,
    required this.onTargetName,
    required this.onTypeName,
    required this.onNullable,
  });

  final List<ImportColumnPlan> columns;
  final ImportTargetKind targetKind;
  final List<ColumnDetails> targetColumns;
  final void Function(int sourceIndex, bool include) onInclude;
  final void Function(int sourceIndex, String name) onTargetName;
  final void Function(int sourceIndex, String typeName) onTypeName;
  final void Function(int sourceIndex, bool nullable) onNullable;

  bool get _newTable => targetKind == ImportTargetKind.newTable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = theme.textTheme.labelMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Column(
      key: const Key('import-mapping'),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              const SizedBox(width: 44),
              Expanded(flex: 3, child: Text('File column', style: heading)),
              const SizedBox(width: 32),
              Expanded(
                flex: 3,
                child: Text(switch (targetKind) {
                  ImportTargetKind.existingTable => 'Table column',
                  ImportTargetKind.newTable => 'New column',
                  ImportTargetKind.collection => 'Field',
                }, style: heading),
              ),
              if (_newTable) ...[
                const SizedBox(width: 8),
                Expanded(flex: 2, child: Text('Type', style: heading)),
                SizedBox(width: 72, child: Text('Nullable', style: heading)),
              ],
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView.builder(
            itemCount: columns.length,
            itemExtent: 44,
            itemBuilder: (context, index) => _MappingRow(
              column: columns[index],
              targetKind: targetKind,
              targetColumns: targetColumns,
              onInclude: onInclude,
              onTargetName: onTargetName,
              onTypeName: onTypeName,
              onNullable: onNullable,
            ),
          ),
        ),
      ],
    );
  }
}

class _MappingRow extends StatelessWidget {
  const _MappingRow({
    required this.column,
    required this.targetKind,
    required this.targetColumns,
    required this.onInclude,
    required this.onTargetName,
    required this.onTypeName,
    required this.onNullable,
  });

  final ImportColumnPlan column;
  final ImportTargetKind targetKind;
  final List<ColumnDetails> targetColumns;
  final void Function(int, bool) onInclude;
  final void Function(int, String) onTargetName;
  final void Function(int, String) onTypeName;
  final void Function(int, bool) onNullable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final index = column.sourceIndex;
    final muted = theme.colorScheme.onSurfaceVariant;
    final Widget target = switch (targetKind) {
      ImportTargetKind.existingTable => _TargetDropdown(
        key: Key('map-target-$index'),
        selected: column.include ? column.targetName : null,
        targetColumns: targetColumns,
        onChanged: (name) => onTargetName(index, name ?? ''),
      ),
      _ => TransferTextField(
        key: Key('map-target-$index'),
        value: column.targetName,
        onChanged: (name) => onTargetName(index, name),
      ),
    };
    return Row(
      key: Key('map-row-$index'),
      children: [
        SizedBox(
          width: 44,
          child: Checkbox(
            key: Key('map-include-$index'),
            value: column.include,
            onChanged: (value) => onInclude(index, value ?? false),
          ),
        ),
        Expanded(
          flex: 3,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(column.sourceName, overflow: TextOverflow.ellipsis),
              Text(
                column.kind.name,
                style: theme.textTheme.labelSmall?.copyWith(color: muted),
              ),
            ],
          ),
        ),
        SizedBox(
          width: 32,
          child: Icon(Icons.arrow_forward, size: 16, color: muted),
        ),
        Expanded(flex: 3, child: target),
        if (targetKind == ImportTargetKind.newTable) ...[
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: TransferTextField(
              key: Key('map-type-$index'),
              value: column.typeName,
              onChanged: (type) => onTypeName(index, type),
            ),
          ),
          SizedBox(
            width: 72,
            child: Checkbox(
              key: Key('map-nullable-$index'),
              value: column.nullable,
              onChanged: (value) => onNullable(index, value ?? true),
            ),
          ),
        ],
      ],
    );
  }
}

class _TargetDropdown extends StatelessWidget {
  const _TargetDropdown({
    super.key,
    required this.selected,
    required this.targetColumns,
    required this.onChanged,
  });

  final String? selected;
  final List<ColumnDetails> targetColumns;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButton<String?>(
    isExpanded: true,
    isDense: true,
    value: targetColumns.any((c) => c.name == selected) ? selected : null,
    items: [
      const DropdownMenuItem<String?>(value: null, child: Text('— skip —')),
      for (final column in targetColumns)
        DropdownMenuItem<String?>(
          value: column.name,
          child: Text(
            '${column.name} · ${column.typeName}',
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ],
    onChanged: onChanged,
  );
}
