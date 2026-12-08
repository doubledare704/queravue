import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/gen/queravue/v1/compare.pb.dart' as pb;
import 'package:queravue/core_client/gen/queravue/v1/compare.pbenum.dart'
    as pbenum;
import 'package:queravue/features/compare/data/compare_repository.dart';
import 'package:queravue/features/compare/domain/compare_models.dart';

void main() {
  test('a change-less unsupported item reads as its reason', () {
    final row = schemaRow(
      pb.SchemaChangeItem(
        id: 'unsupported:families',
        risk: pbenum.ChangeRisk.CHANGE_RISK_UNSUPPORTED,
        reason: 'schemas of different families (postgres and mysql) cannot be compared',
      ),
    );

    expect(row.summary, contains('different families'));
    expect(row.risk, ChangeRisk.unsupported);
    expect(row.isSelectable, isFalse);
  });
}
