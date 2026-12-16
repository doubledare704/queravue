import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../connections/application/connections_controller.dart';
import '../../connections/domain/models.dart';
import '../data/mcp_repository.dart';
import '../domain/mcp_approval.dart';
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

const mcpAuditPageSize = 100;

class McpAuditState {
  const McpAuditState({
    this.entries = const [],
    this.nextPageToken = '',
    this.loading = false,
    this.error,
  });

  final List<McpAuditEntry> entries;
  final String nextPageToken;
  final bool loading;
  final String? error;

  bool get hasMore => nextPageToken.isNotEmpty;
}

class McpAuditController extends Notifier<McpAuditState> {
  @override
  McpAuditState build() {
    Future.microtask(loadMore);
    return const McpAuditState(loading: true);
  }

  Future<void> reload() {
    state = const McpAuditState(loading: true);
    return loadMore();
  }

  Future<void> loadMore() async {
    if (!ref.mounted) return;
    final before = state;
    if (before.entries.isNotEmpty && !before.hasMore) return;
    state = McpAuditState(
      entries: before.entries,
      nextPageToken: before.nextPageToken,
      loading: true,
    );
    try {
      final page = await ref
          .read(mcpRepositoryProvider)
          .listAudit(limit: mcpAuditPageSize, pageToken: before.nextPageToken);
      if (!ref.mounted) return;
      state = McpAuditState(
        entries: [...before.entries, ...page.entries],
        nextPageToken: page.nextPageToken,
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = McpAuditState(
        entries: before.entries,
        nextPageToken: before.nextPageToken,
        error: '$e',
      );
    }
  }
}

final mcpAuditProvider =
    NotifierProvider.autoDispose<McpAuditController, McpAuditState>(
      McpAuditController.new,
    );
