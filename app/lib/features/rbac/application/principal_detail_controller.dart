import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/rbac_repository.dart';
import '../domain/rbac_models.dart';
import 'rbac_providers.dart';

@immutable
class PrincipalDetailState {
  const PrincipalDetailState({
    this.selected,
    this.detail,
    this.grants = const [],
    this.nextGrantToken = '',
    this.loading = false,
    this.failure,
  });

  final PrincipalRef? selected;
  final PrincipalDetail? detail;
  final List<Grant> grants;
  final String nextGrantToken;
  final bool loading;
  final RbacFailure? failure;

  bool get hasMoreGrants => nextGrantToken.isNotEmpty;

  Map<GrantObjectKind, List<Grant>> get grantsByKind {
    final groups = <GrantObjectKind, List<Grant>>{};
    for (final g in grants) {
      (groups[g.object.kind] ??= []).add(g);
    }
    return groups;
  }

  PrincipalDetailState copyWith({
    PrincipalDetail? detail,
    List<Grant>? grants,
    String? nextGrantToken,
    bool? loading,
    RbacFailure? failure,
    bool clearFailure = false,
  }) => PrincipalDetailState(
    selected: selected,
    detail: detail ?? this.detail,
    grants: grants ?? this.grants,
    nextGrantToken: nextGrantToken ?? this.nextGrantToken,
    loading: loading ?? this.loading,
    failure: clearFailure ? null : (failure ?? this.failure),
  );
}

class PrincipalDetailController extends Notifier<PrincipalDetailState> {
  PrincipalDetailController(this.connectionId);

  final String connectionId;
  int _generation = 0;

  @override
  PrincipalDetailState build() {
    ref.onDispose(() => _generation++);
    return const PrincipalDetailState();
  }

  Future<void> select(PrincipalRef? ref) async {
    _generation++;
    state = PrincipalDetailState(selected: ref, loading: ref != null);
    if (ref != null) await _load(ref, _generation);
  }

  Future<void> refresh() async {
    final ref = state.selected;
    if (ref != null) await select(ref);
  }

  Future<void> loadMoreGrants() async {
    final sessionId = ref.read(rbacSessionIdProvider(connectionId));
    final selected = state.selected;
    if (sessionId == null || selected == null || !state.hasMoreGrants) return;
    final generation = _generation;
    try {
      final page = await ref
          .read(rbacRepositoryProvider)
          .listGrants(sessionId, selected, pageToken: state.nextGrantToken);
      if (generation != _generation) return;
      state = state.copyWith(
        grants: [...state.grants, ...page.items],
        nextGrantToken: page.nextToken,
      );
    } on RbacFailure catch (f) {
      if (generation == _generation) state = state.copyWith(failure: f);
    }
  }

  Future<void> _load(PrincipalRef target, int generation) async {
    final sessionId = ref.read(rbacSessionIdProvider(connectionId));
    if (sessionId == null) return;
    final repo = ref.read(rbacRepositoryProvider);
    try {
      final results = await Future.wait<Object>([
        repo.describe(sessionId, target),
        repo.listGrants(sessionId, target),
      ]);
      if (generation != _generation) return;
      final grants = results[1] as RbacPage<Grant>;
      state = state.copyWith(
        detail: results[0] as PrincipalDetail,
        grants: grants.items,
        nextGrantToken: grants.nextToken,
        loading: false,
      );
    } on RbacFailure catch (f) {
      if (generation == _generation) {
        state = state.copyWith(loading: false, failure: f);
      }
    }
  }
}

final principalDetailControllerProvider = NotifierProvider.autoDispose
    .family<PrincipalDetailController, PrincipalDetailState, String>(
      PrincipalDetailController.new,
    );
