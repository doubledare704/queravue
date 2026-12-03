package api

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/google/uuid"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
	"google.golang.org/protobuf/proto"
	"google.golang.org/protobuf/types/known/timestamppb"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/tasks"
	"github.com/doubledare704/queravue/core/internal/tasks/schedule"
)

// CapabilityTasks is reported by Hello only when TaskService is backed by a scheduler.
const CapabilityTasks = "tasks"

const (
	defaultPreviewCount = 5
	maxPreviewCount     = 50
	defaultRunPage      = 50
	maxRunPage          = 500
)

// TaskService implements queravuev1.TaskServiceServer on the scheduler's
// stores. Channels and output roots come from the embedded taskChannels.
type TaskService struct {
	taskChannels

	mgr       *tasks.Manager
	agentMode bool
}

// NewTaskService returns the TaskService. A nil manager makes every RPC fail
// with FAILED_PRECONDITION, as for a core without the capability.
func NewTaskService(mgr *tasks.Manager, agentMode bool) *TaskService {
	return &TaskService{mgr: mgr, agentMode: agentMode}
}

func (s *TaskService) ready() error {
	if s.mgr == nil {
		return status.Error(codes.FailedPrecondition, "this core cannot schedule tasks")
	}
	return nil
}

// GetTaskCapabilities lists what this core can schedule.
func (s *TaskService) GetTaskCapabilities(context.Context, *queravuev1.GetTaskCapabilitiesRequest) (*queravuev1.GetTaskCapabilitiesResponse, error) {
	if err := s.ready(); err != nil {
		return nil, err
	}
	resp := &queravuev1.GetTaskCapabilitiesResponse{
		SuggestedTimeZone: suggestTimeZone(),
		AgentMode:         s.agentMode,
		Limits: &queravuev1.TaskLimits{
			MaxTriggers: tasks.MaxTriggers, MinIntervalSeconds: uint32(schedule.MinInterval.Seconds()),
			MaxConcurrentRuns:  tasks.DefaultConcurrency,
			RetainedRunsPerJob: uint32(tasks.DefaultRetention.PerJob), //nolint:gosec // small constant
			RetainedDays:       uint32(tasks.DefaultRetention.MaxAge / (24 * time.Hour)),
			MaxLogBytes:        tasks.MaxLogBytes,
		},
	}
	for _, kind := range s.mgr.Registry.Kinds() {
		resp.JobKinds = append(resp.JobKinds, tasks.ProtoKind(kind))
	}
	if s.notifications != nil {
		resp.ChannelKinds = []queravuev1.ChannelKind{
			queravuev1.ChannelKind_CHANNEL_KIND_DESKTOP, queravuev1.ChannelKind_CHANNEL_KIND_WEBHOOK, queravuev1.ChannelKind_CHANNEL_KIND_SLACK,
		}
	}
	return resp, nil
}

func suggestTimeZone() string {
	if name := os.Getenv("TZ"); name != "" {
		if _, err := schedule.LoadZone(name); err == nil {
			return name
		}
	}
	if name := time.Local.String(); name != "Local" && name != "" {
		return name
	}
	target, err := filepath.EvalSymlinks("/etc/localtime")
	if err != nil {
		return ""
	}
	if _, zone, found := strings.Cut(target, "zoneinfo/"); found {
		if _, err := schedule.LoadZone(zone); err == nil {
			return zone
		}
	}
	return ""
}

// ListJobs returns every job, damaged ones included with their definition error.
func (s *TaskService) ListJobs(context.Context, *queravuev1.ListJobsRequest) (*queravuev1.ListJobsResponse, error) {
	if err := s.ready(); err != nil {
		return nil, err
	}
	return &queravuev1.ListJobsResponse{Jobs: s.mgr.Jobs.List()}, nil
}

// GetJob returns one job.
func (s *TaskService) GetJob(_ context.Context, req *queravuev1.GetJobRequest) (*queravuev1.GetJobResponse, error) {
	if err := s.ready(); err != nil {
		return nil, err
	}
	job, ok := s.mgr.Jobs.Get(req.GetJobId())
	if !ok {
		return nil, status.Error(codes.NotFound, "job not found")
	}
	return &queravuev1.GetJobResponse{Job: job}, nil
}

func withTriggerIDs(job *queravuev1.Job) *queravuev1.Job {
	out := proto.Clone(job).(*queravuev1.Job)
	for _, t := range out.GetTriggers() {
		if t.GetId() == "" {
			t.Id = uuid.NewString()
		}
	}
	return out
}

// CreateJob validates and stores a new job.
func (s *TaskService) CreateJob(ctx context.Context, req *queravuev1.CreateJobRequest) (*queravuev1.CreateJobResponse, error) {
	if err := s.ready(); err != nil {
		return nil, err
	}
	job := withTriggerIDs(req.GetJob())
	job.Pin = nil
	if errs := tasks.ValidateDefinition(ctx, job, s.mgr.Registry); len(errs) > 0 {
		return &queravuev1.CreateJobResponse{Error: errs[0]}, nil
	}
	if terr := tasks.GateJob(ctx, s.mgr.Registry, job, req.GetConfirmed(), s.mgr.Clock.Now()); terr != nil {
		return &queravuev1.CreateJobResponse{Error: terr}, nil
	}
	created, err := s.mgr.Jobs.Create(job, uuid.NewString())
	if err != nil {
		return nil, status.Error(codes.Internal, "could not store the job")
	}
	s.mgr.Scheduler.Kick()
	return &queravuev1.CreateJobResponse{Job: created}, nil
}

// UpdateJob replaces a job when expected_version still matches.
func (s *TaskService) UpdateJob(ctx context.Context, req *queravuev1.UpdateJobRequest) (*queravuev1.UpdateJobResponse, error) {
	if err := s.ready(); err != nil {
		return nil, err
	}
	job := withTriggerIDs(req.GetJob())
	if _, ok := s.mgr.Jobs.Get(job.GetId()); !ok {
		return nil, status.Error(codes.NotFound, "job not found")
	}
	if errs := tasks.ValidateDefinition(ctx, job, s.mgr.Registry); len(errs) > 0 {
		return &queravuev1.UpdateJobResponse{Error: errs[0]}, nil
	}
	pinned := proto.Clone(job).(*queravuev1.Job)
	if terr := tasks.GateJob(ctx, s.mgr.Registry, pinned, req.GetConfirmed(), s.mgr.Clock.Now()); terr != nil {
		return &queravuev1.UpdateJobResponse{Error: terr}, nil
	}
	updated, err := s.mgr.Jobs.Update(job, req.GetExpectedVersion())
	if err == nil && !proto.Equal(updated.GetPin(), pinned.GetPin()) {
		updated, err = s.setPin(updated.GetId(), pinned.GetPin())
	}
	switch {
	case errors.Is(err, tasks.ErrConflict):
		return &queravuev1.UpdateJobResponse{Error: tasks.NewTaskError(queravuev1.TaskErrorKind_TASK_ERROR_KIND_CONFLICT,
			"the job was changed elsewhere", "Reload the job and apply your edit again.")}, nil
	case errors.Is(err, tasks.ErrJobNotFound):
		return nil, status.Error(codes.NotFound, "job not found")
	case err != nil:
		return nil, status.Error(codes.Internal, "could not store the job")
	}
	s.mgr.Scheduler.Kick()
	return &queravuev1.UpdateJobResponse{Job: updated}, nil
}

func (s *TaskService) setPin(id string, pin *queravuev1.ConfirmationPin) (*queravuev1.Job, error) {
	return s.mgr.Jobs.Mutate(id, func(j *queravuev1.Job) error {
		j.Pin = pin
		return nil
	})
}

// DeleteJob removes a job and cancels its active runs; its history stays.
func (s *TaskService) DeleteJob(ctx context.Context, req *queravuev1.DeleteJobRequest) (*queravuev1.DeleteJobResponse, error) {
	if err := s.ready(); err != nil {
		return nil, err
	}
	if err := s.mgr.DeleteJob(ctx, req.GetJobId()); errors.Is(err, tasks.ErrJobNotFound) {
		return nil, status.Error(codes.NotFound, "job not found")
	} else if err != nil {
		return nil, status.Error(codes.Internal, "could not delete the job")
	}
	return &queravuev1.DeleteJobResponse{}, nil
}

// SetJobEnabled turns a job on or off.
func (s *TaskService) SetJobEnabled(ctx context.Context, req *queravuev1.SetJobEnabledRequest) (*queravuev1.SetJobEnabledResponse, error) {
	if err := s.ready(); err != nil {
		return nil, err
	}
	var pin *queravuev1.ConfirmationPin
	if current, ok := s.mgr.Jobs.Get(req.GetJobId()); ok && req.GetEnabled() && current.GetDefinitionError() == nil {
		gated := proto.Clone(current).(*queravuev1.Job)
		if terr := tasks.GateJob(ctx, s.mgr.Registry, gated, req.GetConfirmed(), s.mgr.Clock.Now()); terr != nil {
			return &queravuev1.SetJobEnabledResponse{Error: terr}, nil
		}
		pin = gated.GetPin()
	}
	job, err := s.mgr.Jobs.Mutate(req.GetJobId(), func(j *queravuev1.Job) error {
		if req.GetEnabled() && j.GetDefinitionError() != nil {
			return tasks.ErrJobInvalid
		}
		j.Enabled = req.GetEnabled()
		if req.GetEnabled() {
			j.Pin = pin
		}
		return nil
	})
	switch {
	case errors.Is(err, tasks.ErrJobNotFound):
		return nil, status.Error(codes.NotFound, "job not found")
	case errors.Is(err, tasks.ErrJobInvalid):
		return &queravuev1.SetJobEnabledResponse{Error: tasks.NewTaskError(queravuev1.TaskErrorKind_TASK_ERROR_KIND_INVALID,
			"the job definition is damaged and cannot be enabled", "Edit and save the job, or delete it.")}, nil
	case err != nil:
		return nil, status.Error(codes.Internal, "could not store the job")
	}
	s.mgr.Scheduler.Kick()
	return &queravuev1.SetJobEnabledResponse{Job: job}, nil
}

// ValidateJob checks a job without running it; the kind's runner adds its own checks.
func (s *TaskService) ValidateJob(ctx context.Context, req *queravuev1.ValidateJobRequest) (*queravuev1.ValidateJobResponse, error) {
	if err := s.ready(); err != nil {
		return nil, err
	}
	job := withTriggerIDs(req.GetJob())
	resp := &queravuev1.ValidateJobResponse{Errors: tasks.ValidateDefinition(ctx, job, s.mgr.Registry)}
	if len(resp.Errors) == 0 {
		if a, ok, err := tasks.AssessJob(ctx, s.mgr.Registry, job); err == nil && ok {
			resp.Effects, resp.NeedsConfirmation = a.Effects, a.NeedsConfirmation
		}
	}
	return resp, nil
}

// PreviewSchedule lists the next fires of the given triggers with their UTC offsets.
func (s *TaskService) PreviewSchedule(_ context.Context, req *queravuev1.PreviewScheduleRequest) (*queravuev1.PreviewScheduleResponse, error) {
	if err := s.ready(); err != nil {
		return nil, err
	}
	count := int(req.GetCount())
	if count <= 0 {
		count = defaultPreviewCount
	}
	count = min(count, maxPreviewCount)
	from := s.mgr.Clock.Now()
	if req.GetFrom() != nil {
		from = req.GetFrom().AsTime()
	}
	triggers := make([]*queravuev1.Trigger, len(req.GetTriggers()))
	for i, t := range req.GetTriggers() {
		triggers[i] = withTriggerIDs(&queravuev1.Job{Triggers: []*queravuev1.Trigger{t}}).GetTriggers()[0]
	}
	built, err := tasks.BuildTriggers(triggers)
	if err != nil {
		resp := &queravuev1.PreviewScheduleResponse{Error: tasks.NewTaskError(queravuev1.TaskErrorKind_TASK_ERROR_KIND_INVALID, err.Error(), "")}
		var parse *schedule.ParseError
		if errors.As(err, &parse) {
			resp.ErrorPosition = uint32(parse.Position) //nolint:gosec // field positions are 1 to 5
		}
		return resp, nil
	}
	var fires []*queravuev1.ScheduleFire
	for _, t := range built {
		if !t.Def.GetEnabled() {
			continue
		}
		for _, f := range schedule.Preview(t.Schedule, from, count) {
			fires = append(fires, &queravuev1.ScheduleFire{
				TriggerId: t.Def.GetId(), At: timestamppb.New(f.At), UtcOffsetSeconds: int32(f.OffsetSeconds), //nolint:gosec // offsets fit 32 bits
				LocalText: f.At.Format("Mon 2006-01-02 15:04 MST"),
			})
		}
	}
	sort.SliceStable(fires, func(i, j int) bool { return fires[i].GetAt().AsTime().Before(fires[j].GetAt().AsTime()) })
	if len(fires) > count {
		fires = fires[:count]
	}
	return &queravuev1.PreviewScheduleResponse{Fires: fires}, nil
}

// RunJobNow queues a manual run.
func (s *TaskService) RunJobNow(ctx context.Context, req *queravuev1.RunJobNowRequest) (*queravuev1.RunJobNowResponse, error) {
	if err := s.ready(); err != nil {
		return nil, err
	}
	if current, ok := s.mgr.Jobs.Get(req.GetJobId()); ok && current.GetDefinitionError() == nil {
		gated := proto.Clone(current).(*queravuev1.Job)
		if terr := tasks.GateJob(ctx, s.mgr.Registry, gated, req.GetConfirmed(), s.mgr.Clock.Now()); terr != nil {
			return &queravuev1.RunJobNowResponse{Error: terr}, nil
		}
		if gated.GetPin() != nil {
			if _, err := s.setPin(current.GetId(), gated.GetPin()); err != nil {
				return nil, status.Error(codes.Internal, "could not store the confirmation")
			}
		}
	}
	runID, err := s.mgr.Scheduler.RunNow(ctx, req.GetJobId())
	switch {
	case errors.Is(err, tasks.ErrJobNotFound):
		return nil, status.Error(codes.NotFound, "job not found")
	case errors.Is(err, tasks.ErrJobBusy):
		return &queravuev1.RunJobNowResponse{Error: tasks.NewTaskError(queravuev1.TaskErrorKind_TASK_ERROR_KIND_INVALID,
			"the job already has an active run", "Wait for it or cancel it first.")}, nil
	case errors.Is(err, tasks.ErrJobInvalid):
		return &queravuev1.RunJobNowResponse{Error: tasks.NewTaskError(queravuev1.TaskErrorKind_TASK_ERROR_KIND_INVALID,
			"the job definition is damaged", "Edit and save the job, or delete it.")}, nil
	case err != nil:
		return nil, status.Error(codes.Internal, "could not queue the run")
	}
	return &queravuev1.RunJobNowResponse{RunId: runID}, nil
}

// CancelRun cancels a running or waiting run.
func (s *TaskService) CancelRun(ctx context.Context, req *queravuev1.CancelRunRequest) (*queravuev1.CancelRunResponse, error) {
	if err := s.ready(); err != nil {
		return nil, err
	}
	if err := s.mgr.Scheduler.CancelRun(ctx, req.GetRunId()); errors.Is(err, tasks.ErrRunNotFound) {
		return nil, status.Error(codes.NotFound, "run not found")
	} else if err != nil {
		return nil, status.Error(codes.Internal, "could not cancel the run")
	}
	return &queravuev1.CancelRunResponse{}, nil
}

// ListRuns pages through runs, newest first.
func (s *TaskService) ListRuns(ctx context.Context, req *queravuev1.ListRunsRequest) (*queravuev1.ListRunsResponse, error) {
	if err := s.ready(); err != nil {
		return nil, err
	}
	filter := tasks.RunFilter{JobID: req.GetJobId(), Limit: int(req.GetPageSize())}
	if filter.Limit <= 0 {
		filter.Limit = defaultRunPage
	}
	filter.Limit = min(filter.Limit, maxRunPage)
	if token := req.GetPageToken(); token != "" {
		seq, err := strconv.ParseInt(token, 10, 64)
		if err != nil || seq <= 0 {
			return nil, status.Error(codes.InvalidArgument, "invalid page token")
		}
		filter.BeforeSeq = seq
	}
	for _, st := range req.GetStatuses() {
		if runStatus := tasks.StatusOf(st); runStatus != "" {
			filter.Statuses = append(filter.Statuses, runStatus)
		}
	}
	runs, next, err := s.mgr.Runs.ListRuns(ctx, filter)
	if err != nil {
		return nil, status.Error(codes.Internal, "could not read runs")
	}
	resp := &queravuev1.ListRunsResponse{}
	for _, r := range runs {
		resp.Runs = append(resp.Runs, tasks.RunProto(r))
	}
	if next > 0 {
		resp.NextPageToken = strconv.FormatInt(next, 10)
	}
	return resp, nil
}

// GetRun returns one run.
func (s *TaskService) GetRun(ctx context.Context, req *queravuev1.GetRunRequest) (*queravuev1.GetRunResponse, error) {
	if err := s.ready(); err != nil {
		return nil, err
	}
	run, ok, err := s.mgr.Runs.GetRun(ctx, req.GetRunId())
	if err != nil {
		return nil, status.Error(codes.Internal, "could not read the run")
	}
	if !ok {
		return nil, status.Error(codes.NotFound, "run not found")
	}
	out := tasks.RunProto(run)
	if s.notifications != nil {
		deliveries, err := s.notifications.Deliveries(ctx, run.ID)
		if err != nil {
			return nil, status.Error(codes.Internal, "could not read the run's notifications")
		}
		out.Deliveries = deliveries
	}
	return &queravuev1.GetRunResponse{Run: out}, nil
}

// StreamRunLogs replays stored lines from from_seq, then follows a live run.
func (s *TaskService) StreamRunLogs(req *queravuev1.StreamRunLogsRequest, stream queravuev1.TaskService_StreamRunLogsServer) error {
	if err := s.ready(); err != nil {
		return err
	}
	ctx := stream.Context()
	if _, ok, err := s.mgr.Runs.GetRun(ctx, req.GetRunId()); err != nil {
		return status.Error(codes.Internal, "could not read the run")
	} else if !ok {
		return status.Error(codes.NotFound, "run not found")
	}
	return s.mgr.Logs.Stream(ctx, req.GetRunId(), req.GetFromSeq(), func(item tasks.LogItem) error {
		if item.Gap > 0 {
			return stream.Send(&queravuev1.StreamRunLogsResponse{Event: &queravuev1.StreamRunLogsResponse_Gap{Gap: &queravuev1.LogGap{Omitted: item.Gap}}})
		}
		return stream.Send(&queravuev1.StreamRunLogsResponse{Event: &queravuev1.StreamRunLogsResponse_Entry{Entry: &queravuev1.LogEntry{
			Seq: item.Line.Seq, Time: timestamppb.New(item.Line.Time), Level: logLevelProto(item.Line.Level), Message: item.Line.Message,
		}}})
	})
}

func logLevelProto(l tasks.Level) queravuev1.LogLevel {
	switch l {
	case tasks.LevelWarn:
		return queravuev1.LogLevel_LOG_LEVEL_WARN
	case tasks.LevelError:
		return queravuev1.LogLevel_LOG_LEVEL_ERROR
	}
	return queravuev1.LogLevel_LOG_LEVEL_INFO
}

// WatchTasks sends a snapshot of jobs and active runs, then their changes.
func (s *TaskService) WatchTasks(_ *queravuev1.WatchTasksRequest, stream queravuev1.TaskService_WatchTasksServer) error {
	if err := s.ready(); err != nil {
		return err
	}
	ctx := stream.Context()
	sub := s.mgr.Events.Subscribe()
	defer sub.Close()
	sendSnapshot := func() error {
		active, err := s.mgr.Runs.ActiveRuns(ctx)
		if err != nil {
			return status.Error(codes.Internal, "could not read runs")
		}
		snapshot := &queravuev1.TaskSnapshot{Jobs: s.mgr.Jobs.List()}
		for _, r := range active {
			snapshot.ActiveRuns = append(snapshot.ActiveRuns, tasks.RunProto(r))
		}
		return stream.Send(&queravuev1.WatchTasksResponse{Event: &queravuev1.WatchTasksResponse_Snapshot{Snapshot: snapshot}})
	}
	if err := sendSnapshot(); err != nil {
		return err
	}
	for {
		change, missed, ok := sub.Next(ctx)
		if !ok {
			return nil
		}
		if missed > 0 {
			if err := sendSnapshot(); err != nil {
				return err
			}
			continue
		}
		if err := stream.Send(&queravuev1.WatchTasksResponse{Event: &queravuev1.WatchTasksResponse_Change{Change: taskEvent(change)}}); err != nil {
			return err //nolint:wrapcheck // a failed Send already carries the stream status
		}
	}
}

func taskEvent(c tasks.Change) *queravuev1.TaskEvent {
	switch {
	case c.JobChanged != nil:
		return &queravuev1.TaskEvent{Change: &queravuev1.TaskEvent_JobChanged{JobChanged: c.JobChanged}}
	case c.RunChanged != nil:
		return &queravuev1.TaskEvent{Change: &queravuev1.TaskEvent_RunChanged{RunChanged: c.RunChanged}}
	}
	return &queravuev1.TaskEvent{Change: &queravuev1.TaskEvent_JobRemoved{JobRemoved: c.JobRemoved}}
}

// PruneRuns deletes finished runs of one job, or of every job.
func (s *TaskService) PruneRuns(ctx context.Context, req *queravuev1.PruneRunsRequest) (*queravuev1.PruneRunsResponse, error) {
	if err := s.ready(); err != nil {
		return nil, err
	}
	deleted, err := s.mgr.Runs.DeleteFinishedRuns(ctx, req.GetJobId())
	if err != nil {
		return nil, status.Error(codes.Internal, "could not prune runs")
	}
	return &queravuev1.PruneRunsResponse{Deleted: uint32(deleted)}, nil //nolint:gosec // bounded by the retention caps
}
