import 'package:material_ui/material_ui.dart';

import '../domain/transfer_models.dart';

class FormatOptionsEditor extends StatelessWidget {
  const FormatOptionsEditor({
    super.key,
    required this.format,
    required this.options,
    required this.onChanged,
    this.forImport = false,
  });

  final TransferFormat format;
  final FormatOptions options;
  final ValueChanged<FormatOptions> onChanged;
  final bool forImport;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      if (format.isDelimited) ...[
        _OptionSwitch(
          switchKey: const Key('option-header'),
          title: forImport ? 'First row is a header' : 'Write a header row',
          value: options.header,
          onChanged: (value) => onChanged(options.copyWith(header: value)),
        ),
        _OptionField(
          fieldKey: const Key('option-delimiter'),
          label: 'Delimiter',
          value: options.delimiter,
          hint: format == TransferFormat.tsv ? 'tab' : ',',
          width: 110,
          onSubmitted: (value) => onChanged(options.copyWith(delimiter: value)),
        ),
        _OptionField(
          fieldKey: const Key('option-null-text'),
          label: 'NULL text',
          value: options.nullText,
          hint: 'empty field',
          width: 130,
          onSubmitted: (value) => onChanged(options.copyWith(nullText: value)),
        ),
      ],
      if (format.isJson)
        SizedBox(
          width: 200,
          child: DropdownButtonFormField<JsonFlavor>(
            key: const Key('option-json-flavor'),
            initialValue: options.jsonFlavor,
            decoration: const InputDecoration(
              labelText: 'Extended JSON',
              isDense: true,
            ),
            items: [
              for (final flavor in JsonFlavor.values)
                DropdownMenuItem(value: flavor, child: Text(flavor.label)),
            ],
            onChanged: (flavor) {
              if (flavor != null) {
                onChanged(options.copyWith(jsonFlavor: flavor));
              }
            },
          ),
        ),
      if (format == TransferFormat.sql && !forImport) ...[
        _OptionSwitch(
          switchKey: const Key('option-sql-ddl'),
          title: 'Include CREATE TABLE',
          value: options.sqlIncludeDdl,
          onChanged: (value) =>
              onChanged(options.copyWith(sqlIncludeDdl: value)),
        ),
        _OptionField(
          fieldKey: const Key('option-sql-table'),
          label: 'Table name in the dump',
          value: options.sqlTargetTable,
          hint: 'source table',
          width: 220,
          onSubmitted: (value) =>
              onChanged(options.copyWith(sqlTargetTable: value)),
        ),
      ],
    ];
    if (children.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: children,
    );
  }
}

class _OptionSwitch extends StatelessWidget {
  const _OptionSwitch({
    required this.switchKey,
    required this.title,
    required this.value,
    required this.onChanged,
  });

  final Key switchKey;
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 240,
    child: SwitchListTile(
      key: switchKey,
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      value: value,
      onChanged: onChanged,
    ),
  );
}

class _OptionField extends StatefulWidget {
  const _OptionField({
    required this.fieldKey,
    required this.label,
    required this.value,
    required this.hint,
    required this.width,
    required this.onSubmitted,
  });

  final Key fieldKey;
  final String label;
  final String value;
  final String hint;
  final double width;
  final ValueChanged<String> onSubmitted;

  @override
  State<_OptionField> createState() => _OptionFieldState();
}

class _OptionFieldState extends State<_OptionField> {
  late final _controller = TextEditingController(text: widget.value);
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) widget.onSubmitted(_controller.text);
    });
  }

  @override
  void didUpdateWidget(_OptionField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && widget.value != _controller.text) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: widget.width,
    child: TextField(
      key: widget.fieldKey,
      controller: _controller,
      focusNode: _focus,
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint,
        isDense: true,
      ),
      onSubmitted: widget.onSubmitted,
    ),
  );
}
