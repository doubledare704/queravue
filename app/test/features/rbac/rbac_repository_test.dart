import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';
import 'package:queravue/core_client/core_connection.dart';
import 'package:queravue/core_client/gen/queravue/v1/rbac.pbgrpc.dart' as pb;
import 'package:queravue/features/rbac/data/rbac_repository.dart';
import 'package:queravue/features/rbac/domain/rbac_models.dart';

class _Connection extends Fake implements CoreConnection {
  _Connection(this.rbacService);

  @override
  final _Service rbacService;
}

class _Service extends Fake implements pb.RbacServiceClient {
  pb.RbacError? error;
  GrpcError? transport;
  pb.ListPrincipalsRequest? listRequest;
  pb.PreviewChangeRequest? previewRequest;
  pb.ApplyChangeRequest? applyRequest;

  T _answer<T>(T Function(pb.RbacError?) build) {
    if (transport != null) throw transport!;
    return build(error);
  }

  @override
  ResponseFuture<pb.ListPrincipalsResponse> listPrincipals(
    pb.ListPrincipalsRequest request, {
    CallOptions? options,
  }) {
    listRequest = request;
    return _future(
      _answer(
        (e) => pb.ListPrincipalsResponse(
          principals: [
            pb.Principal(
              ref: pb.PrincipalRef(name: 'app', host: '%'),
              kind: pb.PrincipalKind.PRINCIPAL_KIND_USER,
              isSessionLogin: true,
              attributes: [pb.PrincipalAttribute(key: 'login', value: 'true')],
            ),
            pb.Principal(
              ref: pb.PrincipalRef(name: 'pg_monitor'),
              kind: pb.PrincipalKind.PRINCIPAL_KIND_ROLE,
              builtIn: true,
            ),
          ],
          nextPageToken: 'next',
          error: e,
        ),
      ),
    );
  }

  @override
  ResponseFuture<pb.ListGrantsResponse> listGrants(
    pb.ListGrantsRequest request, {
    CallOptions? options,
  }) => _future(
    _answer(
      (e) => pb.ListGrantsResponse(
        grants: [
          pb.Grant(
            grantee: pb.PrincipalRef(name: 'app'),
            object: pb.GrantObject(
              kind: pb.GrantObjectKind.GRANT_OBJECT_KIND_TABLE,
              path: ['public', 'orders'],
            ),
            privileges: ['SELECT'],
            grantOption: true,
            inheritedFrom: pb.PrincipalRef(name: 'readers'),
          ),
        ],
        error: e,
      ),
    ),
  );

  @override
  ResponseFuture<pb.DescribePrincipalResponse> describePrincipal(
    pb.DescribePrincipalRequest request, {
    CallOptions? options,
  }) => _future(
    _answer(
      (e) => pb.DescribePrincipalResponse(
        principal: pb.Principal(ref: request.ref),
        memberships: [
          pb.Membership(
            role: pb.PrincipalRef(name: 'readers'),
            adminOption: true,
            inherit: true,
          ),
        ],
        error: e,
      ),
    ),
  );

  @override
  ResponseFuture<pb.PreviewChangeResponse> previewChange(
    pb.PreviewChangeRequest request, {
    CallOptions? options,
  }) {
    previewRequest = request;
    return _future(
      _answer(
        (e) => pb.PreviewChangeResponse(
          previewToken: 'tok',
          script: 'CREATE ROLE x PASSWORD ********',
          warnings: [
            pb.RbacWarning(
              kind: pb.RbacWarningKind.RBAC_WARNING_KIND_SELF_LOCKOUT,
              message: 'lockout',
            ),
          ],
          error: e,
        ),
      ),
    );
  }

  @override
  ResponseFuture<pb.ApplyChangeResponse> applyChange(
    pb.ApplyChangeRequest request, {
    CallOptions? options,
  }) {
    applyRequest = request;
    return _future(
      _answer((e) => pb.ApplyChangeResponse(script: 'done', error: e)),
    );
  }
}

ResponseFuture<R> _future<R>(R value) =>
    _ImmediateCall<R>(value) as ResponseFuture<R>;

class _ImmediateCall<R> extends Fake implements ResponseFuture<R> {
  _ImmediateCall(this.value);

  final R value;

  @override
  Future<S> then<S>(FutureOr<S> Function(R) onValue, {Function? onError}) =>
      Future.value(value).then(onValue, onError: onError);

  @override
  Future<R> catchError(Function onError, {bool Function(Object)? test}) =>
      Future.value(value);

  @override
  Future<R> whenComplete(FutureOr<void> Function() action) =>
      Future.value(value).whenComplete(action);

  @override
  Future<R> timeout(Duration timeLimit, {FutureOr<R> Function()? onTimeout}) =>
      Future.value(value);

  @override
  Stream<R> asStream() => Stream.value(value);
}

void main() {
  late _Service service;
  late GrpcRbacRepository repo;

  setUp(() {
    service = _Service();
    repo = GrpcRbacRepository(() => _Connection(service));
  });

  test('maps principals and sends the search, page size and token', () async {
    final page = await repo.listPrincipals('s', search: 'ap', pageToken: 't');
    expect(service.listRequest!.pageSize, 500);
    expect(service.listRequest!.search, 'ap');
    expect(service.listRequest!.pageToken, 't');
    expect(page.nextToken, 'next');
    final app = page.items.first;
    expect(app.ref, const PrincipalRef(name: 'app', host: '%'));
    expect(app.kind, PrincipalKind.user);
    expect(app.isSessionLogin, isTrue);
    expect(app.attribute('login'), 'true');
    expect(page.items.last.builtIn, isTrue);
    expect(page.items.last.kind, PrincipalKind.role);
  });

  test('maps grants with inherited-from and memberships', () async {
    final grants = await repo.listGrants('s', const PrincipalRef(name: 'app'));
    final g = grants.items.single;
    expect(g.object.kind, GrantObjectKind.table);
    expect(g.object.path, ['public', 'orders']);
    expect(g.grantOption, isTrue);
    expect(g.inheritedFrom, const PrincipalRef(name: 'readers'));
    final detail = await repo.describe('s', const PrincipalRef(name: 'app'));
    expect(detail.memberships.single.adminOption, isTrue);
    expect(detail.memberships.single.inherit, isTrue);
  });

  test('preview maps the script, token and warnings', () async {
    final preview = await repo.preview(
      's',
      const CreatePrincipal(
        ref: PrincipalRef(name: 'x'),
        kind: PrincipalKind.user,
        password: 'pw',
      ),
    );
    expect(preview.token, 'tok');
    expect(preview.has(RbacWarningKind.selfLockout), isTrue);
    expect(service.previewRequest!.change.createPrincipal.password, 'pw');
  });

  test(
    'apply re-sends the change, token and both confirmation flags',
    () async {
      final script = await repo.apply(
        's',
        const SetPassword(
          ref: PrincipalRef(name: 'x'),
          password: 'pw',
        ),
        previewToken: 'tok',
        confirmed: true,
        confirmedSelfLockout: true,
      );
      expect(script, 'done');
      final r = service.applyRequest!;
      expect(r.previewToken, 'tok');
      expect(r.confirmed, isTrue);
      expect(r.confirmedSelfLockout, isTrue);
      expect(r.change.setPassword.password, 'pw');
    },
  );

  test('every change type converts to its operation', () async {
    const ref = PrincipalRef(name: 'x');
    const object = GrantObject(GrantObjectKind.table, ['t']);
    final changes = <RbacChange, pb.RbacChange_Operation>{
      const AlterPrincipal(ref: ref, attributes: []):
          pb.RbacChange_Operation.alterPrincipal,
      const DropPrincipal(ref): pb.RbacChange_Operation.dropPrincipal,
      const GrantPrivileges(grantee: ref, object: object, privileges: ['A']):
          pb.RbacChange_Operation.grant,
      const RevokePrivileges(grantee: ref, object: object, privileges: ['A']):
          pb.RbacChange_Operation.revoke,
      const SetMembership(member: ref, role: ref, granted: true):
          pb.RbacChange_Operation.setMembership,
    };
    for (final e in changes.entries) {
      await repo.preview('s', e.key);
      expect(service.previewRequest!.change.whichOperation(), e.value);
    }
  });

  group('in-band errors', () {
    final kinds = {
      pb.RbacErrorKind.RBAC_ERROR_KIND_UNSUPPORTED: RbacFailureKind.unsupported,
      pb.RbacErrorKind.RBAC_ERROR_KIND_PERMISSION_DENIED:
          RbacFailureKind.permissionDenied,
      pb.RbacErrorKind.RBAC_ERROR_KIND_PREVIEW_STALE:
          RbacFailureKind.previewStale,
      pb.RbacErrorKind.RBAC_ERROR_KIND_CONFIRMATION_REQUIRED:
          RbacFailureKind.confirmationRequired,
      pb.RbacErrorKind.RBAC_ERROR_KIND_SELF_LOCKOUT_CONFIRMATION_REQUIRED:
          RbacFailureKind.selfLockoutConfirmationRequired,
      pb.RbacErrorKind.RBAC_ERROR_KIND_BUILT_IN: RbacFailureKind.builtIn,
      pb.RbacErrorKind.RBAC_ERROR_KIND_UNSPECIFIED: RbacFailureKind.unspecified,
    };
    for (final e in kinds.entries) {
      test(
        '${e.key.name} becomes ${e.value.name} with message and hint',
        () async {
          service.error = pb.RbacError(
            kind: e.key,
            message: 'why',
            hint: 'CREATEROLE',
          );
          for (final call in <Future<Object?> Function()>[
            () => repo.listPrincipals('s'),
            () => repo.describe('s', const PrincipalRef(name: 'x')),
            () => repo.listGrants('s', const PrincipalRef(name: 'x')),
            () =>
                repo.preview('s', const DropPrincipal(PrincipalRef(name: 'x'))),
            () => repo.apply(
              's',
              const DropPrincipal(PrincipalRef(name: 'x')),
              previewToken: 't',
            ),
          ]) {
            await expectLater(
              call(),
              throwsA(
                isA<RbacFailure>()
                    .having((f) => f.kind, 'kind', e.value)
                    .having((f) => f.message, 'message', 'why')
                    .having((f) => f.hint, 'hint', 'CREATEROLE'),
              ),
            );
          }
        },
      );
    }
  });

  test('a transport error becomes a transport failure', () async {
    service.transport = GrpcError.unavailable('down');
    await expectLater(
      repo.listPrincipals('s'),
      throwsA(
        isA<RbacFailure>().having(
          (f) => f.kind,
          'kind',
          RbacFailureKind.transport,
        ),
      ),
    );
  });
}
