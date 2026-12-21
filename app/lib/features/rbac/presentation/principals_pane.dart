import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../application/principal_detail_controller.dart';
import '../application/principals_controller.dart';
import '../domain/rbac_models.dart';
import 'rbac_failure_banner.dart';
import '../../../shared/theme.dart';

const principalRowExtent = 40.0;

sealed class _Entry {
  const _Entry();
}

class _PrincipalEntry extends _Entry {
  const _PrincipalEntry(this.principal);

  final Principal principal;
}

class _BuiltInHeader extends _Entry {
  const _BuiltInHeader(this.count, this.expanded);

  final int count;
  final bool expanded;
}

class PrincipalsPane extends ConsumerStatefulWidget {
  const PrincipalsPane({super.key, required this.connectionId});

  final String connectionId;

  @override
  ConsumerState<PrincipalsPane> createState() => _PrincipalsPaneState();
}

class _PrincipalsPaneState extends ConsumerState<PrincipalsPane> {
  final _scroll = ScrollController();
  final _listFocus = FocusNode(debugLabel: 'rbac-principals');
  bool _builtInsExpanded = false;

  String get _id => widget.connectionId;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.hasClients && _scroll.position.extentAfter < 600) {
        ref.read(principalsControllerProvider(_id).notifier).loadMore();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _listFocus.dispose();
    super.dispose();
  }

  List<_Entry> _entries(PrincipalsState s) => [
    for (final p in s.regular) _PrincipalEntry(p),
    if (s.builtIns.isNotEmpty) ...[
      _BuiltInHeader(s.builtIns.length, _builtInsExpanded),
      if (_builtInsExpanded)
        for (final p in s.builtIns) _PrincipalEntry(p),
    ],
  ];

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final delta = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown => 1,
      LogicalKeyboardKey.arrowUp => -1,
      _ => 0,
    };
    if (delta == 0) return KeyEventResult.ignored;
    final principals = [
      for (final e in _entries(ref.read(principalsControllerProvider(_id))))
        if (e is _PrincipalEntry) e.principal,
    ];
    if (principals.isEmpty) return KeyEventResult.handled;
    final selected = ref.read(principalDetailControllerProvider(_id)).selected;
    final current = principals.indexWhere((p) => p.ref == selected);
    final next = (current + delta).clamp(0, principals.length - 1);
    ref
        .read(principalDetailControllerProvider(_id).notifier)
        .select(principals[next].ref);
    _scrollToVisible(
      _entries(ref.read(principalsControllerProvider(_id))).indexWhere(
        (e) => e is _PrincipalEntry && e.principal == principals[next],
      ),
    );
    return KeyEventResult.handled;
  }

  void _scrollToVisible(int index) {
    if (index < 0 || !_scroll.hasClients) return;
    final top = index * principalRowExtent;
    final position = _scroll.position;
    if (top < position.pixels) {
      _scroll.jumpTo(top);
    } else if (top + principalRowExtent >
        position.pixels + position.viewportDimension) {
      _scroll.jumpTo(top + principalRowExtent - position.viewportDimension);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(principalsControllerProvider(_id));
    final selected = ref.watch(
      principalDetailControllerProvider(_id).select((s) => s.selected),
    );
    final entries = _entries(state);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: TextField(
            key: const Key('rbac-search'),
            decoration: const InputDecoration(
              isDense: true,
              prefixIcon: Icon(Icons.search, size: 18),
              hintText: 'Search users and roles',
            ),
            onChanged: ref
                .read(principalsControllerProvider(_id).notifier)
                .setSearch,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: SegmentedButton<PrincipalKind?>(
            key: const Key('rbac-kind-filter'),
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: null, label: Text('All')),
              ButtonSegment(value: PrincipalKind.user, label: Text('Users')),
              ButtonSegment(value: PrincipalKind.role, label: Text('Roles')),
            ],
            selected: {state.kind},
            onSelectionChanged: (s) => ref
                .read(principalsControllerProvider(_id).notifier)
                .setKind(s.first),
          ),
        ),
        if (state.failure case final failure?)
          Padding(
            padding: const EdgeInsets.all(8),
            child: RbacFailureBanner(failure),
          ),
        if (state.loading) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: Focus(
            focusNode: _listFocus,
            onKeyEvent: _onKey,
            child: ListView.builder(
              key: const Key('rbac-principals'),
              controller: _scroll,
              itemExtent: scaledExtent(context, principalRowExtent),
              itemCount: entries.length,
              itemBuilder: (context, i) => switch (entries[i]) {
                _PrincipalEntry(:final principal) => _PrincipalRow(
                  principal: principal,
                  selected: principal.ref == selected,
                  onTap: () {
                    _listFocus.requestFocus();
                    ref
                        .read(principalDetailControllerProvider(_id).notifier)
                        .select(principal.ref);
                  },
                ),
                _BuiltInHeader(:final count, :final expanded) => ListTile(
                  key: const Key('rbac-builtins-header'),
                  dense: true,
                  leading: Icon(
                    expanded ? Icons.expand_more : Icons.chevron_right,
                    size: 18,
                  ),
                  title: Text('Built-in ($count)'),
                  trailing: const Icon(Icons.lock_outline, size: 16),
                  onTap: () =>
                      setState(() => _builtInsExpanded = !_builtInsExpanded),
                ),
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _PrincipalRow extends StatelessWidget {
  const _PrincipalRow({
    required this.principal,
    required this.selected,
    required this.onTap,
  });

  final Principal principal;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isUser = principal.kind == PrincipalKind.user;
    return Semantics(
      selected: selected,
      label:
          '${isUser ? 'User' : 'Role'} ${principal.ref.label}'
          '${principal.builtIn ? ', built-in, locked' : ''}',
      excludeSemantics: true,
      child: ListTile(
        key: Key('rbac-row-${principal.ref.label}'),
        dense: true,
        selected: selected,
        leading: Icon(
          isUser ? Icons.person_outline : Icons.groups_outlined,
          size: 18,
        ),
        title: Text(principal.ref.label, overflow: TextOverflow.ellipsis),
        trailing: principal.builtIn
            ? const Icon(Icons.lock_outline, size: 14)
            : principal.isSessionLogin
            ? const Tooltip(
                message: 'The login this connection uses',
                child: Icon(Icons.key, size: 14),
              )
            : null,
        onTap: onTap,
      ),
    );
  }
}
