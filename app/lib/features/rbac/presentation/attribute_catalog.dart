enum AttributeInput { flag, number, text }

class AttributeSpec {
  const AttributeSpec(this.label, this.input, {this.readOnly = false});

  final String label;
  final AttributeInput input;
  final bool readOnly;
}

const _specs = {
  'login': AttributeSpec('Can log in', AttributeInput.flag),
  'superuser': AttributeSpec('Superuser', AttributeInput.flag),
  'createdb': AttributeSpec('Can create databases', AttributeInput.flag),
  'createrole': AttributeSpec('Can create roles', AttributeInput.flag),
  'inherit': AttributeSpec('Inherits privileges', AttributeInput.flag),
  'replication': AttributeSpec('Replication', AttributeInput.flag),
  'bypassrls': AttributeSpec('Bypass row security', AttributeInput.flag),
  'connection_limit': AttributeSpec('Connection limit', AttributeInput.number),
  'valid_until': AttributeSpec('Valid until', AttributeInput.text),
  'account_locked': AttributeSpec('Account locked', AttributeInput.flag),
  'password_expired': AttributeSpec('Password expired', AttributeInput.flag),
  'password_lifetime': AttributeSpec('Password lifetime', AttributeInput.text),
  'max_user_connections': AttributeSpec(
    'Max user connections',
    AttributeInput.number,
  ),
  'max_connections_per_hour': AttributeSpec(
    'Connections per hour',
    AttributeInput.number,
  ),
  'max_queries_per_hour': AttributeSpec(
    'Queries per hour',
    AttributeInput.number,
  ),
  'max_updates_per_hour': AttributeSpec(
    'Updates per hour',
    AttributeInput.number,
  ),
  'require_ssl': AttributeSpec('Require TLS', AttributeInput.flag),
  'mechanisms': AttributeSpec('Auth mechanisms', AttributeInput.text),
  'authentication_restrictions': AttributeSpec(
    'Authentication restrictions',
    AttributeInput.text,
  ),
  'plugin': AttributeSpec('Auth plugin', AttributeInput.text, readOnly: true),
  'default_roles': AttributeSpec(
    'Default roles',
    AttributeInput.text,
    readOnly: true,
  ),
  'partial_revokes': AttributeSpec(
    'Partial revokes',
    AttributeInput.text,
    readOnly: true,
  ),
  'user_id': AttributeSpec('User id', AttributeInput.text, readOnly: true),
};

AttributeSpec attributeSpec(String key) =>
    _specs[key] ?? AttributeSpec(key, AttributeInput.text);
