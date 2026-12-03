import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef JobEditorOpener = void Function(
  BuildContext context, {
  String? jobId,
  bool duplicate,
});

final jobEditorOpenerProvider = Provider<JobEditorOpener?>((ref) => null);
