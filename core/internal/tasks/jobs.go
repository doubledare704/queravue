package tasks

import (
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"sort"
	"strings"
	"sync"
	"time"

	"google.golang.org/protobuf/encoding/protojson"
	"google.golang.org/protobuf/proto"
	"google.golang.org/protobuf/types/known/timestamppb"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// JobsFormatVersion is the version of the jobs/<id>.json envelope.
const JobsFormatVersion = 1

// Job store errors.
var (
	ErrJobNotFound = errors.New("tasks: job not found")
	ErrConflict    = errors.New("tasks: the job changed since it was read")
)

var jobIDPattern = regexp.MustCompile(`^[A-Za-z0-9_-]{1,64}$`)

type jobFile struct {
	FormatVersion int             `json:"format_version"`
	Job           json.RawMessage `json:"job"`
}

type jobEntry struct {
	job     *queravuev1.Job
	modTime time.Time
	size    int64
}

// Jobs stores job definitions as one human-readable JSON file each. A file
// that cannot be read becomes a disabled job carrying a definition error, so
// one bad file never affects the others.
type Jobs struct {
	dir    string
	clock  Clock
	log    *slog.Logger
	events *Events

	mu      sync.Mutex
	entries map[string]*jobEntry
}

// OpenJobs loads the definitions in dir, creating it when missing.
func OpenJobs(dir string, clock Clock, events *Events, log *slog.Logger) (*Jobs, error) {
	if log == nil {
		log = slog.Default()
	}
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return nil, fmt.Errorf("tasks: create jobs dir: %w", err)
	}
	j := &Jobs{dir: dir, clock: clock, log: log, events: events, entries: map[string]*jobEntry{}}
	if err := j.Refresh(); err != nil {
		return nil, err
	}
	return j, nil
}

func (j *Jobs) path(id string) string { return filepath.Join(j.dir, id+".json") }

// Refresh re-reads files that were added, changed or removed since the last
// call, so a definition edited by hand is picked up.
func (j *Jobs) Refresh() error {
	files, err := os.ReadDir(j.dir)
	if err != nil {
		return fmt.Errorf("tasks: read jobs dir: %w", err)
	}
	j.mu.Lock()
	defer j.mu.Unlock()
	seen := map[string]bool{}
	for _, f := range files {
		name := f.Name()
		if f.IsDir() || !strings.HasSuffix(name, ".json") {
			continue
		}
		id := strings.TrimSuffix(name, ".json")
		seen[id] = true
		info, err := f.Info()
		if err != nil {
			continue
		}
		if old, ok := j.entries[id]; ok && old.modTime.Equal(info.ModTime()) && old.size == info.Size() {
			continue
		}
		job := j.readFile(id)
		j.entries[id] = &jobEntry{job: job, modTime: info.ModTime(), size: info.Size()}
		j.events.publish(Change{JobChanged: proto.Clone(job).(*queravuev1.Job)})
	}
	for id := range j.entries {
		if !seen[id] {
			delete(j.entries, id)
			j.events.publish(Change{JobRemoved: id})
		}
	}
	return nil
}

func (j *Jobs) readFile(id string) *queravuev1.Job {
	data, err := os.ReadFile(j.path(id))
	if err != nil {
		return damagedJob(id, "the job file cannot be read")
	}
	var envelope jobFile
	if err := json.Unmarshal(data, &envelope); err != nil {
		return damagedJob(id, "the job file is not valid JSON")
	}
	if envelope.FormatVersion > JobsFormatVersion {
		job := damagedJob(id, "the job file was written by a newer Queravue")
		job.DefinitionError.Kind = queravuev1.TaskErrorKind_TASK_ERROR_KIND_UNSUPPORTED
		return job
	}
	job := &queravuev1.Job{}
	if err := protojson.Unmarshal(envelope.Job, job); err != nil {
		return damagedJob(id, "the job definition does not match the job format")
	}
	if job.GetId() != id {
		return damagedJob(id, "the job id does not match the file name")
	}
	return job
}

func damagedJob(id, message string) *queravuev1.Job {
	return &queravuev1.Job{
		Id: id, Name: id,
		DefinitionError: NewTaskError(queravuev1.TaskErrorKind_TASK_ERROR_KIND_INVALID, message,
			"Fix or delete jobs/"+id+".json"),
	}
}

// List returns every job, ordered by name.
func (j *Jobs) List() []*queravuev1.Job {
	j.mu.Lock()
	defer j.mu.Unlock()
	jobs := make([]*queravuev1.Job, 0, len(j.entries))
	for _, e := range j.entries {
		jobs = append(jobs, proto.Clone(e.job).(*queravuev1.Job))
	}
	sort.Slice(jobs, func(a, b int) bool {
		if jobs[a].GetName() != jobs[b].GetName() {
			return jobs[a].GetName() < jobs[b].GetName()
		}
		return jobs[a].GetId() < jobs[b].GetId()
	})
	return jobs
}

// Get returns one job.
func (j *Jobs) Get(id string) (*queravuev1.Job, bool) {
	j.mu.Lock()
	defer j.mu.Unlock()
	e, ok := j.entries[id]
	if !ok {
		return nil, false
	}
	return proto.Clone(e.job).(*queravuev1.Job), true
}

// Create stores a new job: version 1, fresh timestamps, id when missing.
func (j *Jobs) Create(job *queravuev1.Job, id string) (*queravuev1.Job, error) {
	if !jobIDPattern.MatchString(id) {
		return nil, fmt.Errorf("tasks: invalid job id")
	}
	j.mu.Lock()
	defer j.mu.Unlock()
	if _, exists := j.entries[id]; exists {
		return nil, fmt.Errorf("tasks: job %s already exists", id)
	}
	stored := proto.Clone(job).(*queravuev1.Job)
	now := timestamppb.New(j.clock.Now())
	stored.Id, stored.Version, stored.CreatedAt, stored.UpdatedAt = id, 1, now, now
	stored.DefinitionError = nil
	return j.store(stored)
}

// Update replaces a job when expectedVersion matches. Version 0 skips the check.
func (j *Jobs) Update(job *queravuev1.Job, expectedVersion uint64) (*queravuev1.Job, error) {
	return j.Mutate(job.GetId(), func(current *queravuev1.Job) error {
		if expectedVersion != 0 && current.GetVersion() != expectedVersion {
			return ErrConflict
		}
		created, pin := current.GetCreatedAt(), current.GetPin()
		proto.Reset(current)
		proto.Merge(current, job)
		current.CreatedAt, current.Pin = created, pin
		current.DefinitionError = nil
		return nil
	})
}

// Mutate applies change to a copy of the job, bumps its version and saves it.
func (j *Jobs) Mutate(id string, change func(*queravuev1.Job) error) (*queravuev1.Job, error) {
	j.mu.Lock()
	defer j.mu.Unlock()
	e, ok := j.entries[id]
	if !ok {
		return nil, ErrJobNotFound
	}
	next := proto.Clone(e.job).(*queravuev1.Job)
	version := next.GetVersion()
	if err := change(next); err != nil {
		return nil, err
	}
	next.Id, next.Version = id, version+1
	next.UpdatedAt = timestamppb.New(j.clock.Now())
	return j.store(next)
}

func (j *Jobs) store(job *queravuev1.Job) (*queravuev1.Job, error) {
	body, err := protojson.MarshalOptions{Multiline: true, Indent: "  "}.Marshal(job)
	if err != nil {
		return nil, fmt.Errorf("tasks: encode job: %w", err)
	}
	data, err := json.MarshalIndent(jobFile{FormatVersion: JobsFormatVersion, Job: body}, "", "  ")
	if err != nil {
		return nil, fmt.Errorf("tasks: encode job file: %w", err)
	}
	if err := writeFileAtomic(j.path(job.GetId()), append(data, '\n')); err != nil {
		return nil, err
	}
	info, err := os.Stat(j.path(job.GetId()))
	if err != nil {
		return nil, fmt.Errorf("tasks: stat job file: %w", err)
	}
	j.entries[job.GetId()] = &jobEntry{job: job, modTime: info.ModTime(), size: info.Size()}
	out := proto.Clone(job).(*queravuev1.Job)
	j.events.publish(Change{JobChanged: proto.Clone(job).(*queravuev1.Job)})
	return out, nil
}

// Delete removes a job file.
func (j *Jobs) Delete(id string) error {
	if !jobIDPattern.MatchString(id) {
		return ErrJobNotFound
	}
	j.mu.Lock()
	defer j.mu.Unlock()
	if _, ok := j.entries[id]; !ok {
		return ErrJobNotFound
	}
	if err := os.Remove(j.path(id)); err != nil && !errors.Is(err, os.ErrNotExist) {
		return fmt.Errorf("tasks: delete job file: %w", err)
	}
	delete(j.entries, id)
	j.events.publish(Change{JobRemoved: id})
	return nil
}

func writeFileAtomic(path string, data []byte) error {
	tmp, err := os.CreateTemp(filepath.Dir(path), "."+filepath.Base(path)+".tmp*")
	if err != nil {
		return fmt.Errorf("tasks: create temp file: %w", err)
	}
	_, werr := tmp.Write(data)
	serr := tmp.Sync()
	cerr := tmp.Close()
	if err := errors.Join(werr, serr, cerr); err != nil {
		_ = os.Remove(tmp.Name())
		return fmt.Errorf("tasks: write %s: %w", filepath.Base(path), err)
	}
	if err := os.Rename(tmp.Name(), path); err != nil {
		_ = os.Remove(tmp.Name())
		return fmt.Errorf("tasks: replace %s: %w", filepath.Base(path), err)
	}
	return nil
}

// RemoveNotifyChannel drops the notification rules that point at a deleted channel.
func (j *Jobs) RemoveNotifyChannel(channelID string) {
	for _, job := range j.List() {
		if !slices.ContainsFunc(job.GetNotify(), func(r *queravuev1.NotifyRule) bool { return r.GetChannelId() == channelID }) {
			continue
		}
		_, err := j.Mutate(job.GetId(), func(next *queravuev1.Job) error {
			next.Notify = slices.DeleteFunc(next.Notify, func(r *queravuev1.NotifyRule) bool { return r.GetChannelId() == channelID })
			return nil
		})
		if err != nil {
			j.log.Warn("tasks: drop notify rule of a deleted channel", "job", job.GetId(), "err", err)
		}
	}
}
