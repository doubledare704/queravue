import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/completion/domain/statement_window.dart';
import 'package:queravue/features/documents/domain/models.dart';
import 'package:queravue/features/documents/pipeline_builder/domain/pipeline_stage.dart';
import 'package:queravue/features/explain/domain/mongo_explain_target.dart';

void main() {
  test('find preserves the actual filter, projection, sort and bounds', () {
    final target = mongoFindTarget(
      'shop',
      'orders',
      const FindQuery(
        filter: '{"state":"open"}',
        projection: '{"total":1}',
        sort: '{"total":-1}',
        skip: 30,
        limit: 20,
      ),
    ).mongo;
    expect(target.database, 'shop');
    expect(target.collection, 'orders');
    expect(target.command, 'find');
    expect(jsonDecode(target.bodyJson), {
      'filter': {'state': 'open'},
      'projection': {'total': 1},
      'sort': {'total': -1},
      'skip': 30,
      'limit': 20,
    });
  });

  test('literal shell find preserves cursor modifiers and EJSON types', () {
    final target = shellExplainTarget(
      "db.getCollection('line-items').find({owner: ObjectId('507f1f77bcf86cd799439011')}, {total: 1}).sort({total: -1}).skip(3).limit(8).toArray();",
      'shop',
    ).mongo;
    expect(target.collection, 'line-items');
    expect(jsonDecode(target.bodyJson), {
      'filter': {
        'owner': {r'$oid': '507f1f77bcf86cd799439011'},
      },
      'projection': {'total': 1},
      'sort': {'total': -1},
      'skip': 3,
      'limit': 8,
    });
    expect(
      () => shellExplainTarget('db.orders.find(filter)', 'shop'),
      throwsFormatException,
    );
  });

  test(
    'caret statement includes dollar quoted literals and is not cropped',
    () {
      final sql = "SELECT \$body\$a;b\$body\$ || '${'a' * 24000}'; SELECT 2";
      final statement = sqlStatementWindow(
        sql,
        sql.indexOf('||'),
        bounded: false,
      );
      expect(statement.text, sql.substring(0, sql.lastIndexOf(';')));
    },
  );
  test('caret after a terminator or in its gap uses the preceding SQL', () {
    const first = 'SELECT 1';
    const sql = '$first;  /* gap */  SELECT 2;';
    for (final cursor in [first.length, first.length + 1, sql.indexOf('gap')]) {
      expect(sqlStatementWindow(sql, cursor, bounded: false).text, first);
    }
    expect(
      sqlStatementWindow(sql, sql.length, bounded: false).text.trim(),
      '/* gap */  SELECT 2',
    );
    expect(sqlStatementWindow('SELECT 1;', 9, bounded: false).text, first);
  });

  test('shell caret splitting and parsing ignore leading comments', () {
    const script =
        "// don't split; here\n/* comment */ db.orders.find({active: true});";
    final statement = shellStatementWindow(script, script.length).text;
    final target = shellExplainTarget(statement, 'shop').mongo;
    expect(target.collection, 'orders');
    expect(jsonDecode(target.bodyJson), {
      'filter': {'active': true},
    });
  });

  test('history recognizes database headers and keeps ordinary comments', () {
    for (final name in ['open orders', r'sales\old', 'sales.today']) {
      final target = mongoHistoryExplainTarget(
        '// $name\ndb.orders.find({})',
        'default',
      );
      expect(target.mongo.database, 'default');
    }
    expect(
      mongoHistoryExplainTarget(
        '// shop\r\ndb.orders.find({})',
        'default',
      ).mongo.database,
      'shop',
    );
  });

  test('pipeline rejects enabled invalid stages and skips disabled ones', () {
    final invalid = PipelineStage.unparsed(r'{ $match: externalValue }');
    expect(
      () => mongoPipelineExplainTarget('shop', 'orders', [invalid]),
      throwsFormatException,
    );
    final target = mongoPipelineExplainTarget('shop', 'orders', [
      invalid.copyWith(enabled: false),
    ]);
    expect(jsonDecode(target.mongo.bodyJson), {'pipeline': <Object?>[]});
  });
}
