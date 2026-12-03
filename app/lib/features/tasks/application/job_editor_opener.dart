import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../presentation/job_editor_dialog.dart';
import 'job_editor_controller.dart';

typedef JobEditorOpener = void Function(
  BuildContext context, {
  String? jobId,
  bool duplicate,
});

final jobEditorOpenerProvider = Provider<JobEditorOpener?>(
  (ref) =>
      (context, {jobId, duplicate = false}) => showJobEditor(
        context,
        JobEditorRequest(jobId: jobId, duplicate: duplicate),
      ),
);
