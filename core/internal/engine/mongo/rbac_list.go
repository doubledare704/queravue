package mongo

import (
	"context"
	"encoding/json"
	"errors"
	"slices"
	"strings"

	"github.com/google/uuid"
	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"

	"github.com/doubledare704/queravue/core/internal/engine"
)

type roleKey struct {
	Database string `json:"d"`
	Name     string `json:"n"`
}

func keyOf(ref engine.PrincipalRef) roleKey {
	return roleKey{Database: ref.Database, Name: ref.Name}
}

type principalSortKey struct {
	Database string               `json:"d"`
	Name     string               `json:"n"`
	Kind     engine.PrincipalKind `json:"k"`
}

func comparePrincipalKey(a, b principalSortKey) int {
	if c := strings.Compare(a.Database, b.Database); c != 0 {
		return c
	}
	if c := strings.Compare(a.Name, b.Name); c != 0 {
		return c
	}
	return int(a.Kind - b.Kind)
}

func sortKeyOf(p engine.Principal) principalSortKey {
	return principalSortKey{Database: p.Ref.Database, Name: p.Ref.Name, Kind: p.Kind}
}

func variantName(v Variant) string {
	switch v {
	case VariantCosmos:
		return "Azure Cosmos DB"
	case VariantDocumentDB:
		return "Amazon DocumentDB"
	default:
		return "MongoDB"
	}
}

func (c *Conn) classifyRBACRead(op string, err error) error {
	e := classify(op, err, c.secret)
	e.Engine = c.id
	if c.variant != VariantMongoDB && isCommandUnsupported(err, e) {
		return engine.Errorf(engine.KindUnsupported, c.id, op, "%s does not support %s", variantName(c.variant), op)
	}
	return e
}

func isCommandUnsupported(err error, e *engine.Error) bool {
	if e.Kind == engine.KindUnsupported {
		return true
	}
	low := strings.ToLower(e.Msg)
	if strings.Contains(low, "not supported") || strings.Contains(low, "not implemented") || strings.Contains(low, "unrecognized") || strings.Contains(low, "unknown command") {
		return true
	}
	var cmd mongo.CommandError
	if errors.As(err, &cmd) && (cmd.Code == codeCommandNotFound || cmd.Code == codeCommandNotSupported || cmd.Code == codeNotImplemented) {
		return true
	}
	return false
}

type authRestriction struct {
	ClientSource  []string `bson:"clientSource,omitempty" json:"clientSource,omitempty"`
	ServerAddress []string `bson:"serverAddress,omitempty" json:"serverAddress,omitempty"`
}

func decodeUserPrincipal(raw bson.Raw, sessionUsers map[roleKey]bool) (engine.Principal, []engine.Membership) {
	name := rawString(raw, "user")
	db := rawString(raw, "db")
	var attrs []engine.Attribute
	if mechs := rawStrings(raw, "mechanisms"); len(mechs) > 0 {
		slices.Sort(mechs)
		attrs = append(attrs, engine.Attribute{Key: "mechanisms", Value: strings.Join(mechs, ",")})
	}
	if restrictions := decodeAuthRestrictions(raw); len(restrictions) > 0 {
		if b, err := json.Marshal(restrictions); err == nil {
			attrs = append(attrs, engine.Attribute{Key: "authentication_restrictions", Value: string(b)})
		}
	}
	if v, err := raw.LookupErr("userId"); err == nil {
		if subtype, data, ok := v.BinaryOK(); ok && subtype == bson.TypeBinaryUUID && len(data) == 16 {
			if id, err := uuid.FromBytes(data); err == nil {
				attrs = append(attrs, engine.Attribute{Key: "user_id", Value: id.String()})
			}
		} else if s, ok := v.StringValueOK(); ok && s != "" {
			attrs = append(attrs, engine.Attribute{Key: "user_id", Value: s})
		}
	}
	ref := engine.PrincipalRef{Name: name, Database: db}
	p := engine.Principal{
		Ref:            ref,
		Kind:           engine.PrincipalUser,
		BuiltIn:        false,
		IsSessionLogin: sessionUsers[keyOf(ref)],
		Attributes:     attrs,
	}
	return p, decodeMemberships(raw)
}

func decodeRolePrincipal(raw bson.Raw) (engine.Principal, []engine.Membership) {
	name := rawString(raw, "role")
	db := rawString(raw, "db")
	builtIn, _ := raw.Lookup("isBuiltin").BooleanOK()
	p := engine.Principal{
		Ref:     engine.PrincipalRef{Name: name, Database: db},
		Kind:    engine.PrincipalRole,
		BuiltIn: builtIn,
	}
	return p, decodeMemberships(raw)
}

func decodeAuthRestrictions(raw bson.Raw) []authRestriction {
	v, err := raw.LookupErr("authenticationRestrictions")
	if err != nil {
		return nil
	}
	vals, err := v.Array().Values()
	if err != nil {
		return nil
	}
	var out []authRestriction
	for _, elem := range vals {
		doc, ok := elem.DocumentOK()
		if !ok {
			continue
		}
		var r authRestriction
		r.ClientSource = rawStrings(doc, "clientSource")
		r.ServerAddress = rawStrings(doc, "serverAddress")
		if len(r.ClientSource) > 0 || len(r.ServerAddress) > 0 {
			out = append(out, r)
		}
	}
	return out
}

func decodeMemberships(raw bson.Raw) []engine.Membership {
	v, err := raw.LookupErr("roles")
	if err != nil {
		return nil
	}
	vals, err := v.Array().Values()
	if err != nil {
		return nil
	}
	out := make([]engine.Membership, 0, len(vals))
	for _, elem := range vals {
		doc, ok := elem.DocumentOK()
		if !ok {
			continue
		}
		role, db := rawString(doc, "role"), rawString(doc, "db")
		if role == "" {
			continue
		}
		out = append(out, engine.Membership{
			Role: engine.PrincipalRef{Name: role, Database: db},
		})
	}
	slices.SortFunc(out, func(a, b engine.Membership) int {
		if c := strings.Compare(a.Role.Database, b.Role.Database); c != 0 {
			return c
		}
		return strings.Compare(a.Role.Name, b.Role.Name)
	})
	return out
}

func rawString(raw bson.Raw, key string) string {
	v, err := raw.LookupErr(key)
	if err != nil {
		return ""
	}
	s, _ := v.StringValueOK()
	return s
}

func rawStrings(raw bson.Raw, key string) []string {
	v, err := raw.LookupErr(key)
	if err != nil {
		return nil
	}
	vals, err := v.Array().Values()
	if err != nil {
		return nil
	}
	out := make([]string, 0, len(vals))
	for _, elem := range vals {
		if s, ok := elem.StringValueOK(); ok {
			out = append(out, s)
		}
	}
	return out
}

func rawArrayDocs(raw bson.Raw, key string) []bson.Raw {
	v, err := raw.LookupErr(key)
	if err != nil {
		return nil
	}
	vals, err := v.Array().Values()
	if err != nil {
		return nil
	}
	out := make([]bson.Raw, 0, len(vals))
	for _, elem := range vals {
		if doc, ok := elem.DocumentOK(); ok {
			out = append(out, doc)
		}
	}
	return out
}

func (c *Conn) sessionUsers(ctx context.Context, cl *mongo.Client) (map[roleKey]bool, error) {
	raw, err := cl.Database("admin").RunCommand(ctx, bson.D{
		{Key: "connectionStatus", Value: 1},
		{Key: "showPrivileges", Value: false},
	}).Raw()
	if err != nil {
		e := c.classifyRBACRead("connection status", err)
		if engine.KindOf(e) == engine.KindUnsupported {
			return nil, nil
		}
		return nil, e
	}
	out := map[roleKey]bool{}
	authInfo, ok := raw.Lookup("authInfo").DocumentOK()
	if !ok {
		return out, nil
	}
	for _, u := range rawArrayDocs(authInfo, "authenticatedUsers") {
		out[roleKey{Database: rawString(u, "db"), Name: rawString(u, "user")}] = true
	}
	return out, nil
}

func (c *Conn) roleDatabases(ctx context.Context, cl *mongo.Client, extra map[string]bool) []string {
	seen := map[string]bool{"admin": true}
	if c.defaultDB != "" {
		seen[c.defaultDB] = true
	}
	for db := range extra {
		if db != "" {
			seen[db] = true
		}
	}
	if names, err := cl.ListDatabaseNames(ctx, bson.D{}); err == nil {
		for _, db := range names {
			if db != "" {
				seen[db] = true
			}
		}
	}
	dbs := make([]string, 0, len(seen))
	for db := range seen {
		dbs = append(dbs, db)
	}
	slices.Sort(dbs)
	return dbs
}

// ListPrincipals implements engine.UserManager.
// MongoDB usersInfo and rolesInfo do not support server-side pagination, so core
// streams their reply elements into a bounded page window.
func (c *Conn) ListPrincipals(ctx context.Context, q engine.ListPrincipalsQuery) (engine.PrincipalPage, error) {
	cl, err := c.live("list principals")
	if err != nil {
		return engine.PrincipalPage{}, err
	}
	after, hasAfter, err := decodeOpaqueToken[principalSortKey](q.Page.Token)
	if err != nil {
		return engine.PrincipalPage{}, engine.Errorf(engine.KindInvalidConfig, c.id, "list principals", "%s", err.Error())
	}
	size := pageSize(q.Page)
	needle := strings.ToLower(q.Search)
	sessionUsers, err := c.sessionUsers(ctx, cl)
	if err != nil && c.variant == VariantMongoDB {
		return engine.PrincipalPage{}, err
	}
	win := newTopWindow(size+1, after, hasAfter, sortKeyOf, comparePrincipalKey)
	extraDBs := map[string]bool{}
	usersRaw, err := c.runUsersInfo(ctx, cl, "admin", bson.D{{Key: "forAllDBs", Value: true}}, false, "list users")
	if err != nil {
		return engine.PrincipalPage{}, err
	}
	for _, u := range rawArrayDocs(usersRaw, "users") {
		if db := rawString(u, "db"); db != "" {
			extraDBs[db] = true
		}
		for _, r := range rawArrayDocs(u, "roles") {
			if db := rawString(r, "db"); db != "" {
				extraDBs[db] = true
			}
		}
		p, _ := decodeUserPrincipal(u, sessionUsers)
		if needle != "" && !strings.Contains(strings.ToLower(p.Ref.Name), needle) {
			continue
		}
		win.add(p)
	}
	for _, db := range c.roleDatabases(ctx, cl, extraDBs) {
		rolesRaw, err := cl.Database(db).RunCommand(ctx, bson.D{
			{Key: "rolesInfo", Value: 1},
			{Key: "showBuiltinRoles", Value: true},
			{Key: "showPrivileges", Value: false},
		}).Raw()
		if err != nil {
			classified := c.classifyRBACRead("list roles", err)
			if c.variant != VariantMongoDB && engine.KindOf(classified) == engine.KindUnsupported {
				break
			}
			return engine.PrincipalPage{}, classified
		}
		for _, r := range rawArrayDocs(rolesRaw, "roles") {
			p, _ := decodeRolePrincipal(r)
			if needle != "" && !strings.Contains(strings.ToLower(p.Ref.Name), needle) {
				continue
			}
			win.add(p)
		}
	}
	items := win.sorted()
	if len(items) > size {
		return engine.PrincipalPage{
			Principals: items[:size],
			NextToken:  encodeOpaqueToken(sortKeyOf(items[size-1])),
		}, nil
	}
	return engine.PrincipalPage{Principals: items}, nil
}

// DescribePrincipal implements engine.UserManager.
func (c *Conn) DescribePrincipal(ctx context.Context, ref engine.PrincipalRef) (engine.PrincipalDetails, error) {
	cl, err := c.live("describe principal")
	if err != nil {
		return engine.PrincipalDetails{}, err
	}
	if err := validatePrincipalRef(ref); err != nil {
		return engine.PrincipalDetails{}, engine.Errorf(engine.KindInvalidConfig, c.id, "describe principal", "%s", err.Error())
	}
	sessionUsers, _ := c.sessionUsers(ctx, cl)
	doc, kind, err := c.lookupPrincipalDoc(ctx, cl, ref, false)
	if err != nil {
		return engine.PrincipalDetails{}, err
	}
	if kind == engine.PrincipalUser {
		p, memberships := decodeUserPrincipal(doc, sessionUsers)
		return engine.PrincipalDetails{Principal: p, Memberships: memberships}, nil
	}
	p, memberships := decodeRolePrincipal(doc)
	return engine.PrincipalDetails{Principal: p, Memberships: memberships}, nil
}

func (c *Conn) runUsersInfo(ctx context.Context, cl *mongo.Client, db string, spec any, showPrivileges bool, op string) (bson.Raw, error) {
	cmd := bson.D{{Key: "usersInfo", Value: spec}}
	// DocumentDB Local rejects the showCredentials field (code 2); MongoDB defaults it to false.
	if c.variant == VariantMongoDB {
		cmd = append(cmd, bson.E{Key: "showCredentials", Value: false})
	}
	if showPrivileges {
		cmd = append(cmd, bson.E{Key: "showPrivileges", Value: true})
	}
	raw, err := cl.Database(db).RunCommand(ctx, cmd).Raw()
	if err != nil {
		return nil, c.classifyRBACRead(op, err)
	}
	return raw, nil
}

func (c *Conn) lookupPrincipalDoc(ctx context.Context, cl *mongo.Client, ref engine.PrincipalRef, showPrivileges bool) (bson.Raw, engine.PrincipalKind, error) {
	usersRaw, err := c.runUsersInfo(ctx, cl, ref.Database, ref.Name, showPrivileges, "describe user")
	if err != nil {
		return nil, 0, err
	}
	if users := rawArrayDocs(usersRaw, "users"); len(users) > 0 {
		return users[0], engine.PrincipalUser, nil
	}
	rolesRaw, err := cl.Database(ref.Database).RunCommand(ctx, bson.D{
		{Key: "rolesInfo", Value: ref.Name},
		{Key: "showBuiltinRoles", Value: true},
		{Key: "showPrivileges", Value: showPrivileges},
	}).Raw()
	if err != nil {
		classified := c.classifyRBACRead("describe role", err)
		if c.variant != VariantMongoDB && engine.KindOf(classified) == engine.KindUnsupported {
			return nil, 0, engine.Errorf(engine.KindNotFound, c.id, "describe principal", "principal %s.%s not found", ref.Database, ref.Name)
		}
		return nil, 0, classified
	}
	if roles := rawArrayDocs(rolesRaw, "roles"); len(roles) > 0 {
		return roles[0], engine.PrincipalRole, nil
	}
	return nil, 0, engine.Errorf(engine.KindNotFound, c.id, "describe principal", "principal %s.%s not found", ref.Database, ref.Name)
}
