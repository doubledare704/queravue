package mongo

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"slices"
	"strings"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"

	"github.com/doubledare704/queravue/core/internal/engine"
)

var _ engine.UserManager = (*Conn)(nil)

func (c *Conn) unsupportedChange() error {
	return engine.Errorf(engine.KindUnsupported, c.id, "change principal", "%s changes are not supported; users and roles are read-only here", variantName(c.variant))
}

// BuildChange implements engine.UserManager.
func (c *Conn) BuildChange(ctx context.Context, change engine.PrincipalChange) (engine.ChangePlan, error) {
	plan, _, err := c.planChange(ctx, change)
	return plan, err
}

// ApplyChange implements engine.UserManager. MongoDB user-management commands are
// non-transactional, so each change runs as exactly one command.
func (c *Conn) ApplyChange(ctx context.Context, change engine.PrincipalChange) (engine.ChangePlan, error) {
	plan, cmd, err := c.planChange(ctx, change)
	if err != nil {
		return engine.ChangePlan{}, err
	}
	if i := slices.IndexFunc(plan.Warnings, func(w engine.ChangeWarning) bool { return w.Kind == engine.WarnBuiltIn }); i >= 0 {
		return engine.ChangePlan{}, fmt.Errorf("mongo: %s: %w", plan.Warnings[i].Message, engine.ErrBuiltIn)
	}
	cl, err := c.live("apply change")
	if err != nil {
		return engine.ChangePlan{}, err
	}
	if err := cl.Database(cmd.db).RunCommand(ctx, cmd.cmd).Err(); err != nil {
		return engine.ChangePlan{}, redactedError(c.id, "apply change", err, changePassword(change), c.secret)
	}
	return plan, nil
}

func (c *Conn) planChange(ctx context.Context, change engine.PrincipalChange) (engine.ChangePlan, rbacCommand, error) {
	if c.variant != VariantMongoDB {
		return engine.ChangePlan{}, rbacCommand{}, c.unsupportedChange()
	}
	cl, err := c.live("build change")
	if err != nil {
		return engine.ChangePlan{}, rbacCommand{}, err
	}
	password := changePassword(change)
	if countOperations(change) != 1 {
		return engine.ChangePlan{}, rbacCommand{}, &engine.Error{
			Kind: engine.KindInvalidConfig, Engine: c.id, Op: "build change", Msg: "a change needs exactly one operation",
		}
	}
	target := targetRef(change)
	if err := validatePrincipalRef(target); err != nil {
		return engine.ChangePlan{}, rbacCommand{}, &engine.Error{
			Kind: engine.KindInvalidConfig, Engine: c.id, Op: "build change", Msg: engine.Redact(err.Error(), password, c.secret),
		}
	}
	targetKind, targetDoc, builtIn, err := c.inspectChangeTarget(ctx, cl, change, target)
	if err != nil {
		return engine.ChangePlan{}, rbacCommand{}, redactedError(c.id, "build change", err, password, c.secret)
	}
	if change.Alter != nil && builtIn {
		return engine.ChangePlan{}, rbacCommand{}, fmt.Errorf("mongo: %s is a built-in role: %w", formatRoleKey(keyOf(target)), engine.ErrBuiltIn)
	}
	cmd, err := buildCommand(change, targetKind)
	if err != nil {
		return engine.ChangePlan{}, rbacCommand{}, &engine.Error{
			Kind: engine.KindInvalidConfig, Engine: c.id, Op: "build change", Msg: engine.Redact(err.Error(), password, c.secret),
		}
	}
	script, err := cmd.render()
	if err != nil {
		return engine.ChangePlan{}, rbacCommand{}, &engine.Error{
			Kind: engine.KindUnknown, Engine: c.id, Op: "build change", Msg: engine.Redact(err.Error(), password, c.secret),
		}
	}
	plan := engine.ChangePlan{Script: script}
	session, err := c.loadSessionInfo(ctx, cl)
	if err != nil {
		return engine.ChangePlan{}, rbacCommand{}, redactedError(c.id, "build change", err, password, c.secret)
	}
	if reason := selfLockoutReason(change, session); reason != "" {
		plan.Warnings = append(plan.Warnings, engine.ChangeWarning{Kind: engine.WarnSelfLockout, Message: "This change " + reason + "."})
	}
	if builtIn {
		plan.Warnings = append(plan.Warnings, engine.ChangeWarning{Kind: engine.WarnBuiltIn, Message: formatRoleKey(keyOf(target)) + " is a built-in role."})
	}
	fp, err := c.changeFingerprint(ctx, cl, change, targetDoc)
	if err != nil {
		return engine.ChangePlan{}, rbacCommand{}, redactedError(c.id, "build change", err, password, c.secret)
	}
	plan.Fingerprint = fp
	return plan, cmd, nil
}

func (c *Conn) inspectChangeTarget(ctx context.Context, cl *mongo.Client, change engine.PrincipalChange, target engine.PrincipalRef) (engine.PrincipalKind, bson.Raw, bool, error) {
	if change.Create != nil {
		doc, kind, err := c.lookupPrincipalDoc(ctx, cl, target, false)
		if err != nil {
			if engine.KindOf(err) == engine.KindNotFound {
				return change.Create.Kind, nil, false, nil
			}
			return 0, nil, false, err
		}
		builtIn := false
		if kind == engine.PrincipalRole && change.Create.Kind == engine.PrincipalRole {
			builtIn, _ = doc.Lookup("isBuiltin").BooleanOK()
		}
		return change.Create.Kind, doc, builtIn, nil
	}
	showPrivs := change.Grant != nil || change.Revoke != nil
	doc, kind, err := c.lookupPrincipalDoc(ctx, cl, target, showPrivs)
	if err != nil {
		return 0, nil, false, err
	}
	builtIn := false
	if kind == engine.PrincipalRole {
		builtIn, _ = doc.Lookup("isBuiltin").BooleanOK()
	}
	return kind, doc, builtIn, nil
}

func (c *Conn) changeFingerprint(ctx context.Context, cl *mongo.Client, change engine.PrincipalChange, targetDoc bson.Raw) (string, error) {
	h := sha256.New()
	if len(targetDoc) == 0 {
		h.Write([]byte("absent:"))
		h.Write([]byte(formatRoleKey(keyOf(targetRef(change)))))
	} else {
		writeWithoutCredentials(h, targetDoc)
	}
	if change.SetMembership != nil {
		h.Write([]byte("\nrole:"))
		roleDoc, _, err := c.lookupPrincipalDoc(ctx, cl, change.SetMembership.Role, false)
		if err != nil {
			if engine.KindOf(err) != engine.KindNotFound {
				return "", err
			}
			h.Write([]byte("absent:"))
			h.Write([]byte(formatRoleKey(keyOf(change.SetMembership.Role))))
		} else {
			writeWithoutCredentials(h, roleDoc)
		}
	}
	return hex.EncodeToString(h.Sum(nil)), nil
}

func writeWithoutCredentials(h interface{ Write([]byte) (int, error) }, raw bson.Raw) {
	elems, err := raw.Elements()
	if err != nil {
		_, _ = h.Write(raw)
		return
	}
	var filtered bson.D
	for _, elem := range elems {
		k := elem.Key()
		if k == "credentials" || k == "customData" {
			continue
		}
		filtered = append(filtered, bson.E{Key: k, Value: elem.Value()})
	}
	b, err := bson.Marshal(filtered)
	if err != nil {
		_, _ = h.Write(raw)
		return
	}
	_, _ = h.Write(b)
}

// redactedError drops the driver cause chain and strips raw command payloads so
// no password can escape in an error message.
func redactedError(id, op string, err error, secrets ...engine.Secret) error {
	var e *engine.Error
	if errors.As(err, &e) {
		return &engine.Error{
			Kind:   e.Kind,
			Engine: id,
			Op:     op,
			Msg:    stripCommandDetail(engine.Redact(e.Msg, secrets...)),
			Code:   e.Code,
		}
	}
	classified := classify(op, err, engine.Secret{})
	return &engine.Error{
		Kind:   classified.Kind,
		Engine: id,
		Op:     op,
		Msg:    stripCommandDetail(engine.Redact(classified.Msg, secrets...)),
		Code:   classified.Code,
	}
}

func stripCommandDetail(msg string) string {
	if i := strings.Index(msg, "full response:"); i >= 0 {
		msg = strings.TrimSpace(msg[:i])
	}
	return msg
}
