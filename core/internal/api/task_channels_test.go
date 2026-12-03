package api

import (
	"context"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"testing"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/notify"
	"github.com/doubledare704/queravue/core/internal/secrets"
)

func newChannelFixture(t *testing.T) *taskFixture {
	t.Helper()
	f := newTaskFixture(t)
	channels, err := notify.OpenStore(filepath.Join(t.TempDir(), "channels.json"))
	if err != nil {
		t.Fatal(err)
	}
	f.svc.SetNotifications(notify.NewService(notify.Config{
		Channels: channels, Secrets: secrets.NewMemory(), Runs: f.mgr.Runs, Clock: f.clock,
		OnChannelDeleted: f.mgr.Jobs.RemoveNotifyChannel,
	}))
	return f
}

func TestChannelRPCsNeedNotifications(t *testing.T) {
	f := newTaskFixture(t)
	_, err := f.svc.ListChannels(context.Background(), &queravuev1.ListChannelsRequest{})
	if status.Code(err) != codes.FailedPrecondition {
		t.Fatalf("err = %v", err)
	}
}

func TestChannelLifecycleKeepsSecretsOut(t *testing.T) {
	f := newChannelFixture(t)
	ctx := context.Background()
	hits := 0
	receiver := httptest.NewServer(http.HandlerFunc(func(http.ResponseWriter, *http.Request) { hits++ }))
	t.Cleanup(receiver.Close)

	list, err := f.svc.ListChannels(ctx, &queravuev1.ListChannelsRequest{})
	if err != nil || len(list.Channels) != 1 || list.Channels[0].Kind != queravuev1.ChannelKind_CHANNEL_KIND_DESKTOP {
		t.Fatalf("the default Desktop channel is missing: %v, %v", list, err)
	}

	bad, err := f.svc.SaveChannel(ctx, &queravuev1.SaveChannelRequest{
		Channel: &queravuev1.Channel{Name: "w", Kind: queravuev1.ChannelKind_CHANNEL_KIND_WEBHOOK},
		Secrets: &queravuev1.ChannelSecrets{Url: "http://example.com/x"},
	})
	if err != nil || bad.Error.GetKind() != queravuev1.TaskErrorKind_TASK_ERROR_KIND_INVALID || bad.Channel != nil {
		t.Fatalf("plain http: %v, %v", bad, err)
	}

	saved, err := f.svc.SaveChannel(ctx, &queravuev1.SaveChannelRequest{
		Channel: &queravuev1.Channel{Name: "w", Kind: queravuev1.ChannelKind_CHANNEL_KIND_WEBHOOK},
		Secrets: &queravuev1.ChannelSecrets{Url: receiver.URL, SigningSecret: "sig"},
	})
	if err != nil || saved.Error != nil || !saved.Channel.HasUrl || !saved.Channel.HasSigningSecret || saved.Channel.HasHeaders {
		t.Fatalf("%v, %v", saved, err)
	}

	tested, err := f.svc.TestChannel(ctx, &queravuev1.TestChannelRequest{ChannelId: saved.Channel.Id})
	if err != nil || !tested.Delivered || tested.HttpStatus != 200 || hits != 1 {
		t.Fatalf("%v, %v, hits %d", tested, err, hits)
	}

	job := scriptJob("with rule")
	job.Notify = []*queravuev1.NotifyRule{{ChannelId: saved.Channel.Id, Events: []queravuev1.NotifyEvent{queravuev1.NotifyEvent_NOTIFY_EVENT_FAILURE}}}
	created, err := f.svc.CreateJob(ctx, &queravuev1.CreateJobRequest{Job: job})
	if err != nil || created.GetError() != nil {
		t.Fatalf("%v, %v", created, err)
	}

	if _, err := f.svc.DeleteChannel(ctx, &queravuev1.DeleteChannelRequest{ChannelId: saved.Channel.Id}); err != nil {
		t.Fatal(err)
	}
	got, err := f.svc.GetJob(ctx, &queravuev1.GetJobRequest{JobId: created.Job.Id})
	if err != nil || len(got.Job.Notify) != 0 {
		t.Fatalf("the rule survived the channel: %v, %v", got, err)
	}
	if _, err := f.svc.DeleteChannel(ctx, &queravuev1.DeleteChannelRequest{ChannelId: saved.Channel.Id}); status.Code(err) != codes.NotFound {
		t.Fatalf("err = %v", err)
	}
	if _, err := f.svc.TestChannel(ctx, &queravuev1.TestChannelRequest{ChannelId: saved.Channel.Id}); status.Code(err) != codes.NotFound {
		t.Fatalf("err = %v", err)
	}
}

func TestCapabilitiesListChannelKinds(t *testing.T) {
	f := newChannelFixture(t)
	resp, err := f.svc.GetTaskCapabilities(context.Background(), &queravuev1.GetTaskCapabilitiesRequest{})
	if err != nil || len(resp.ChannelKinds) != 3 {
		t.Fatalf("%v, %v", resp, err)
	}
}
