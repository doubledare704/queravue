package api

import (
	"context"
	"log/slog"
	"os"
	"sync"
	"time"

	"google.golang.org/protobuf/types/known/timestamppb"

	"github.com/doubledare704/queravue/core/internal/agent"
	"github.com/doubledare704/queravue/core/internal/crashreport"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/version"
)

// CapabilityAgent is reported by Hello only when the real AgentService is registered.
const CapabilityAgent = "agent"

// LiveAgentConfig wires LiveAgentService to the running core.
type LiveAgentConfig struct {
	RunMode    queravuev1.RunMode
	StartedAt  time.Time
	InstanceID string
	// ActiveRuns reports queued and running job runs; nil means none.
	ActiveRuns func() uint32
	// NextFire reports the next scheduled fire; nil means no scheduler.
	NextFire func() (time.Time, bool)
	// Stop makes the process exit.
	Stop func()
	// DrainPoll is how often a draining stop checks ActiveRuns.
	DrainPoll time.Duration
}

// LiveAgentService implements AgentService for a running core.
type LiveAgentService struct {
	queravuev1.UnimplementedAgentServiceServer
	cfg      LiveAgentConfig
	stopOnce sync.Once
}

// NewLiveAgentService returns the AgentService backed by cfg.
func NewLiveAgentService(cfg LiveAgentConfig) *LiveAgentService {
	if cfg.ActiveRuns == nil {
		cfg.ActiveRuns = func() uint32 { return 0 }
	}
	if cfg.DrainPoll <= 0 {
		cfg.DrainPoll = 100 * time.Millisecond
	}
	return &LiveAgentService{cfg: cfg}
}

// SetInstanceID sets the id GetAgentStatus reports, the one Hello reports.
func (s *LiveAgentService) SetInstanceID(id string) { s.cfg.InstanceID = id }

// GetAgentStatus describes this core process.
func (s *LiveAgentService) GetAgentStatus(context.Context, *queravuev1.GetAgentStatusRequest) (*queravuev1.GetAgentStatusResponse, error) {
	pid := uint32(os.Getpid()) //nolint:gosec // pids are positive and fit 32 bits
	resp := &queravuev1.GetAgentStatusResponse{
		RunMode:         s.cfg.RunMode,
		Pid:             pid,
		StartedAt:       timestamppb.New(s.cfg.StartedAt),
		CoreVersion:     version.Version,
		ProtocolVersion: version.ProtocolVersion,
		InstanceId:      s.cfg.InstanceID,
		ActiveRuns:      s.cfg.ActiveRuns(),
	}
	if s.cfg.NextFire != nil {
		resp.SchedulerRunning = true
		if next, ok := s.cfg.NextFire(); ok {
			resp.NextFireAt = timestamppb.New(next)
		}
	}
	return resp, nil
}

// StopAgent answers, then stops the core, after active runs finish when drain is set.
func (s *LiveAgentService) StopAgent(_ context.Context, req *queravuev1.StopAgentRequest) (*queravuev1.StopAgentResponse, error) {
	active := s.cfg.ActiveRuns()
	wait := agent.DrainTimeout
	if req.GetWaitSeconds() > 0 {
		wait = time.Duration(req.GetWaitSeconds()) * time.Second
	}
	s.stopOnce.Do(func() {
		go s.stopAfter(req.GetDrain(), wait)
	})
	return &queravuev1.StopAgentResponse{ActiveRuns: active}, nil
}

func (s *LiveAgentService) stopAfter(drain bool, wait time.Duration) {
	defer func() {
		if r := recover(); r != nil {
			crashreport.Record("stop agent", r)
			slog.Error("stop agent panic", "panic", r)
		}
	}()
	if drain {
		deadline := time.Now().Add(wait)
		for s.cfg.ActiveRuns() > 0 && time.Now().Before(deadline) {
			time.Sleep(s.cfg.DrainPoll)
		}
	}
	if s.cfg.Stop != nil {
		s.cfg.Stop()
	}
}
