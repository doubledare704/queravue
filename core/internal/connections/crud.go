package connections

import (
	"context"
	"fmt"
	"slices"
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/netpath"
)

// sanitize validates c against its engine and strips params the engine does
// not know, including any password-kind key, so secrets can never reach disk.
func (s *Service) sanitize(c Connection) (Connection, error) {
	c = c.Clone()
	c.Name = strings.TrimSpace(c.Name)
	if c.Name == "" {
		return c, engine.Errorf(engine.KindInvalidConfig, c.EngineID, "validate", "Name is required")
	}
	e, ok := s.registry.Get(c.EngineID)
	if !ok {
		return c, engine.Errorf(engine.KindInvalidConfig, c.EngineID, "validate", "unknown engine %q", c.EngineID)
	}
	d := e.Descriptor()
	params := map[string]string{}
	for k, v := range c.Params {
		if d.KnownKey(k) && v != "" {
			params[k] = strings.TrimSpace(v)
		}
	}
	c.Params = params
	if err := d.Validate(engine.Config{EngineID: c.EngineID, Params: params}); err != nil {
		return c, err
	}
	s.migrateLegacyTLS(&c)
	if err := validateNetwork(c, d); err != nil {
		return c, err
	}
	c.Folder = NormalizeFolder(c.Folder)
	if c.Color < ColorNone || c.Color > ColorGray {
		c.Color = ColorNone
	}
	if c.McpAccess < McpAccessOff || c.McpAccess > McpAccessReadWrite {
		c.McpAccess = McpAccessOff
	}
	return c, nil
}

// Create saves a new connection. A non-empty password is stored in the
// keychain before the config is written.
func (s *Service) Create(ctx context.Context, c Connection, password *string) (Connection, error) {
	return s.CreateWith(ctx, c, Secrets{Password: password})
}

// CreateWith is Create with tunnel and TLS secrets.
func (s *Service) CreateWith(_ context.Context, c Connection, sec Secrets) (Connection, error) {
	c, err := s.sanitize(c)
	if err != nil {
		return Connection{}, err
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := s.load(); err != nil {
		return Connection{}, err
	}
	now := s.now().UTC()
	c.ID, c.CreatedAt, c.UpdatedAt, c.SecretRef = s.newID(), now, now, ""
	clearStoredFlags(&c)
	var backups []secretBackup
	if sec.Password != nil && *sec.Password != "" {
		ref := secretRef(c.ID)
		if err := s.secrets.Set(ref, *sec.Password); err != nil {
			return Connection{}, fmt.Errorf("connections: store password: %w", err)
		}
		backups = append(backups, secretBackup{ref: ref})
		c.SecretRef = ref
	}
	netBackups, _, err := s.applyNetworkSecrets(&c, nil, sec)
	if err != nil {
		s.restoreSecrets(backups)
		return Connection{}, err
	}
	backups = append(backups, netBackups...)
	next := append(slices.Clone(s.conns), c)
	if err := s.store.Save(next); err != nil {
		s.restoreSecrets(backups)
		return Connection{}, err
	}
	s.conns = next
	return c.Clone(), nil
}

// Update replaces a connection's settings. password nil keeps the stored
// secret; clearPassword removes it (ignored when password is set).
func (s *Service) Update(ctx context.Context, c Connection, password *string, clearPassword bool) (Connection, error) {
	return s.UpdateWith(ctx, c, Secrets{Password: password, ClearPassword: clearPassword})
}

// UpdateWith is Update with tunnel and TLS secrets.
func (s *Service) UpdateWith(_ context.Context, c Connection, sec Secrets) (Connection, error) {
	c, err := s.sanitize(c)
	if err != nil {
		return Connection{}, err
	}
	var deleteAfter []string
	var out Connection
	err = func() error {
		s.mu.Lock()
		defer s.mu.Unlock()
		if err := s.load(); err != nil {
			return err
		}
		i := s.index(c.ID)
		if i < 0 {
			return ErrNotFound
		}
		old := s.conns[i]
		c.CreatedAt, c.UpdatedAt, c.SecretRef = old.CreatedAt, s.now().UTC(), old.SecretRef

		var backups []secretBackup
		switch {
		case sec.Password != nil && *sec.Password != "":
			ref := secretRef(c.ID)
			backup := s.backupSecret(ref, old.SecretRef != "")
			if err := s.secrets.Set(ref, *sec.Password); err != nil {
				return fmt.Errorf("connections: store password: %w", err)
			}
			backups = append(backups, backup)
			c.SecretRef = ref
		case sec.ClearPassword || (sec.Password != nil && *sec.Password == ""):
			if old.SecretRef != "" {
				deleteAfter = append(deleteAfter, old.SecretRef)
			}
			c.SecretRef = ""
		}
		netBackups, stale, err := s.applyNetworkSecrets(&c, &old, sec)
		if err != nil {
			s.restoreSecrets(backups)
			return err
		}
		backups = append(backups, netBackups...)
		deleteAfter = append(deleteAfter, stale...)

		next := slices.Clone(s.conns)
		next[i] = c
		if err := s.store.Save(next); err != nil {
			s.restoreSecrets(backups)
			return err
		}
		s.conns = next
		out = c.Clone()
		return nil
	}()
	if err != nil {
		return Connection{}, err
	}
	for _, ref := range deleteAfter {
		if err := s.secrets.Delete(ref); err != nil {
			s.log.Warn("delete stale secret", "connection", out.ID, "err", err)
		}
	}
	return out, nil
}

type secretBackup struct {
	ref     string
	hadPrev bool
	prev    string
}

func (s *Service) backupSecret(ref string, hadPrev bool) secretBackup {
	if !hadPrev {
		return secretBackup{ref: ref}
	}
	v, err := s.secrets.Get(ref)
	if err != nil {
		return secretBackup{ref: ref}
	}
	return secretBackup{ref: ref, hadPrev: true, prev: v}
}

func (s *Service) restoreSecrets(backups []secretBackup) {
	for i := len(backups) - 1; i >= 0; i-- {
		b := backups[i]
		if b.hadPrev {
			if err := s.secrets.Set(b.ref, b.prev); err != nil {
				s.log.Warn("restore secret", "ref", b.ref, "err", err)
			}
		} else {
			_ = s.secrets.Delete(b.ref)
		}
	}
}

func clearStoredFlags(c *Connection) {
	for _, slot := range allSlots {
		if f := c.flag(slot); f != nil {
			*f = false
		}
	}
}

// applyNetworkSecrets writes the tunnel and TLS secrets sec carries and sets
// the Has flags on c. It returns backups for every written secret and the refs
// of stored secrets that no longer apply, for the caller to delete after saving.
func (s *Service) applyNetworkSecrets(c, old *Connection, sec Secrets) (backups []secretBackup, stale []string, err error) {
	for _, slot := range allSlots {
		ref := slotRef(c.ID, slot)
		flag := c.flag(slot)
		oldHad := false
		if old != nil {
			if f := old.flag(slot); f != nil {
				oldHad = *f
			}
		}
		if flag == nil {
			if oldHad {
				stale = append(stale, ref)
			}
			continue
		}
		v := sec.value(slot)
		switch {
		case v != nil && *v != "":
			backup := s.backupSecret(ref, oldHad)
			if err := s.secrets.Set(ref, *v); err != nil {
				s.restoreSecrets(backups)
				return nil, nil, fmt.Errorf("connections: store %s: %w", slot, err)
			}
			backups = append(backups, backup)
			*flag = true
		case (v != nil && *v == "") || sec.clears(slot):
			*flag = false
			if oldHad {
				stale = append(stale, ref)
			}
		default:
			*flag = oldHad
		}
	}
	return backups, stale, nil
}

// Delete removes a connection, then its keychain secrets.
func (s *Service) Delete(_ context.Context, id string) error {
	var refs []string
	err := func() error {
		s.mu.Lock()
		defer s.mu.Unlock()
		if err := s.load(); err != nil {
			return err
		}
		i := s.index(id)
		if i < 0 {
			return ErrNotFound
		}
		old := s.conns[i]
		next := slices.Delete(slices.Clone(s.conns), i, i+1)
		if err := s.store.Save(next); err != nil {
			return err
		}
		s.conns = next
		if old.SecretRef != "" {
			refs = append(refs, old.SecretRef)
		}
		for _, slot := range allSlots {
			if f := old.flag(slot); f != nil && *f {
				refs = append(refs, slotRef(id, slot))
			}
		}
		return nil
	}()
	if err != nil {
		return err
	}
	for _, ref := range refs {
		if err := s.secrets.Delete(ref); err != nil {
			s.log.Warn("delete secret", "connection", id, "err", err)
		}
	}
	return nil
}

func validateNetwork(c Connection, d engine.Descriptor) error {
	if c.SSH != nil {
		if !d.SupportsSSH {
			return engine.Errorf(engine.KindInvalidConfig, d.ID, "validate", "%s cannot be reached through an SSH tunnel", d.DisplayName)
		}
		if err := validateTunnel(c.SSH, d.ID, false); err != nil {
			return err
		}
	}
	if c.TLS != nil {
		if !d.SupportsTLS {
			return engine.Errorf(engine.KindInvalidConfig, d.ID, "validate", "%s does not support TLS settings", d.DisplayName)
		}
		if c.TLS.Mode < netpath.TLSUnset || c.TLS.Mode > netpath.TLSVerifyFull {
			return engine.Errorf(engine.KindInvalidConfig, d.ID, "validate", "unknown TLS mode")
		}
	}
	return nil
}

func validateTunnel(t *SSHTunnel, engineID string, jump bool) error {
	who := "SSH tunnel"
	if jump {
		who = "SSH jump host"
	}
	switch {
	case strings.TrimSpace(t.Host) == "":
		return engine.Errorf(engine.KindInvalidConfig, engineID, "validate", "%s: host is required", who)
	case strings.TrimSpace(t.User) == "":
		return engine.Errorf(engine.KindInvalidConfig, engineID, "validate", "%s: user is required", who)
	case t.Port < 0 || t.Port > 65535:
		return engine.Errorf(engine.KindInvalidConfig, engineID, "validate", "%s: port is out of range", who)
	case t.Auth == netpath.SSHAuthKeyFile && t.KeyFile == "":
		return engine.Errorf(engine.KindInvalidConfig, engineID, "validate", "%s: key file is required", who)
	}
	if t.Jump != nil {
		if jump {
			return engine.Errorf(engine.KindInvalidConfig, engineID, "validate", "only one jump host is supported")
		}
		return validateTunnel(t.Jump, engineID, true)
	}
	return nil
}
