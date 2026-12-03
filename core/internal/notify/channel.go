// Package notify delivers run outcomes to desktop, webhook and Slack channels
// (ADR 0032): channel definitions, the dispatcher that applies job rules, the
// failure rate limit and the outbox worker.
package notify

import (
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"sync"

	"github.com/google/uuid"
)

// Kind is a channel transport.
type Kind string

// Channel kinds.
const (
	KindDesktop Kind = "desktop"
	KindWebhook Kind = "webhook"
	KindSlack   Kind = "slack"
)

// DefaultDesktopID is the id of the channel created on first start.
const DefaultDesktopID = "desktop"

const channelsFormatVersion = 1

// Channel is a stored channel definition. Secrets live in the keychain.
type Channel struct {
	ID                  string `json:"id"`
	Name                string `json:"name"`
	Kind                Kind   `json:"kind"`
	IncludeErrorMessage bool   `json:"include_error_message,omitempty"`
	HasURL              bool   `json:"has_url,omitempty"`
	HasHeaders          bool   `json:"has_headers,omitempty"`
	HasSigningSecret    bool   `json:"has_signing_secret,omitempty"`
}

type channelsFile struct {
	FormatVersion int       `json:"format_version"`
	Channels      []Channel `json:"channels"`
}

// ErrChannelNotFound means no channel has the id.
var ErrChannelNotFound = errors.New("notify: channel not found")

// Store keeps channel definitions in one JSON file.
type Store struct {
	path string
	mu   sync.Mutex
	list []Channel
}

// OpenStore loads channels.json, creating it with a Desktop channel when the
// file does not exist yet.
func OpenStore(path string) (*Store, error) {
	s := &Store{path: path}
	data, err := os.ReadFile(path) //nolint:gosec // path comes from the config dir, not a request
	switch {
	case errors.Is(err, os.ErrNotExist):
		s.list = []Channel{{ID: DefaultDesktopID, Name: "Desktop", Kind: KindDesktop}}
		return s, s.writeLocked()
	case err != nil:
		return nil, fmt.Errorf("notify: read channels: %w", err)
	}
	var f channelsFile
	if err := json.Unmarshal(data, &f); err != nil {
		return nil, fmt.Errorf("notify: parse channels: %w", err)
	}
	if f.FormatVersion > channelsFormatVersion {
		return nil, errors.New("notify: channels.json was written by a newer Queravue")
	}
	s.list = f.Channels
	return s, nil
}

func (s *Store) writeLocked() error {
	data, err := json.MarshalIndent(channelsFile{FormatVersion: channelsFormatVersion, Channels: s.list}, "", "  ")
	if err != nil {
		return fmt.Errorf("notify: encode channels: %w", err)
	}
	if err := os.MkdirAll(filepath.Dir(s.path), 0o700); err != nil {
		return fmt.Errorf("notify: create config dir: %w", err)
	}
	tmp, err := os.CreateTemp(filepath.Dir(s.path), ".channels-*")
	if err != nil {
		return fmt.Errorf("notify: write channels: %w", err)
	}
	defer func() { _ = os.Remove(tmp.Name()) }()
	if _, err := tmp.Write(data); err != nil {
		_ = tmp.Close()
		return fmt.Errorf("notify: write channels: %w", err)
	}
	if err := tmp.Close(); err != nil {
		return fmt.Errorf("notify: write channels: %w", err)
	}
	if err := os.Rename(tmp.Name(), s.path); err != nil {
		return fmt.Errorf("notify: replace channels: %w", err)
	}
	return nil
}

// List returns channels ordered by name.
func (s *Store) List() []Channel {
	s.mu.Lock()
	defer s.mu.Unlock()
	out := append([]Channel(nil), s.list...)
	sort.SliceStable(out, func(i, j int) bool { return out[i].Name < out[j].Name })
	return out
}

// Get returns one channel.
func (s *Store) Get(id string) (Channel, bool) {
	s.mu.Lock()
	defer s.mu.Unlock()
	for _, c := range s.list {
		if c.ID == id {
			return c, true
		}
	}
	return Channel{}, false
}

// Put inserts or replaces a channel; an empty id is assigned.
func (s *Store) Put(c Channel) (Channel, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if c.ID == "" {
		c.ID = uuid.NewString()
	}
	previous := append([]Channel(nil), s.list...)
	replaced := false
	for i := range s.list {
		if s.list[i].ID == c.ID {
			s.list[i], replaced = c, true
		}
	}
	if !replaced {
		s.list = append(s.list, c)
	}
	if err := s.writeLocked(); err != nil {
		s.list = previous
		return Channel{}, err
	}
	return c, nil
}

// Remove deletes a channel.
func (s *Store) Remove(id string) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	for i := range s.list {
		if s.list[i].ID == id {
			previous := append([]Channel(nil), s.list...)
			s.list = append(s.list[:i], s.list[i+1:]...)
			if err := s.writeLocked(); err != nil {
				s.list = previous
				return err
			}
			return nil
		}
	}
	return ErrChannelNotFound
}
