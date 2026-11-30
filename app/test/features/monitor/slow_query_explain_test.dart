import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/monitor/application/slow_query_explain.dart';
import 'package:queravue/features/monitor/domain/monitor_models.dart';

SlowQueryExplainRoute route(
  SlowQueryEntry query, {
  bool canExplain = true,
  bool isSql = true,
}) => routeSlowQueryExplain(
  query: query,
  canExplain: canExplain,
  isSqlConnection: isSql,
);

void main() {
  group('SQL slow queries', () {
    test('a sample is explained as is, in its database', () {
      final result = route(
        const SlowQueryEntry(
          fingerprint: 'f',
          text: r'SELECT * FROM t WHERE a = $1',
          sample: 'SELECT * FROM t WHERE a = 7',
          database: 'shop',
        ),
      );
      final target = (result as ExplainInPlanView).target.sql;
      expect(target.text, 'SELECT * FROM t WHERE a = 7');
      expect(target.database, 'shop');
    });

    test(
      'normalised text with placeholders opens the editor with a notice',
      () {
        for (final text in [
          r'SELECT * FROM t WHERE a = $1',
          'SELECT * FROM t WHERE a = ?',
        ]) {
          final result = route(SlowQueryEntry(fingerprint: 'f', text: text));
          expect((result as OpenInEditor).notice, normalisedTextNotice);
        }
      },
    );

    test('text without placeholders is explained when no sample exists', () {
      final result = route(
        const SlowQueryEntry(fingerprint: 'f', text: 'SELECT count(*) FROM t'),
      );
      expect(
        (result as ExplainInPlanView).target.sql.text,
        'SELECT count(*) FROM t',
      );
    });

    test('without the explain capability the editor opens silently', () {
      final result = route(
        const SlowQueryEntry(
          fingerprint: 'f',
          text: 'SELECT 1',
          sample: 'SELECT 1',
        ),
        canExplain: false,
      );
      expect((result as OpenInEditor).notice, isNull);
    });
  });

  group('placeholder detection', () {
    test('ignores literals, comments and JSONB operators', () {
      for (final sql in [
        r"SELECT '$10', 'why?' FROM t",
        'SELECT 1 -- ?',
        'SELECT 1 /* \$1 */',
        r'SELECT $$ ? $$',
        'SELECT data ?| array[\'a\'] FROM t',
        'SELECT x::int FROM t',
      ]) {
        expect(hasPlaceholders(sql), isFalse, reason: sql);
      }
    });

    test('finds numbered, positional and named placeholders', () {
      for (final sql in [
        r'SELECT * FROM t WHERE a = $1',
        'SELECT * FROM t WHERE a = ?',
        'SELECT * FROM t WHERE a = :id',
        'SELECT * FROM t WHERE a = @p1',
      ]) {
        expect(hasPlaceholders(sql), isTrue, reason: sql);
      }
    });
  });

  group('Mongo slow queries', () {
    SlowQueryEntry profiler(String command, {String collection = 'orders'}) =>
        SlowQueryEntry(
          fingerprint: 'f',
          text: command,
          sample: command,
          database: 'shop',
          collection: collection,
          source: SlowQuerySourceKind.profiler,
        );

    test('a profiler find becomes a MongoExplainTarget', () {
      final result = route(
        profiler(
          jsonEncode({
            'find': 'orders',
            'filter': {'status': 'new'},
            'sort': {'at': -1},
            r'$db': 'shop',
            'lsid': {'id': 'x'},
          }),
        ),
        isSql: false,
      );
      final mongo = (result as ExplainInPlanView).target.mongo;
      expect(mongo.database, 'shop');
      expect(mongo.collection, 'orders');
      expect(mongo.command, 'find');
      expect(jsonDecode(mongo.bodyJson), {
        'filter': {'status': 'new'},
        'sort': {'at': -1},
      });
    });

    test('a currentOp aggregate keeps its pipeline', () {
      final result = route(
        profiler(
          jsonEncode({
            'aggregate': 'orders',
            'pipeline': [
              {
                r'$match': {'a': 1},
              },
            ],
          }),
          collection: '',
        ),
        isSql: false,
      );
      final mongo = (result as ExplainInPlanView).target.mongo;
      expect(mongo.collection, 'orders');
      expect(mongo.command, 'aggregate');
      expect(jsonDecode(mongo.bodyJson)['pipeline'], hasLength(1));
    });

    test(
      'an entry that is not an explainable command falls back to the shell',
      () {
        expect(
          route(profiler('{"insert":"orders"}'), isSql: false),
          isA<OpenInEditor>(),
        );
        expect(route(profiler('not json'), isSql: false), isA<OpenInEditor>());
      },
    );

    test('without the explain capability the shell opens', () {
      expect(
        route(profiler('{"find":"orders"}'), canExplain: false, isSql: false),
        isA<OpenInEditor>(),
      );
    });
  });
}
