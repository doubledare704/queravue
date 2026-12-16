import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/actions/app_action.dart';
import '../../../shared/actions/key_chord.dart';
import '../presentation/approvals_flows.dart';
import 'approvals_controller.dart';

bool _canDecide(ActionWatch watch) =>
    watch(approvalsProvider.select((s) => s.dialogOpen && s.canDecide));

bool _canShow(ActionWatch watch) =>
    watch(approvalsProvider.select((s) => !s.dialogOpen && s.queue.isNotEmpty));

KeyChord _chord(LogicalKeyboardKey key) =>
    KeyChord(key, primary: true, alt: true);

Future<void> _decideHead(WidgetRef ref, {required bool approve}) async {
  final head = ref.read(approvalsProvider).head;
  if (head == null) return;
  await ref
      .read(approvalsProvider.notifier)
      .decide(head.request.id, approve: approve);
}

const approveActionId = 'mcp.approve';
const denyActionId = 'mcp.deny';

List<AppAction> approvalActions() => [
  AppAction(
    id: approveActionId,
    title: 'Approve the MCP write',
    subtitle: 'The request shown in the approval dialog',
    category: ActionCategory.view,
    defaultChord: _chord(LogicalKeyboardKey.keyY),
    hideWhenDisabled: true,
    enabledWhen: _canDecide,
    run: (context, ref) => _decideHead(ref, approve: true),
  ),
  AppAction(
    id: denyActionId,
    title: 'Deny the MCP write',
    subtitle: 'The request shown in the approval dialog',
    category: ActionCategory.view,
    defaultChord: _chord(LogicalKeyboardKey.keyK),
    hideWhenDisabled: true,
    enabledWhen: _canDecide,
    run: (context, ref) => _decideHead(ref, approve: false),
  ),
  AppAction(
    id: 'mcp.approvals.show',
    title: 'Show pending MCP approvals',
    subtitle: 'Writes an MCP client is waiting on',
    category: ActionCategory.view,
    defaultChord: _chord(LogicalKeyboardKey.keyL),
    hideWhenDisabled: true,
    enabledWhen: _canShow,
    run: showApprovals,
  ),
];
