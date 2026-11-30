import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/gen/queravue/v1/explain.pb.dart';
import 'package:queravue/features/connections/application/connections_controller.dart';
import 'package:queravue/features/editor/application/editor_tabs.dart';
import 'package:queravue/features/explain/application/explain_actions.dart';
import 'package:queravue/features/explain/application/plan_controller.dart';
import 'package:queravue/features/explain/data/explain_repository.dart';
import 'package:queravue/features/explain/data/plan_files.dart';
import 'package:queravue/features/explain/domain/plan_file.dart';
import 'package:queravue/features/workspace/application/tab_files.dart';
import 'package:queravue/features/workspace/domain/workspace_models.dart';

import '../../support/fake_query_repository.dart';
import '../../support/shell_workspace_fakes.dart';
import 'fake_explain_repository.dart';
import 'plan_fixture.dart';

const _saved = FilePath('ws', 'plans/orders.plan.json');

typedef _Env = ({
  ProviderContainer container,
  FakeWorkspaceRepository workspace,
  FakeQueryRepository query,
  FakeExplainRepository explain,
});

Future<_Env> _env({Map<String, String> files = const {}}) async {
  final workspace = FakeWorkspaceRepository(files: files);
  final query = FakeQueryRepository();
  final explain = FakeExplainRepository();
  final container = ProviderContainer(
    overrides: [
      ...shellOverrides(
        shell: FakeShellRepository(),
        workspace: workspace,
        query: query,
      ),
      explainRepositoryProvider.overrideWithValue(explain),
    ],
  );
  addTearDown(container.dispose);
  await container.read(connectionsControllerProvider.future);
  return (
    container: container,
    workspace: workspace,
    query: query,
    explain: explain,
  );
}

Future<OpenOutcome> _open(_Env env, FilePath file) =>
    env.container.read(fileOpenerProvider).open(file);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('open', () {
    test(
      'a plan file opens read-only without a session or explain call',
      () async {
        final env = await _env(files: {_saved.path: sqlPlanFile().encode()});
        env.container.read(selectedConnectionProvider.notifier).select('c2');

        final tabId = (await _open(env, _saved) as Opened).tabId;

        final tab = env.container.read(editorTabsProvider).tabs.single;
        expect(tab.id, tabId);
        expect(tab.isPlan, isTrue);
        expect(tab.title, 'orders');
        expect(tab.connectionId, 'c2');
        final state = env.container.read(planControllerProvider(tabId));
        expect(state.isReadOnly, isTrue);
        expect(state.file, _saved);
        expect(state.mode, explainAnalyze);
        expect(state.modes, isEmpty);
        expect(state.plan!.plan.root.id, 'merge');

        await env.container
            .read(planControllerProvider(tabId).notifier)
            .run(explainAnalyze);
        expect(env.query.openSessions, 0);
        expect(env.explain.sessions, isEmpty);
        expect(env.explain.requests, isEmpty);
      },
    );

    test('without a selected connection the first one hosts the tab', () async {
      final env = await _env(files: {_saved.path: sqlPlanFile().encode()});
      await _open(env, _saved);
      expect(
        env.container.read(editorTabsProvider).tabs.single.connectionId,
        'c1',
      );
      expect(env.container.read(selectedConnectionProvider), 'c1');
    });

    test('opening the same file again focuses its tab', () async {
      final env = await _env(files: {_saved.path: sqlPlanFile().encode()});
      final first = (await _open(env, _saved) as Opened).tabId;
      final second = (await _open(env, _saved) as Opened).tabId;
      expect(second, first);
      expect(env.container.read(editorTabsProvider).tabs, hasLength(1));
    });

    for (final (reason, content, message) in [
      ('malformed', '{"format":', 'not valid JSON'),
      (
        'from a newer version',
        '{"format":"queravue.plan","version":9}',
        'newer Queravue',
      ),
    ]) {
      test('a $reason file fails with a message and opens no tab', () async {
        final env = await _env(files: {_saved.path: content});
        final outcome = await _open(env, _saved);
        expect((outcome as OpenFailed).message, contains(message));
        expect(env.container.read(editorTabsProvider).tabs, isEmpty);
      });
    }

    test('a missing file fails with a message', () async {
      final env = await _env();
      final outcome = await _open(env, _saved);
      expect((outcome as OpenFailed).message, contains('does not exist'));
    });

    test('saved plans are listed from the plans folder', () async {
      final env = await _env(
        files: {
          _saved.path: sqlPlanFile().encode(),
          'plans/notes.txt': 'x',
          'other/b.plan.json': sqlPlanFile().encode(),
        },
      );
      expect(await env.container.read(planFilesProvider).listSaved(), [_saved]);
    });
  });

  group('save', () {
    Future<(String, PlanController)> liveTab(_Env env) async {
      final tab = env.container
          .read(editorTabsProvider.notifier)
          .restoreTab(
            connectionId: 'c2',
            kind: TabKind.plan,
            title: 'Query plan',
          );
      final controller = env.container.read(
        planControllerProvider(tab.id).notifier,
      );
      await controller.load((
        connectionId: 'c2',
        target: ExplainTarget(sql: SqlExplainTarget(text: 'SELECT 1')),
      ), explainEstimate);
      return (tab.id, controller);
    }

    test(
      'a live plan is written as a plan file that reopens read-only',
      () async {
        final env = await _env();
        final (_, controller) = await liveTab(env);
        final files = env.container.read(planFilesProvider);

        final outcome = await files.save(
          const FilePath('ws', 'plans/one'),
          controller.snapshot!,
        );

        expect((outcome as PlanSaved).file.path, 'plans/one.plan.json');
        final written = PlanFile.decode(
          env.workspace.contents['plans/one.plan.json']!,
        );
        expect(written.target.sql.text, 'SELECT 1');
        expect(written.mode, explainEstimate);
        expect(written.plan, fixturePlan(mode: explainEstimate));

        final reopened = await _open(env, outcome.file) as Opened;
        expect(
          env.container.read(planControllerProvider(reopened.tabId)).isReadOnly,
          isTrue,
        );
      },
    );

    test('an existing file is reported, then replaced on request', () async {
      final env = await _env(files: {_saved.path: 'old'});
      final (_, controller) = await liveTab(env);
      final files = env.container.read(planFilesProvider);

      final first = await files.save(_saved, controller.snapshot!);
      expect(first, isA<PlanFileExists>());
      expect(env.workspace.contents[_saved.path], 'old');

      final second = await files.save(
        _saved,
        controller.snapshot!,
        overwrite: true,
      );
      expect(second, isA<PlanSaved>());
      expect(env.workspace.writes.single.force, isTrue);
      expect(
        PlanFile.decode(env.workspace.contents[_saved.path]!).mode,
        explainEstimate,
      );
    });

    test('there is nothing to save before a plan arrives', () async {
      final env = await _env();
      final tab = env.container
          .read(editorTabsProvider.notifier)
          .restoreTab(
            connectionId: 'c2',
            kind: TabKind.plan,
            title: 'Query plan',
          );
      expect(
        env.container.read(planControllerProvider(tab.id).notifier).snapshot,
        isNull,
      );
    });

    test('Save plan is offered only on a plan tab that shows a plan', () async {
      final env = await _env(files: {_saved.path: sqlPlanFile().encode()});
      bool enabled() => canSaveActivePlan(env.container.read);
      expect(enabled(), isFalse);
      await _open(env, _saved);
      expect(enabled(), isTrue);
    });
  });
}
