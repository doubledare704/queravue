package mongo

import (
	"context"
	"slices"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"

	"github.com/doubledare704/queravue/core/internal/engine"
)

type sessionInfo struct {
	users          map[roleKey]bool
	roles          map[roleKey]bool
	userAdminRoles map[roleKey]bool
}

func (c *Conn) loadSessionInfo(ctx context.Context, cl *mongo.Client) (sessionInfo, error) {
	raw, err := cl.Database("admin").RunCommand(ctx, bson.D{
		{Key: "connectionStatus", Value: 1},
		{Key: "showPrivileges", Value: true},
	}).Raw()
	if err != nil {
		return sessionInfo{}, c.classifyRBACRead("connection status", err)
	}
	s := sessionInfo{
		users:          map[roleKey]bool{},
		roles:          map[roleKey]bool{},
		userAdminRoles: map[roleKey]bool{},
	}
	authInfo, ok := raw.Lookup("authInfo").DocumentOK()
	if !ok {
		return s, nil
	}
	for _, u := range rawArrayDocs(authInfo, "authenticatedUsers") {
		s.users[roleKey{Database: rawString(u, "db"), Name: rawString(u, "user")}] = true
	}
	initial := decodeRoleRefs(authInfo)
	for _, r := range initial {
		s.roles[r] = true
		if userAdminRoleNames[r.Name] {
			s.userAdminRoles[r] = true
		}
	}
	parents := map[roleKey][]roleKey{}
	err = resolveRoleGraph(initial, nil, func(wave []roleKey) ([]bson.Raw, error) {
		return c.fetchRolesBatch(ctx, cl, wave)
	}, func(k roleKey, doc bson.Raw) {
		s.roles[k] = true
		if userAdminRoleNames[k.Name] || hasUserAdminPrivilege(doc) {
			s.userAdminRoles[k] = true
		}
		for _, p := range decodeRoleRefs(doc) {
			parents[p] = append(parents[p], k)
		}
	})
	if err != nil && engine.KindOf(err) != engine.KindAuth && engine.KindOf(err) != engine.KindUnsupported {
		return sessionInfo{}, err
	}
	// Propagate admin status down to every role that inherits a user-admin role.
	markUserAdminAncestors(s.userAdminRoles, parents)
	return s, nil
}

func hasUserAdminPrivilege(doc bson.Raw) bool {
	for _, pe := range decodePrivileges(doc, "privileges") {
		if slices.ContainsFunc(pe.actions, func(a string) bool { return userAdminActions[a] }) {
			return true
		}
	}
	return false
}

func markUserAdminAncestors(admin map[roleKey]bool, dependents map[roleKey][]roleKey) {
	queue := make([]roleKey, 0, len(admin))
	for k := range admin {
		queue = append(queue, k)
	}
	for len(queue) > 0 {
		cur := queue[0]
		queue = queue[1:]
		for _, dep := range dependents[cur] {
			if !admin[dep] {
				admin[dep] = true
				queue = append(queue, dep)
			}
		}
	}
}

func formatRoleKey(k roleKey) string {
	return k.Database + "." + k.Name
}

func selfLockoutReason(change engine.PrincipalChange, s sessionInfo) string {
	switch {
	case change.Drop != nil:
		k := keyOf(*change.Drop)
		if s.users[k] {
			return "drops session user " + formatRoleKey(k)
		}
		if s.roles[k] && s.userAdminRoles[k] {
			return "drops role " + formatRoleKey(k) + ", which the session depends on to manage users"
		}
	case change.SetMembership != nil && !change.SetMembership.Granted:
		member := keyOf(change.SetMembership.Member)
		role := keyOf(change.SetMembership.Role)
		if (s.users[member] || s.roles[member]) && s.roles[role] && s.userAdminRoles[role] {
			return "revokes role " + formatRoleKey(role) + " from " + formatRoleKey(member) + ", which the session depends on to manage users"
		}
	case change.SetPassword != nil && s.users[keyOf(change.SetPassword.Ref)]:
		return "changes the session user's password; the current session stays valid, but reconnects will need the new password"
	case change.Revoke != nil && s.roles[keyOf(change.Revoke.Grantee)]:
		for _, a := range change.Revoke.Privileges {
			if selfLockoutActions[a] {
				return "revokes " + a + " from role " + formatRoleKey(keyOf(change.Revoke.Grantee)) + ", which the session holds"
			}
		}
	}
	return ""
}
