import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../connections/application/connections_controller.dart';
import '../../editor/application/editor_tabs.dart';
import '../../workspace/application/tab_files.dart';
import '../../workspace/domain/workspace_models.dart';
import '../application/job_editor_controller.dart';
import '../application/schedule_prefill.dart';
import '../domain/job_draft.dart';
import 'job_editor_dialog.dart';

Future<void> scheduleDraftFlow(BuildContext context, JobDraft draft) =>
    showJobEditor(context, JobEditorRequest(prefill: draft));

Future<void> newJobFlow(BuildContext context, WidgetRef ref) =>
    scheduleDraftFlow(
      context,
      JobDraft(connectionId: ref.read(selectedConnectionProvider) ?? ''),
    );

Future<void> scheduleTabFlow(
  BuildContext context,
  WidgetRef ref,
  EditorTab tab,
) => scheduleDraftFlow(
  context,
  scriptDraftFromTab(tab, boundFile: ref.read(tabFileProvider(tab.id))?.file),
);

Future<void> scheduleActiveTabFlow(BuildContext context, WidgetRef ref) async {
  final tab = ref
      .read(editorTabsProvider)
      .activeFor(ref.read(selectedConnectionProvider));
  if (tab == null || !(tab.isQuery || tab.isShell)) return;
  await scheduleTabFlow(context, ref, tab);
}

Future<void> scheduleWorkspaceFileFlow(
  BuildContext context,
  WidgetRef ref,
  FilePath file,
) => scheduleDraftFlow(
  context,
  scriptDraftFromFile(
    connectionId: ref.read(selectedConnectionProvider) ?? '',
    file: file,
  ),
);
