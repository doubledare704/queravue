import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../editor/application/editor_tabs.dart';
import '../application/task_attention.dart';
import 'schedule_flows.dart';

class ScheduleButton extends ConsumerWidget {
  const ScheduleButton({super.key, required this.tab});

  final EditorTab tab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(tasksAvailableProvider)) return const SizedBox.shrink();
    return IconButton(
      key: const Key('schedule-script-button'),
      tooltip: 'Schedule this script…',
      icon: const Icon(Icons.schedule, size: 18),
      onPressed: () => scheduleTabFlow(context, ref, tab),
    );
  }
}
