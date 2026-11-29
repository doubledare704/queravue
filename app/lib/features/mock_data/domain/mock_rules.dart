import 'package:fixnum/fixnum.dart';
import 'package:protobuf/well_known_types/google/protobuf/struct.pbenum.dart'
    show NullValue;

import '../../../core_client/gen/queravue/v1/mockdata.pb.dart' as pb;
import '../../../core_client/gen/queravue/v1/query.pb.dart' as query_pb;
import '../../../core_client/gen/queravue/v1/schema.pb.dart' as schema_pb;

enum MockRuleKind {
  faker('Faker'),
  sequence('Sequence'),
  intRange('Integer range'),
  floatRange('Float range'),
  decimalRange('Decimal range'),
  timeRange('Date range'),
  weightedValues('Weighted values'),
  constant('Constant'),
  pattern('Pattern'),
  foreignKey('Foreign key'),
  document('Document'),
  array('Array'),
  skip('Skip (server default)');

  const MockRuleKind(this.label);

  final String label;

  static MockRuleKind? of(pb.MockColumnRule rule) => switch (rule.whichRule()) {
    pb.MockColumnRule_Rule.faker => faker,
    pb.MockColumnRule_Rule.sequence => sequence,
    pb.MockColumnRule_Rule.intRange => intRange,
    pb.MockColumnRule_Rule.floatRange => floatRange,
    pb.MockColumnRule_Rule.decimalRange => decimalRange,
    pb.MockColumnRule_Rule.timeRange => timeRange,
    pb.MockColumnRule_Rule.weightedValues => weightedValues,
    pb.MockColumnRule_Rule.constant => constant,
    pb.MockColumnRule_Rule.pattern => pattern,
    pb.MockColumnRule_Rule.foreignKey => foreignKey,
    pb.MockColumnRule_Rule.document => document,
    pb.MockColumnRule_Rule.array => array,
    pb.MockColumnRule_Rule.skip => skip,
    pb.MockColumnRule_Rule.notSet => null,
  };

  bool get isNested => this == document || this == array;
}

const _twoYears = Duration(days: 730);

String _defaultFakerKind(List<String> fakerKinds) =>
    fakerKinds.contains('name') ? 'name' : fakerKinds.firstOrNull ?? 'name';

/// The rule for [kind] with the column's name, null ratio and unique flag
/// kept and a body that generates something valid at once.
pb.MockColumnRule changeRuleKind(
  pb.MockColumnRule rule,
  MockRuleKind kind, {
  required List<String> fakerKinds,
  required DateTime now,
  schema_pb.TableRef? parentTable,
}) {
  final next = rule.deepCopy();
  switch (kind) {
    case MockRuleKind.faker:
      next.faker = pb.FakerRule(kind: _defaultFakerKind(fakerKinds));
    case MockRuleKind.sequence:
      next.sequence = pb.SequenceRule(start: Int64(1), step: Int64(1));
    case MockRuleKind.intRange:
      next.intRange = pb.IntRangeRule(min: Int64(0), max: Int64(1000));
    case MockRuleKind.floatRange:
      next.floatRange = pb.FloatRangeRule(min: 0, max: 1000);
    case MockRuleKind.decimalRange:
      next.decimalRange = pb.DecimalRangeRule(min: '0', max: '1000', scale: 2);
    case MockRuleKind.timeRange:
      next.timeRange = pb.TimeRangeRule(
        fromMs: Int64(now.subtract(_twoYears).millisecondsSinceEpoch),
        toMs: Int64(now.millisecondsSinceEpoch),
      );
    case MockRuleKind.weightedValues:
      next.weightedValues = pb.WeightedValuesRule(
        values: [textValue('a'), textValue('b')],
      );
    case MockRuleKind.constant:
      next.constant = pb.ConstantRule(value: textValue(''));
    case MockRuleKind.pattern:
      next.pattern = pb.PatternRule(pattern: '###-??');
    case MockRuleKind.foreignKey:
      next.foreignKey = pb.ForeignKeyRule(
        parent: parentTable ?? schema_pb.TableRef(),
        parentColumn: 'id',
      );
    case MockRuleKind.document:
      next.document = pb.DocumentRule();
    case MockRuleKind.array:
      next.array = pb.ArrayRule(
        minLength: 1,
        maxLength: 3,
        element: pb.MockColumnRule(
          faker: pb.FakerRule(kind: _defaultFakerKind(fakerKinds)),
        ),
      );
    case MockRuleKind.skip:
      next.skip = pb.SkipRule();
  }
  return next;
}

query_pb.Value textValue(String text) => query_pb.Value(textValue: text);

/// Text a value is shown as: strings that read as another type are quoted.
String valueText(query_pb.Value value) => switch (value.whichKind()) {
  query_pb.Value_Kind.nullValue || query_pb.Value_Kind.notSet => 'null',
  query_pb.Value_Kind.boolValue => '${value.boolValue}',
  query_pb.Value_Kind.intValue => '${value.intValue}',
  query_pb.Value_Kind.doubleValue => '${value.doubleValue}',
  query_pb.Value_Kind.decimalValue => value.decimalValue,
  query_pb.Value_Kind.textValue =>
    _readsAsOtherType(value.textValue)
        ? '"${value.textValue}"'
        : value.textValue,
  query_pb.Value_Kind.jsonValue => value.jsonValue,
  query_pb.Value_Kind.uuidValue => value.uuidValue,
  _ => '',
};

final _intText = RegExp(r'^-?\d{1,18}$');
final _doubleText = RegExp(r'^-?\d+\.\d+$');

bool _readsAsOtherType(String text) =>
    text == 'null' ||
    text == 'true' ||
    text == 'false' ||
    _intText.hasMatch(text) ||
    _doubleText.hasMatch(text) ||
    (text.length >= 2 && text.startsWith('"') && text.endsWith('"'));

/// The value typed [text] stands for: null, booleans and numbers by their
/// spelling, anything else (or a quoted string) as text.
query_pb.Value parseValueText(String text) {
  if (text == 'null') return query_pb.Value(nullValue: NullValue.NULL_VALUE);
  if (text == 'true') return query_pb.Value(boolValue: true);
  if (text == 'false') return query_pb.Value(boolValue: false);
  if (_intText.hasMatch(text)) {
    return query_pb.Value(intValue: Int64.parseInt(text));
  }
  if (_doubleText.hasMatch(text)) {
    return query_pb.Value(doubleValue: double.parse(text));
  }
  if (text.length >= 2 && text.startsWith('"') && text.endsWith('"')) {
    return textValue(text.substring(1, text.length - 1));
  }
  return textValue(text);
}

/// "a=3, b=1" style text of a weighted list; weights default to 1.
String weightedText(pb.WeightedValuesRule rule) => [
  for (var i = 0; i < rule.values.length; i++)
    i < rule.weights.length
        ? '${valueText(rule.values[i])}=${_trim(rule.weights[i])}'
        : valueText(rule.values[i]),
].join(', ');

String _trim(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toString();

/// Parses `value=weight, value, ...`; null if a weight is not a positive
/// number.
({List<query_pb.Value> values, List<double> weights})? parseWeightedText(
  String text,
) {
  final values = <query_pb.Value>[];
  final weights = <double>[];
  var weighted = false;
  for (final part in text.split(',')) {
    final item = part.trim();
    if (item.isEmpty) continue;
    final eq = item.lastIndexOf('=');
    final weight = eq > 0
        ? double.tryParse(item.substring(eq + 1).trim())
        : null;
    if (eq > 0 && weight != null) {
      if (weight <= 0) return null;
      weighted = true;
      values.add(parseValueText(item.substring(0, eq).trim()));
      weights.add(weight);
    } else {
      values.add(parseValueText(item));
      weights.add(1);
    }
  }
  return (values: values, weights: weighted ? weights : const []);
}
