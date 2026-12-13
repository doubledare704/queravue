import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/dashboard/application/dashboard_controller.dart';
import 'package:queravue/features/dashboard/data/dashboard_repository.dart';
import 'package:queravue/features/dashboard/data/fake_dashboard_repository.dart';
import 'package:queravue/features/dashboard/domain/dashboard_models.dart';

DashboardTile _tile(String id, {String title = 'Tile'}) => DashboardTile(
  id: id,
  title: title,
  source: const TileSource(
    connection: 'c1',
    query: InlineQuerySource('SELECT 1'),
  ),
  chart: const TableChartSpec(),
);

void main() {
  late FakeDashboardRepository repo;
  late ProviderContainer container;
  late DashboardController ctl;

  setUp(() {
    repo = FakeDashboardRepository();
    container = ProviderContainer(
      overrides: [dashboardRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    container.listen(dashboardControllerProvider('d1'), (_, _) {});
    ctl = container.read(dashboardControllerProvider('d1').notifier);
  });

  DashboardState state() => container.read(dashboardControllerProvider('d1'));

  test('load populates state, hash, and clears dirty', () async {
    repo.putDashboard(
      'ws',
      'ops.qvdash.json',
      Dashboard(title: 'Ops', tiles: [_tile('t1')]),
    );

    final ok = await ctl.load('ws', 'ops.qvdash.json');
    expect(ok, isTrue);
    expect(state().phase, DashboardPhase.ready);
    expect(state().dashboard.title, 'Ops');
    expect(state().savedHash, isNotEmpty);
    expect(state().isDirty, isFalse);
    expect(state().readOnly, isFalse);
  });

  test('load failure sets failed phase and error', () async {
    final ok = await ctl.load('ws', 'missing.qvdash.json');
    expect(ok, isFalse);
    expect(state().phase, DashboardPhase.failed);
    expect(state().loadError?.kind, DashboardErrorKind.notFound);
  });

  test('dirty tracking tracks edits and clears on revert or save', () async {
    repo.putDashboard('ws', 'ops.qvdash.json', Dashboard(title: 'Ops'));
    await ctl.load('ws', 'ops.qvdash.json');

    ctl.setTitle('Ops 2');
    expect(state().isDirty, isTrue);

    ctl.setTitle('Ops');
    expect(state().isDirty, isFalse);

    ctl.setRefreshInterval(30);
    expect(state().isDirty, isTrue);

    final outcome = await ctl.save();
    expect(outcome, isA<DashboardSaveSaved>());
    expect(state().isDirty, isFalse);
    expect(
      repo.storedDashboard('ws', 'ops.qvdash.json')!.refreshIntervalSeconds,
      30,
    );
  });

  test(
    'read-only future version shows banner and blocks edits and save',
    () async {
      repo.putDashboard(
        'ws',
        'future.qvdash.json',
        Dashboard(formatVersion: 2, title: 'Future', tiles: [_tile('t1')]),
        readOnly: true,
      );

      await ctl.load('ws', 'future.qvdash.json');
      expect(state().readOnly, isTrue);
      expect(state().showReadOnlyBanner, isTrue);
      expect(state().canEdit, isFalse);
      expect(state().canSave, isFalse);

      ctl.setTitle('Mutated');
      expect(ctl.addTile(_tile('t2')), isNull);
      expect(ctl.removeTile('t1'), isFalse);
      expect(state().dashboard.title, 'Future');
      expect(state().dashboard.tiles, hasLength(1));

      final outcome = await ctl.save();
      expect(
        outcome,
        isA<DashboardSaveFailed>().having(
          (f) => f.failure.kind,
          'kind',
          DashboardErrorKind.unsupportedVersion,
        ),
      );

      ctl.dismissReadOnlyBanner();
      expect(state().showReadOnlyBanner, isFalse);
      expect(state().readOnly, isTrue);
    },
  );

  test(
    'tile CRUD supports add, auto-id, update, upsert, remove, and max 64',
    () {
      ctl.initNew(rootId: 'ws', path: 'new.qvdash.json', title: 'New');
      expect(state().isDirty, isFalse);

      final added = ctl.addTile(_tile(''));
      expect(added, isNotNull);
      expect(added!.id, isNotEmpty);
      expect(state().isDirty, isTrue);
      expect(state().dashboard.tiles, hasLength(1));

      expect(ctl.updateTile(added.copyWith(title: 'Renamed')), isTrue);
      expect(state().tileById(added.id)?.title, 'Renamed');

      final upserted = ctl.upsertTile(_tile('custom', title: 'Custom'));
      expect(upserted?.id, 'custom');
      expect(state().dashboard.tiles, hasLength(2));

      expect(
        ctl.upsertTile(_tile('custom', title: 'Custom 2'))?.title,
        'Custom 2',
      );
      expect(state().dashboard.tiles, hasLength(2));

      expect(ctl.removeTile(added.id), isTrue);
      expect(ctl.removeTile('missing'), isFalse);
      expect(state().dashboard.tiles.map((t) => t.id), ['custom']);

      for (var i = 0; i < 63; i++) {
        expect(ctl.addTile(_tile('fill-$i')), isNotNull);
      }
      expect(state().dashboard.tiles, hasLength(DashboardLimits.maxTiles));
      expect(ctl.addTile(_tile('overflow')), isNull);
      expect(state().saveError?.kind, DashboardErrorKind.invalid);
    },
  );

  test('save conflict resolves via keepMine or reload', () async {
    repo.putDashboard('ws', 'ops.qvdash.json', Dashboard(title: 'Initial'));
    await ctl.load('ws', 'ops.qvdash.json');

    ctl.setTitle('Mine');
    repo.editExternally('ws', 'ops.qvdash.json', Dashboard(title: 'Theirs'));

    final conflictOutcome = await ctl.save();
    expect(conflictOutcome, isA<DashboardSaveConflict>());
    expect(state().hasConflict, isTrue);
    expect(state().conflict!.deletedOnDisk, isFalse);

    // Reload replaces local edits with disk version.
    expect(await ctl.reload(), isTrue);
    expect(state().hasConflict, isFalse);
    expect(state().dashboard.title, 'Theirs');
    expect(state().isDirty, isFalse);

    // Trigger conflict again, then resolve with keepMine.
    ctl.setTitle('Mine wins');
    repo.editExternally('ws', 'ops.qvdash.json', Dashboard(title: 'Theirs 2'));
    expect(await ctl.save(), isA<DashboardSaveConflict>());

    final kept = await ctl.keepMine();
    expect(kept, isA<DashboardSaveSaved>());
    expect(state().hasConflict, isFalse);
    expect(state().isDirty, isFalse);
    expect(repo.storedDashboard('ws', 'ops.qvdash.json')?.title, 'Mine wins');
  });

  test('conflict on deleted file allows keepMine to recreate', () async {
    repo.putDashboard('ws', 'ops.qvdash.json', Dashboard(title: 'Initial'));
    await ctl.load('ws', 'ops.qvdash.json');

    ctl.setTitle('Recreated');
    repo.deleteExternally('ws', 'ops.qvdash.json');

    final outcome = await ctl.save();
    expect(outcome, isA<DashboardSaveConflict>());
    expect(state().conflict!.deletedOnDisk, isTrue);

    final kept = await ctl.keepMine();
    expect(kept, isA<DashboardSaveSaved>());
    expect(repo.hasDashboard('ws', 'ops.qvdash.json'), isTrue);
    expect(repo.storedDashboard('ws', 'ops.qvdash.json')?.title, 'Recreated');
  });

  test('createFromStarter creates and loads dashboard', () async {
    final ok = await ctl.createFromStarter(
      starterId: 'postgres-activity',
      connectionId: 'c1',
      rootId: 'ws',
    );
    expect(ok, isTrue);
    expect(state().path, 'postgres-activity.qvdash.json');
    expect(state().dashboard.title, 'PostgreSQL activity');
    expect(state().dashboard.tiles, hasLength(1));
  });
}
