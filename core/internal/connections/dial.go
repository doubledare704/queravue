package connections

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/netpath"
	"github.com/doubledare704/queravue/core/internal/secrets"
)

// Test timeouts.
const (
	DefaultTestTimeout = 10 * time.Second
	MinTestTimeout     = time.Second
	MaxTestTimeout     = 60 * time.Second
)

// TrustHostKey records the host key a failed connect presented.
func (s *Service) TrustHostKey(host string, port int, fingerprint string) error {
	if err := s.hostKeys.Trust(host, port, fingerprint); err != nil {
		var cfg *netpath.ConfigError
		if errors.As(err, &cfg) {
			return engine.Errorf(engine.KindInvalidConfig, "", "trust host key", "%s", cfg.Msg)
		}
		return err
	}
	return nil
}

// TestRequest selects what to test. With both ID and Draft, the draft's
// settings are used and unset secrets fall back to the ones stored for ID.
type TestRequest struct {
	ID       string
	Draft    *Connection
	Password *string
	Secrets  Secrets
	Timeout  time.Duration
}

// Stage is one step of a connection test. Values mirror queravue.v1.TestStage.
type Stage int

// Test stages.
const (
	StageSSH Stage = iota + 1
	StageTLS
	StageAuth
	StagePing
)

// Step is the outcome of one stage.
type Step struct {
	Stage   Stage
	OK      bool
	Elapsed time.Duration
	Err     *engine.Error
}

// TestResult is the outcome of a test. Err is nil on success and an
// *engine.Error otherwise. Steps stop at the first failure.
type TestResult struct {
	Server  engine.ServerInfo
	Connect time.Duration
	Latency time.Duration
	Steps   []Step
	Err     *engine.Error
}

// ClampTimeout applies the default and bounds to a requested test timeout.
func ClampTimeout(d time.Duration) time.Duration {
	if d <= 0 {
		return DefaultTestTimeout
	}
	return min(max(d, MinTestTimeout), MaxTestTimeout)
}

// credentials are the secrets one connect needs, read from the keychain or the request.
type credentials struct {
	db                           engine.Secret
	sshPassword, sshPassphrase   string
	jumpPassword, jumpPassphrase string
	tlsPassphrase                string
}

func (c credentials) redactable() []engine.Secret {
	var out []engine.Secret
	for _, v := range []string{c.sshPassword, c.sshPassphrase, c.jumpPassword, c.jumpPassphrase, c.tlsPassphrase} {
		if v != "" {
			out = append(out, engine.NewSecret(v))
		}
	}
	return append(out, c.db)
}

// loadCredentials reads what target needs. Values in sec win; otherwise the
// keychain entries of saved (if any) are used.
func (s *Service) loadCredentials(target Connection, saved *Connection, password *string, sec Secrets) (credentials, error) {
	var creds credentials
	switch {
	case password != nil:
		creds.db = engine.NewSecret(*password)
	case saved != nil && saved.SecretRef != "":
		v, err := s.read(saved.SecretRef)
		if err != nil {
			return creds, err
		}
		creds.db = engine.NewSecret(v)
	}
	dests := map[secretSlot]*string{
		slotSSHPassword: &creds.sshPassword, slotSSHPassphrase: &creds.sshPassphrase,
		slotJumpPassword: &creds.jumpPassword, slotJumpPassphrase: &creds.jumpPassphrase,
		slotTLSKeyPassphrase: &creds.tlsPassphrase,
	}
	for slot, dst := range dests {
		if target.flag(slot) == nil {
			continue
		}
		if v := sec.value(slot); v != nil {
			*dst = *v
			continue
		}
		if saved == nil || saved.flag(slot) == nil || !*saved.flag(slot) {
			continue
		}
		v, err := s.read(slotRef(saved.ID, slot))
		if err != nil {
			return creds, err
		}
		*dst = v
	}
	return creds, nil
}

func (s *Service) read(ref string) (string, error) {
	v, err := s.secrets.Get(ref)
	switch {
	case errors.Is(err, secrets.ErrNotFound):
		return "", nil
	case err != nil:
		s.log.Warn("read secret", "ref", ref, "err", err)
		return "", errors.New("could not read a secret from the keychain")
	}
	return v, nil
}

// establish opens the tunnel (if configured) and the engine connection. It
// returns the steps it completed or failed, and a tunnel the caller must close
// together with the connection.
func (s *Service) establish(ctx context.Context, eng engine.Engine, target Connection, creds credentials) (engine.Conn, *netpath.Tunnel, []Step, error) {
	var steps []Step
	cfg := connectionConfig(target, creds.tlsPassphrase, nil)
	var tunnel *netpath.Tunnel
	if target.SSH != nil {
		start := time.Now()
		t, err := netpath.OpenTunnel(ctx, target.SSH.netpathConfig(creds, false), s.hostKeys)
		if err != nil {
			steps = append(steps, failedStep(StageSSH, start, target.EngineID, err, creds))
			return nil, nil, steps, err
		}
		steps = append(steps, Step{Stage: StageSSH, OK: true, Elapsed: time.Since(start)})
		tunnel, cfg.Net.Dial = t, t.DialContext
	}
	start := time.Now()
	conn, err := eng.Connect(ctx, cfg, creds.db)
	if err != nil {
		if tunnel != nil {
			_ = tunnel.Close()
		}
		steps = append(steps, connectFailure(target, start, err, creds)...)
		return nil, nil, steps, err
	}
	elapsed := time.Since(start)
	if target.TLS != nil && target.TLS.Mode > netpath.TLSDisable {
		steps = append(steps, Step{Stage: StageTLS, OK: true, Elapsed: elapsed})
	}
	steps = append(steps, Step{Stage: StageAuth, OK: true, Elapsed: elapsed})
	return conn, tunnel, steps, nil
}

// connectFailure attributes a failed connect to a stage. The engine connects
// and authenticates in one call, so a TLS error is the TLS step, any other
// failure is the step it most likely happened in.
func connectFailure(target Connection, start time.Time, err error, creds credentials) []Step {
	tlsOn := target.TLS != nil && target.TLS.Mode > netpath.TLSDisable
	kind := engine.ClassifyCommon(err)
	var ee *engine.Error
	if errors.As(err, &ee) {
		kind = ee.Kind
	}
	var steps []Step
	failedStage := StageAuth
	switch {
	case kind == engine.KindTLS:
		failedStage = StageTLS
	case tlsOn && kind != engine.KindAuth:
		failedStage = StageTLS
	case tlsOn:
		steps = append(steps, Step{Stage: StageTLS, OK: true, Elapsed: time.Since(start)})
	}
	return append(steps, failedStep(failedStage, start, target.EngineID, err, creds))
}

func failedStep(stage Stage, start time.Time, engineID string, err error, creds credentials) Step {
	return Step{Stage: stage, Elapsed: time.Since(start), Err: asEngineError(engineID, err, creds.redactable()...)}
}

// Test connects, pings, reads server info and disconnects. Failures are
// returned in TestResult.Err; the error return is only for ErrNotFound and
// cancellation by the caller.
func (s *Service) Test(ctx context.Context, req TestRequest) (TestResult, error) {
	var saved *Connection
	if req.ID != "" {
		c, err := s.Get(ctx, req.ID)
		if err != nil {
			return TestResult{}, err
		}
		saved = &c
	}
	var target Connection
	switch {
	case req.Draft != nil:
		target = *req.Draft
		s.migrateLegacyTLS(&target)
	case saved != nil:
		target = *saved
	default:
		return TestResult{Err: engine.Errorf(engine.KindInvalidConfig, "", "test", "nothing to test")}, nil
	}
	eng, ok := s.registry.Get(target.EngineID)
	if !ok {
		return TestResult{Err: engine.Errorf(engine.KindInvalidConfig, target.EngineID, "test", "unknown engine %q", target.EngineID)}, nil
	}
	if err := validateNetwork(target, eng.Descriptor()); err != nil {
		return TestResult{Err: asEngineError(target.EngineID, err)}, nil
	}
	creds, err := s.loadCredentials(target, saved, req.Password, req.Secrets)
	if err != nil {
		return TestResult{Err: engine.Errorf(engine.KindUnknown, target.EngineID, "test", "%s", err.Error())}, nil
	}

	timeout := ClampTimeout(req.Timeout)
	tctx, cancel := context.WithTimeout(ctx, timeout)
	defer cancel()
	res, err := s.runTest(tctx, eng, target, creds)
	if err != nil {
		if ctx.Err() != nil {
			return TestResult{}, fmt.Errorf("connections: test: %w", ctx.Err())
		}
		e := asEngineError(target.EngineID, err, creds.redactable()...)
		if errors.Is(tctx.Err(), context.DeadlineExceeded) {
			e = &engine.Error{Kind: engine.KindTimeout, Engine: e.Engine, Op: e.Op,
				Msg: fmt.Sprintf("timed out after %s", timeout), Err: e}
		}
		res.Err = e
		if n := len(res.Steps); n > 0 && res.Steps[n-1].Err != nil {
			res.Steps[n-1].Err = e
		}
	}
	return res, nil
}

// Release frees what an opened connection holds besides the engine
// connection itself: its SSH tunnel.
type Release func()

// Open connects to a saved connection. A connection that needs an SSH tunnel
// cannot be opened this way, because nothing would close the tunnel: use
// OpenReleasing.
func (s *Service) Open(ctx context.Context, id string) (engine.Conn, engine.Descriptor, error) {
	conn, desc, release, err := s.OpenReleasing(ctx, id)
	if err != nil {
		return nil, engine.Descriptor{}, err
	}
	if release != nil {
		_ = conn.Close()
		release()
		return nil, engine.Descriptor{}, engine.Errorf(engine.KindInvalidConfig, desc.ID, "open", "this connection uses an SSH tunnel; open it through a session")
	}
	return conn, desc, nil
}

// OpenReleasing connects to a saved connection and returns the live Conn, its
// engine's descriptor, and a Release that closes the tunnel (nil without
// one). The caller owns the Conn and must close it, then call Release. ctx
// bounds only the connect; failures are *engine.Error (or ErrNotFound).
func (s *Service) OpenReleasing(ctx context.Context, id string) (engine.Conn, engine.Descriptor, func(), error) {
	conn, desc, release, _, err := s.OpenWithCompanion(ctx, id)
	return conn, desc, release, err
}

// OpenWithCompanion binds the extra connection’s configuration and route to the primary connection’s lifetime.
func (s *Service) OpenWithCompanion(ctx context.Context, id string) (engine.Conn, engine.Descriptor, func(), func(context.Context, string) (engine.Conn, error), error) {
	c, err := s.Get(ctx, id)
	if err != nil {
		return nil, engine.Descriptor{}, nil, nil, err
	}
	eng, ok := s.registry.Get(c.EngineID)
	if !ok {
		return nil, engine.Descriptor{}, nil, nil, engine.Errorf(engine.KindInvalidConfig, c.EngineID, "open", "unknown engine %q", c.EngineID)
	}
	creds, err := s.loadCredentials(c, &c, nil, Secrets{})
	if err != nil {
		return nil, engine.Descriptor{}, nil, nil, engine.Errorf(engine.KindUnknown, c.EngineID, "open", "%s", err.Error())
	}
	cctx, cancel := context.WithTimeout(ctx, DefaultTestTimeout)
	defer cancel()
	conn, tunnel, _, err := s.establish(cctx, eng, c, creds)
	if err != nil {
		if ctx.Err() != nil {
			return nil, engine.Descriptor{}, nil, nil, fmt.Errorf("connections: open: %w", ctx.Err())
		}
		e := asEngineError(c.EngineID, err, creds.redactable()...)
		if errors.Is(cctx.Err(), context.DeadlineExceeded) {
			e = &engine.Error{Kind: engine.KindTimeout, Engine: e.Engine, Op: e.Op,
				Msg: fmt.Sprintf("timed out after %s", DefaultTestTimeout), Err: e}
		}
		return nil, engine.Descriptor{}, nil, nil, e
	}
	var release func()
	if tunnel != nil {
		release = func() { _ = tunnel.Close() }
	}
	cfg := connectionConfig(c, creds.tlsPassphrase, tunnel)
	return conn, eng.Descriptor(), release, companionOpener(eng, cfg, creds.db), nil
}

// OpenConfig resolves a saved connection's engine configuration, secret, and
// optional SSH tunnel without opening a database connection. The caller must
// call release (when non-nil) to close the tunnel.
func (s *Service) OpenConfig(ctx context.Context, id string) (engine.Config, engine.Secret, func(), error) {
	c, err := s.Get(ctx, id)
	if err != nil {
		return engine.Config{}, engine.Secret{}, nil, err
	}
	return s.OpenConnectionConfig(ctx, c)
}

// OpenConnectionConfig is OpenConfig for a connection the caller already read,
// so decisions made on c (such as its production flag) apply to what is dialed.
func (s *Service) OpenConnectionConfig(ctx context.Context, c Connection) (engine.Config, engine.Secret, func(), error) {
	eng, ok := s.registry.Get(c.EngineID)
	if !ok {
		return engine.Config{}, engine.Secret{}, nil, engine.Errorf(engine.KindInvalidConfig, c.EngineID, "open config", "unknown engine %q", c.EngineID)
	}
	creds, err := s.loadCredentials(c, &c, nil, Secrets{})
	if err != nil {
		return engine.Config{}, engine.Secret{}, nil, engine.Errorf(engine.KindUnknown, c.EngineID, "open config", "%s", err.Error())
	}
	var tunnel *netpath.Tunnel
	if c.SSH != nil {
		cctx, cancel := context.WithTimeout(ctx, DefaultTestTimeout)
		defer cancel()
		t, err := netpath.OpenTunnel(cctx, c.SSH.netpathConfig(creds, false), s.hostKeys)
		if err != nil {
			if ctx.Err() != nil {
				return engine.Config{}, engine.Secret{}, nil, fmt.Errorf("connections: open config: %w", ctx.Err())
			}
			e := asEngineError(c.EngineID, err, creds.redactable()...)
			if errors.Is(cctx.Err(), context.DeadlineExceeded) {
				e = &engine.Error{Kind: engine.KindTimeout, Engine: e.Engine, Op: e.Op,
					Msg: fmt.Sprintf("timed out after %s", DefaultTestTimeout), Err: e}
			}
			return engine.Config{}, engine.Secret{}, nil, e
		}
		tunnel = t
	}
	var release func()
	if tunnel != nil {
		release = func() { _ = tunnel.Close() }
	}
	cfg := eng.Descriptor().WithDefaults(connectionConfig(c, creds.tlsPassphrase, tunnel))
	return cfg, creds.db, release, nil
}

func connectionConfig(c Connection, tlsPassphrase string, tunnel *netpath.Tunnel) engine.Config {
	cfg := engine.Config{EngineID: c.EngineID, Params: c.Params}
	cfg.Net.TLS = c.TLS.netpathSettings(tlsPassphrase)
	if tunnel != nil {
		cfg.Net.Dial = tunnel.DialContext
	}
	return cfg
}

func companionOpener(eng engine.Engine, cfg engine.Config, secret engine.Secret) func(context.Context, string) (engine.Conn, error) {
	return func(ctx context.Context, applicationName string) (engine.Conn, error) {
		cfg := cfg
		cfg.ApplicationName = applicationName
		ctx, cancel := context.WithTimeout(ctx, DefaultTestTimeout)
		defer cancel()
		return eng.Connect(ctx, cfg, secret)
	}
}

func (s *Service) runTest(ctx context.Context, eng engine.Engine, target Connection, creds credentials) (TestResult, error) {
	var res TestResult
	start := time.Now()
	conn, tunnel, steps, err := s.establish(ctx, eng, target, creds)
	res.Steps = steps
	if err != nil {
		return res, err
	}
	defer func() {
		_ = conn.Close()
		if tunnel != nil {
			_ = tunnel.Close()
		}
	}()
	res.Connect = time.Since(start)

	start = time.Now()
	if err := conn.Ping(ctx); err != nil {
		res.Steps = append(res.Steps, failedStep(StagePing, start, target.EngineID, err, creds))
		return res, err
	}
	res.Latency = time.Since(start)
	res.Steps = append(res.Steps, Step{Stage: StagePing, OK: true, Elapsed: res.Latency})

	info, err := conn.ServerInfo(ctx)
	if err != nil {
		return res, err
	}
	res.Server = info
	return res, nil
}

// asEngineError guarantees a typed, redacted error.
func asEngineError(engineID string, err error, secret ...engine.Secret) *engine.Error {
	var e *engine.Error
	if errors.As(err, &e) {
		cp := *e
		cp.Msg = engine.Redact(cp.Msg, secret...)
		return &cp
	}
	return &engine.Error{
		Kind: engine.ClassifyCommon(err), Engine: engineID, Op: "test",
		Msg: engine.Redact(err.Error(), secret...), Err: err,
	}
}
