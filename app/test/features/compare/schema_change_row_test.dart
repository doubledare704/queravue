import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/gen/queravue/v1/compare.pb.dart' as pb;
import 'package:queravue/core_client/gen/queravue/v1/compare.pbenum.dart'
    as pbenum;
import 'package:queravue/core_client/gen/queravue/v1/design.pb.dart' as design;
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

  test('a possible rename keeps the id of its paired change', () {
    final row = schemaRow(
      pb.SchemaChangeItem(
        id: 'drop_column:people.name',
        risk: pbenum.ChangeRisk.CHANGE_RISK_DESTRUCTIVE,
        possibleRenameWith: 'add_column:people.full_name',
        change: design.SchemaChange(
          dropColumn: design.DropColumn(name: 'name'),
        ),
      ),
    );

    expect(row.isPossibleRename, isTrue);
    expect(row.possibleRenameWith, 'add_column:people.full_name');
    expect(row.column, 'name');
    expect(row.dropsColumn, isTrue);
  });

  test('an added column keeps its name without the type', () {
    final row = schemaRow(
      pb.SchemaChangeItem(
        id: 'add_column:people.full_name',
        change: design.SchemaChange(
          addColumn: design.AddColumn(
            column: design.ColumnSpec(name: 'full_name', typeName: 'text'),
          ),
        ),
      ),
    );

    expect(row.column, 'full_name');
    expect(row.dropsColumn, isFalse);
  });

  test('a change without a pair is not a possible rename', () {
    final row = schemaRow(pb.SchemaChangeItem(id: 'drop_column:people.age'));

    expect(row.isPossibleRename, isFalse);
  });
}
