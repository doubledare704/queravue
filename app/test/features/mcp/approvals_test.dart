import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:queravue/core_client/core_connection.dart';
import 'package:queravue/core_client/core_supervisor.dart';
import 'package:queravue/features/command_palette/application/builtin_actions.dart';
import 'package:queravue/features/core_status/core_status_controller.dart';
import 'package:queravue/features/keybindings/application/keybindings_controller.dart';
import 'package:queravue/features/mcp/application/approvals_controller.dart';
import 'package:queravue/features/mcp/data/mcp_repository.dart';
import 'package:queravue/features/mcp/domain/mcp_approval.dart';
import 'package:queravue/features/mcp/presentation/approvals_flows.dart';

import '../../support/builder_golden_comparator.dart';
import '../../support/fake_connections_repository.dart';
import '../../support/fake_mcp.dart';
import '../../support/providers.dart';

Set<String> _capabilities = {'mcp'};

class _Status extends CoreStatusController {
  @override
  CoreStatus build() => CoreConnected(
    CoreInfo(
      version: '0.1.0-dev',
      protocolVersion: 18,
      capabilities: _capabilities,
    ),
  );
}

final _t0 = DateTime(2026, 1, 1, 12);

class _Tabs extends ConsumerStatefulWidget {
  const _Tabs();

  @override
  ConsumerState<_Tabs> createState() => _TabsState();
}

class _TabsState extends ConsumerState<_Tabs> {
  var _other = false;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(_other ? 'other tab' : 'home'),
      TextButton(
        onPressed: () => setState(() => _other = !_other),
        child: const Text('switch'),
      ),
      TextButton(
        onPressed: () => ref
            .read(builtinActionsProvider)
            .firstWhere((a) => a.id == 'mcp.approvals.show')
            .run(context, ref),
        child: const Text('show'),
      ),
    ],
  );
}

void main() {
  late FakeMcpRepository repo;
  late DateTime now;
  late ProviderContainer container;

  setUp(() {
    repo = FakeMcpRepository();
    now = _t0;
    _capabilities = {'mcp'};
  });

  Future<void> pump(
    WidgetTester tester, {
    Brightness brightness = Brightness.light,
    Widget? body,
  }) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final scope = ProviderScope(
      overrides: [
        ...fakeCoreOverrides(FakeConnectionsRepository()),
        coreStatusProvider.overrideWith(_Status.new),
        mcpRepositoryProvider.overrideWithValue(repo),
        approvalsClockProvider.overrideWithValue(() => now),
        approvalsBackoffProvider.overrideWithValue(
          (_) => const Duration(seconds: 1),
        ),
      ],
      child: MaterialApp(
        theme: ThemeData(brightness: brightness, useMaterial3: true),
        home: ApprovalsHost(child: Scaffold(body: body ?? const Text('home'))),
      ),
    );
    await tester.pumpWidget(scope);
    container = ProviderScope.containerOf(tester.element(find.text('home')));
    await tester.pump();
  }

  Future<void> emit(WidgetTester tester, ApprovalEvent event) async {
    repo.watcher.add(event);
    await tester.pump();
    await tester.pump();
  }

  Future<void> tick(WidgetTester tester, Duration d) async {
    now = now.add(d);
    await tester.pump(d);
  }

  ApprovalPending pending(
    String id, {
    Duration ttl = const Duration(minutes: 2),
  }) => ApprovalPending(approvalRequest(id, expiresAt: _t0.add(ttl)));

  testWidgets('does not watch when core lacks the mcp capability', (
    tester,
  ) async {
    _capabilities = {};
    await pump(tester);
    expect(repo.watchers, isEmpty);
  });

  testWidgets('shows a pending approval with every detail', (tester) async {
    await pump(tester);
    expect(repo.watchers, hasLength(1));
    await emit(tester, pending('a1'));
    expect(find.text('MCP write approval'), findsOneWidget);
    expect(find.text('claude-code'), findsOneWidget);
    expect(find.text('Orders (rw)'), findsOneWidget);
    expect(find.text('write'), findsOneWidget);
    expect(find.text('DELETE FROM orders WHERE id = 7'), findsOneWidget);
    expect(find.byType(SelectableText), findsOneWidget);
    expect(find.text('Expires in 2:00'), findsOneWidget);
    final deny = tester.widget<FilledButton>(
      find.byKey(const Key('approvals.deny')),
    );
    expect(deny.autofocus, isTrue);
  });

  testWidgets('approve sends the decision and closes the dialog', (
    tester,
  ) async {
    await pump(tester);
    await emit(tester, pending('a1'));
    await tester.tap(find.byKey(const Key('approvals.approve')));
    await tester.pumpAndSettle();
    expect(repo.decisions, [('a1', true)]);
    expect(find.text('MCP write approval'), findsNothing);
  });

  testWidgets('deny and Escape both deny', (tester) async {
    await pump(tester);
    await emit(tester, pending('a1'));
    await tester.tap(find.byKey(const Key('approvals.deny')));
    await tester.pumpAndSettle();
    await emit(tester, pending('a2'));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(repo.decisions, [('a1', false), ('a2', false)]);
  });

  testWidgets('the approve chord decides only while the dialog is open', (
    tester,
  ) async {
    await pump(tester);
    final ids = container.read(enabledActionIdsProvider);
    expect(ids, isNot(contains('mcp.approve')));
    expect(ids, isNot(contains('mcp.approvals.show')));

    await emit(tester, pending('a1'));
    expect(container.read(enabledActionIdsProvider), contains('mcp.approve'));
    final chord = container
        .read(actionRegistryProvider)
        .bindings
        .entries
        .firstWhere((e) => e.value.id == 'mcp.approve')
        .key;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.alt);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(chord.key);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.alt);
    await tester.pumpAndSettle();
    expect(repo.decisions, [('a1', true)]);
  });

  testWidgets('queues several approvals in one dialog', (tester) async {
    await pump(tester);
    await emit(tester, pending('a1'));
    await emit(tester, pending('a2'));
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('2 in queue'), findsOneWidget);
    await tester.tap(find.byKey(const Key('approvals.deny')));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('2 in queue'), findsNothing);
    await tester.tap(find.byKey(const Key('approvals.approve')));
    await tester.pumpAndSettle();
    expect(repo.decisions, [('a1', false), ('a2', true)]);
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('the countdown reaches zero and approve is disabled', (
    tester,
  ) async {
    await pump(tester);
    await emit(tester, pending('a1', ttl: const Duration(seconds: 3)));
    expect(find.text('Expires in 0:03'), findsOneWidget);
    await tick(tester, const Duration(seconds: 2));
    expect(find.text('Expires in 0:01'), findsOneWidget);
    await tick(tester, const Duration(seconds: 1));
    expect(find.text('Timed out'), findsOneWidget);
    final approve = tester.widget<OutlinedButton>(
      find.byKey(const Key('approvals.approve')),
    );
    expect(approve.onPressed, isNull);
    await emit(tester, const ApprovalResolved('a1', ApprovalOutcome.timedOut));
    expect(find.text('Timed out.'), findsOneWidget);
  });

  for (final (outcome, text) in [
    (ApprovalOutcome.approved, 'Approved elsewhere.'),
    (ApprovalOutcome.denied, 'Denied elsewhere.'),
    (ApprovalOutcome.cancelled, 'Cancelled by the client.'),
    (ApprovalOutcome.revoked, 'Access was revoked.'),
  ]) {
    testWidgets('resolved as ${outcome.name} shows it until dismissed', (
      tester,
    ) async {
      await pump(tester);
      await emit(tester, pending('a1'));
      await emit(tester, ApprovalResolved('a1', outcome));
      expect(find.text(text), findsOneWidget);
      expect(find.byKey(const Key('approvals.approve')), findsNothing);
      await tester.tap(find.byKey(const Key('approvals.dismiss')));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(repo.decisions, isEmpty);
    });
  }

  testWidgets('applied=false says another decision won, not an error', (
    tester,
  ) async {
    repo.applied = false;
    await pump(tester);
    await emit(tester, pending('a1'));
    await tester.tap(find.byKey(const Key('approvals.approve')));
    await tester.pumpAndSettle();
    expect(find.text('Someone else decided first.'), findsOneWidget);
    expect(container.read(approvalsProvider).error, isNull);
  });

  testWidgets('a failed decision keeps the request and shows the error', (
    tester,
  ) async {
    repo.decideError = StateError('boom');
    await pump(tester);
    await emit(tester, pending('a1'));
    await tester.tap(find.byKey(const Key('approvals.deny')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not send the decision'), findsOneWidget);
    expect(find.byKey(const Key('approvals.deny')), findsOneWidget);
  });

  testWidgets('the request stays put while its decision is in flight', (
    tester,
  ) async {
    repo.applied = false;
    repo.decideGate = Completer<void>();
    await pump(tester);
    await emit(tester, pending('a1'));
    await emit(tester, pending('a2'));
    await tester.tap(find.byKey(const Key('approvals.approve')));
    await tester.pump();
    expect(find.text('2 in queue'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('approvals.deny')))
          .onPressed,
      isNull,
    );
    repo.decideGate!.complete();
    await tester.pump();
    await tester.pump();
    expect(find.text('Someone else decided first.'), findsOneWidget);
    expect(repo.decisions, [('a1', true)]);
  });

  testWidgets('a single request does not close the dialog while deciding', (
    tester,
  ) async {
    repo.decideGate = Completer<void>();
    repo.decideError = StateError('boom');
    await pump(tester);
    await emit(tester, pending('a1'));
    await tester.tap(find.byKey(const Key('approvals.deny')));
    await tester.pump();
    expect(find.byType(Dialog), findsOneWidget);
    repo.decideGate!.complete();
    await tester.pump();
    await tester.pump();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.textContaining('Could not send the decision'), findsOneWidget);
  });

  testWidgets('a decision finishing after a stream drop is ignored', (
    tester,
  ) async {
    repo.decideGate = Completer<void>();
    repo.decideError = StateError('connection lost');
    await pump(tester);
    await emit(tester, pending('a1'));
    await tester.tap(find.byKey(const Key('approvals.deny')));
    await tester.pump();
    repo.watcher.addError(StateError('aborted'));
    await tester.pump();
    repo.decideGate!.complete();
    await tester.pump();
    await tester.pump();
    final state = container.read(approvalsProvider);
    expect(state.queue, isEmpty);
    expect(state.error, isNull);
    await tester.pump(const Duration(seconds: 1));
    await emit(tester, pending('b1'));
    expect(state.queue, isEmpty);
    expect(container.read(approvalsProvider).queue.single.request.id, 'b1');
  });

  testWidgets('Deny takes focus again when the queue advances', (tester) async {
    await pump(tester);
    await emit(tester, pending('a1'));
    await emit(tester, pending('a2'));
    Focus.of(tester.element(find.text('Approve'))).requestFocus();
    await tester.pump();
    await tester.tap(find.byKey(const Key('approvals.approve')));
    await tester.pumpAndSettle();
    expect(find.text('2 in queue'), findsNothing);
    expect(Focus.of(tester.element(find.text('Deny'))).hasPrimaryFocus, isTrue);
  });

  testWidgets('the approve chord does nothing once the countdown is zero', (
    tester,
  ) async {
    await pump(tester);
    await emit(tester, pending('a1', ttl: const Duration(seconds: 1)));
    await tick(tester, const Duration(seconds: 1));
    final chord = container
        .read(actionRegistryProvider)
        .bindings
        .entries
        .firstWhere((e) => e.value.id == 'mcp.approve')
        .key;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.alt);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(chord.key);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.alt);
    await tester.pump();
    expect(repo.decisions, isEmpty);
  });

  testWidgets('closing leaves a route pushed above the dialog alone', (
    tester,
  ) async {
    await pump(tester);
    await emit(tester, pending('a1'));
    final nav = Navigator.of(tester.element(find.byType(Dialog)));
    nav.push(MaterialPageRoute<void>(builder: (_) => const Text('settings')));
    await tester.pumpAndSettle();
    repo.watcher.addError(StateError('aborted'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('settings'), findsOneWidget);
    nav.pop();
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('a reconnect snapshot replaces what was pending', (tester) async {
    await pump(tester);
    await emit(tester, pending('old'));
    repo.watcher.addError(StateError('aborted'));
    await tester.pumpAndSettle();
    expect(container.read(approvalsProvider).queue, isEmpty);
    expect(find.byType(Dialog), findsNothing);
    expect(repo.watchers, hasLength(1));

    await tester.pump(const Duration(seconds: 1));
    expect(repo.watchers, hasLength(2));
    await emit(tester, pending('new'));
    expect(container.read(approvalsProvider).queue.map((i) => i.request.id), [
      'new',
    ]);
  });

  testWidgets('pending approvals survive tab switches and can be reopened', (
    tester,
  ) async {
    await pump(tester, body: const _Tabs());
    await emit(tester, pending('a1'));
    await tester.tap(find.byKey(const Key('approvals.later')));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(container.read(approvalsProvider).pendingCount, 1);
    expect(
      container.read(enabledActionIdsProvider),
      contains('mcp.approvals.show'),
    );

    await tester.tap(find.text('switch'));
    await tester.pumpAndSettle();
    expect(find.text('other tab'), findsOneWidget);
    expect(container.read(approvalsProvider).pendingCount, 1);

    await tester.tap(find.text('show'));
    await tester.pumpAndSettle();
    expect(find.text('DELETE FROM orders WHERE id = 7'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    testWidgets('dialog golden ${brightness.name}', (tester) async {
      await pump(tester, brightness: brightness);
      await emit(
        tester,
        ApprovalPending(
          approvalRequest(
            'a1',
            expiresAt: _t0.add(const Duration(seconds: 95)),
            statement: 'UPDATE orders\nSET status = \'cancelled\'\nWHERE created_at < now() - interval \'30 days\'\n  AND status = \'pending\'',
          ),
        ),
      );
      await emit(tester, pending('a2'));
      await tester.pump(const Duration(milliseconds: 500));
      final current = goldenFileComparator;
      if (current is LocalFileComparator) {
        goldenFileComparator = BuilderGoldenComparator(
          current.basedir.resolve('approvals_test.dart'),
          maxDiff: 2 / (1000 * 800),
        );
        addTearDown(() => goldenFileComparator = current);
      }
      await expectLater(
        find.byType(Dialog),
        matchesGoldenFile('goldens/dialog_${brightness.name}.png'),
      );
    });
  }
}
