package rbac

import (
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/binary"
	"hash"
	"slices"

	"github.com/doubledare704/queravue/core/internal/engine"
)

const previewMACDomain = "queravue-rbac-preview-v1"

// TokenSigner signs and verifies stateless HMAC-SHA256 preview tokens bound to
// a session, change (with only a password hash), engine fingerprint and warnings.
type TokenSigner struct {
	key []byte
}

// NewTokenSigner generates a signer with a fresh random per-process key.
func NewTokenSigner() *TokenSigner {
	key := make([]byte, sha256.Size)
	_, _ = rand.Read(key)
	return &TokenSigner{key: key}
}

// NewTokenSignerWithKey constructs a signer using a copy of key.
func NewTokenSignerWithKey(key []byte) *TokenSigner {
	return &TokenSigner{key: slices.Clone(key)}
}

// Sign returns a base64url HMAC-SHA256 preview token for the given inputs.
func (ts *TokenSigner) Sign(sessionID string, change engine.PrincipalChange, fingerprint string, kinds []WarningKind) string {
	return base64.RawURLEncoding.EncodeToString(ts.mac(sessionID, change, fingerprint, kinds))
}

// Verify checks whether token matches the session, change, fingerprint and warning kinds.
func (ts *TokenSigner) Verify(token, sessionID string, change engine.PrincipalChange, fingerprint string, kinds []WarningKind) bool {
	if token == "" {
		return false
	}
	got, err := base64.RawURLEncoding.DecodeString(token)
	if err != nil || len(got) != sha256.Size {
		return false
	}
	return hmac.Equal(got, ts.mac(sessionID, change, fingerprint, kinds))
}

func (ts *TokenSigner) mac(sessionID string, change engine.PrincipalChange, fingerprint string, kinds []WarningKind) []byte {
	h := hmac.New(sha256.New, ts.key)
	writeString(h, previewMACDomain)
	writeString(h, sessionID)
	writeChange(h, change)
	writeString(h, fingerprint)
	sorted := slices.Clone(kinds)
	slices.Sort(sorted)
	writeUint64(h, uint64(len(sorted)))
	for _, k := range sorted {
		writeUint64(h, uint64(max(k, 0)))
	}
	return h.Sum(nil)
}

func writeChange(h hash.Hash, c engine.PrincipalChange) {
	switch {
	case c.Create != nil:
		writeString(h, "create")
		writeRef(h, c.Create.Ref)
		writeUint64(h, uint64(max(c.Create.Kind, 0)))
		writeAttrs(h, c.Create.Attributes)
		writeSecretHash(h, c.Create.Password)
	case c.Alter != nil:
		writeString(h, "alter")
		writeRef(h, c.Alter.Ref)
		writeAttrs(h, c.Alter.Attributes)
	case c.Drop != nil:
		writeString(h, "drop")
		writeRef(h, *c.Drop)
	case c.Grant != nil:
		writeString(h, "grant")
		writeRef(h, c.Grant.Grantee)
		writeObject(h, c.Grant.Object)
		writeStrings(h, c.Grant.Privileges)
		writeBool(h, c.Grant.GrantOption)
	case c.Revoke != nil:
		writeString(h, "revoke")
		writeRef(h, c.Revoke.Grantee)
		writeObject(h, c.Revoke.Object)
		writeStrings(h, c.Revoke.Privileges)
	case c.SetMembership != nil:
		writeString(h, "set_membership")
		writeRef(h, c.SetMembership.Member)
		writeRef(h, c.SetMembership.Role)
		writeBool(h, c.SetMembership.Granted)
		writeBool(h, c.SetMembership.Admin)
		writeOptBool(h, c.SetMembership.Inherit)
		writeOptBool(h, c.SetMembership.Set)
	case c.SetPassword != nil:
		writeString(h, "set_password")
		writeRef(h, c.SetPassword.Ref)
		writeSecretHash(h, c.SetPassword.Password)
	default:
		writeString(h, "none")
	}
}

func writeUint64(h hash.Hash, v uint64) {
	var buf [8]byte
	binary.BigEndian.PutUint64(buf[:], v)
	_, _ = h.Write(buf[:])
}

func writeString(h hash.Hash, s string) {
	writeUint64(h, uint64(len(s)))
	_, _ = h.Write([]byte(s))
}

func writeStrings(h hash.Hash, ss []string) {
	writeUint64(h, uint64(len(ss)))
	for _, s := range ss {
		writeString(h, s)
	}
}

func writeBool(h hash.Hash, b bool) {
	if b {
		_, _ = h.Write([]byte{1})
		return
	}
	_, _ = h.Write([]byte{0})
}

func writeOptBool(h hash.Hash, p *bool) {
	switch {
	case p == nil:
		_, _ = h.Write([]byte{0})
	case *p:
		_, _ = h.Write([]byte{2})
	default:
		_, _ = h.Write([]byte{1})
	}
}

func writeRef(h hash.Hash, r engine.PrincipalRef) {
	writeString(h, r.Name)
	writeString(h, r.Host)
	writeString(h, r.Database)
}

func writeObject(h hash.Hash, o engine.GrantObject) {
	writeUint64(h, uint64(max(o.Kind, 0)))
	writeStrings(h, o.Path)
}

func writeAttrs(h hash.Hash, attrs []engine.Attribute) {
	writeUint64(h, uint64(len(attrs)))
	for _, a := range attrs {
		writeString(h, a.Key)
		writeString(h, a.Value)
	}
}

func writeSecretHash(h hash.Hash, s engine.Secret) {
	if s.IsZero() {
		_, _ = h.Write([]byte{0})
		return
	}
	_, _ = h.Write([]byte{1})
	sum := sha256.Sum256([]byte(s.Reveal()))
	_, _ = h.Write(sum[:])
}
