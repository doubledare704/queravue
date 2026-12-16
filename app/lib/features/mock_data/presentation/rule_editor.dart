import 'package:fixnum/fixnum.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core_client/gen/queravue/v1/mockdata.pb.dart' as pb;
import '../../../core_client/gen/queravue/v1/schema.pb.dart' as schema_pb;
import '../domain/mock_models.dart';
import '../domain/mock_rules.dart';

/// Edits one rule, and the rules nested in a document or an array, as a pure
/// function of [rule]: every edit calls [onChanged] with a changed copy.
class MockRuleEditor extends StatelessWidget {
  const MockRuleEditor({
    super.key,
    required this.rule,
    required this.onChanged,
    required this.fakerKinds,
    this.parents = const [],
    this.nameEditable = false,
    this.scope = 'rule',
  });

  final pb.MockColumnRule rule;
  final ValueChanged<pb.MockColumnRule> onChanged;
  final List<String> fakerKinds;
  final List<schema_pb.TableRef> parents;
  final bool nameEditable;
  final String scope;

  @override
  Widget build(BuildContext context) {
    final kind = MockRuleKind.of(rule);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (nameEditable)
              _TextBox(
                fieldKey: Key('$scope-name'),
                label: 'Field',
                width: 160,
                initial: rule.columnOrPath,
                onChanged: (text) =>
                    onChanged(rule.deepCopy()..columnOrPath = text.trim()),
              ),
            _KindMenu(
              key: Key('$scope-kind'),
              kind: kind,
              onSelected: (next) => onChanged(
                changeRuleKind(
                  rule,
                  next,
                  fakerKinds: fakerKinds,
                  now: DateTime.now(),
                  parentTable: parents.firstOrNull,
                ),
              ),
            ),
            _TextBox(
              fieldKey: Key('$scope-null-ratio'),
              label: 'NULL %',
              width: 84,
              initial: _percent(rule.nullRatio),
              validator: (text) {
                final percent = double.tryParse(text.trim());
                return percent != null && percent >= 0 && percent <= 100
                    ? null
                    : '0 to 100';
              },
              onChanged: (text) {
                final percent = double.tryParse(text.trim());
                if (percent != null && percent >= 0 && percent <= 100) {
                  onChanged(rule.deepCopy()..nullRatio = percent / 100);
                }
              },
            ),
            FilterChip(
              key: Key('$scope-unique'),
              label: const Text('Unique'),
              selected: rule.unique,
              visualDensity: VisualDensity.compact,
              onSelected: (value) => onChanged(rule.deepCopy()..unique = value),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (kind != null) _body(context, kind),
      ],
    );
  }

  Widget _body(BuildContext context, MockRuleKind kind) => switch (kind) {
    MockRuleKind.faker => _fakerBody(),
    MockRuleKind.sequence => _numberRow([
      _int(
        'Start',
        rule.sequence.start,
        (v) => rule.deepCopy()..sequence.start = v,
      ),
      _int(
        'Step',
        rule.sequence.step,
        (v) => rule.deepCopy()..sequence.step = v,
      ),
    ]),
    MockRuleKind.intRange => _numberRow([
      _int('Min', rule.intRange.min, (v) => rule.deepCopy()..intRange.min = v),
      _int('Max', rule.intRange.max, (v) => rule.deepCopy()..intRange.max = v),
    ]),
    MockRuleKind.floatRange => _numberRow([
      _double(
        'Min',
        rule.floatRange.min,
        (v) => rule.deepCopy()..floatRange.min = v,
      ),
      _double(
        'Max (exclusive)',
        rule.floatRange.max,
        (v) => rule.deepCopy()..floatRange.max = v,
      ),
    ]),
    MockRuleKind.decimalRange => _numberRow([
      _text(
        'Min',
        rule.decimalRange.min,
        (v) => rule.deepCopy()..decimalRange.min = v,
        validate: _isDecimal,
      ),
      _text(
        'Max',
        rule.decimalRange.max,
        (v) => rule.deepCopy()..decimalRange.max = v,
        validate: _isDecimal,
      ),
      _int(
        'Scale',
        Int64(rule.decimalRange.scale),
        (v) => rule.deepCopy()..decimalRange.scale = v.toInt(),
        width: 80,
        min: 0,
      ),
    ]),
    MockRuleKind.timeRange => _timeBody(),
    MockRuleKind.weightedValues => _weightedBody(),
    MockRuleKind.constant => _numberRow([
      _TextBox(
        fieldKey: Key('$scope-constant'),
        label: 'Value (null, true, 12, "text")',
        width: 280,
        initial: valueText(rule.constant.value),
        onChanged: (text) => onChanged(
          rule.deepCopy()
            ..constant = pb.ConstantRule(value: parseValueText(text)),
        ),
      ),
    ]),
    MockRuleKind.pattern => _numberRow([
      _TextBox(
        fieldKey: Key('$scope-pattern'),
        label: 'Pattern (# digit, ? letter)',
        width: 280,
        initial: rule.pattern.pattern,
        onChanged: (text) => onChanged(rule.deepCopy()..pattern.pattern = text),
      ),
    ]),
    MockRuleKind.foreignKey => _foreignKeyBody(),
    MockRuleKind.document => _documentBody(),
    MockRuleKind.array => _arrayBody(),
    MockRuleKind.skip => Text(
      'Left to the server: its default or identity value.',
      style: Theme.of(context).textTheme.bodySmall,
    ),
  };

  Widget _numberRow(List<Widget> children) =>
      Wrap(spacing: 12, runSpacing: 10, children: children);

  Widget _fakerBody() {
    final current = rule.faker.kind;
    final kinds = [
      if (current.isNotEmpty && !fakerKinds.contains(current)) current,
      ...fakerKinds,
    ];
    return DropdownMenu<String>(
      key: Key('$scope-faker-kind'),
      label: const Text('Faker kind'),
      width: 240,
      initialSelection: current.isEmpty ? null : current,
      enableFilter: true,
      requestFocusOnTap: true,
      dropdownMenuEntries: [
        for (final k in kinds) DropdownMenuEntry(value: k, label: k),
      ],
      onSelected: (value) {
        if (value != null) {
          onChanged(rule.deepCopy()..faker = pb.FakerRule(kind: value));
        }
      },
    );
  }

  Widget _timeBody() {
    final time = rule.timeRange;
    String date(Int64 ms) => DateTime.fromMillisecondsSinceEpoch(
      ms.toInt(),
      isUtc: true,
    ).toIso8601String().substring(0, 10);
    Int64? parse(String text) {
      final parsed = DateTime.tryParse(text.trim());
      return parsed == null
          ? null
          : Int64(
              DateTime.utc(
                parsed.year,
                parsed.month,
                parsed.day,
              ).millisecondsSinceEpoch,
            );
    }

    return Wrap(
      spacing: 12,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _TextBox(
          fieldKey: Key('$scope-from'),
          label: 'From (YYYY-MM-DD)',
          width: 160,
          initial: date(time.fromMs),
          onChanged: (text) {
            final ms = parse(text);
            if (ms != null) onChanged(rule.deepCopy()..timeRange.fromMs = ms);
          },
        ),
        _TextBox(
          fieldKey: Key('$scope-to'),
          label: 'To (YYYY-MM-DD)',
          width: 160,
          initial: date(time.toMs),
          onChanged: (text) {
            final ms = parse(text);
            if (ms != null) {
              onChanged(rule.deepCopy()..timeRange.toMs = ms + Int64(86399999));
            }
          },
        ),
        FilterChip(
          key: Key('$scope-date-only'),
          label: const Text('Date only'),
          selected: time.dateOnly,
          visualDensity: VisualDensity.compact,
          onSelected: (value) =>
              onChanged(rule.deepCopy()..timeRange.dateOnly = value),
        ),
      ],
    );
  }

  Widget _weightedBody() => _TextBox(
    fieldKey: Key('$scope-weighted'),
    label: 'Values with weights: a=3, b=1',
    width: 420,
    initial: weightedText(rule.weightedValues),
    onChanged: (text) {
      final parsed = parseWeightedText(text);
      if (parsed == null || parsed.values.isEmpty) return;
      onChanged(
        rule.deepCopy()
          ..weightedValues = pb.WeightedValuesRule(
            values: parsed.values,
            weights: parsed.weights,
          ),
      );
    },
  );

  Widget _foreignKeyBody() {
    final foreignKey = rule.foreignKey;
    final options = [
      for (final p in parents) p,
      if (!parents.any((p) => tableRefKey(p) == tableRefKey(foreignKey.parent)))
        foreignKey.parent,
    ];
    return Wrap(
      spacing: 12,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        DropdownMenu<String>(
          key: Key('$scope-fk-parent'),
          label: const Text('Parent table'),
          width: 240,
          initialSelection: tableRefKey(foreignKey.parent),
          dropdownMenuEntries: [
            for (final p in options)
              DropdownMenuEntry(value: tableRefKey(p), label: tableRefLabel(p)),
          ],
          onSelected: (key) {
            final parent = options
                .where((p) => tableRefKey(p) == key)
                .firstOrNull;
            if (parent != null) {
              onChanged(rule.deepCopy()..foreignKey.parent = parent);
            }
          },
        ),
        _TextBox(
          fieldKey: Key('$scope-fk-column'),
          label: 'Parent column',
          width: 160,
          initial: foreignKey.parentColumn,
          onChanged: (text) =>
              onChanged(rule.deepCopy()..foreignKey.parentColumn = text.trim()),
        ),
        FilterChip(
          key: Key('$scope-fk-existing'),
          label: const Text('From existing rows'),
          selected: foreignKey.fromExistingRows,
          visualDensity: VisualDensity.compact,
          onSelected: (value) =>
              onChanged(rule.deepCopy()..foreignKey.fromExistingRows = value),
        ),
      ],
    );
  }

  Widget _documentBody() {
    final fields = rule.document.fields;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < fields.length; i++)
          _Nested(
            key: Key('$scope-field-$i'),
            onRemove: () =>
                onChanged(rule.deepCopy()..document.fields.removeAt(i)),
            child: MockRuleEditor(
              rule: fields[i],
              fakerKinds: fakerKinds,
              parents: parents,
              nameEditable: true,
              scope: '$scope-f$i',
              onChanged: (child) =>
                  onChanged(rule.deepCopy()..document.fields[i] = child),
            ),
          ),
        TextButton.icon(
          key: Key('$scope-add-field'),
          icon: const Icon(Icons.add, size: 16),
          label: const Text('Add field'),
          onPressed: () => onChanged(
            rule.deepCopy()
              ..document.fields.add(
                pb.MockColumnRule(
                  columnOrPath: 'field${fields.length + 1}',
                  faker: pb.FakerRule(
                    kind: fakerKinds.contains('word')
                        ? 'word'
                        : fakerKinds.firstOrNull ?? 'word',
                  ),
                ),
              ),
          ),
        ),
      ],
    );
  }

  Widget _arrayBody() {
    final array = rule.array;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _numberRow([
          _int(
            'Fewest elements',
            Int64(array.minLength),
            (v) => rule.deepCopy()..array.minLength = v.toInt(),
            width: 130,
            min: 0,
          ),
          _int(
            'Most elements',
            Int64(array.maxLength),
            (v) => rule.deepCopy()..array.maxLength = v.toInt(),
            width: 130,
            min: 0,
          ),
        ]),
        const SizedBox(height: 8),
        _Nested(
          key: Key('$scope-element'),
          child: MockRuleEditor(
            rule: array.element,
            fakerKinds: fakerKinds,
            parents: parents,
            scope: '$scope-element',
            onChanged: (child) =>
                onChanged(rule.deepCopy()..array.element = child),
          ),
        ),
      ],
    );
  }

  Widget _int(
    String label,
    Int64 value,
    pb.MockColumnRule Function(Int64) change, {
    double width = 120,
    int? min,
  }) => _TextBox(
    fieldKey: Key('$scope-${_slug(label)}'),
    label: label,
    width: width,
    initial: '$value',
    validator: (text) {
      final parsed = int.tryParse(text.trim());
      return parsed != null && (min == null || parsed >= min)
          ? null
          : 'a whole number';
    },
    onChanged: (text) {
      final parsed = int.tryParse(text.trim());
      if (parsed != null && (min == null || parsed >= min)) {
        onChanged(change(Int64(parsed)));
      }
    },
  );

  Widget _double(
    String label,
    double value,
    pb.MockColumnRule Function(double) change,
  ) => _TextBox(
    fieldKey: Key('$scope-${_slug(label)}'),
    label: label,
    width: 140,
    initial: _plain(value),
    onChanged: (text) {
      final parsed = double.tryParse(text.trim());
      if (parsed != null) onChanged(change(parsed));
    },
  );

  Widget _text(
    String label,
    String value,
    pb.MockColumnRule Function(String) change, {
    bool Function(String)? validate,
  }) => _TextBox(
    fieldKey: Key('$scope-${_slug(label)}'),
    label: label,
    width: 140,
    initial: value,
    onChanged: (text) {
      final trimmed = text.trim();
      if (validate == null || validate(trimmed)) onChanged(change(trimmed));
    },
  );
}

String _slug(String label) =>
    label.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');

final _decimalPattern = RegExp(r'^-?\d+(\.\d+)?$');

bool _isDecimal(String text) => _decimalPattern.hasMatch(text);

String _plain(double value) => value.isFinite && value == value.roundToDouble()
    ? value.toInt().toString()
    : '$value';

String _percent(double ratio) =>
    _plain(double.parse((ratio * 100).toStringAsFixed(4)));

class _TextBox extends StatefulWidget {
  const _TextBox({
    required this.fieldKey,
    required this.label,
    required this.initial,
    required this.onChanged,
    required this.width,
    this.validator,
  });

  final Key fieldKey;
  final String label;
  final String initial;
  final ValueChanged<String> onChanged;
  final double width;
  final String? Function(String)? validator;

  @override
  State<_TextBox> createState() => _TextBoxState();
}

/// Shows the rule's value: follows changes made elsewhere (another field
/// shifting into this place, a cycle set to NULL) while the box is not being
/// typed in.
class _TextBoxState extends State<_TextBox> {
  late final _controller = TextEditingController(text: widget.initial);
  final _focus = FocusNode();

  @override
  void didUpdateWidget(_TextBox old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && _controller.text != widget.initial) {
      _controller.text = widget.initial;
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
    child: TextFormField(
      key: widget.fieldKey,
      controller: _controller,
      focusNode: _focus,
      onChanged: widget.onChanged,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      validator: widget.validator == null
          ? null
          : (text) => widget.validator!(text ?? ''),
      style: Theme.of(context).textTheme.bodyMedium,
      decoration: InputDecoration(
        labelText: widget.label,
        isDense: true,
        border: const OutlineInputBorder(),
      ),
    ),
  );
}

class _KindMenu extends StatelessWidget {
  const _KindMenu({super.key, required this.kind, required this.onSelected});

  final MockRuleKind? kind;
  final ValueChanged<MockRuleKind> onSelected;

  @override
  Widget build(BuildContext context) => DropdownMenu<MockRuleKind>(
    label: const Text('Rule'),
    width: 210,
    initialSelection: kind,
    dropdownMenuEntries: [
      for (final k in MockRuleKind.values)
        DropdownMenuEntry(value: k, label: k.label),
    ],
    onSelected: (value) {
      if (value != null && value != kind) onSelected(value);
    },
  );
}

class _Nested extends StatelessWidget {
  const _Nested({super.key, required this.child, this.onRemove});

  final Widget child;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 10, 4, 6),
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: colors.outlineVariant, width: 2),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: child),
          if (onRemove != null)
            IconButton(
              tooltip: 'Remove field',
              icon: const Icon(Icons.close, size: 16),
              visualDensity: VisualDensity.compact,
              onPressed: onRemove,
            ),
        ],
      ),
    );
  }
}
