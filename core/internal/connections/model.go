// Package connections manages saved connection profiles: persistence without
// secrets, keychain-backed passwords, and connection tests.
package connections

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"maps"
	"strings"
	"time"
)

// Color is a connection's color tag. Values mirror queravue.v1.ColorTag.
type Color int

// Color tags.
const (
	ColorNone Color = iota
	ColorRed
	ColorOrange
	ColorYellow
	ColorGreen
	ColorBlue
	ColorPurple
	ColorGray
)

var colorNames = []string{"", "red", "orange", "yellow", "green", "blue", "purple", "gray"}

// MarshalText stores colors by name so the JSON file stays readable.
func (c Color) MarshalText() ([]byte, error) {
	if c < 0 || int(c) >= len(colorNames) {
		return nil, errors.New("connections: invalid color")
	}
	return []byte(colorNames[c]), nil
}

// UnmarshalText implements encoding.TextUnmarshaler. Unknown names map to
// ColorNone so a newer file never fails to load.
func (c *Color) UnmarshalText(b []byte) error {
	for i, n := range colorNames {
		if n == string(b) {
			*c = Color(i)
			return nil
		}
	}
	*c = ColorNone
	return nil
}

// McpAccess is a connection's MCP opt-in. Values mirror queravue.v1.McpAccess.
type McpAccess int

// MCP access levels; the zero value is off.
const (
	McpAccessOff McpAccess = iota
	McpAccessRead
	McpAccessReadWrite
)

var mcpAccessNames = []string{"", "read", "read_write"}

// MarshalText stores the level by name so the JSON file stays readable.
func (a McpAccess) MarshalText() ([]byte, error) {
	if a < 0 || int(a) >= len(mcpAccessNames) {
		return nil, errors.New("connections: invalid mcp access")
	}
	return []byte(mcpAccessNames[a]), nil
}

// UnmarshalText maps unknown names to off so a hand-edited file never grants access.
func (a *McpAccess) UnmarshalText(b []byte) error {
	*a = McpAccessOff
	for i, n := range mcpAccessNames {
		if n == string(b) {
			*a = McpAccess(i)
		}
	}
	return nil
}

// Connection is a saved profile. It deliberately has no password field: the
// secret lives in the keychain under SecretRef.
type Connection struct {
	ID         string            `json:"id"`
	Name       string            `json:"name"`
	EngineID   string            `json:"engine"`
	Params     map[string]string `json:"params,omitempty"`
	Folder     string            `json:"folder,omitempty"`
	Color      Color             `json:"color,omitempty"`
	Production bool              `json:"production,omitempty"`
	McpAccess  McpAccess         `json:"mcpAccess,omitempty"`
	// SecretRef is the keychain account holding the password; empty if none.
	SecretRef string `json:"secretRef,omitempty"`
	// SSH is the tunnel, nil for a direct connection.
	SSH *SSHTunnel `json:"ssh,omitempty"`
	// TLS replaces the engine-specific TLS params; nil means the engine default.
	TLS       *TLSSettings `json:"tls,omitempty"`
	CreatedAt time.Time    `json:"createdAt"`
	UpdatedAt time.Time    `json:"updatedAt"`
}

// Revision changes whenever c is saved, so a confirmation can be tied to the connection it was given for.
func (c Connection) Revision() string {
	identity, _ := json.Marshal(struct {
		Engine     string
		Params     map[string]string
		Production bool
		SecretRef  string
		SSH        *SSHTunnel
		TLS        *TLSSettings
		UpdatedAt  time.Time
	}{c.EngineID, c.Params, c.Production, c.SecretRef, c.SSH, c.TLS, c.UpdatedAt})
	sum := sha256.Sum256(identity)
	return hex.EncodeToString(sum[:12])
}

// HasPassword reports whether a password is stored for c.
func (c Connection) HasPassword() bool { return c.SecretRef != "" }

// Clone returns a deep copy of c.
func (c Connection) Clone() Connection {
	c.Params = maps.Clone(c.Params)
	c.SSH = c.SSH.clone()
	if c.TLS != nil {
		cp := *c.TLS
		c.TLS = &cp
	}
	return c
}

// NormalizeFolder trims each "/"-separated segment and drops empty ones:
// " Work / /Clients/ " → "Work/Clients".
func NormalizeFolder(f string) string {
	var segs []string
	for _, s := range strings.Split(f, "/") {
		if s = strings.TrimSpace(s); s != "" {
			segs = append(segs, s)
		}
	}
	return strings.Join(segs, "/")
}

func secretRef(id string) string { return "conn/" + id }
