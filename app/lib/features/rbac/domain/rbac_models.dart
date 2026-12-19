import 'package:flutter/foundation.dart';

enum PrincipalKind { user, role }

@immutable
class PrincipalRef {
  const PrincipalRef({required this.name, this.host = '', this.database = ''});

  final String name;
  final String host;
  final String database;

  String get label => [
    if (host.isNotEmpty) '$name@$host' else name,
    if (database.isNotEmpty) '($database)',
  ].join(' ');

  @override
  bool operator ==(Object other) =>
      other is PrincipalRef &&
      other.name == name &&
      other.host == host &&
      other.database == database;

  @override
  int get hashCode => Object.hash(name, host, database);
}

@immutable
class PrincipalAttribute {
  const PrincipalAttribute(this.key, this.value);

  final String key;
  final String value;
}

@immutable
class Principal {
  const Principal({
    required this.ref,
    required this.kind,
    this.builtIn = false,
    this.isSessionLogin = false,
    this.attributes = const [],
  });

  final PrincipalRef ref;
  final PrincipalKind kind;
  final bool builtIn;
  final bool isSessionLogin;
  final List<PrincipalAttribute> attributes;

  String? attribute(String key) =>
      attributes.where((a) => a.key == key).firstOrNull?.value;
}

@immutable
class Membership {
  const Membership({
    required this.role,
    this.adminOption = false,
    this.inherit = false,
  });

  final PrincipalRef role;
  final bool adminOption;
  final bool inherit;
}

enum GrantObjectKind {
  global,
  database,
  schema,
  table,
  column,
  routine,
  sequence,
  collection,
}

@immutable
class GrantObject {
  const GrantObject(this.kind, [this.path = const []]);

  final GrantObjectKind kind;
  final List<String> path;

  String get label => path.isEmpty ? '(all)' : path.join('.');
}

@immutable
class Grant {
  const Grant({
    required this.grantee,
    required this.object,
    required this.privileges,
    this.grantOption = false,
    this.inheritedFrom,
  });

  final PrincipalRef grantee;
  final GrantObject object;
  final List<String> privileges;
  final bool grantOption;
  final PrincipalRef? inheritedFrom;
}

@immutable
class RbacPage<T> {
  const RbacPage(this.items, this.nextToken);

  final List<T> items;
  final String nextToken;
}

@immutable
class PrincipalDetail {
  const PrincipalDetail(this.principal, this.memberships);

  final Principal principal;
  final List<Membership> memberships;
}

sealed class RbacChange {
  const RbacChange();
}

class CreatePrincipal extends RbacChange {
  const CreatePrincipal({
    required this.ref,
    required this.kind,
    this.attributes = const [],
    this.password = '',
  });

  final PrincipalRef ref;
  final PrincipalKind kind;
  final List<PrincipalAttribute> attributes;
  final String password;
}

class AlterPrincipal extends RbacChange {
  const AlterPrincipal({required this.ref, required this.attributes});

  final PrincipalRef ref;
  final List<PrincipalAttribute> attributes;
}

class DropPrincipal extends RbacChange {
  const DropPrincipal(this.ref);

  final PrincipalRef ref;
}

class GrantPrivileges extends RbacChange {
  const GrantPrivileges({
    required this.grantee,
    required this.object,
    required this.privileges,
    this.grantOption = false,
  });

  final PrincipalRef grantee;
  final GrantObject object;
  final List<String> privileges;
  final bool grantOption;
}

class RevokePrivileges extends RbacChange {
  const RevokePrivileges({
    required this.grantee,
    required this.object,
    required this.privileges,
  });

  final PrincipalRef grantee;
  final GrantObject object;
  final List<String> privileges;
}

class SetMembership extends RbacChange {
  const SetMembership({
    required this.member,
    required this.role,
    required this.granted,
    this.adminOption = false,
  });

  final PrincipalRef member;
  final PrincipalRef role;
  final bool granted;
  final bool adminOption;
}

class SetPassword extends RbacChange {
  const SetPassword({required this.ref, required this.password});

  final PrincipalRef ref;
  final String password;
}

enum RbacWarningKind { production, selfLockout, builtIn, other }

@immutable
class RbacWarning {
  const RbacWarning(this.kind, this.message);

  final RbacWarningKind kind;
  final String message;
}

@immutable
class RbacPreview {
  const RbacPreview({
    required this.token,
    required this.script,
    this.warnings = const [],
  });

  final String token;
  final String script;
  final List<RbacWarning> warnings;

  bool has(RbacWarningKind kind) => warnings.any((w) => w.kind == kind);
}

enum RbacFailureKind {
  unspecified,
  unsupported,
  permissionDenied,
  previewStale,
  confirmationRequired,
  selfLockoutConfirmationRequired,
  builtIn,
  transport,
}

@immutable
class RbacFailure implements Exception {
  const RbacFailure(this.kind, this.message, {this.hint = ''});

  final RbacFailureKind kind;
  final String message;
  final String hint;

  @override
  String toString() => 'RbacFailure(${kind.name}): $message';
}
