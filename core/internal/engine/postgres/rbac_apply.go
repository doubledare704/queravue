package postgres

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"slices"
	"time"

	"github.com/jackc/pgx/v5"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/sqlutil"
)

type nopSink struct{}

func (nopSink) Columns([]engine.Column) error { return nil }
func (nopSink) Batch([][]engine.Value) error  { return nil }

func (c *Conn) unsupportedChange() error {
	return engine.Errorf(engine.KindUnsupported, c.id, "change principal", "%s changes are not supported; users and roles are read-only here", "CockroachDB")
}

func changePassword(c engine.PrincipalChange) engine.Secret {
	switch {
	case c.Create != nil:
		return c.Create.Password
	case c.SetPassword != nil:
		return c.SetPassword.Password
	}
	return engine.Secret{}
}

// editedNames are the principals a change modifies; roleNames also has the
// roles it only references.
func editedNames(c engine.PrincipalChange) []string {
	switch {
	case c.Create != nil:
		return []string{c.Create.Ref.Name}
	case c.Alter != nil:
		return []string{c.Alter.Ref.Name}
	case c.Drop != nil:
		return []string{c.Drop.Name}
	case c.Grant != nil:
		return []string{c.Grant.Grantee.Name}
	case c.Revoke != nil:
		return []string{c.Revoke.Grantee.Name}
	case c.SetMembership != nil:
		return []string{c.SetMembership.Member.Name}
	case c.SetPassword != nil:
		return []string{c.SetPassword.Ref.Name}
	}
	return nil
}

func roleNames(c engine.PrincipalChange) []string {
	names := editedNames(c)
	if c.SetMembership != nil {
		names = append(names, c.SetMembership.Role.Name)
	}
	return names
}

// BuildChange implements engine.UserManager. It reads the catalog only.
func (c *Conn) BuildChange(ctx context.Context, change engine.PrincipalChange) (engine.ChangePlan, error) {
	plan, _, err := c.plan(ctx, change)
	return plan, err
}

func (c *Conn) plan(ctx context.Context, change engine.PrincipalChange) (engine.ChangePlan, []scriptStep, error) {
	if c.variant == VariantCockroach {
		return engine.ChangePlan{}, nil, c.unsupportedChange()
	}
	conn, err := c.live("build change")
	if err != nil {
		return engine.ChangePlan{}, nil, err
	}
	steps, err := buildSteps(change, c.hasMemberOptions(conn))
	if err != nil {
		return engine.ChangePlan{}, nil, &engine.Error{Kind: engine.KindInvalidConfig, Engine: c.id, Op: "build change", Msg: engine.Redact(err.Error(), changePassword(change)), Err: nil}
	}
	plan := engine.ChangePlan{Script: scriptText(steps)}
	session, err := c.sessionRoles(ctx, conn)
	if err != nil {
		return engine.ChangePlan{}, nil, err
	}
	if reason := selfLockoutReason(change, session, time.Now()); reason != "" {
		plan.Warnings = append(plan.Warnings, engine.ChangeWarning{Kind: engine.WarnSelfLockout, Message: "This change " + reason + "."})
	}
	builtIns, err := c.builtInNames(ctx, conn, editedNames(change))
	if err != nil {
		return engine.ChangePlan{}, nil, err
	}
	for _, name := range builtIns {
		plan.Warnings = append(plan.Warnings, engine.ChangeWarning{Kind: engine.WarnBuiltIn, Message: name + " is a built-in role."})
	}
	if plan.Fingerprint, err = c.fingerprint(ctx, conn, change); err != nil {
		return engine.ChangePlan{}, nil, err
	}
	return plan, steps, nil
}

// ApplyChange implements engine.UserManager.
func (c *Conn) ApplyChange(ctx context.Context, change engine.PrincipalChange) (engine.ChangePlan, error) {
	plan, steps, err := c.plan(ctx, change)
	if err != nil {
		return engine.ChangePlan{}, err
	}
	if i := slices.IndexFunc(plan.Warnings, func(w engine.ChangeWarning) bool { return w.Kind == engine.WarnBuiltIn }); i >= 0 {
		return engine.ChangePlan{}, fmt.Errorf("postgres: %s: %w", plan.Warnings[i].Message, engine.ErrBuiltIn)
	}
	password := changePassword(change)
	err = sqlutil.RunTransaction(ctx, c, "BEGIN;", func(ctx context.Context) error {
		for _, step := range steps {
			if _, err := c.Execute(ctx, engine.Statement{SQL: step.sql}, nopSink{}); err != nil {
				return err
			}
		}
		return nil
	})
	if err != nil {
		return engine.ChangePlan{}, redactedError(c.id, err, password)
	}
	return plan, nil
}

// redactedError drops the cause chain so no driver text can carry the password.
func redactedError(id string, err error, password engine.Secret) error {
	var e *engine.Error
	if errors.As(err, &e) {
		return &engine.Error{Kind: e.Kind, Engine: id, Op: "apply change", Msg: engine.Redact(e.Msg, password), Code: e.Code}
	}
	return &engine.Error{Kind: engine.KindUnknown, Engine: id, Op: "apply change", Msg: engine.Redact(err.Error(), password)}
}

func (c *Conn) sessionRoles(ctx context.Context, conn *pgx.Conn) (sessionRoles, error) {
	rows, err := conn.Query(ctx, `
		WITH RECURSIVE reach(oid, depth) AS (
			SELECT oid, 0 FROM pg_roles WHERE rolname = session_user
			UNION
			SELECT m.roleid, reach.depth + 1 FROM reach JOIN pg_auth_members m ON m.member = reach.oid WHERE reach.depth < 16
		)
		SELECT DISTINCT r.rolname, r.rolname = session_user FROM reach JOIN pg_roles r ON r.oid = reach.oid`)
	if err != nil {
		return sessionRoles{}, classify(c.id, "session roles", err, engine.Secret{})
	}
	defer rows.Close()
	out := sessionRoles{roles: map[string]bool{}}
	for rows.Next() {
		var name string
		var login bool
		if err := rows.Scan(&name, &login); err != nil {
			return sessionRoles{}, classify(c.id, "session roles", err, engine.Secret{})
		}
		out.roles[name] = true
		if login {
			out.login = name
		}
	}
	if err := rows.Err(); err != nil {
		return sessionRoles{}, classify(c.id, "session roles", err, engine.Secret{})
	}
	return out, nil
}

func (c *Conn) builtInNames(ctx context.Context, conn *pgx.Conn, names []string) ([]string, error) {
	rows, err := conn.Query(ctx, `SELECT rolname FROM pg_roles WHERE rolname = ANY($1::text[]) AND (oid < 16384 OR rolname LIKE 'pg\_%') ORDER BY rolname`, names)
	if err != nil {
		return nil, classify(c.id, "built-in roles", err, engine.Secret{})
	}
	defer rows.Close()
	var out []string
	for rows.Next() {
		var name string
		if err := rows.Scan(&name); err != nil {
			return nil, classify(c.id, "built-in roles", err, engine.Secret{})
		}
		out = append(out, name)
	}
	return out, classifyRows(c.id, "built-in roles", rows.Err())
}

func classifyRows(id, op string, err error) error {
	if err == nil {
		return nil
	}
	return classify(id, op, err, engine.Secret{})
}

// fingerprint hashes the role rows, memberships and object ACL a change depends on.
func (c *Conn) fingerprint(ctx context.Context, conn *pgx.Conn, change engine.PrincipalChange) (string, error) {
	var roles, members string
	err := conn.QueryRow(ctx, `
		SELECT COALESCE((SELECT string_agg(r::text, ';' ORDER BY r.rolname) FROM pg_roles r WHERE r.rolname = ANY($1::text[])), ''),
		       COALESCE((SELECT string_agg(concat_ws('|', m.roleid, m.member, m.admin_option), ';' ORDER BY m.roleid, m.member)
		                   FROM pg_auth_members m JOIN pg_roles r ON r.oid IN (m.roleid, m.member) WHERE r.rolname = ANY($1::text[])), '')`,
		roleNames(change)).Scan(&roles, &members)
	if err != nil {
		return "", classify(c.id, "fingerprint", err, engine.Secret{})
	}
	acl, err := c.objectACL(ctx, conn, change)
	if err != nil {
		return "", err
	}
	sum := sha256.Sum256([]byte(roles + "\n" + members + "\n" + acl))
	return hex.EncodeToString(sum[:]), nil
}

func (c *Conn) objectACL(ctx context.Context, conn *pgx.Conn, change engine.PrincipalChange) (string, error) {
	var obj engine.GrantObject
	switch {
	case change.Grant != nil:
		obj = change.Grant.Object
	case change.Revoke != nil:
		obj = change.Revoke.Object
	default:
		return "", nil
	}
	if privilegeKindUnknown(obj) {
		return "", nil
	}
	var query string
	var args []any
	switch obj.Kind {
	case engine.GrantTable, engine.GrantSequence, engine.GrantColumn:
		query, args = `SELECT COALESCE(relacl::text, '') || COALESCE((SELECT string_agg(attacl::text, ',') FROM pg_attribute WHERE attrelid = c.oid AND attacl IS NOT NULL), '') FROM pg_class c WHERE c.oid = to_regclass($1)`, []any{objectTarget(obj)[len(objectKeywords[obj.Kind])+1:]}
	case engine.GrantSchema:
		query, args = `SELECT COALESCE(nspacl::text, '') FROM pg_namespace WHERE nspname = $1`, []any{obj.Path[0]}
	case engine.GrantDatabase:
		query, args = `SELECT COALESCE(datacl::text, '') FROM pg_database WHERE datname = $1`, []any{obj.Path[0]}
	default:
		query, args = `SELECT COALESCE(string_agg(proacl::text, ','), '') FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = $1 AND p.proname = $2`, []any{obj.Path[0], obj.Path[1]}
	}
	var acl string
	if err := conn.QueryRow(ctx, query, args...).Scan(&acl); err != nil && !errors.Is(err, pgx.ErrNoRows) {
		return "", classify(c.id, "fingerprint", err, engine.Secret{})
	}
	return acl, nil
}

func privilegeKindUnknown(obj engine.GrantObject) bool {
	return pathLengths[obj.Kind] == 0 || len(obj.Path) != pathLengths[obj.Kind]
}
