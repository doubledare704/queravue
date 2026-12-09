import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/gen/queravue/v1/tasks.pbenum.dart'
    as pbenum;
import 'package:queravue/features/connections/domain/models.dart';
import 'package:queravue/features/tasks/data/job_draft_mapper.dart';
import 'package:queravue/features/tasks/domain/sync_engines.dart';
import 'package:queravue/features/tasks/domain/task_models.dart';

const _pgA = ConnectionProfile(id: 'a', name: 'PgA', engineId: 'postgres');
const _pgB = ConnectionProfile(id: 'b', name: 'PgB', engineId: 'postgres');
const _mongo = ConnectionProfile(id: 'm', name: 'Mongo', engineId: 'mongodb');
const _mysql = ConnectionProfile(id: 'y', name: 'My', engineId: 'mysql');
const _all = [_pgA, _pgB, _mongo, _mysql];

void main() {
  test('sources are the engines a sync can read', () {
    expect(syncSourceChoices(_all), [_pgA, _pgB, _mongo]);
  });

  test('targets share the source engine and exclude the source', () {
    expect(syncTargetChoices(_all, 'a'), [_pgB]);
    expect(syncTargetChoices(_all, 'm'), isEmpty);
  });

  test('without a source every sync-capable connection is a target', () {
    expect(syncTargetChoices(_all, ''), [_pgA, _pgB, _mongo]);
  });

  test('the compare job kind survives the capability mapping', () {
    expect(jobKindFromProto(pbenum.JobKind.JOB_KIND_COMPARE), JobKind.compare);
    expect(
      jobKindFromProto(pbenum.JobKind.JOB_KIND_UNSPECIFIED),
      JobKind.unspecified,
    );
  });
}
