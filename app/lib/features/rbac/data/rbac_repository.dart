import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grpc/grpc.dart';

import '../../../core_client/core_connection.dart';
import '../../../core_client/core_providers.dart';
import '../../../core_client/gen/queravue/v1/rbac.pbgrpc.dart' as pb;
import '../domain/rbac_models.dart';

abstract interface class RbacRepository {
  Future<RbacPage<Principal>> listPrincipals(
    String sessionId, {
    String search = '',
    String pageToken = '',
  });

  Future<PrincipalDetail> describe(String sessionId, PrincipalRef ref);

  Future<RbacPage<Grant>> listGrants(
    String sessionId,
    PrincipalRef ref, {
    String pageToken = '',
  });

  Future<RbacPreview> preview(String sessionId, RbacChange change);

  Future<String> apply(
    String sessionId,
    RbacChange change, {
    required String previewToken,
    bool confirmed = false,
    bool confirmedSelfLockout = false,
  });
}

final rbacRepositoryProvider = Provider<RbacRepository>((ref) {
  final supervisor = ref.watch(coreSupervisorProvider);
  return GrpcRbacRepository(() => supervisor.connection);
});

class GrpcRbacRepository implements RbacRepository {
  GrpcRbacRepository(this._connection);

  final CoreConnection? Function() _connection;

  static const pageSize = 500;
  static final _options = CallOptions(timeout: const Duration(seconds: 30));

  pb.RbacServiceClient get _service =>
      (_connection() ?? (throw StateError('Core is not connected')))
          .rbacService;

  Future<T> _call<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on GrpcError catch (e) {
      throw RbacFailure(RbacFailureKind.transport, e.message ?? e.codeName);
    }
  }

  @override
  Future<RbacPage<Principal>> listPrincipals(
    String sessionId, {
    String search = '',
    String pageToken = '',
  }) => _call(() async {
    final r = await _service.listPrincipals(
      pb.ListPrincipalsRequest(
        sessionId: sessionId,
        search: search,
        pageSize: pageSize,
        pageToken: pageToken,
      ),
      options: _options,
    );
    _throwIfError(r.hasError() ? r.error : null);
    return RbacPage(r.principals.map(_principal).toList(), r.nextPageToken);
  });

  @override
  Future<PrincipalDetail> describe(String sessionId, PrincipalRef ref) =>
      _call(() async {
        final r = await _service.describePrincipal(
          pb.DescribePrincipalRequest(sessionId: sessionId, ref: _ref(ref)),
          options: _options,
        );
        _throwIfError(r.hasError() ? r.error : null);
        return PrincipalDetail(_principal(r.principal), [
          for (final m in r.memberships)
            Membership(
              role: _fromRef(m.role),
              adminOption: m.adminOption,
              inherit: m.inherit,
            ),
        ]);
      });

  @override
  Future<RbacPage<Grant>> listGrants(
    String sessionId,
    PrincipalRef ref, {
    String pageToken = '',
  }) => _call(() async {
    final r = await _service.listGrants(
      pb.ListGrantsRequest(
        sessionId: sessionId,
        principal: _ref(ref),
        pageSize: pageSize,
        pageToken: pageToken,
      ),
      options: _options,
    );
    _throwIfError(r.hasError() ? r.error : null);
    return RbacPage(r.grants.map(_grant).toList(), r.nextPageToken);
  });

  @override
  Future<RbacPreview> preview(String sessionId, RbacChange change) => _call(
    () async {
      final r = await _service.previewChange(
        pb.PreviewChangeRequest(sessionId: sessionId, change: _change(change)),
        options: _options,
      );
      _throwIfError(r.hasError() ? r.error : null);
      return RbacPreview(
        token: r.previewToken,
        script: r.script,
        warnings: [
          for (final w in r.warnings)
            RbacWarning(_warningKind(w.kind), w.message),
        ],
      );
    },
  );

  @override
  Future<String> apply(
    String sessionId,
    RbacChange change, {
    required String previewToken,
    bool confirmed = false,
    bool confirmedSelfLockout = false,
  }) => _call(() async {
    final r = await _service.applyChange(
      pb.ApplyChangeRequest(
        sessionId: sessionId,
        previewToken: previewToken,
        change: _change(change),
        confirmed: confirmed,
        confirmedSelfLockout: confirmedSelfLockout,
      ),
      options: _options,
    );
    _throwIfError(r.hasError() ? r.error : null);
    return r.script;
  });
}

void _throwIfError(pb.RbacError? e) {
  if (e == null) return;
  throw RbacFailure(_failureKind(e.kind), e.message, hint: e.hint);
}

RbacFailureKind _failureKind(pb.RbacErrorKind k) => switch (k) {
  pb.RbacErrorKind.RBAC_ERROR_KIND_UNSUPPORTED => RbacFailureKind.unsupported,
  pb.RbacErrorKind.RBAC_ERROR_KIND_PERMISSION_DENIED =>
    RbacFailureKind.permissionDenied,
  pb.RbacErrorKind.RBAC_ERROR_KIND_PREVIEW_STALE =>
    RbacFailureKind.previewStale,
  pb.RbacErrorKind.RBAC_ERROR_KIND_CONFIRMATION_REQUIRED =>
    RbacFailureKind.confirmationRequired,
  pb.RbacErrorKind.RBAC_ERROR_KIND_SELF_LOCKOUT_CONFIRMATION_REQUIRED =>
    RbacFailureKind.selfLockoutConfirmationRequired,
  pb.RbacErrorKind.RBAC_ERROR_KIND_BUILT_IN => RbacFailureKind.builtIn,
  _ => RbacFailureKind.unspecified,
};

RbacWarningKind _warningKind(pb.RbacWarningKind k) => switch (k) {
  pb.RbacWarningKind.RBAC_WARNING_KIND_PRODUCTION => RbacWarningKind.production,
  pb.RbacWarningKind.RBAC_WARNING_KIND_SELF_LOCKOUT =>
    RbacWarningKind.selfLockout,
  pb.RbacWarningKind.RBAC_WARNING_KIND_BUILT_IN => RbacWarningKind.builtIn,
  _ => RbacWarningKind.other,
};

PrincipalRef _fromRef(pb.PrincipalRef r) =>
    PrincipalRef(name: r.name, host: r.host, database: r.database);

pb.PrincipalRef _ref(PrincipalRef r) =>
    pb.PrincipalRef(name: r.name, host: r.host, database: r.database);

Principal _principal(pb.Principal p) => Principal(
  ref: _fromRef(p.ref),
  kind: p.kind == pb.PrincipalKind.PRINCIPAL_KIND_ROLE
      ? PrincipalKind.role
      : PrincipalKind.user,
  builtIn: p.builtIn,
  isSessionLogin: p.isSessionLogin,
  attributes: [
    for (final a in p.attributes) PrincipalAttribute(a.key, a.value),
  ],
);

const _objectKinds = {
  pb.GrantObjectKind.GRANT_OBJECT_KIND_GLOBAL: GrantObjectKind.global,
  pb.GrantObjectKind.GRANT_OBJECT_KIND_DATABASE: GrantObjectKind.database,
  pb.GrantObjectKind.GRANT_OBJECT_KIND_SCHEMA: GrantObjectKind.schema,
  pb.GrantObjectKind.GRANT_OBJECT_KIND_TABLE: GrantObjectKind.table,
  pb.GrantObjectKind.GRANT_OBJECT_KIND_COLUMN: GrantObjectKind.column,
  pb.GrantObjectKind.GRANT_OBJECT_KIND_ROUTINE: GrantObjectKind.routine,
  pb.GrantObjectKind.GRANT_OBJECT_KIND_SEQUENCE: GrantObjectKind.sequence,
  pb.GrantObjectKind.GRANT_OBJECT_KIND_COLLECTION: GrantObjectKind.collection,
};

Grant _grant(pb.Grant g) => Grant(
  grantee: _fromRef(g.grantee),
  object: GrantObject(
    _objectKinds[g.object.kind] ?? GrantObjectKind.global,
    List.of(g.object.path),
  ),
  privileges: List.of(g.privileges),
  grantOption: g.grantOption,
  inheritedFrom: g.hasInheritedFrom() ? _fromRef(g.inheritedFrom) : null,
);

pb.GrantObject _object(GrantObject o) => pb.GrantObject(
  kind: _objectKinds.entries.firstWhere((e) => e.value == o.kind).key,
  path: o.path,
);

List<pb.PrincipalAttribute> _attributes(List<PrincipalAttribute> l) => [
  for (final a in l) pb.PrincipalAttribute(key: a.key, value: a.value),
];

pb.RbacChange _change(RbacChange c) => switch (c) {
  CreatePrincipal() => pb.RbacChange(
    createPrincipal: pb.CreatePrincipal(
      ref: _ref(c.ref),
      kind: c.kind == PrincipalKind.role
          ? pb.PrincipalKind.PRINCIPAL_KIND_ROLE
          : pb.PrincipalKind.PRINCIPAL_KIND_USER,
      attributes: _attributes(c.attributes),
      password: c.password,
    ),
  ),
  AlterPrincipal() => pb.RbacChange(
    alterPrincipal: pb.AlterPrincipal(
      ref: _ref(c.ref),
      attributes: _attributes(c.attributes),
    ),
  ),
  DropPrincipal() => pb.RbacChange(
    dropPrincipal: pb.DropPrincipal(ref: _ref(c.ref)),
  ),
  GrantPrivileges() => pb.RbacChange(
    grant: pb.GrantPrivileges(
      grantee: _ref(c.grantee),
      object: _object(c.object),
      privileges: c.privileges,
      grantOption: c.grantOption,
    ),
  ),
  RevokePrivileges() => pb.RbacChange(
    revoke: pb.RevokePrivileges(
      grantee: _ref(c.grantee),
      object: _object(c.object),
      privileges: c.privileges,
    ),
  ),
  SetMembership() => pb.RbacChange(
    setMembership: pb.SetMembership(
      member: _ref(c.member),
      role: _ref(c.role),
      granted: c.granted,
      adminOption: c.adminOption,
    ),
  ),
  SetPassword() => pb.RbacChange(
    setPassword: pb.SetPassword(ref: _ref(c.ref), password: c.password),
  ),
};
