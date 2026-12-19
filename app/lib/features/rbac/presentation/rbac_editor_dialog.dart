import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/shortcuts.dart';
import '../application/change_controller.dart';
import '../application/principals_controller.dart';
import '../application/rbac_providers.dart';
import '../domain/rbac_models.dart';
import 'preview_pane.dart';
import 'rbac_flows.dart';
import 'rbac_form_host.dart';
import 'rbac_forms.dart';
import 'rbac_grant_forms.dart';

sealed class EditorRequest {
  const EditorRequest();
}

class CreateRequest extends EditorRequest {
  const CreateRequest(this.kind);

  final PrincipalKind kind;
}

class AlterRequest extends EditorRequest {
  const AlterRequest(this.principal);

  final Principal principal;
}

class DropRequest extends EditorRequest {
  const DropRequest(this.principal);

  final Principal principal;
}

class PasswordRequest extends EditorRequest {
  const PasswordRequest(this.principal);

  final Principal principal;
}

class GrantRequest extends EditorRequest {
  const GrantRequest(this.grantee, {this.revoke = false, this.initial});

  final PrincipalRef grantee;
  final bool revoke;
  final Grant? initial;
}

class MembershipRequest extends EditorRequest {
  const MembershipRequest(this.member, {this.granted = true, this.role});

  final PrincipalRef member;
  final bool granted;
  final PrincipalRef? role;
}

Future<void> showRbacEditor(
  BuildContext context,
  WidgetRef ref,
  String connectionId,
  EditorRequest request,
) async {
  ref.read(changeControllerProvider(connectionId).notifier).reset();
  await showDialog<void>(
    context: context,
    builder: (_) =>
        RbacEditorDialog(connectionId: connectionId, request: request),
  );
}

class RbacEditorDialog extends ConsumerStatefulWidget {
  const RbacEditorDialog({
    super.key,
    required this.connectionId,
    required this.request,
  });

  final String connectionId;
  final EditorRequest request;

  @override
  ConsumerState<RbacEditorDialog> createState() => _RbacEditorDialogState();
}

class _RbacEditorDialogState extends ConsumerState<RbacEditorDialog> {
  late final FormHost _host = FormHost(onEdited: _edited);

  String get _id => widget.connectionId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  void _edited() {
    ref.read(changeControllerProvider(_id).notifier).invalidatePreview();
    setState(() {});
  }

  @override
  void dispose() {
    _host.clearSecrets();
    super.dispose();
  }

  String get _title => switch (widget.request) {
    CreateRequest(:final kind) =>
      kind == PrincipalKind.user ? 'New user' : 'New role',
    AlterRequest(:final principal) => 'Edit ${principal.ref.label}',
    DropRequest(:final principal) => 'Drop ${principal.ref.label}',
    PasswordRequest(:final principal) =>
      'Set password for ${principal.ref.label}',
    GrantRequest(:final revoke) =>
      revoke ? 'Revoke privileges' : 'Grant privileges',
    MembershipRequest(:final granted) =>
      granted ? 'Add to role' : 'Remove from role',
  };

  bool get _destructive =>
      widget.request is DropRequest ||
      (widget.request is GrantRequest &&
          (widget.request as GrantRequest).revoke) ||
      (widget.request is MembershipRequest &&
          !(widget.request as MembershipRequest).granted);

  Widget _form(IdentityFields identity) => switch (widget.request) {
    CreateRequest(:final kind) => CreatePrincipalForm(
      host: _host,
      kind: kind,
      identity: identity,
    ),
    AlterRequest(:final principal) => AlterPrincipalForm(
      host: _host,
      principal: principal,
    ),
    DropRequest(:final principal) => DropPrincipalForm(
      host: _host,
      principal: principal,
    ),
    PasswordRequest(:final principal) => SetPasswordForm(
      host: _host,
      principal: principal,
    ),
    GrantRequest(:final grantee, :final revoke, :final initial) => GrantForm(
      host: _host,
      grantee: grantee,
      revoke: revoke,
      initial: initial,
    ),
    MembershipRequest(:final member, :final granted, :final role) =>
      MembershipForm(
        host: _host,
        member: member,
        granted: granted,
        identity: identity,
        initialRole: role,
      ),
  };

  Future<void> _preview() async {
    final change = _host.build();
    if (change == null) return;
    await ref.read(changeControllerProvider(_id).notifier).preview(change);
  }

  Future<void> _apply() async {
    final change = _host.build();
    if (change == null) return;
    final done = await applyChangeFlow(context, ref, _id, change);
    if (!done) return;
    _host.clearSecrets();
    if (mounted) Navigator.pop(context);
  }

  void _cancel() {
    _host.clearSecrets();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final principals = ref.watch(principalsControllerProvider(_id));
    final identity = IdentityFields(
      host: principals.hasHost,
      database: principals.hasDatabase,
    );
    final state = ref.watch(changeControllerProvider(_id));
    final readOnly = ref.watch(rbacReadOnlyProvider(_id));
    final cs = Theme.of(context).colorScheme;
    final canPreview = !readOnly && !state.busy && _host.build() != null;
    return CallbackShortcuts(
      bindings: {
        primaryShortcut(LogicalKeyboardKey.enter): () {
          if (state.canApply) {
            _apply();
          } else if (canPreview) {
            _preview();
          }
        },
      },
      child: AlertDialog(
        key: const Key('rbac-editor'),
        title: Text(_title),
        content: SizedBox(
          width: 640,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (readOnly)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      key: const Key('rbac-read-only-note'),
                      'This server allows viewing users and roles only.',
                      style: TextStyle(color: cs.error),
                    ),
                  ),
                IgnorePointer(ignoring: readOnly, child: _form(identity)),
                const Divider(height: 24),
                PreviewPane(connectionId: _id),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            key: const Key('rbac-cancel'),
            onPressed: _cancel,
            child: const Text('Cancel'),
          ),
          OutlinedButton(
            key: const Key('rbac-preview'),
            onPressed: canPreview ? _preview : null,
            child: const Text('Preview'),
          ),
          FilledButton(
            key: const Key('rbac-apply'),
            style: _destructive
                ? FilledButton.styleFrom(backgroundColor: cs.error)
                : null,
            onPressed: !readOnly && state.canApply ? _apply : null,
            child: Text(_destructive ? 'Apply (destructive)' : 'Apply'),
          ),
        ],
      ),
    );
  }
}
