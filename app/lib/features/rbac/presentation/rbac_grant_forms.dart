import 'package:material_ui/material_ui.dart';

import '../domain/rbac_models.dart';
import 'rbac_form_host.dart';
import 'rbac_forms.dart' show IdentityInputs;

const grantObjectKindLabels = {
  GrantObjectKind.global: 'Global',
  GrantObjectKind.database: 'Database',
  GrantObjectKind.schema: 'Schema',
  GrantObjectKind.table: 'Table',
  GrantObjectKind.column: 'Column',
  GrantObjectKind.routine: 'Routine',
  GrantObjectKind.sequence: 'Sequence',
  GrantObjectKind.collection: 'Collection',
};

const _commonPrivileges = ['SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALL'];

class GrantForm extends StatefulWidget {
  const GrantForm({
    super.key,
    required this.host,
    required this.grantee,
    required this.revoke,
    this.initial,
  });

  final FormHost host;
  final PrincipalRef grantee;
  final bool revoke;
  final Grant? initial;

  @override
  State<GrantForm> createState() => _GrantFormState();
}

class _GrantFormState extends State<GrantForm> {
  late GrantObjectKind _kind =
      widget.initial?.object.kind ?? GrantObjectKind.table;
  late final _path = TextEditingController(
    text: widget.initial?.object.path.join('/') ?? '',
  );
  late final _privileges = TextEditingController(
    text: widget.initial?.privileges.join(', ') ?? '',
  );
  bool _grantOption = false;

  List<String> get _privilegeList => [
    for (final p in _privileges.text.split(','))
      if (p.trim().isNotEmpty) p.trim().toUpperCase(),
  ];

  @override
  void initState() {
    super.initState();
    widget.host.build = () {
      final path = [
        for (final s in _path.text.split('/'))
          if (s.trim().isNotEmpty) s.trim(),
      ];
      if (_privilegeList.isEmpty ||
          (_kind != GrantObjectKind.global && path.isEmpty)) {
        return null;
      }
      final object = GrantObject(
        _kind,
        _kind == GrantObjectKind.global ? [] : path,
      );
      return widget.revoke
          ? RevokePrivileges(
              grantee: widget.grantee,
              object: object,
              privileges: _privilegeList,
            )
          : GrantPrivileges(
              grantee: widget.grantee,
              object: object,
              privileges: _privilegeList,
              grantOption: _grantOption,
            );
    };
  }

  @override
  void dispose() {
    _path.dispose();
    _privileges.dispose();
    super.dispose();
  }

  void _edited() {
    setState(() {});
    widget.host.onEdited();
  }

  void _togglePrivilege(String p, bool on) {
    final list = _privilegeList..remove(p);
    if (on) list.add(p);
    _privileges.text = list.join(', ');
    _edited();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        '${widget.revoke ? 'Revoke from' : 'Grant to'} '
        '${widget.grantee.label}',
      ),
      const SizedBox(height: 8),
      DropdownButtonFormField<GrantObjectKind>(
        key: const Key('rbac-object-kind'),
        initialValue: _kind,
        decoration: const InputDecoration(labelText: 'Object kind'),
        items: [
          for (final e in grantObjectKindLabels.entries)
            DropdownMenuItem(value: e.key, child: Text(e.value)),
        ],
        onChanged: (k) {
          if (k == null) return;
          _kind = k;
          _edited();
        },
      ),
      if (_kind != GrantObjectKind.global)
        TextField(
          key: const Key('rbac-object-path'),
          controller: _path,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Object path',
            helperText: 'Parts separated by /, for example public/orders',
          ),
          onChanged: (_) => _edited(),
        ),
      TextField(
        key: const Key('rbac-privileges'),
        controller: _privileges,
        decoration: const InputDecoration(
          labelText: 'Privileges',
          helperText: 'Comma separated, as the engine spells them',
        ),
        onChanged: (_) => _edited(),
      ),
      Wrap(
        spacing: 6,
        children: [
          for (final p in _commonPrivileges)
            FilterChip(
              label: Text(p),
              selected: _privilegeList.contains(p),
              onSelected: (on) => _togglePrivilege(p, on),
            ),
        ],
      ),
      if (!widget.revoke)
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('With grant option'),
          value: _grantOption,
          onChanged: (v) {
            _grantOption = v;
            _edited();
          },
        ),
    ],
  );
}

class MembershipForm extends StatefulWidget {
  const MembershipForm({
    super.key,
    required this.host,
    required this.member,
    required this.granted,
    required this.identity,
    this.initialRole,
  });

  final FormHost host;
  final PrincipalRef member;
  final bool granted;
  final IdentityFields identity;
  final PrincipalRef? initialRole;

  @override
  State<MembershipForm> createState() => _MembershipFormState();
}

class _MembershipFormState extends State<MembershipForm> {
  late final _role = IdentityInputs(
    widget.identity,
    _edited,
    name: widget.initialRole?.name ?? '',
  );
  bool _admin = false;

  @override
  void initState() {
    super.initState();
    widget.host.build = () => _role.valid
        ? SetMembership(
            member: widget.member,
            role: widget.initialRole ?? _role.ref,
            granted: widget.granted,
            adminOption: widget.granted && _admin,
          )
        : null;
  }

  @override
  void dispose() {
    _role.dispose();
    super.dispose();
  }

  void _edited() {
    setState(() {});
    widget.host.onEdited();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        '${widget.granted ? 'Add' : 'Remove'} ${widget.member.label} '
        '${widget.granted ? 'to' : 'from'} a role',
      ),
      if (widget.initialRole == null)
        _role.build(label: 'Role name', autofocus: true)
      else
        Text(
          widget.initialRole!.label,
          style: Theme.of(context).textTheme.titleSmall,
        ),
      if (widget.granted)
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('With admin option'),
          value: _admin,
          onChanged: (v) {
            _admin = v;
            _edited();
          },
        ),
    ],
  );
}
