import 'package:queravue/features/rbac/data/rbac_repository.dart';
import 'package:queravue/features/rbac/domain/rbac_models.dart';

class FakeRbacRepository implements RbacRepository {
  List<Principal> principals = [];
  Map<PrincipalRef, List<Grant>> grants = {};
  Map<PrincipalRef, List<Membership>> memberships = {};
  int pageSize = 500;

  RbacFailure? listFailure;
  RbacFailure? previewFailure;
  final applyFailures = <RbacFailure>[];
  RbacPreview nextPreview = const RbacPreview(token: 'tok-1', script: 'SQL');

  final listCalls = <({String search, String pageToken})>[];
  final previews = <RbacChange>[];
  final applies =
      <({RbacChange change, String token, bool confirmed, bool lockout})>[];
  int previewCount = 0;

  @override
  Future<RbacPage<Principal>> listPrincipals(
    String sessionId, {
    String search = '',
    String pageToken = '',
  }) async {
    listCalls.add((search: search, pageToken: pageToken));
    if (listFailure != null) throw listFailure!;
    final matching = [
      for (final p in principals)
        if (p.ref.name.toLowerCase().contains(search.toLowerCase())) p,
    ];
    final start = pageToken.isEmpty ? 0 : int.parse(pageToken);
    final end = (start + pageSize).clamp(0, matching.length);
    return RbacPage(
      matching.sublist(start, end),
      end < matching.length ? '$end' : '',
    );
  }

  @override
  Future<PrincipalDetail> describe(String sessionId, PrincipalRef ref) async =>
      PrincipalDetail(
        principals.firstWhere((p) => p.ref == ref),
        memberships[ref] ?? const [],
      );

  @override
  Future<RbacPage<Grant>> listGrants(
    String sessionId,
    PrincipalRef ref, {
    String pageToken = '',
  }) async {
    final all = grants[ref] ?? const <Grant>[];
    final start = pageToken.isEmpty ? 0 : int.parse(pageToken);
    final end = (start + pageSize).clamp(0, all.length);
    return RbacPage(all.sublist(start, end), end < all.length ? '$end' : '');
  }

  @override
  Future<RbacPreview> preview(String sessionId, RbacChange change) async {
    previews.add(change);
    previewCount++;
    if (previewFailure != null) throw previewFailure!;
    return RbacPreview(
      token: 'tok-$previewCount',
      script: nextPreview.script,
      warnings: nextPreview.warnings,
    );
  }

  @override
  Future<String> apply(
    String sessionId,
    RbacChange change, {
    required String previewToken,
    bool confirmed = false,
    bool confirmedSelfLockout = false,
  }) async {
    applies.add((
      change: change,
      token: previewToken,
      confirmed: confirmed,
      lockout: confirmedSelfLockout,
    ));
    if (applyFailures.isNotEmpty) throw applyFailures.removeAt(0);
    return 'APPLIED';
  }
}

Principal fakePrincipal(
  String name, {
  PrincipalKind kind = PrincipalKind.user,
  bool builtIn = false,
  String host = '',
  List<PrincipalAttribute> attributes = const [],
}) => Principal(
  ref: PrincipalRef(name: name, host: host),
  kind: kind,
  builtIn: builtIn,
  attributes: attributes,
);
