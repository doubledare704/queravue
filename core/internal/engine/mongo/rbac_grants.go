package mongo

import (
	"context"
	"slices"
	"strings"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"

	"github.com/doubledare704/queravue/core/internal/engine"
)

const (
	maxRoleDepth  = 16
	maxRoleNodes  = 512
	roleBatchSize = 100
)

type grantSortKey struct {
	Rank      int                    `json:"r"`
	Kind      engine.GrantObjectKind `json:"k"`
	Path      []string               `json:"p"`
	GranteeDB string                 `json:"gd"`
	Grantee   string                 `json:"g"`
	InheritDB string                 `json:"id"`
	Inherit   string                 `json:"i"`
}

func grantSortKeyOf(g engine.Grant, rank int) grantSortKey {
	sk := grantSortKey{
		Rank:      rank,
		Kind:      g.Object.Kind,
		Path:      g.Object.Path,
		GranteeDB: g.Grantee.Database,
		Grantee:   g.Grantee.Name,
	}
	if g.InheritedFrom != nil {
		sk.InheritDB = g.InheritedFrom.Database
		sk.Inherit = g.InheritedFrom.Name
	}
	return sk
}

func compareGrantSortKey(a, b grantSortKey) int {
	if a.Rank != b.Rank {
		return a.Rank - b.Rank
	}
	if a.Kind != b.Kind {
		return int(a.Kind - b.Kind)
	}
	if c := slices.Compare(a.Path, b.Path); c != 0 {
		return c
	}
	if c := strings.Compare(a.GranteeDB, b.GranteeDB); c != 0 {
		return c
	}
	if c := strings.Compare(a.Grantee, b.Grantee); c != 0 {
		return c
	}
	if c := strings.Compare(a.InheritDB, b.InheritDB); c != 0 {
		return c
	}
	return strings.Compare(a.Inherit, b.Inherit)
}

type grantBucketKey struct {
	resKey    string
	inherited roleKey
	direct    bool
}

type grantCollector struct {
	grantee engine.PrincipalRef
	privs   map[grantBucketKey]map[string]bool
	res     map[grantBucketKey]mongoResource
}

func newGrantCollector(grantee engine.PrincipalRef) *grantCollector {
	return &grantCollector{
		grantee: grantee,
		privs:   map[grantBucketKey]map[string]bool{},
		res:     map[grantBucketKey]mongoResource{},
	}
}

func (gc *grantCollector) add(res mongoResource, actions []string, inherited *roleKey) {
	bk := grantBucketKey{resKey: res.key(), direct: inherited == nil}
	if inherited != nil {
		bk.inherited = *inherited
	}
	set := gc.privs[bk]
	if set == nil {
		set = map[string]bool{}
		gc.privs[bk] = set
		gc.res[bk] = res
	}
	for _, a := range actions {
		set[a] = true
	}
}

func (gc *grantCollector) grants() []engine.Grant {
	out := make([]engine.Grant, 0, len(gc.privs))
	for bk, set := range gc.privs {
		actions := make([]string, 0, len(set))
		for a := range set {
			actions = append(actions, a)
		}
		slices.Sort(actions)
		g := engine.Grant{
			Grantee:    gc.grantee,
			Object:     gc.res[bk].toGrantObject(),
			Privileges: actions,
		}
		if !bk.direct {
			from := engine.PrincipalRef{Name: bk.inherited.Name, Database: bk.inherited.Database}
			g.InheritedFrom = &from
		}
		out = append(out, g)
	}
	return out
}

func (c *Conn) fetchRolesBatch(ctx context.Context, cl *mongo.Client, keys []roleKey) ([]bson.Raw, error) {
	var docs []bson.Raw
	for start := 0; start < len(keys); start += roleBatchSize {
		end := min(start+roleBatchSize, len(keys))
		specs := make(bson.A, 0, end-start)
		for _, k := range keys[start:end] {
			specs = append(specs, bson.D{{Key: "role", Value: k.Name}, {Key: "db", Value: k.Database}})
		}
		raw, err := cl.Database("admin").RunCommand(ctx, bson.D{
			{Key: "rolesInfo", Value: specs},
			{Key: "showBuiltinRoles", Value: true},
			{Key: "showPrivileges", Value: true},
		}).Raw()
		if err != nil {
			return nil, c.classifyRBACRead("list roles", err)
		}
		docs = append(docs, rawArrayDocs(raw, "roles")...)
	}
	return docs, nil
}

// resolveRoleGraph walks role memberships in breadth-first waves with batched
// rolesInfo calls, bounded by maxRoleDepth and maxRoleNodes.
func resolveRoleGraph(
	initial []roleKey,
	seedVisited map[roleKey]bool,
	fetch func(wave []roleKey) ([]bson.Raw, error),
	visit func(k roleKey, doc bson.Raw),
) error {
	visited := make(map[roleKey]bool, len(seedVisited))
	for k, v := range seedVisited {
		visited[k] = v
	}
	wave := initial
	for depth := 0; depth < maxRoleDepth && len(wave) > 0 && len(visited) < maxRoleNodes; depth++ {
		next := make([]roleKey, 0, len(wave))
		for _, k := range wave {
			if visited[k] || len(visited) >= maxRoleNodes {
				continue
			}
			visited[k] = true
			next = append(next, k)
		}
		if len(next) == 0 {
			break
		}
		docs, err := fetch(next)
		if err != nil {
			return err
		}
		var children []roleKey
		for _, doc := range docs {
			k := roleKey{Database: rawString(doc, "db"), Name: rawString(doc, "role")}
			visit(k, doc)
			children = append(children, decodeRoleRefs(doc)...)
		}
		wave = children
	}
	return nil
}

func attributeUnmatched(gc *grantCollector, inherited []privilegeEntry, attributed map[string]map[string]bool) {
	for _, pe := range inherited {
		rk := pe.resource.key()
		seen := attributed[rk]
		var missing []string
		for _, a := range pe.actions {
			if !seen[a] {
				missing = append(missing, a)
			}
		}
		if len(missing) > 0 {
			gc.add(pe.resource, missing, nil)
		}
	}
}

func recordAttributed(attributed map[string]map[string]bool, pe privilegeEntry) {
	rk := pe.resource.key()
	set := attributed[rk]
	if set == nil {
		set = map[string]bool{}
		attributed[rk] = set
	}
	for _, a := range pe.actions {
		set[a] = true
	}
}

func (c *Conn) listPrincipalGrants(ctx context.Context, cl *mongo.Client, ref engine.PrincipalRef, page engine.PageQuery) (engine.GrantPage, error) {
	if err := validatePrincipalRef(ref); err != nil {
		return engine.GrantPage{}, engine.Errorf(engine.KindInvalidConfig, c.id, "list grants", "%s", err.Error())
	}
	after, hasAfter, err := decodeOpaqueToken[grantSortKey](page.Token)
	if err != nil {
		return engine.GrantPage{}, engine.Errorf(engine.KindInvalidConfig, c.id, "list grants", "%s", err.Error())
	}
	doc, kind, err := c.lookupPrincipalDoc(ctx, cl, ref, true)
	if err != nil {
		return engine.GrantPage{}, err
	}
	gc := newGrantCollector(ref)
	attributed := map[string]map[string]bool{}
	seedVisited := map[roleKey]bool{}
	if kind == engine.PrincipalRole {
		seedVisited[keyOf(ref)] = true
		for _, pe := range decodePrivileges(doc, "privileges") {
			gc.add(pe.resource, pe.actions, nil)
			recordAttributed(attributed, pe)
		}
	}
	err = resolveRoleGraph(decodeRoleRefs(doc), seedVisited, func(wave []roleKey) ([]bson.Raw, error) {
		return c.fetchRolesBatch(ctx, cl, wave)
	}, func(k roleKey, rdoc bson.Raw) {
		src := k
		for _, pe := range decodePrivileges(rdoc, "privileges") {
			gc.add(pe.resource, pe.actions, &src)
			recordAttributed(attributed, pe)
		}
	})
	if err != nil && (c.variant == VariantMongoDB || engine.KindOf(err) != engine.KindUnsupported) {
		return engine.GrantPage{}, err
	}
	attributeUnmatched(gc, decodePrivileges(doc, "inheritedPrivileges"), attributed)
	return pageGrants(gc.grants(), nil, page, after, hasAfter), nil
}

type roleGraphNode struct {
	matching []privilegeEntry
	parents  []roleKey
}

func collectInheritedMatches(start roleKey, directSelf bool, graph map[roleKey]roleGraphNode, grantee engine.PrincipalRef) []engine.Grant {
	gc := newGrantCollector(grantee)
	var parents []roleKey
	if node, ok := graph[start]; ok {
		if directSelf {
			for _, pe := range node.matching {
				gc.add(pe.resource, pe.actions, nil)
			}
		}
		parents = node.parents
	}
	walkMatchingRoles(gc, parents, map[roleKey]bool{start: true}, graph)
	return gc.grants()
}

func walkMatchingRoles(gc *grantCollector, initial []roleKey, visited map[roleKey]bool, graph map[roleKey]roleGraphNode) {
	wave := initial
	for depth := 0; depth < maxRoleDepth && len(wave) > 0 && len(visited) < maxRoleNodes; depth++ {
		var children []roleKey
		for _, k := range wave {
			if visited[k] || len(visited) >= maxRoleNodes {
				continue
			}
			visited[k] = true
			node, ok := graph[k]
			if !ok {
				continue
			}
			src := k
			for _, pe := range node.matching {
				gc.add(pe.resource, pe.actions, &src)
			}
			children = append(children, node.parents...)
		}
		wave = children
	}
}

func (c *Conn) listObjectGrants(ctx context.Context, cl *mongo.Client, obj engine.GrantObject, page engine.PageQuery) (engine.GrantPage, error) {
	target, err := resourceFromGrantObject(obj)
	if err != nil {
		return engine.GrantPage{}, engine.Errorf(engine.KindInvalidConfig, c.id, "list grants", "%s", err.Error())
	}
	after, hasAfter, err := decodeOpaqueToken[grantSortKey](page.Token)
	if err != nil {
		return engine.GrantPage{}, engine.Errorf(engine.KindInvalidConfig, c.id, "list grants", "%s", err.Error())
	}
	size := pageSize(page)
	keyFn := func(g engine.Grant) grantSortKey {
		res, err := resourceFromGrantObject(g.Object)
		if err != nil {
			return grantSortKeyOf(g, 0)
		}
		r, _ := resourceCoverRank(res, target)
		return grantSortKeyOf(g, r)
	}
	win := newTopWindow(size+1, after, hasAfter, keyFn, compareGrantSortKey)
	extraDBs := map[string]bool{}
	if target.DB != "" {
		extraDBs[target.DB] = true
	}
	usersRaw, err := c.runUsersInfo(ctx, cl, "admin", bson.D{{Key: "forAllDBs", Value: true}}, c.variant != VariantMongoDB, "list users")
	if err != nil {
		return engine.GrantPage{}, err
	}
	userDocs := rawArrayDocs(usersRaw, "users")
	for _, u := range userDocs {
		if db := rawString(u, "db"); db != "" {
			extraDBs[db] = true
		}
		for _, r := range decodeRoleRefs(u) {
			if r.Database != "" {
				extraDBs[r.Database] = true
			}
		}
	}
	graph := map[roleKey]roleGraphNode{}
	rolesUnsupported := false
	for _, db := range c.roleDatabases(ctx, cl, extraDBs) {
		rolesRaw, err := cl.Database(db).RunCommand(ctx, bson.D{
			{Key: "rolesInfo", Value: 1},
			{Key: "showBuiltinRoles", Value: true},
			{Key: "showPrivileges", Value: true},
		}).Raw()
		if err != nil {
			classified := c.classifyRBACRead("list roles", err)
			if c.variant != VariantMongoDB && engine.KindOf(classified) == engine.KindUnsupported {
				rolesUnsupported = true
				break
			}
			return engine.GrantPage{}, classified
		}
		for _, r := range rawArrayDocs(rolesRaw, "roles") {
			k := roleKey{Database: rawString(r, "db"), Name: rawString(r, "role")}
			var matching []privilegeEntry
			for _, pe := range decodePrivileges(r, "privileges") {
				if _, ok := resourceCoverRank(pe.resource, target); ok {
					matching = append(matching, pe)
				}
			}
			graph[k] = roleGraphNode{matching: matching, parents: decodeRoleRefs(r)}
		}
	}
	for k := range graph {
		for _, g := range collectInheritedMatches(k, true, graph, engine.PrincipalRef{Name: k.Name, Database: k.Database}) {
			win.add(g)
		}
	}
	for _, u := range userDocs {
		gc := newGrantCollector(engine.PrincipalRef{Name: rawString(u, "user"), Database: rawString(u, "db")})
		if rolesUnsupported {
			for _, pe := range decodePrivileges(u, "inheritedPrivileges") {
				if _, ok := resourceCoverRank(pe.resource, target); ok {
					gc.add(pe.resource, pe.actions, nil)
				}
			}
		} else {
			walkMatchingRoles(gc, decodeRoleRefs(u), map[roleKey]bool{}, graph)
		}
		for _, g := range gc.grants() {
			win.add(g)
		}
	}
	return finishGrantPage(win.sorted(), size, keyFn), nil
}

func pageGrants(grants []engine.Grant, rankFn func(engine.Grant) int, page engine.PageQuery, after grantSortKey, hasAfter bool) engine.GrantPage {
	keyFn := func(g engine.Grant) grantSortKey {
		r := 0
		if rankFn != nil {
			r = rankFn(g)
		}
		return grantSortKeyOf(g, r)
	}
	size := pageSize(page)
	win := newTopWindow(size+1, after, hasAfter, keyFn, compareGrantSortKey)
	for _, g := range grants {
		win.add(g)
	}
	return finishGrantPage(win.sorted(), size, keyFn)
}

func finishGrantPage(items []engine.Grant, size int, keyFn func(engine.Grant) grantSortKey) engine.GrantPage {
	if len(items) > size {
		return engine.GrantPage{
			Grants:    items[:size],
			NextToken: encodeOpaqueToken(keyFn(items[size-1])),
		}
	}
	return engine.GrantPage{Grants: items}
}

// ListGrants implements engine.UserManager.
func (c *Conn) ListGrants(ctx context.Context, scope engine.GrantScope, page engine.PageQuery) (engine.GrantPage, error) {
	cl, err := c.live("list grants")
	if err != nil {
		return engine.GrantPage{}, err
	}
	switch {
	case scope.Principal != nil && scope.Object != nil:
		return engine.GrantPage{}, engine.Errorf(engine.KindInvalidConfig, c.id, "list grants", "scope must set either a principal or an object, not both")
	case scope.Principal != nil:
		return c.listPrincipalGrants(ctx, cl, *scope.Principal, page)
	case scope.Object != nil:
		return c.listObjectGrants(ctx, cl, *scope.Object, page)
	default:
		return engine.GrantPage{}, engine.Errorf(engine.KindInvalidConfig, c.id, "list grants", "scope needs a principal or an object")
	}
}

// DefaultPrivileges implements engine.UserManager. MongoDB has no default privileges.
func (c *Conn) DefaultPrivileges(context.Context, engine.PrincipalRef) ([]engine.DefaultPrivilege, error) {
	if _, err := c.live("default privileges"); err != nil {
		return nil, err
	}
	return []engine.DefaultPrivilege{}, nil
}
