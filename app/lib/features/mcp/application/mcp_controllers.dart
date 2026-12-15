import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../connections/application/connections_controller.dart';
import '../../connections/domain/models.dart';
import '../../history/data/history_repository.dart';
import '../../history/domain/history_models.dart';
import '../domain/mcp_setup.dart';

Future<void> setMcpAccess(
  WidgetRef ref,
  ConnectionProfile profile,
  McpAccessLevel level,
) async {
  if (mcpAccessLockReason(profile) != null) return;
  await ref
      .read(connectionsControllerProvider.notifier)
      .save(profile.copyWith(mcpAccess: level));
}

const mcpAuditLimit = 500;

final mcpAuditProvider = FutureProvider.autoDispose<List<HistoryItem>>((
  ref,
) async {
  final page = await ref
      .watch(historyRepositoryProvider)
      .listHistory(limit: mcpAuditLimit);
  return page.items.where((e) => e.isMcp).toList();
});
