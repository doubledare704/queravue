package mssql

import (
	"context"

	"github.com/doubledare704/queravue/core/internal/engine"
)

var _ engine.ReadOnlyAccountVerifier = (*Conn)(nil)

// Lists every permission of the session's login and user beyond reads: server
// and database scope through fn_my_permissions, schema and object grants to
// the user or a role it belongs to, and schemas or objects the user or one of
// its roles owns (owners hold CONTROL without a permission row). Each fixed
// role owns its empty namesake schema, so fixed roles are left out.
const writablePermissionsSQL = `SELECT permission_name COLLATE DATABASE_DEFAULT FROM fn_my_permissions(NULL, 'SERVER')
WHERE permission_name NOT IN ('CONNECT SQL', 'SHOWPLAN') AND permission_name NOT LIKE 'VIEW %'
UNION ALL
SELECT permission_name COLLATE DATABASE_DEFAULT FROM fn_my_permissions(NULL, 'DATABASE')
WHERE permission_name NOT IN ('CONNECT', 'SELECT', 'SHOWPLAN') AND permission_name NOT LIKE 'VIEW %'
UNION ALL
SELECT p.permission_name COLLATE DATABASE_DEFAULT FROM sys.database_permissions p
WHERE p.state IN ('G', 'W') AND p.class IN (1, 3)
  AND p.permission_name NOT IN ('SELECT', 'SHOWPLAN') AND p.permission_name NOT LIKE 'VIEW %'
  AND (p.grantee_principal_id = DATABASE_PRINCIPAL_ID() OR IS_ROLEMEMBER(USER_NAME(p.grantee_principal_id)) = 1)
UNION ALL
SELECT N'OWNS SCHEMA' COLLATE DATABASE_DEFAULT FROM sys.schemas s
JOIN sys.database_principals o ON o.principal_id = s.principal_id
WHERE o.is_fixed_role = 0 AND (o.principal_id = DATABASE_PRINCIPAL_ID() OR IS_ROLEMEMBER(o.name) = 1)
UNION ALL
SELECT N'OWNS OBJECT' COLLATE DATABASE_DEFAULT FROM sys.objects ob
JOIN sys.database_principals o ON o.principal_id = ob.principal_id
WHERE o.is_fixed_role = 0 AND (o.principal_id = DATABASE_PRINCIPAL_ID() OR IS_ROLEMEMBER(o.name) = 1)`

// AccountIsReadOnly implements engine.ReadOnlyAccountVerifier.
func (c *Conn) AccountIsReadOnly(ctx context.Context) (bool, error) {
	conn, err := c.live("verify read-only account")
	if err != nil {
		return false, err
	}
	rows, err := conn.QueryContext(ctx, writablePermissionsSQL)
	if err != nil {
		return false, c.execError(ctx, err)
	}
	writable, err := c.collectStrings(ctx, rows)
	return err == nil && len(writable) == 0, err
}
