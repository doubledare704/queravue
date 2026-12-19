import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../monitor/application/monitor_capabilities.dart'
    show connectionIsProductionProvider;
import '../application/principals_controller.dart';
import '../application/rbac_providers.dart';
import '../domain/rbac_models.dart';
import 'principal_detail_pane.dart';
import 'principals_pane.dart';
import 'rbac_editor_dialog.dart';

class RbacTabView extends ConsumerStatefulWidget {
  const RbacTabView({super.key, required this.connectionId});

  final String connectionId;

  @override
  ConsumerState<RbacTabView> createState() => _RbacTabViewState();
}

class _RbacTabViewState extends ConsumerState<RbacTabView> {
  String get _id => widget.connectionId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(principalsControllerProvider(_id).notifier).load();
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(rbacSessionIdProvider(_id), (previous, next) {
      if (next != null) {
        ref.read(principalsControllerProvider(_id).notifier).load();
      }
    });
    if (!ref.watch(rbacAvailableProvider(_id))) {
      return const Center(
        child: Text('This connection does not support users and roles.'),
      );
    }
    if (ref.watch(rbacSessionIdProvider(_id)) == null) {
      return const Center(child: Text('Connect to manage users and roles.'));
    }
    final readOnly = ref.watch(rbacReadOnlyProvider(_id));
    final production = ref.watch(connectionIsProductionProvider(_id));
    return Column(
      children: [
        _Toolbar(connectionId: _id, readOnly: readOnly, production: production),
        const Divider(height: 1),
        Expanded(
          child: Row(
            children: [
              SizedBox(width: 340, child: PrincipalsPane(connectionId: _id)),
              const VerticalDivider(width: 1),
              Expanded(child: PrincipalDetailPane(connectionId: _id)),
            ],
          ),
        ),
      ],
    );
  }
}

class _Toolbar extends ConsumerWidget {
  const _Toolbar({
    required this.connectionId,
    required this.readOnly,
    required this.production,
  });

  final String connectionId;
  final bool readOnly;
  final bool production;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          TextButton.icon(
            key: const Key('rbac-new-user'),
            icon: const Icon(Icons.person_add_alt, size: 18),
            label: const Text('New user'),
            onPressed: readOnly
                ? null
                : () => showRbacEditor(
                    context,
                    ref,
                    connectionId,
                    const CreateRequest(PrincipalKind.user),
                  ),
          ),
          TextButton.icon(
            key: const Key('rbac-new-role'),
            icon: const Icon(Icons.group_add_outlined, size: 18),
            label: const Text('New role'),
            onPressed: readOnly
                ? null
                : () => showRbacEditor(
                    context,
                    ref,
                    connectionId,
                    const CreateRequest(PrincipalKind.role),
                  ),
          ),
          IconButton(
            key: const Key('rbac-refresh'),
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh, size: 18),
            onPressed: () => ref
                .read(principalsControllerProvider(connectionId).notifier)
                .refresh(),
          ),
          const Spacer(),
          if (readOnly)
            const Chip(
              visualDensity: VisualDensity.compact,
              avatar: Icon(Icons.visibility_outlined, size: 14),
              label: Text('Read-only'),
            ),
          if (production)
            Chip(
              visualDensity: VisualDensity.compact,
              backgroundColor: cs.errorContainer,
              label: Text(
                'Production',
                style: TextStyle(color: cs.onErrorContainer),
              ),
            ),
        ],
      ),
    );
  }
}
