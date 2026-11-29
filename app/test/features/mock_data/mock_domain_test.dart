import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/gen/queravue/v1/mockdata.pb.dart' as pb;
import 'package:queravue/features/mock_data/domain/mock_models.dart';
import 'package:queravue/features/mock_data/domain/mock_rules.dart';
import 'package:queravue/features/mock_data/domain/mock_spec_edit.dart';
import 'package:queravue/features/mock_data/domain/saved_mock_spec.dart';

import 'fake_mock_data.dart';

List<String> _names(pb.MockSpec spec) => [
  for (final t in spec.targets) targetName(t.target),
];

void main() {
  group('orderByForeignKeys', () {
    test('puts parents first and keeps the rest in place', () {
      final spec = pb.MockSpec(
        targets: [
          tableTarget_('items', [foreignKeyRule('order_id', 'orders')]),
          tableTarget_('audit', [sequenceRule('id')]),
          tableTarget_('orders', [foreignKeyRule('customer_id', 'customers')]),
          tableTarget_('customers', [sequenceRule('id')]),
        ],
      );

      expect(_names(orderByForeignKeys(spec)), [
        'audit',
        'customers',
        'orders',
        'items',
      ]);
    });

    test('ignores keys that are always NULL or read existing rows', () {
      final spec = pb.MockSpec(
        targets: [
          tableTarget_('a', [foreignKeyRule('b_id', 'b')..nullRatio = 1]),
          tableTarget_('b', [foreignKeyRule('a_id', 'a')]),
        ],
      );

      expect(_names(orderByForeignKeys(spec)), ['a', 'b']);
    });

    test('leaves an unbroken cycle at the end instead of looping', () {
      final spec = pb.MockSpec(
        targets: [
          tableTarget_('a', [foreignKeyRule('b_id', 'b')]),
          tableTarget_('b', [foreignKeyRule('a_id', 'a')]),
          tableTarget_('c', [sequenceRule('id')]),
        ],
      );

      expect(_names(orderByForeignKeys(spec)), ['c', 'a', 'b']);
    });
  });

  group('cycles', () {
    final cycle = pb.MockCycle(
      edges: [
        cycleEdge('a', 'b', 'a_b_fk', nullable: true),
        cycleEdge('b', 'a', 'b_a_fk'),
      ],
    );

    pb.MockSpec cyclic() => pb.MockSpec(
      targets: [
        tableTarget_('a', [foreignKeyRule('b_id', 'b')]),
        tableTarget_('b', [foreignKeyRule('a_id', 'a')]),
      ],
    );

    test('is open while every key is generated', () {
      expect(openCycles(cyclic(), [cycle]), hasLength(1));
    });

    test('closes when one table is left out', () {
      expect(
        openCycles(removeTarget(cyclic(), 't:.public.b'), [cycle]),
        isEmpty,
      );
    });

    test('closes when one edge is set to NULL', () {
      final spec = breakEdgeWithNull(cyclic(), cycle.edges.first);

      expect(openCycles(spec, [cycle]), isEmpty);
      expect(spec.targets.first.rules.single.nullRatio, 1);
      expect(
        cyclic().targets.first.rules.single.nullRatio,
        0,
        reason: 'the input is not changed',
      );
    });
  });

  group('rule values', () {
    test('typed text becomes the value it spells', () {
      expect(valueText(parseValueText('null')), 'null');
      expect(parseValueText('true').boolValue, isTrue);
      expect(parseValueText('12').intValue, Int64(12));
      expect(parseValueText('1.5').doubleValue, 1.5);
      expect(parseValueText('"12"').textValue, '12');
      expect(parseValueText('paid').textValue, 'paid');
    });

    test('text that reads as another type is quoted when shown', () {
      expect(valueText(textValue('12')), '"12"');
      expect(valueText(textValue('paid')), 'paid');
    });

    test('weighted text round-trips', () {
      final parsed = parseWeightedText('paid=8, pending=2')!;
      final rule = pb.WeightedValuesRule(
        values: parsed.values,
        weights: parsed.weights,
      );

      expect(weightedText(rule), 'paid=8, pending=2');
    });

    test('a weight that is not positive is refused', () {
      expect(parseWeightedText('a=0, b=1'), isNull);
    });

    test('every kind builds a rule of that kind', () {
      for (final kind in MockRuleKind.values) {
        final rule = changeRuleKind(
          fakerRule('c', 'name')
            ..nullRatio = 0.2
            ..unique = true,
          kind,
          fakerKinds: fakerKinds,
          now: DateTime.utc(2026, 11, 29),
          parentTable: tableRef('p'),
        );

        expect(MockRuleKind.of(rule), kind, reason: kind.name);
        expect(rule.columnOrPath, 'c');
        expect(rule.nullRatio, 0.2);
        expect(rule.unique, isTrue);
      }
    });
  });

  group('saved spec', () {
    test('round-trips seeds above the signed 64-bit range', () {
      final spec = customersAndOrders()
        ..seed = Int64.parseHex('F123456789ABCDEF');
      spec.targets.first.rules.add(
        pb.MockColumnRule(
          columnOrPath: 'tier',
          weightedValues: pb.WeightedValuesRule(
            values: [textValue('gold'), textValue('basic')],
            weights: [1, 9],
          ),
        ),
      );

      final decoded = decodeSavedMockSpec(encodeSavedMockSpec(spec))!;

      expect(decoded, spec);
      expect(
        decoded.seed.toStringUnsigned(),
        BigInt.parse('F123456789ABCDEF', radix: 16).toString(),
      );
    });

    test('anything else is not a spec', () {
      expect(decodeSavedMockSpec('not json'), isNull);
      expect(decodeSavedMockSpec('{"version":2,"spec":{}}'), isNull);
      expect(decodeSavedMockSpec('{"version":1}'), isNull);
    });
  });
}
