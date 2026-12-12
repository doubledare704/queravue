// Package logical implements changesource.Source for PostgreSQL logical
// replication using pglogrepl and pgoutput protocol v1 (ADR 0036).
package logical

import (
	"cmp"
	"context"
	"errors"
	"fmt"
	"log/slog"
	"maps"
	"net"
	"os"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"github.com/jackc/pglogrepl"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"

	"github.com/doubledare704/queravue/core/internal/changesource"
	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/netpath"
)

const (
	engineID     = "postgres"
	closeTimeout = 2 * time.Second
)

// ErrTransactionTooLarge is returned when a single source transaction exceeds
// the spill size limit.
var ErrTransactionTooLarge = errors.New("postgres: source transaction exceeds the buffered size limit")

var allowedKeys = []string{"host", "port", "dbname", "user", "sslmode", "application_name", "connect_timeout"}

// Config configures a PostgreSQL logical replication Source.
type Config struct {
	EngineConfig    engine.Config
	Secret          engine.Secret
	Release         func()
	OwnedHandles    []string
	ExpectedColumns map[changesource.Table][]string
	TableKeys       map[changesource.Table][]string
	SpillDir        string
	MaxTxBytes      int64
	Logger          *slog.Logger
}

// Source implements changesource.Source for PostgreSQL logical decoding.
type Source struct {
	cfg Config
	log *slog.Logger

	mu           sync.Mutex
	sql          *pgx.Conn
	repl         *pgconn.PgConn
	closed       bool
	expectedCols map[changesource.Table][]string
	tableKeys    map[changesource.Table][]string

	ackLSN atomic.Uint64
}

var _ changesource.Source = (*Source)(nil)

// New creates a Source from an already-resolved engine configuration.
func New(cfg Config) (*Source, error) {
	if cfg.EngineConfig.Param("host", "") == "" {
		return nil, engine.Errorf(engine.KindInvalidConfig, engineID, "config", "host is required")
	}
	log := cfg.Logger
	if log == nil {
		log = slog.Default()
	}
	expected := make(map[changesource.Table][]string, len(cfg.ExpectedColumns))
	for tbl, cols := range cfg.ExpectedColumns {
		expected[normTable(tbl)] = append([]string(nil), cols...)
	}
	keys := make(map[changesource.Table][]string, len(cfg.TableKeys))
	for tbl, cols := range cfg.TableKeys {
		keys[normTable(tbl)] = append([]string(nil), cols...)
	}
	return &Source{
		cfg:          cfg,
		log:          log,
		expectedCols: expected,
		tableKeys:    keys,
	}, nil
}

// Open resolves connection settings (including SSH tunnel via netpath and
// keychain secrets) through connections.Service and returns a Source.
func Open(ctx context.Context, conns *connections.Service, connID string, ownedHandles []string, log *slog.Logger) (*Source, error) {
	cfg, sec, release, err := conns.OpenConfig(ctx, connID)
	if err != nil {
		return nil, err
	}
	return newOpened(cfg, sec, release, ownedHandles, log)
}

// OpenConnection is Open for a connection the caller already read.
func OpenConnection(ctx context.Context, conns *connections.Service, conn connections.Connection, ownedHandles []string, log *slog.Logger) (*Source, error) {
	cfg, sec, release, err := conns.OpenConnectionConfig(ctx, conn)
	if err != nil {
		return nil, err
	}
	return newOpened(cfg, sec, release, ownedHandles, log)
}

func newOpened(cfg engine.Config, sec engine.Secret, release func(), ownedHandles []string, log *slog.Logger) (*Source, error) {
	src, err := New(Config{
		EngineConfig: cfg,
		Secret:       sec,
		Release:      release,
		OwnedHandles: ownedHandles,
		Logger:       log,
	})
	if err != nil {
		if release != nil {
			release()
		}
		return nil, err
	}
	return src, nil
}

// SetExpectedColumns records the expected source column names per table for
// schema-drift detection during streaming.
func (s *Source) SetExpectedColumns(cols map[changesource.Table][]string) {
	s.mu.Lock()
	defer s.mu.Unlock()
	for tbl, list := range cols {
		s.expectedCols[normTable(tbl)] = append([]string(nil), list...)
	}
}

// SetTableKeys records the source key column names per table.
func (s *Source) SetTableKeys(keys map[changesource.Table][]string) {
	s.mu.Lock()
	defer s.mu.Unlock()
	for tbl, list := range keys {
		s.tableKeys[normTable(tbl)] = append([]string(nil), list...)
	}
}

// OpenSQLConn opens a fresh regular PostgreSQL connection using the source's
// configuration, TLS settings, and SSH tunnel.
func (s *Source) OpenSQLConn(ctx context.Context) (*pgx.Conn, error) {
	connCfg, err := BuildPGXConfig(s.cfg.EngineConfig, s.cfg.Secret)
	if err != nil {
		return nil, err
	}
	conn, err := pgx.ConnectConfig(ctx, connCfg)
	if err != nil {
		return nil, classifyPG(engineID, "connect", err, s.cfg.Secret)
	}
	return conn, nil
}

func (s *Source) sqlConn(ctx context.Context) (*pgx.Conn, error) {
	s.mu.Lock()
	if s.closed {
		s.mu.Unlock()
		return nil, engine.Errorf(engine.KindConnectionLost, engineID, "connect", "source is closed")
	}
	existing := s.sql
	s.mu.Unlock()

	if existing != nil && !existing.IsClosed() {
		return existing, nil
	}
	conn, err := s.OpenSQLConn(ctx)
	if err != nil {
		return nil, err
	}
	s.mu.Lock()
	if s.closed {
		s.mu.Unlock()
		closeCtx, cancel := context.WithTimeout(context.Background(), closeTimeout)
		defer cancel()
		_ = conn.Close(closeCtx)
		return nil, engine.Errorf(engine.KindConnectionLost, engineID, "connect", "source is closed")
	}
	if s.sql != nil && !s.sql.IsClosed() {
		keep := s.sql
		s.mu.Unlock()
		closeCtx, cancel := context.WithTimeout(context.Background(), closeTimeout)
		defer cancel()
		_ = conn.Close(closeCtx)
		return keep, nil
	}
	s.sql = conn
	s.mu.Unlock()
	return conn, nil
}

func (s *Source) openReplConn(ctx context.Context) (*pgconn.PgConn, error) {
	rcfg, err := buildReplConfig(s.cfg.EngineConfig, s.cfg.Secret)
	if err != nil {
		return nil, err
	}
	conn, err := pgconn.ConnectConfig(ctx, rcfg)
	if err != nil {
		return nil, classifyPG(engineID, "connect replication", err, s.cfg.Secret)
	}
	return conn, nil
}

// Acknowledge records the highest target-committed LSN so Stream can report it
// to PostgreSQL via StandbyStatusUpdate.
func (s *Source) Acknowledge(_ context.Context, _ changesource.Spec, upTo changesource.Checkpoint) error {
	if upTo == "" {
		return nil
	}
	lsn, err := pglogrepl.ParseLSN(string(upTo))
	if err != nil {
		return engine.Errorf(engine.KindInvalidConfig, engineID, "acknowledge", "invalid LSN %q", upTo)
	}
	for {
		cur := s.ackLSN.Load()
		if uint64(lsn) <= cur {
			return nil
		}
		if s.ackLSN.CompareAndSwap(cur, uint64(lsn)) {
			return nil
		}
	}
}

// Close closes open connections and releases any SSH tunnel.
func (s *Source) Close(_ context.Context) error {
	s.mu.Lock()
	if s.closed {
		s.mu.Unlock()
		return nil
	}
	s.closed = true
	sqlC := s.sql
	replC := s.repl
	s.sql = nil
	s.repl = nil
	release := s.cfg.Release
	s.mu.Unlock()

	closeCtx, cancel := context.WithTimeout(context.Background(), closeTimeout)
	defer cancel()

	var errs []error
	if replC != nil {
		if err := replC.Close(closeCtx); err != nil {
			errs = append(errs, err)
		}
	}
	if sqlC != nil {
		if err := sqlC.Close(closeCtx); err != nil {
			errs = append(errs, err)
		}
	}
	if release != nil {
		release()
	}
	return errors.Join(errs...)
}

// BuildPGXConfig builds a *pgx.ConnConfig from engine.Config and secret,
// routing through netpath SSH tunnels with the DNS bypass required for remote
// resolution on the bastion.
func BuildPGXConfig(cfg engine.Config, secret engine.Secret) (*pgx.ConnConfig, error) {
	kv := []string{
		kvPair("host", cfg.Param("host", "")),
		kvPair("port", cfg.Param("port", "5432")),
		kvPair("sslmode", sslModeFor(cfg)),
		kvPair("application_name", cmp.Or(cfg.ApplicationName, "Queravue-Sync")),
	}
	if db := cfg.Param("database", ""); db != "" {
		kv = append(kv, kvPair("dbname", db))
	}
	if u := cfg.Param("user", ""); u != "" {
		kv = append(kv, kvPair("user", u))
	}
	connCfg, err := pgx.ParseConfigWithOptions(strings.Join(kv, " "), pgx.ParseConfigOptions{
		ParseConfigOptions: pgconn.ParseConfigOptions{ConnStringAllowedKeys: allowedKeys},
	})
	if err != nil {
		return nil, &engine.Error{
			Kind: engine.KindInvalidConfig, Engine: engineID, Op: "config",
			Msg: engine.Redact(err.Error(), secret), Err: err,
		}
	}
	connCfg.Password = secret.Reveal()
	if err := applyNetwork(connCfg, cfg.Net, secret); err != nil {
		return nil, err
	}
	return connCfg, nil
}

func buildReplConfig(cfg engine.Config, secret engine.Secret) (*pgconn.Config, error) {
	connCfg, err := BuildPGXConfig(cfg, secret)
	if err != nil {
		return nil, err
	}
	rcfg := connCfg.Config
	rt := make(map[string]string, len(rcfg.RuntimeParams)+1)
	maps.Copy(rt, rcfg.RuntimeParams)
	rt["replication"] = "database"
	rcfg.RuntimeParams = rt
	return &rcfg, nil
}

func applyNetwork(connCfg *pgx.ConnConfig, n engine.NetworkPath, secret engine.Secret) error {
	if n.Tunneled() {
		connCfg.DialFunc = pgconn.DialFunc(n.Dial)
		// Bastion resolves the target hostname; pgx must not resolve it locally.
		connCfg.LookupFunc = func(_ context.Context, host string) ([]string, error) { return []string{host}, nil }
	}
	if !n.HasTLSSettings() || !n.TLS.Enabled() {
		return nil
	}
	tlsCfg, err := n.TLS.Build(connCfg.Host)
	if err != nil {
		return &engine.Error{Kind: engine.KindInvalidConfig, Engine: engineID, Op: "config", Msg: engine.Redact(err.Error(), secret), Err: err}
	}
	if connCfg.TLSConfig != nil {
		connCfg.TLSConfig = tlsCfg
	}
	for _, fb := range connCfg.Fallbacks {
		if fb.TLSConfig != nil {
			fbCfg := tlsCfg.Clone()
			fbCfg.ServerName = cmp.Or(n.TLS.ServerName, fb.Host)
			fb.TLSConfig = fbCfg
		}
	}
	return nil
}

func sslModeFor(cfg engine.Config) string {
	modes := map[netpath.TLSMode]string{
		netpath.TLSDisable: "disable", netpath.TLSPrefer: "prefer", netpath.TLSRequire: "require",
		netpath.TLSVerifyCA: "verify-ca", netpath.TLSVerifyFull: "verify-full",
	}
	if m, ok := modes[cfg.Net.TLS.Mode]; ok {
		return m
	}
	return cfg.Param("sslmode", "prefer")
}

func kvPair(k, v string) string {
	v = strings.ReplaceAll(v, `\`, `\\`)
	v = strings.ReplaceAll(v, `'`, `\'`)
	return fmt.Sprintf("%s='%s'", k, v)
}

func normTable(t changesource.Table) changesource.Table {
	if t.Schema == "" {
		t.Schema = "public"
	}
	return t
}

func classifyPG(id, op string, err error, secret engine.Secret) error {
	if err == nil {
		return nil
	}
	kind := engine.KindUnknown
	msg := err.Error()
	var pgErr *pgconn.PgError
	if errors.As(err, &pgErr) {
		switch pgErr.Code {
		case "28000", "28P01", "42501":
			kind = engine.KindAuth
		case "3D000", "42P01":
			kind = engine.KindNotFound
		case "57014":
			kind = engine.KindTimeout
		case "53300", "57P03":
			kind = engine.KindNetwork
		case "55000", "42704":
			kind = engine.KindServer
		}
		msg = pgErr.Message
	} else {
		kind = engine.ClassifyCommon(err)
		var netErr net.Error
		if kind == engine.KindUnknown && errors.As(err, &netErr) {
			kind = engine.KindNetwork
		}
	}
	return &engine.Error{Kind: kind, Engine: id, Op: op, Msg: engine.Redact(msg, secret), Err: err}
}

func (s *Source) spillDir() string {
	if s.cfg.SpillDir != "" {
		return s.cfg.SpillDir
	}
	return os.TempDir()
}

func (s *Source) maxTxBytes() int64 {
	if s.cfg.MaxTxBytes > 0 {
		return s.cfg.MaxTxBytes
	}
	return defaultMaxTxBytes
}
