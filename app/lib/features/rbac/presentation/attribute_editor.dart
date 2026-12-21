import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'attribute_catalog.dart';
import 'rbac_form_host.dart';

class AttributeEditor extends StatefulWidget {
  const AttributeEditor({
    super.key,
    required this.rows,
    required this.onEdited,
    this.canAdd = false,
  });

  final AttributeRows rows;
  final VoidCallback onEdited;
  final bool canAdd;

  @override
  State<AttributeEditor> createState() => _AttributeEditorState();
}

class _AttributeEditorState extends State<AttributeEditor> {
  void _edited() {
    setState(() {});
    widget.onEdited();
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows.rows;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < rows.length; i++)
          _Row(
            key: ObjectKey(rows[i]),
            row: rows[i],
            newKey: widget.canAdd && rows[i].isNew,
            onEdited: _edited,
            onRemove: widget.canAdd && rows[i].isNew
                ? () {
                    rows.removeAt(i).dispose();
                    _edited();
                  }
                : null,
          ),
        if (widget.canAdd)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('rbac-add-attribute'),
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Add attribute'),
              onPressed: () {
                rows.add(AttributeRow('', '', isNew: true));
                _edited();
              },
            ),
          ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.row,
    required this.newKey,
    required this.onEdited,
    this.onRemove,
  });

  final AttributeRow row;
  final bool newKey;
  final VoidCallback onEdited;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final spec = attributeSpec(row.key.text.trim());
    final label = newKey && row.key.text.isEmpty ? 'Attribute' : spec.label;
    final value = switch (spec.input) {
      AttributeInput.flag => SwitchListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        value: row.value.text == 'true',
        onChanged: row.readOnly
            ? null
            : (v) {
                row.value.text = v ? 'true' : 'false';
                onEdited();
              },
      ),
      AttributeInput.number => _field(label, numeric: true),
      AttributeInput.text => _field(label),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          if (newKey) ...[
            SizedBox(
              width: 180,
              child: TextField(
                controller: row.key,
                decoration: const InputDecoration(
                  labelText: 'Key',
                  isDense: true,
                ),
                onChanged: (_) => onEdited(),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(child: value),
          if (onRemove != null)
            IconButton(
              tooltip: 'Remove attribute',
              icon: const Icon(Icons.close, size: 16),
              onPressed: onRemove,
            ),
        ],
      ),
    );
  }

  Widget _field(String label, {bool numeric = false}) => TextField(
    controller: row.value,
    enabled: !row.readOnly,
    keyboardType: numeric ? TextInputType.number : null,
    inputFormatters: numeric ? [FilteringTextInputFormatter.digitsOnly] : null,
    decoration: InputDecoration(labelText: label, isDense: true),
    onChanged: (_) => onEdited(),
  );
}
