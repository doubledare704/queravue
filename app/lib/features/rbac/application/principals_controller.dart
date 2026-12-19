import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/rbac_repository.dart';
import '../domain/rbac_models.dart';
import 'rbac_providers.dart';

@immutable
class PrincipalsState {
  const PrincipalsState({
    this.items = const [],
    this.search = '',
    this.kind,
    this.nextToken = '',
    this.loading = false,
    this.failure,
  });

  final List<Principal> items;
  final String search;
  final PrincipalKind? kind;
  final String nextToken;
  final bool loading;
  final RbacFailure? failure;

  bool get hasMore => nextToken.isNotEmpty;

  List<Principal> _filtered({required bool builtIn}) => [
    for (final p in items)
      if (p.builtIn == builtIn && (kind == null || p.kind == kind)) p,
  ];

  List<Principal> get regular => _filtered(builtIn: false);
  List<Principal> get builtIns => _filtered(builtIn: true);

  bool get hasHost => items.any((p) => p.ref.host.isNotEmpty);
  bool get hasDatabase => items.any((p) => p.ref.database.isNotEmpty);

  PrincipalsState copyWith({
    List<Principal>? items,
    String? search,
    PrincipalKind? kind,
    bool clearKind = false,
    String? nextToken,
    bool? loading,
    RbacFailure? failure,
    bool clearFailure = false,
  }) => PrincipalsState(
    items: items ?? this.items,
    search: search ?? this.search,
    kind: clearKind ? null : (kind ?? this.kind),
    nextToken: nextToken ?? this.nextToken,
    loading: loading ?? this.loading,
    failure: clearFailure ? null : (failure ?? this.failure),
  );
}

class PrincipalsController extends Notifier<PrincipalsState> {
  PrincipalsController(this.connectionId);

  static const searchDebounce = Duration(milliseconds: 250);

  final String connectionId;
  Timer? _debounce;
  int _generation = 0;

  @override
  PrincipalsState build() {
    ref.onDispose(() {
      _debounce?.cancel();
      _generation++;
    });
    return const PrincipalsState();
  }

  Future<void> load() => _fetch(reset: true);

  Future<void> refresh() => _fetch(reset: true);

  Future<void> loadMore() async {
    if (state.loading || !state.hasMore) return;
    await _fetch(reset: false);
  }

  void setSearch(String text) {
    _debounce?.cancel();
    state = state.copyWith(search: text);
    _debounce = Timer(searchDebounce, load);
  }

  void setKind(PrincipalKind? kind) =>
      state = state.copyWith(kind: kind, clearKind: kind == null);

  Future<void> _fetch({required bool reset}) async {
    final sessionId = ref.read(rbacSessionIdProvider(connectionId));
    if (sessionId == null) return;
    final generation = ++_generation;
    state = state.copyWith(loading: true, clearFailure: true);
    try {
      final page = await ref
          .read(rbacRepositoryProvider)
          .listPrincipals(
            sessionId,
            search: state.search,
            pageToken: reset ? '' : state.nextToken,
          );
      if (generation != _generation) return;
      state = state.copyWith(
        items: reset ? page.items : [...state.items, ...page.items],
        nextToken: page.nextToken,
        loading: false,
      );
    } on RbacFailure catch (f) {
      if (generation != _generation) return;
      state = state.copyWith(loading: false, failure: f);
    }
  }
}

final principalsControllerProvider = NotifierProvider.autoDispose
    .family<PrincipalsController, PrincipalsState, String>(
      PrincipalsController.new,
    );
