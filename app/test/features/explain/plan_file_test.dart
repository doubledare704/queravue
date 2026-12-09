import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/gen/queravue/v1/explain.pb.dart';
import 'package:queravue/features/explain/application/plan_controller.dart';
import 'package:queravue/features/explain/domain/plan_file.dart';

import 'plan_fixture.dart';

String withField(String key, Object? value) {
  final json = sqlPlanFile().toJson()..[key] = value;
  return jsonEncode(json);
}

void main() {
  test('a SQL plan survives encode and decode unchanged', () {
    final original = sqlPlanFile();
    final decoded = PlanFile.decode(original.encode());
    expect(decoded.mode, explainAnalyze);
    expect(decoded.target, original.target);
    expect(decoded.plan, original.plan);
    expect(decoded.plan.findings.first.message, contains('fetching'));
  });

  test('the engine id survives encode and decode and is optional', () {
    final original = sqlPlanFile();
    expect(PlanFile.decode(original.encode()).engine, isNull);
    final withEngine = PlanFile(
      target: original.target,
      mode: original.mode,
      plan: original.plan,
      engine: 'postgres',
    );
    expect(PlanFile.decode(withEngine.encode()).engine, 'postgres');
  });

  test('a Mongo target survives encode and decode unchanged', () {
    final original = PlanFile(
      target: ExplainTarget(
        mongo: MongoExplainTarget(
          database: 'shop',
          collection: 'orders',
          command: 'find',
          bodyJson: '{"filter":{"status":"open"}}',
        ),
      ),
      mode: explainEstimate,
      plan: fixturePlan(mode: explainEstimate),
    );
    final decoded = PlanFile.decode(original.encode());
    expect(decoded.target, original.target);
    expect(decoded.mode, explainEstimate);
  });

  test('the file names its format and version and uses proto JSON names', () {
    final json = jsonDecode(sqlPlanFile().encode()) as Map<String, Object?>;
    expect(json['format'], planFileFormat);
    expect(json['version'], planFileVersion);
    expect(json['mode'], 'EXPLAIN_MODE_ANALYZE');
    expect((json['plan']! as Map)['root'], isA<Map<String, Object?>>());
    expect((json['plan']! as Map)['executionMs'], 18.4);
  });

  test('unknown fields from a later minor change are ignored', () {
    final json = sqlPlanFile().toJson();
    (json['plan']! as Map<String, Object?>)['futureField'] = 1;
    expect(PlanFile.decode(jsonEncode(json)).plan.root.id, 'merge');
  });

  for (final (reason, text, message) in [
    ('not JSON', '{plan', 'not valid JSON'),
    ('a JSON array', '[]', 'not a Queravue plan file'),
    ('another format', withField('format', 'other'), 'not a Queravue plan'),
    ('a newer version', withField('version', 2), 'newer Queravue'),
    ('no version', withField('version', null), 'unsupported plan file'),
    ('an unknown mode', withField('mode', 'EXPLAIN_MODE_X'), 'unknown explain'),
    (
      'an unspecified mode',
      withField('mode', 'EXPLAIN_MODE_UNSPECIFIED'),
      'unknown explain',
    ),
    ('no plan', withField('plan', null), 'missing its plan'),
    ('no target', withField('target', 'x'), 'missing its plan'),
    ('an empty plan', withField('plan', <String, Object?>{}), 'empty plan'),
    (
      'a malformed plan',
      withField('plan', {
        'root': {'estimatedRows': 'many'},
      }),
      'malformed plan',
    ),
  ]) {
    test('a file with $reason is rejected with a clear message', () {
      expect(
        () => PlanFile.decode(text, name: 'q.plan.json'),
        throwsA(
          isA<PlanFileFailure>()
              .having((e) => e.message, 'message', contains(message))
              .having((e) => e.message, 'message', startsWith('q.plan.json')),
        ),
      );
    });
  }

  test('names and paths gain the extension once', () {
    expect(withPlanFileExtension('plans/slow'), 'plans/slow.plan.json');
    expect(withPlanFileExtension('a.plan.json'), 'a.plan.json');
    expect(planFileNameOf('slow.plan.json'), 'slow');
  });
}
