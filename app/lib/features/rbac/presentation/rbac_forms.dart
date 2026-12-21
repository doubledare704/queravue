import 'package:material_ui/material_ui.dart';

import '../domain/rbac_models.dart';
import 'attribute_editor.dart';
import 'password_fields.dart';
import 'rbac_form_host.dart';

class IdentityInputs {
  IdentityInputs(this.fields, this.onEdited, {String name = ''})
    : name = TextEditingController(text: name),
      host = TextEditingController(text: fields.host ? '%' : ''),
      database = TextEditingController();

  final IdentityFields fields;
  final VoidCallback onEdited;
  final TextEditingController name;
  final TextEditingController host;
  final TextEditingController database;

  PrincipalRef get ref => PrincipalRef(
    name: name.text.trim(),
    host: fields.host ? host.text.trim() : '',
    database: fields.database ? database.text.trim() : '',
  );

  bool get valid => name.text.trim().isNotEmpty;

  void dispose() {
    name.dispose();
    host.dispose();
    database.dispose();
  }

  Widget build({required String label, bool autofocus = false}) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        flex: 3,
        child: TextField(
          key: const Key('rbac-name'),
          controller: name,
          autofocus: autofocus,
          decoration: InputDecoration(labelText: label),
          onChanged: (_) => onEdited(),
        ),
      ),
      if (fields.host) ...[
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: TextField(
            key: const Key('rbac-host'),
            controller: host,
            decoration: const InputDecoration(labelText: 'Host'),
            onChanged: (_) => onEdited(),
          ),
        ),
      ],
      if (fields.database) ...[
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: TextField(
            key: const Key('rbac-database'),
            controller: database,
            decoration: const InputDecoration(labelText: 'Database'),
            onChanged: (_) => onEdited(),
          ),
        ),
      ],
    ],
  );
}

class CreatePrincipalForm extends StatefulWidget {
  const CreatePrincipalForm({
    super.key,
    required this.host,
    required this.kind,
    required this.identity,
  });

  final FormHost host;
  final PrincipalKind kind;
  final IdentityFields identity;

  @override
  State<CreatePrincipalForm> createState() => _CreatePrincipalFormState();
}

class _CreatePrincipalFormState extends State<CreatePrincipalForm> {
  late final _id = IdentityInputs(widget.identity, _edited);
  late final _password = PasswordFields(onEdited: _edited);
  final _attributes = AttributeRows();

  @override
  void initState() {
    super.initState();
    widget.host.build = _build;
    widget.host.clearSecrets = _password.clear;
  }

  @override
  void dispose() {
    _id.dispose();
    _password.dispose();
    _attributes.dispose();
    super.dispose();
  }

  void _edited() {
    setState(() {});
    widget.host.onEdited();
  }

  RbacChange? _build() {
    final needsPassword = widget.kind == PrincipalKind.user;
    if (!_id.valid || (needsPassword && !_password.matches)) return null;
    return CreatePrincipal(
      ref: _id.ref,
      kind: widget.kind,
      attributes: _attributes.changedAttributes(),
      password: needsPassword ? _password.password.text : '',
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _id.build(
        label: widget.kind == PrincipalKind.user ? 'User name' : 'Role name',
        autofocus: true,
      ),
      if (widget.kind == PrincipalKind.user) _password.build(),
      const SizedBox(height: 8),
      AttributeEditor(rows: _attributes, canAdd: true, onEdited: _edited),
    ],
  );
}

class AlterPrincipalForm extends StatefulWidget {
  const AlterPrincipalForm({
    super.key,
    required this.host,
    required this.principal,
  });

  final FormHost host;
  final Principal principal;

  @override
  State<AlterPrincipalForm> createState() => _AlterPrincipalFormState();
}

class _AlterPrincipalFormState extends State<AlterPrincipalForm> {
  late final _attributes = AttributeRows(widget.principal.attributes);

  @override
  void initState() {
    super.initState();
    widget.host.build = () {
      final changed = _attributes.changedAttributes();
      return changed.isEmpty
          ? null
          : AlterPrincipal(ref: widget.principal.ref, attributes: changed);
    };
  }

  @override
  void dispose() {
    _attributes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AttributeEditor(
    rows: _attributes,
    canAdd: true,
    onEdited: widget.host.onEdited,
  );
}

class DropPrincipalForm extends StatefulWidget {
  const DropPrincipalForm({
    super.key,
    required this.host,
    required this.principal,
  });

  final FormHost host;
  final Principal principal;

  @override
  State<DropPrincipalForm> createState() => _DropPrincipalFormState();
}

class _DropPrincipalFormState extends State<DropPrincipalForm> {
  @override
  void initState() {
    super.initState();
    widget.host.build = () => DropPrincipal(widget.principal.ref);
  }

  @override
  Widget build(BuildContext context) => Text(
    'Drop ${widget.principal.ref.label}? Its grants and memberships are '
    'removed with it. This cannot be undone.',
    style: TextStyle(color: Theme.of(context).colorScheme.error),
  );
}

class SetPasswordForm extends StatefulWidget {
  const SetPasswordForm({
    super.key,
    required this.host,
    required this.principal,
  });

  final FormHost host;
  final Principal principal;

  @override
  State<SetPasswordForm> createState() => _SetPasswordFormState();
}

class _SetPasswordFormState extends State<SetPasswordForm> {
  late final _password = PasswordFields(onEdited: _edited);

  @override
  void initState() {
    super.initState();
    widget.host.clearSecrets = _password.clear;
    widget.host.build = () => _password.filled && _password.matches
        ? SetPassword(
            ref: widget.principal.ref,
            password: _password.password.text,
          )
        : null;
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _edited() {
    setState(() {});
    widget.host.onEdited();
  }

  @override
  Widget build(BuildContext context) => _password.build(autofocus: true);
}
