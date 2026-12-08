package api

import (
	"container/list"
	"context"
	"io"
	"log/slog"
	"sync"

	"github.com/google/uuid"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/doubledare704/queravue/core/internal/connections"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/history"
	"github.com/doubledare704/queravue/core/internal/schema"
	"github.com/doubledare704/queravue/core/internal/session"
)

// CapabilityCompareSchema is reported by Hello when CompareService can diff and migrate schemas.
const CapabilityCompareSchema = "compare_schema"

const maxOpenDiffs = 32

// CompareService implements queravuev1.CompareServiceServer. Schema methods are in compare_schema.go;
// data methods attach to the same struct in their own file.
type CompareService struct {
	queravuev1.UnimplementedCompareServiceServer

	sessions    *session.Manager
	connections *connections.Service
	history     *history.Store
	cache       *schema.Cache
	log         *slog.Logger
	diffs       *diffRegistry
	stateDir    string
}

// NewCompareService returns a CompareService handler.
func NewCompareService(s *session.Manager, c *connections.Service, h *history.Store, cache *schema.Cache, log *slog.Logger) *CompareService {
	if log == nil {
		log = slog.Default()
	}
	return &CompareService{sessions: s, connections: c, history: h, cache: cache, log: log, diffs: newDiffRegistry(maxOpenDiffs)}
}

// SetStateDir sets where data diffs keep their on-disk index.
func (s *CompareService) SetStateDir(dir string) { s.stateDir = dir }

// CloseDiff implements the RPC for every kind of diff.
func (s *CompareService) CloseDiff(_ context.Context, req *queravuev1.CloseDiffRequest) (*queravuev1.CloseDiffResponse, error) {
	s.diffs.close(req.GetDiffId())
	return &queravuev1.CloseDiffResponse{}, nil
}

func compareError(kind queravuev1.CompareErrorKind, msg, hint string) *queravuev1.CompareError {
	return &queravuev1.CompareError{Kind: kind, Message: msg, Hint: hint}
}

type diffRegistry struct {
	mu    sync.Mutex
	max   int
	order *list.List
	byID  map[string]*list.Element
}

type registeredDiff struct {
	id     string
	handle io.Closer
}

func newDiffRegistry(limit int) *diffRegistry {
	return &diffRegistry{max: limit, order: list.New(), byID: map[string]*list.Element{}}
}

// register stores handle and returns its id; the oldest diff is closed beyond the cap.
func (r *diffRegistry) register(handle io.Closer) string {
	id := uuid.NewString()
	var evicted []io.Closer
	r.mu.Lock()
	r.byID[id] = r.order.PushBack(&registeredDiff{id: id, handle: handle})
	for r.order.Len() > r.max {
		oldest := r.order.Front()
		d := r.order.Remove(oldest).(*registeredDiff)
		delete(r.byID, d.id)
		evicted = append(evicted, d.handle)
	}
	r.mu.Unlock()
	for _, h := range evicted {
		_ = h.Close()
	}
	return id
}

func (r *diffRegistry) get(id string) (io.Closer, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	el, ok := r.byID[id]
	if !ok {
		return nil, status.Error(codes.NotFound, "diff not found")
	}
	return el.Value.(*registeredDiff).handle, nil
}

// Shutdown closes every open diff so their files and sessions go with the process.
func (s *CompareService) Shutdown() {
	s.diffs.mu.Lock()
	ids := make([]string, 0, len(s.diffs.byID))
	for id := range s.diffs.byID {
		ids = append(ids, id)
	}
	s.diffs.mu.Unlock()
	for _, id := range ids {
		s.diffs.close(id)
	}
}

func (r *diffRegistry) close(id string) {
	r.mu.Lock()
	el, ok := r.byID[id]
	var handle io.Closer
	if ok {
		handle = r.order.Remove(el).(*registeredDiff).handle
		delete(r.byID, id)
	}
	r.mu.Unlock()
	if handle != nil {
		_ = handle.Close()
	}
}
