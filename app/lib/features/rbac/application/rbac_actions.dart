import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/actions/app_action.dart';
import '../../../shared/actions/key_chord.dart';
import '../../connections/application/connections_controller.dart';
import '../../editor/application/editor_tabs.dart';
import '../../monitor/application/monitor_capabilities.dart'
    show keyValueShowingWorkspaceProvider;
import '../domain/rbac_models.dart';
import '../presentation/rbac_editor_dialog.dart';
import 'principal_detail_controller.dart';
import 'principals_controller.dart';
import 'rbac_providers.dart';

void openRbacTab(WidgetRef ref, String connectionId) {
  ref.read(editorTabsProvider.notifier).openRbac(connectionId);
  ref
      .read(keyValueShowingWorkspaceProvider(connectionId).notifier)
      .showWorkspace(false);
}

String? _usableConnection(ActionWatch watch) {
  final id = watch(selectedConnectionProvider);
  if (id == null || !watch(rbacAvailableProvider(id))) return null;
  return watch(rbacSessionIdProvider(id)) == null ? null : id;
}

String? _activeRbacConnection(ActionWatch watch) {
  final id = _usableConnection(watch);
  final tab = id == null ? null : watch(editorTabsProvider).activeFor(id);
  return tab != null && tab.isRbac ? id : null;
}

String? _editableSelectionConnection(ActionWatch watch) {
  final id = _activeRbacConnection(watch);
  if (id == null || watch(rbacReadOnlyProvider(id))) return null;
  final detail = watch(principalDetailControllerProvider(id)).detail;
  return detail != null && !detail.principal.builtIn ? id : null;
}

AppAction _create(String id, String title, PrincipalKind kind) => AppAction(
  id: id,
  title: title,
  subtitle: 'Users and roles',
  category: ActionCategory.workspace,
  hideWhenDisabled: true,
  enabledWhen: (watch) => _usableConnection(watch) != null,
  run: (context, ref) async {
    final connection = ref.read(selectedConnectionProvider);
    if (connection == null) return;
    openRbacTab(ref, connection);
    await showRbacEditor(context, ref, connection, CreateRequest(kind));
  },
);

List<AppAction> rbacActions() => [
  AppAction(
    id: 'rbac.open',
    title: 'Open users and roles',
    subtitle: 'Principals, memberships and grants of this connection',
    category: ActionCategory.view,
    defaultChord: const KeyChord(
      LogicalKeyboardKey.keyG,
      primary: true,
      alt: true,
    ),
    hideWhenDisabled: true,
    enabledWhen: (watch) => _usableConnection(watch) != null,
    run: (_, ref) async {
      final id = ref.read(selectedConnectionProvider);
      if (id != null) openRbacTab(ref, id);
    },
  ),
  _create('rbac.newUser', 'New user…', PrincipalKind.user),
  _create('rbac.newRole', 'New role…', PrincipalKind.role),
  AppAction(
    id: 'rbac.grant',
    title: 'Grant privileges…',
    subtitle: 'To the user or role selected in users and roles',
    category: ActionCategory.workspace,
    hideWhenDisabled: true,
    enabledWhen: (watch) => _editableSelectionConnection(watch) != null,
    run: (context, ref) async {
      final id = _editableSelectionConnection(ref.read);
      final selected = id == null
          ? null
          : ref.read(principalDetailControllerProvider(id)).selected;
      if (id != null && selected != null) {
        await showRbacEditor(context, ref, id, GrantRequest(selected));
      }
    },
  ),
  AppAction(
    id: 'rbac.refresh',
    title: 'Refresh users and roles',
    category: ActionCategory.view,
    hideWhenDisabled: true,
    enabledWhen: (watch) => _activeRbacConnection(watch) != null,
    run: (_, ref) async {
      final id = _activeRbacConnection(ref.read);
      if (id == null) return;
      await ref.read(principalsControllerProvider(id).notifier).refresh();
      await ref.read(principalDetailControllerProvider(id).notifier).refresh();
    },
  ),
];
