package mongo

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"slices"
	"strconv"
	"strings"

	"go.mongodb.org/mongo-driver/v2/bson"

	"github.com/doubledare704/queravue/core/internal/engine"
)

const passwordMask = "********"

type rbacCommand struct {
	db    string
	cmd   bson.D
	shown bson.D
}

func (c rbacCommand) render() (string, error) {
	text, err := RelaxedEJSON(c.shown)
	if err != nil {
		return "", err
	}
	return fmt.Sprintf("db.getSiblingDB(%s).runCommand(%s)", strconv.Quote(c.db), text), nil
}

func validatePrincipalRef(ref engine.PrincipalRef) error {
	if ref.Name == "" {
		return errors.New("principal name must not be empty")
	}
	if ref.Database == "" {
		return errors.New("principal database must not be empty")
	}
	if ref.Host != "" {
		return errors.New("MongoDB principals do not use host patterns")
	}
	return nil
}

func countOperations(c engine.PrincipalChange) int {
	n := 0
	for _, set := range []bool{
		c.Create != nil, c.Alter != nil, c.Drop != nil,
		c.Grant != nil, c.Revoke != nil, c.SetMembership != nil, c.SetPassword != nil,
	} {
		if set {
			n++
		}
	}
	return n
}

func changePassword(c engine.PrincipalChange) engine.Secret {
	switch {
	case c.Create != nil:
		return c.Create.Password
	case c.SetPassword != nil:
		return c.SetPassword.Password
	default:
		return engine.Secret{}
	}
}

func targetRef(c engine.PrincipalChange) engine.PrincipalRef {
	switch {
	case c.Create != nil:
		return c.Create.Ref
	case c.Alter != nil:
		return c.Alter.Ref
	case c.Drop != nil:
		return *c.Drop
	case c.Grant != nil:
		return c.Grant.Grantee
	case c.Revoke != nil:
		return c.Revoke.Grantee
	case c.SetMembership != nil:
		return c.SetMembership.Member
	case c.SetPassword != nil:
		return c.SetPassword.Ref
	default:
		return engine.PrincipalRef{}
	}
}

func parseUserAttributes(attrs []engine.Attribute) (mechanisms []string, hasMechs bool, restrictions []authRestriction, hasRestr bool, err error) {
	seen := map[string]bool{}
	for _, a := range attrs {
		if seen[a.Key] {
			return nil, false, nil, false, fmt.Errorf("duplicate attribute %q", a.Key)
		}
		seen[a.Key] = true
		switch a.Key {
		case "mechanisms":
			mechs, err := parseMechanisms(a.Value)
			if err != nil {
				return nil, false, nil, false, err
			}
			mechanisms, hasMechs = mechs, true
		case "authentication_restrictions":
			rs, err := parseAuthRestrictions(a.Value)
			if err != nil {
				return nil, false, nil, false, err
			}
			restrictions, hasRestr = rs, true
		default:
			return nil, false, nil, false, fmt.Errorf("unknown or unsupported attribute %q", a.Key)
		}
	}
	return mechanisms, hasMechs, restrictions, hasRestr, nil
}

func parseMechanisms(v string) ([]string, error) {
	parts := strings.Split(v, ",")
	seen := map[string]bool{}
	out := make([]string, 0, len(parts))
	for _, raw := range parts {
		m := strings.TrimSpace(raw)
		if m == "" {
			continue
		}
		if !allowedMechanisms[m] {
			return nil, fmt.Errorf("unsupported authentication mechanism %q", m)
		}
		if !seen[m] {
			seen[m] = true
			out = append(out, m)
		}
	}
	if len(out) == 0 {
		return nil, errors.New("mechanisms must not be empty")
	}
	slices.Sort(out)
	return out, nil
}

func parseAuthRestrictions(v string) ([]authRestriction, error) {
	dec := json.NewDecoder(bytes.NewReader([]byte(v)))
	dec.DisallowUnknownFields()
	var list []authRestriction
	if err := dec.Decode(&list); err != nil {
		return nil, fmt.Errorf("invalid authentication_restrictions JSON: %w", err)
	}
	if err := dec.Decode(&struct{}{}); !errors.Is(err, io.EOF) {
		return nil, errors.New("unexpected trailing data in authentication_restrictions JSON")
	}
	if list == nil {
		return nil, errors.New("authentication_restrictions must be a JSON array")
	}
	return list, nil
}

func authRestrictionsBSON(list []authRestriction) bson.A {
	out := make(bson.A, 0, len(list))
	for _, r := range list {
		doc := bson.D{}
		if len(r.ClientSource) > 0 {
			doc = append(doc, bson.E{Key: "clientSource", Value: toBSONStrings(r.ClientSource)})
		}
		if len(r.ServerAddress) > 0 {
			doc = append(doc, bson.E{Key: "serverAddress", Value: toBSONStrings(r.ServerAddress)})
		}
		out = append(out, doc)
	}
	return out
}

func toBSONStrings(ss []string) bson.A {
	out := make(bson.A, len(ss))
	for i, s := range ss {
		out[i] = s
	}
	return out
}

func validateActions(actions []string) ([]string, error) {
	if len(actions) == 0 {
		return nil, errors.New("at least one privilege action is required")
	}
	seen := make(map[string]bool, len(actions))
	out := make([]string, 0, len(actions))
	for _, a := range actions {
		if !knownPrivilegeActions[a] {
			return nil, fmt.Errorf("unknown MongoDB privilege action %q", a)
		}
		if !seen[a] {
			seen[a] = true
			out = append(out, a)
		}
	}
	slices.Sort(out)
	return out, nil
}

func buildCommand(change engine.PrincipalChange, kind engine.PrincipalKind) (rbacCommand, error) {
	if countOperations(change) != 1 {
		return rbacCommand{}, errors.New("a change needs exactly one operation")
	}
	switch {
	case change.Create != nil:
		return buildCreate(*change.Create)
	case change.Alter != nil:
		return buildAlter(*change.Alter, kind)
	case change.Drop != nil:
		return buildDrop(*change.Drop, kind)
	case change.SetPassword != nil:
		return buildSetPassword(*change.SetPassword, kind)
	case change.SetMembership != nil:
		return buildSetMembership(*change.SetMembership, kind)
	case change.Grant != nil:
		return buildPrivilegeChange("grantPrivilegesToRole", change.Grant.Grantee, change.Grant.Object, change.Grant.Privileges, change.Grant.GrantOption, kind)
	default:
		return buildPrivilegeChange("revokePrivilegesFromRole", change.Revoke.Grantee, change.Revoke.Object, change.Revoke.Privileges, false, kind)
	}
}

func buildCreate(c engine.CreatePrincipal) (rbacCommand, error) {
	if err := validatePrincipalRef(c.Ref); err != nil {
		return rbacCommand{}, err
	}
	switch c.Kind {
	case engine.PrincipalRole:
		if !c.Password.IsZero() {
			return rbacCommand{}, errors.New("roles cannot have a password")
		}
		if len(c.Attributes) > 0 {
			return rbacCommand{}, errors.New("createRole does not accept attributes")
		}
		doc := bson.D{
			{Key: "createRole", Value: c.Ref.Name},
			{Key: "privileges", Value: bson.A{}},
			{Key: "roles", Value: bson.A{}},
		}
		return rbacCommand{db: c.Ref.Database, cmd: doc, shown: doc}, nil
	case engine.PrincipalUser:
		mechs, hasMechs, restr, hasRestr, err := parseUserAttributes(c.Attributes)
		if err != nil {
			return rbacCommand{}, err
		}
		cmd := bson.D{{Key: "createUser", Value: c.Ref.Name}}
		shown := bson.D{{Key: "createUser", Value: c.Ref.Name}}
		if c.Ref.Database != "$external" {
			if c.Password.IsZero() {
				return rbacCommand{}, errors.New("password must not be empty")
			}
			cmd = append(cmd, bson.E{Key: "pwd", Value: c.Password.Reveal()})
			shown = append(shown, bson.E{Key: "pwd", Value: passwordMask})
		} else if !c.Password.IsZero() {
			return rbacCommand{}, errors.New("$external users authenticate externally and must not have a password")
		}
		cmd = append(cmd, bson.E{Key: "roles", Value: bson.A{}})
		shown = append(shown, bson.E{Key: "roles", Value: bson.A{}})
		if hasMechs {
			v := toBSONStrings(mechs)
			cmd = append(cmd, bson.E{Key: "mechanisms", Value: v})
			shown = append(shown, bson.E{Key: "mechanisms", Value: v})
		}
		if hasRestr {
			v := authRestrictionsBSON(restr)
			cmd = append(cmd, bson.E{Key: "authenticationRestrictions", Value: v})
			shown = append(shown, bson.E{Key: "authenticationRestrictions", Value: v})
		}
		return rbacCommand{db: c.Ref.Database, cmd: cmd, shown: shown}, nil
	default:
		return rbacCommand{}, errors.New("principal kind must be user or role")
	}
}

func buildAlter(a engine.AlterPrincipal, kind engine.PrincipalKind) (rbacCommand, error) {
	if err := validatePrincipalRef(a.Ref); err != nil {
		return rbacCommand{}, err
	}
	if kind == engine.PrincipalRole {
		return rbacCommand{}, errors.New("updateRole has no alterable attributes; change is a no-op")
	}
	mechs, hasMechs, restr, hasRestr, err := parseUserAttributes(a.Attributes)
	if err != nil {
		return rbacCommand{}, err
	}
	if !hasMechs && !hasRestr {
		return rbacCommand{}, errors.New("no attributes to change")
	}
	doc := bson.D{{Key: "updateUser", Value: a.Ref.Name}}
	if hasMechs {
		doc = append(doc, bson.E{Key: "mechanisms", Value: toBSONStrings(mechs)})
	}
	if hasRestr {
		doc = append(doc, bson.E{Key: "authenticationRestrictions", Value: authRestrictionsBSON(restr)})
	}
	return rbacCommand{db: a.Ref.Database, cmd: doc, shown: doc}, nil
}

func buildDrop(ref engine.PrincipalRef, kind engine.PrincipalKind) (rbacCommand, error) {
	if err := validatePrincipalRef(ref); err != nil {
		return rbacCommand{}, err
	}
	cmdName := "dropUser"
	if kind == engine.PrincipalRole {
		cmdName = "dropRole"
	}
	doc := bson.D{{Key: cmdName, Value: ref.Name}}
	return rbacCommand{db: ref.Database, cmd: doc, shown: doc}, nil
}

func buildSetPassword(sp engine.SetPassword, kind engine.PrincipalKind) (rbacCommand, error) {
	if err := validatePrincipalRef(sp.Ref); err != nil {
		return rbacCommand{}, err
	}
	if kind == engine.PrincipalRole {
		return rbacCommand{}, errors.New("roles cannot have a password")
	}
	if sp.Password.IsZero() {
		return rbacCommand{}, errors.New("password must not be empty")
	}
	cmd := bson.D{
		{Key: "updateUser", Value: sp.Ref.Name},
		{Key: "pwd", Value: sp.Password.Reveal()},
	}
	shown := bson.D{
		{Key: "updateUser", Value: sp.Ref.Name},
		{Key: "pwd", Value: passwordMask},
	}
	return rbacCommand{db: sp.Ref.Database, cmd: cmd, shown: shown}, nil
}

func buildSetMembership(m engine.SetMembership, kind engine.PrincipalKind) (rbacCommand, error) {
	if err := validatePrincipalRef(m.Member); err != nil {
		return rbacCommand{}, err
	}
	if err := validatePrincipalRef(m.Role); err != nil {
		return rbacCommand{}, err
	}
	if m.Admin {
		return rbacCommand{}, errors.New("MongoDB role memberships do not support the admin option")
	}
	if m.Inherit != nil || m.Set != nil {
		return rbacCommand{}, errors.New("MongoDB role memberships do not support inherit or set options")
	}
	var cmdName string
	switch {
	case m.Granted && kind == engine.PrincipalRole:
		cmdName = "grantRolesToRole"
	case m.Granted:
		cmdName = "grantRolesToUser"
	case kind == engine.PrincipalRole:
		cmdName = "revokeRolesFromRole"
	default:
		cmdName = "revokeRolesFromUser"
	}
	doc := bson.D{
		{Key: cmdName, Value: m.Member.Name},
		{Key: "roles", Value: bson.A{bson.D{
			{Key: "role", Value: m.Role.Name},
			{Key: "db", Value: m.Role.Database},
		}}},
	}
	return rbacCommand{db: m.Member.Database, cmd: doc, shown: doc}, nil
}

func buildPrivilegeChange(cmdName string, grantee engine.PrincipalRef, obj engine.GrantObject, actions []string, grantOption bool, kind engine.PrincipalKind) (rbacCommand, error) {
	if err := validatePrincipalRef(grantee); err != nil {
		return rbacCommand{}, err
	}
	if kind != engine.PrincipalRole {
		return rbacCommand{}, errors.New("privileges in MongoDB are granted through roles, not directly to users")
	}
	if grantOption {
		return rbacCommand{}, errors.New("MongoDB privileges do not support grant option")
	}
	res, err := resourceFromGrantObject(obj)
	if err != nil {
		return rbacCommand{}, err
	}
	validActions, err := validateActions(actions)
	if err != nil {
		return rbacCommand{}, err
	}
	doc := bson.D{
		{Key: cmdName, Value: grantee.Name},
		{Key: "privileges", Value: bson.A{bson.D{
			{Key: "resource", Value: res.toBSON()},
			{Key: "actions", Value: toBSONStrings(validActions)},
		}}},
	}
	return rbacCommand{db: grantee.Database, cmd: doc, shown: doc}, nil
}
