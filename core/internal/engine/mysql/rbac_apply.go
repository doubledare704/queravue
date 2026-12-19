package mysql

import (
	"context"
	"crypto/sha256"
	"database/sql"
	"encoding/hex"
	"errors"
	"fmt"
	"maps"
	"slices"
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
)

type nopSink struct{}

func (nopSink) Columns([]engine.Column) error { return nil }
func (nopSink) Batch([][]engine.Value) error  { return nil }

func (c *Conn) unsupportedChange() error {
	return engine.Errorf(engine.KindUnsupported, c.id, "change principal", "%s changes are not supported; users and roles are read-only here", "TiDB")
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

func editedRef(c engine.PrincipalChange) (engine.PrincipalRef, bool) {
	switch {
	case c.Create != nil:
		return c.Create.Ref, true
	case c.Alter != nil:
		return c.Alter.Ref, true
	case c.Drop != nil:
		return *c.Drop, true
	case c.Grant != nil:
		return c.Grant.Grantee, true
	case c.Revoke != nil:
		return c.Revoke.Grantee, true
	case c.SetMembership != nil:
		return c.SetMembership.Member, true
	case c.SetPassword != nil:
		return c.SetPassword.Ref, true
	}
	return engine.PrincipalRef{}, false
}

func grantObjectOf(c engine.PrincipalChange) *engine.GrantObject {
	switch {
	case c.Grant != nil:
		return &c.Grant.Object
	case c.Revoke != nil:
		return &c.Revoke.Object
	}
	return nil
}

// BuildChange implements engine.UserManager. It reads the server only.
func (c *Conn) BuildChange(ctx context.Context, change engine.PrincipalChange) (engine.ChangePlan, error) {
	plan, _, err := c.plan(ctx, change)
	return plan, err
}

func (c *Conn) scriptEnv(ctx context.Context, conn *sql.Conn, change engine.PrincipalChange) (scriptEnv, error) {
	env := scriptEnv{variant: c.variant}
	var mode string
	if err := conn.QueryRowContext(ctx, "SELECT @@SESSION.sql_mode").Scan(&mode); err != nil {
		return env, classify(c.id, "build change", err, engine.Secret{})
	}
	env.noBackslash = slices.Contains(strings.Split(mode, ","), "NO_BACKSLASH_ESCAPES")
	if obj := grantObjectOf(change); obj != nil && obj.Kind == engine.GrantRoutine && len(obj.Path) == 2 {
		kind, err := c.routineType(ctx, conn, obj.Path[0], obj.Path[1])
		if err != nil {
			return env, err
		}
		env.routineType = kind
	}
	if change.Drop != nil {
		r, found, err := c.principalRow(ctx, conn, *change.Drop)
		if err != nil {
			return env, err
		}
		env.dropsRole = found && isRole(c.variant, r)
	}
	return env, nil
}

func (c *Conn) routineType(ctx context.Context, conn *sql.Conn, db, name string) (string, error) {
	rows, err := c.queryRows(ctx, conn, "build change", `SELECT ROUTINE_TYPE AS routine_type FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = ? AND ROUTINE_NAME = ?`, db, name)
	if err != nil {
		return "", err
	}
	switch len(rows) {
	case 0:
		return "", engine.Errorf(engine.KindNotFound, c.id, "build change", "routine %s.%s does not exist", db, name)
	case 1:
		return rows[0]["routine_type"], nil
	}
	return "", engine.Errorf(engine.KindInvalidConfig, c.id, "build change", "%s.%s is both a procedure and a function; grant on it with SQL", db, name)
}

func (c *Conn) plan(ctx context.Context, change engine.PrincipalChange) (engine.ChangePlan, []scriptStep, error) {
	if c.variant == VariantTiDB {
		return engine.ChangePlan{}, nil, c.unsupportedChange()
	}
	conn, err := c.live("build change")
	if err != nil {
		return engine.ChangePlan{}, nil, err
	}
	env, err := c.scriptEnv(ctx, conn, change)
	if err != nil {
		return engine.ChangePlan{}, nil, err
	}
	steps, err := buildSteps(change, env)
	if err != nil {
		return engine.ChangePlan{}, nil, &engine.Error{Kind: engine.KindInvalidConfig, Engine: c.id, Op: "build change", Msg: redactPassword(err.Error(), changePassword(change))}
	}
	plan := engine.ChangePlan{Script: scriptText(steps)}
	session, err := c.sessionState(ctx, conn)
	if err != nil {
		return engine.ChangePlan{}, nil, err
	}
	if reason := selfLockoutReason(change, session); reason != "" {
		plan.Warnings = append(plan.Warnings, engine.ChangeWarning{Kind: engine.WarnSelfLockout, Message: "This change " + reason + "."})
	}
	if ref, ok := editedRef(change); ok && isBuiltIn(c.variant, ref.Name) {
		plan.Warnings = append(plan.Warnings, engine.ChangeWarning{Kind: engine.WarnBuiltIn, Message: ref.Name + " is a built-in account."})
	}
	if plan.Fingerprint, err = c.fingerprint(ctx, conn, change); err != nil {
		return engine.ChangePlan{}, nil, err
	}
	return plan, steps, nil
}

// ApplyChange implements engine.UserManager. Account statements commit
// implicitly, so there is no transaction: steps run in order and stop at the
// first failure.
func (c *Conn) ApplyChange(ctx context.Context, change engine.PrincipalChange) (engine.ChangePlan, error) {
	plan, steps, err := c.plan(ctx, change)
	if err != nil {
		return engine.ChangePlan{}, err
	}
	if i := slices.IndexFunc(plan.Warnings, func(w engine.ChangeWarning) bool { return w.Kind == engine.WarnBuiltIn }); i >= 0 {
		return engine.ChangePlan{}, fmt.Errorf("mysql: %s: %w", plan.Warnings[i].Message, engine.ErrBuiltIn)
	}
	err = runSteps(ctx, steps, func(ctx context.Context, sql string) error {
		_, err := c.Execute(ctx, engine.Statement{SQL: sql}, nopSink{})
		return err
	})
	if err != nil {
		return engine.ChangePlan{}, redactedError(c.id, err, changePassword(change))
	}
	return plan, nil
}

type stepError struct {
	step, total int
	err         error
}

func (e *stepError) Error() string {
	if e.total == 1 {
		return e.err.Error()
	}
	return fmt.Sprintf("step %d of %d failed after %d ran: %s", e.step, e.total, e.step-1, e.err)
}

func (e *stepError) Unwrap() error { return e.err }

func runSteps(ctx context.Context, steps []scriptStep, run func(ctx context.Context, sql string) error) error {
	for i, step := range steps {
		if err := run(ctx, step.sql); err != nil {
			return &stepError{step: i + 1, total: len(steps), err: err}
		}
	}
	return nil
}

// redactPassword hides the password as typed and as the server echoes it
// back after escaping.
func redactPassword(msg string, password engine.Secret) string {
	if password.IsZero() {
		return msg
	}
	raw := password.Reveal()
	forms := []engine.Secret{
		engine.NewSecret(quoteLiteral(raw, false)[1 : len(quoteLiteral(raw, false))-1]),
		engine.NewSecret(quoteLiteral(raw, true)[1 : len(quoteLiteral(raw, true))-1]),
		password,
	}
	return engine.Redact(msg, forms...)
}

// redactedError drops the cause chain so no driver text can carry the password.
func redactedError(id string, err error, password engine.Secret) error {
	kind, code := engine.KindUnknown, 0
	var e *engine.Error
	if errors.As(err, &e) {
		kind, code = e.Kind, e.Code
	}
	msg := err.Error()
	if e != nil {
		msg = e.Msg
		var se *stepError
		if errors.As(err, &se) && se.total > 1 {
			msg = fmt.Sprintf("step %d of %d failed after %d ran: %s", se.step, se.total, se.step-1, e.Msg)
		}
	}
	return &engine.Error{Kind: kind, Engine: id, Op: "apply change", Msg: redactPassword(msg, password), Code: code}
}

func writeRow(sb *strings.Builder, r row) {
	for _, k := range slices.Sorted(maps.Keys(r)) {
		sb.WriteString(k + "=" + r[k] + "\x1f")
	}
	sb.WriteString("\n")
}

// fingerprint hashes the account rows, memberships and object grants a change depends on.
func (c *Conn) fingerprint(ctx context.Context, conn *sql.Conn, change engine.PrincipalChange) (string, error) {
	var sb strings.Builder
	var refs []engine.PrincipalRef
	if ref, ok := editedRef(change); ok {
		refs = append(refs, ref)
	}
	if m := change.SetMembership; m != nil {
		refs = append(refs, roleRef(c.variant, m.Role))
	}
	if len(refs) > 0 {
		cond, args := tupleIn("u.User, u.Host", refs)
		rows, err := c.queryRows(ctx, conn, "fingerprint", c.principalSelect()+" WHERE "+cond+" ORDER BY u.User, u.Host", args...)
		if err != nil {
			return "", err
		}
		for _, r := range rows {
			writeRow(&sb, r)
		}
		edges, err := c.edgesOf(ctx, conn, refs)
		if err != nil {
			return "", err
		}
		for _, e := range edges {
			fmt.Fprintf(&sb, "edge %s>%s %t\n", joinAccount(e.member), joinAccount(e.role), e.admin)
		}
	}
	if obj := grantObjectOf(change); obj != nil {
		if want, ok := pathLengths[obj.Kind]; ok && len(obj.Path) == want {
			entries, err := c.readGrants(ctx, conn, grantFilter{object: obj})
			if err != nil {
				return "", err
			}
			sortEntries(entries)
			for _, e := range entries {
				fmt.Fprintf(&sb, "grant %s %v %v %t\n", joinAccount(e.holder), e.object.Path, e.privileges, e.grantOption)
			}
		}
	}
	sum := sha256.Sum256([]byte(sb.String()))
	return hex.EncodeToString(sum[:]), nil
}
