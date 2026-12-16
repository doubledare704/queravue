import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../connections/application/connections_controller.dart';
import '../../connections/domain/models.dart';
import '../../workspace/domain/workspace_models.dart';
import '../data/dashboard_repository.dart';
import '../domain/dashboard_models.dart';

final dashboardStartersProvider = FutureProvider.autoDispose<List<StarterInfo>>(
  (ref) => ref.read(dashboardRepositoryProvider).listStarters(),
);

@immutable
class NewDashboardRequest {
  const NewDashboardRequest({
    required this.rootId,
    required this.dir,
    this.name = '',
    this.starter,
    this.connectionId = '',
  });

  final String rootId;
  final String dir;
  final String name;
  final StarterInfo? starter;
  final String connectionId;
}

Future<NewDashboardRequest?> showNewDashboardDialog(
  BuildContext context, {
  required List<WorkspaceRoot> roots,
  String? rootId,
  String dir = '',
}) => showDialog<NewDashboardRequest>(
  context: context,
  builder: (_) => _NewDashboardDialog(
    roots: roots,
    initialRoot: rootId ?? roots.first.id,
    dir: dir,
  ),
);

class _NewDashboardDialog extends ConsumerStatefulWidget {
  const _NewDashboardDialog({
    required this.roots,
    required this.initialRoot,
    required this.dir,
  });

  final List<WorkspaceRoot> roots;
  final String initialRoot;
  final String dir;

  @override
  ConsumerState<_NewDashboardDialog> createState() =>
      _NewDashboardDialogState();
}

class _NewDashboardDialogState extends ConsumerState<_NewDashboardDialog> {
  final _name = TextEditingController(text: 'dashboard');
  late String _rootId = widget.initialRoot;
  StarterInfo? _starter;
  String? _connectionId;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  List<ConnectionProfile> _profiles = const [];

  List<ConnectionProfile> _connectionsFor(StarterInfo starter) => [
    for (final p in _profiles)
      if (starter.engines.contains(p.engineId)) p,
  ];

  bool get _canCreate =>
      _starter == null ? _name.text.trim().isNotEmpty : _connectionId != null;

  void _submit() {
    if (!_canCreate) return;
    Navigator.pop(
      context,
      NewDashboardRequest(
        rootId: _rootId,
        dir: _rootId == widget.initialRoot ? widget.dir : '',
        name: _name.text.trim(),
        starter: _starter,
        connectionId: _connectionId ?? '',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final starters = ref.watch(dashboardStartersProvider).value ?? const [];
    _profiles = ref.watch(connectionsControllerProvider).value ?? const [];
    final starter = _starter;
    final connections = starter == null
        ? const <ConnectionProfile>[]
        : _connectionsFor(starter);
    return AlertDialog(
      key: const Key('new-dashboard-dialog'),
      title: const Text('New dashboard'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<StarterInfo?>(
              key: const Key('new-dashboard-starter'),
              initialValue: starter,
              decoration: const InputDecoration(labelText: 'Start from'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Empty')),
                for (final s in starters)
                  DropdownMenuItem(
                    key: Key('new-dashboard-starter-${s.id}'),
                    value: s,
                    child: Text(s.title),
                  ),
              ],
              onChanged: (s) => setState(() {
                _starter = s;
                _connectionId = s == null
                    ? null
                    : _connectionsFor(s).firstOrNull?.id;
              }),
            ),
            if (starter != null) ...[
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  starter.description,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              DropdownButtonFormField<String>(
                key: const Key('new-dashboard-connection'),
                initialValue: _connectionId,
                decoration: InputDecoration(
                  labelText: 'Connection',
                  helperText: connections.isEmpty
                      ? 'No ${starter.engines.join(' or ')} connection.'
                      : null,
                ),
                items: [
                  for (final p in connections)
                    DropdownMenuItem(value: p.id, child: Text(p.name)),
                ],
                onChanged: (id) => setState(() => _connectionId = id),
              ),
            ] else
              TextField(
                key: const Key('new-dashboard-name'),
                controller: _name,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  suffixText: DashboardLimits.fileSuffix,
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _submit(),
              ),
            DropdownButtonFormField<String>(
              key: const Key('new-dashboard-root'),
              initialValue: _rootId,
              decoration: const InputDecoration(labelText: 'Workspace folder'),
              items: [
                for (final r in widget.roots)
                  DropdownMenuItem(value: r.id, child: Text(r.name)),
              ],
              onChanged: (id) => setState(() => _rootId = id ?? _rootId),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('new-dashboard-create'),
          onPressed: _canCreate ? _submit : null,
          child: const Text('Create'),
        ),
      ],
    );
  }
}
