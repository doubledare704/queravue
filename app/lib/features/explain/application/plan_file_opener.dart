import '../../connections/application/connections_controller.dart';
import '../../diagram/application/saved_diagram_opener.dart'
    show ProviderReader;
import '../../editor/application/editor_tabs.dart';
import '../../workspace/application/tab_files.dart';
import '../../workspace/domain/workspace_models.dart';
import '../data/plan_files.dart';
import '../domain/plan_file.dart';
import 'plan_controller.dart';

bool isPlanFilePath(FilePath file) => isPlanFileName(file.name);

// Tabs live in a connection's tab bar; the host connection is never opened.
Future<OpenOutcome> openPlanFile(ProviderReader read, FilePath file) async {
  final tabs = read(editorTabsProvider.notifier);
  final shown = read(editorTabsProvider).tabs
      .where((t) => t.isPlan && read(planControllerProvider(t.id)).file == file)
      .firstOrNull;
  if (shown != null) {
    read(selectedConnectionProvider.notifier).select(shown.connectionId);
    tabs.select(shown.id);
    return Opened(shown.id);
  }
  final PlanFile saved;
  try {
    saved = await read(planFilesProvider).read(file);
  } on PlanFileFailure catch (e) {
    return OpenFailed(e.message);
  } catch (e) {
    return OpenFailed('$e');
  }
  final host = await fileTabHostConnection(read);
  if (host == null) {
    return const OpenFailed(
      'Add a connection first: plan tabs open in its tab bar.',
    );
  }
  final tab = tabs.restoreTab(
    connectionId: host,
    kind: TabKind.plan,
    title: planFileNameOf(file.name),
  );
  read(selectedConnectionProvider.notifier).select(host);
  tabs.select(tab.id);
  read(planControllerProvider(tab.id).notifier).showFile(file, saved);
  return Opened(tab.id);
}

/// The connection whose tab bar shows a file tab that needs none of its own.
Future<String?> fileTabHostConnection(ProviderReader read) async {
  final selected = read(selectedConnectionProvider);
  if (selected != null) return selected;
  try {
    final profiles = await read(connectionsControllerProvider.future);
    return profiles.firstOrNull?.id;
  } catch (_) {
    return null;
  }
}
