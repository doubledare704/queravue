import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/completion/domain/statement_window.dart';
import 'package:queravue/features/documents/domain/models.dart';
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
}
