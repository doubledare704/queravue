import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../application/principal_detail_controller.dart';
import '../application/rbac_providers.dart';
import '../domain/rbac_models.dart';
import 'attribute_catalog.dart';
import 'rbac_editor_dialog.dart';
import 'rbac_failure_banner.dart';
import 'rbac_grant_forms.dart' show grantObjectKindLabels;
import '../../../shared/theme.dart';

sealed class _GrantLine {
  const _GrantLine();
}

class _GroupLine extends _GrantLine {
  const _GroupLine(this.kind, this.count);

  final GrantObjectKind kind;
  final int count;
}

class _GrantRowLine extends _GrantLine {
  const _GrantRowLine(this.grant);

  final Grant grant;
}

class PrincipalDetailPane extends ConsumerStatefulWidget {
  const PrincipalDetailPane({super.key, required this.connectionId});

  final String connectionId;

  @override
  ConsumerState<PrincipalDetailPane> createState() =>
      _PrincipalDetailPaneState();
}

class _PrincipalDetailPaneState extends ConsumerState<PrincipalDetailPane> {
  final _scroll = ScrollController();

  String get _id => widget.connectionId;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.hasClients && _scroll.position.extentAfter < 600) {
        ref
            .read(principalDetailControllerProvider(_id).notifier)
            .loadMoreGrants();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  List<_GrantLine> _lines(PrincipalDetailState s) => [
    for (final e in s.grantsByKind.entries) ...[
      _GroupLine(e.key, e.value.length),
      for (final g in e.value) _GrantRowLine(g),
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(principalDetailControllerProvider(_id));
    final readOnly = ref.watch(rbacReadOnlyProvider(_id));
    final detail = state.detail;
    if (state.selected == null) {
      return const Center(child: Text('Select a user or role'));
    }
    if (detail == null) {
      return state.failure != null
          ? Padding(
              padding: const EdgeInsets.all(12),
              child: RbacFailureBanner(state.failure!),
            )
          : const Center(child: CircularProgressIndicator());
    }
    final principal = detail.principal;
    final editable = !readOnly && !principal.builtIn;
    final lines = _lines(state);
    return CustomScrollView(
      controller: _scroll,
      slivers: [
        SliverToBoxAdapter(
          child: _Header(
            connectionId: _id,
            principal: principal,
            editable: editable,
            readOnly: readOnly,
          ),
        ),
        SliverToBoxAdapter(child: _Attributes(principal: principal)),
        SliverToBoxAdapter(
          child: _Memberships(
            connectionId: _id,
            principal: principal,
            memberships: detail.memberships,
            editable: editable,
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(
              'Grants',
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
        ),
        SliverFixedExtentList(
          key: const Key('rbac-grants'),
          itemExtent: scaledExtent(context, 36),
          delegate: SliverChildBuilderDelegate(
            childCount: lines.length,
            (context, i) => switch (lines[i]) {
              _GroupLine(:final kind, :final count) => _GroupRow(kind, count),
              _GrantRowLine(:final grant) => _GrantRow(
                grant: grant,
                onRevoke: editable && grant.inheritedFrom == null
                    ? () => showRbacEditor(
                        context,
                        ref,
                        _id,
                        GrantRequest(
                          principal.ref,
                          revoke: true,
                          initial: grant,
                        ),
                      )
                    : null,
              ),
            },
          ),
        ),
        if (lines.isEmpty && !state.loading)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No grants.'),
            ),
          ),
      ],
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({
    required this.connectionId,
    required this.principal,
    required this.editable,
    required this.readOnly,
  });

  final String connectionId;
  final Principal principal;
  final bool editable;
  final bool readOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void open(EditorRequest r) => showRbacEditor(context, ref, connectionId, r);
    final isUser = principal.kind == PrincipalKind.user;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(isUser ? Icons.person : Icons.groups, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  principal.ref.label,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              _action(
                'Edit attributes',
                Icons.edit_outlined,
                editable ? () => open(AlterRequest(principal)) : null,
              ),
              if (isUser)
                _action(
                  'Set password',
                  Icons.password,
                  editable ? () => open(PasswordRequest(principal)) : null,
                ),
              _action(
                'Grant privileges',
                Icons.add_moderator_outlined,
                editable ? () => open(GrantRequest(principal.ref)) : null,
              ),
              _action(
                'Add to role',
                Icons.group_add_outlined,
                editable ? () => open(MembershipRequest(principal.ref)) : null,
              ),
              _action(
                'Drop',
                Icons.delete_outline,
                editable ? () => open(DropRequest(principal)) : null,
                destructive: true,
              ),
            ],
          ),
          if (principal.builtIn)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                key: const Key('rbac-locked'),
                children: [
                  const Icon(Icons.lock_outline, size: 16),
                  const SizedBox(width: 6),
                  Text(
                    'Built-in principal: locked, it cannot be changed.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          if (readOnly)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                key: const Key('rbac-read-only'),
                'Read-only: this server does not let Queravue change users '
                'or roles.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }

  Widget _action(
    String label,
    IconData icon,
    VoidCallback? onPressed, {
    bool destructive = false,
  }) => Builder(
    builder: (context) => IconButton(
      key: Key('rbac-action-$label'),
      tooltip: label,
      icon: Icon(icon, size: 20),
      color: destructive ? Theme.of(context).colorScheme.error : null,
      onPressed: onPressed,
    ),
  );
}

class _Attributes extends StatelessWidget {
  const _Attributes({required this.principal});

  final Principal principal;

  @override
  Widget build(BuildContext context) {
    if (principal.attributes.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final a in principal.attributes)
            Chip(
              visualDensity: VisualDensity.compact,
              label: Text('${attributeSpec(a.key).label}: ${a.value}'),
            ),
        ],
      ),
    );
  }
}

class _Memberships extends ConsumerWidget {
  const _Memberships({
    required this.connectionId,
    required this.principal,
    required this.memberships,
    required this.editable,
  });

  final String connectionId;
  final Principal principal;
  final List<Membership> memberships;
  final bool editable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (memberships.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Member of', style: Theme.of(context).textTheme.titleSmall),
          for (final m in memberships)
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${m.role.label}'
                    '${m.adminOption ? '  · admin option' : ''}'
                    '${m.inherit ? '  · inherits' : ''}',
                  ),
                ),
                IconButton(
                  tooltip: 'Remove from ${m.role.label}',
                  icon: const Icon(Icons.remove_circle_outline, size: 18),
                  onPressed: editable
                      ? () => showRbacEditor(
                          context,
                          ref,
                          connectionId,
                          MembershipRequest(
                            principal.ref,
                            granted: false,
                            role: m.role,
                          ),
                        )
                      : null,
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _GroupRow extends StatelessWidget {
  const _GroupRow(this.kind, this.count);

  final GrantObjectKind kind;
  final int count;

  @override
  Widget build(BuildContext context) => Container(
    alignment: Alignment.centerLeft,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    color: Theme.of(context).colorScheme.surfaceContainerHighest,
    child: Text(
      '${grantObjectKindLabels[kind]} ($count)',
      style: Theme.of(context).textTheme.labelLarge,
    ),
  );
}

class _GrantRow extends StatelessWidget {
  const _GrantRow({required this.grant, this.onRevoke});

  final Grant grant;
  final VoidCallback? onRevoke;

  @override
  Widget build(BuildContext context) {
    final inherited = grant.inheritedFrom;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(grant.object.label, overflow: TextOverflow.ellipsis),
          ),
          Expanded(
            flex: 3,
            child: Text(
              '${grant.privileges.join(', ')}'
              '${grant.grantOption ? '  · grant option' : ''}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              inherited == null ? '' : 'via ${inherited.label}',
              key: inherited == null ? null : const Key('rbac-inherited-from'),
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          SizedBox(
            width: 40,
            child: onRevoke == null
                ? null
                : IconButton(
                    tooltip: 'Revoke',
                    icon: const Icon(Icons.remove_moderator_outlined, size: 18),
                    onPressed: onRevoke,
                  ),
          ),
        ],
      ),
    );
  }
}
