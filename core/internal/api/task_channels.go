package api

import (
	"context"
	"errors"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/notify"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

// taskChannels answers the channel RPCs. The embedded Unimplemented server
// also answers GetOutputRoots and SetOutputRoots until PR 5 defines them on
// *TaskService, whose methods win over this embed.
type taskChannels struct {
	queravuev1.UnimplementedTaskServiceServer
	notifications *notify.Service
}

// SetNotifications enables the channel RPCs.
func (s *TaskService) SetNotifications(svc *notify.Service) { s.notifications = svc }

func (c *taskChannels) service() (*notify.Service, error) {
	if c.notifications == nil {
		return nil, status.Error(codes.FailedPrecondition, "this core cannot send notifications")
	}
	return c.notifications, nil
}

var channelKindToProto = map[notify.Kind]queravuev1.ChannelKind{
	notify.KindDesktop: queravuev1.ChannelKind_CHANNEL_KIND_DESKTOP,
	notify.KindWebhook: queravuev1.ChannelKind_CHANNEL_KIND_WEBHOOK,
	notify.KindSlack:   queravuev1.ChannelKind_CHANNEL_KIND_SLACK,
}

func channelKindFromProto(kind queravuev1.ChannelKind) notify.Kind {
	for k, v := range channelKindToProto {
		if v == kind {
			return k
		}
	}
	return ""
}

func channelToProto(c notify.Channel) *queravuev1.Channel {
	return &queravuev1.Channel{
		Id: c.ID, Name: c.Name, Kind: channelKindToProto[c.Kind], IncludeErrorMessage: c.IncludeErrorMessage,
		HasUrl: c.HasURL, HasHeaders: c.HasHeaders, HasSigningSecret: c.HasSigningSecret,
	}
}

func channelTaskError(err error) *queravuev1.TaskError {
	switch {
	case errors.Is(err, notify.ErrInvalidChannel):
		return tasks.NewTaskError(queravuev1.TaskErrorKind_TASK_ERROR_KIND_INVALID, err.Error(), "")
	case errors.Is(err, notify.ErrChannelNotFound):
		return tasks.NewTaskError(queravuev1.TaskErrorKind_TASK_ERROR_KIND_CONFLICT, "the channel no longer exists", "")
	case errors.Is(err, notify.ErrSecretsLocked), errors.Is(err, secrets.ErrLocked):
		return tasks.NewTaskError(queravuev1.TaskErrorKind_TASK_ERROR_KIND_SECRETS_LOCKED,
			"the credential store is locked", "Unlock the keychain and try again.")
	}
	return tasks.NewTaskError(queravuev1.TaskErrorKind_TASK_ERROR_KIND_NETWORK, deliveryFailureText(err), "")
}

func deliveryFailureText(err error) string {
	if err == nil {
		return ""
	}
	return notify.RedactMessage(err.Error())
}

// ListChannels returns the channels without their secrets.
func (c *taskChannels) ListChannels(context.Context, *queravuev1.ListChannelsRequest) (*queravuev1.ListChannelsResponse, error) {
	svc, err := c.service()
	if err != nil {
		return nil, err
	}
	resp := &queravuev1.ListChannelsResponse{}
	for _, ch := range svc.Channels() {
		resp.Channels = append(resp.Channels, channelToProto(ch))
	}
	return resp, nil
}

// SaveChannel creates or updates a channel and stores its secrets in the keychain.
func (c *taskChannels) SaveChannel(_ context.Context, req *queravuev1.SaveChannelRequest) (*queravuev1.SaveChannelResponse, error) {
	svc, err := c.service()
	if err != nil {
		return nil, err
	}
	in, sec := req.GetChannel(), req.GetSecrets()
	saved, err := svc.Save(notify.Channel{
		ID: in.GetId(), Name: in.GetName(), Kind: channelKindFromProto(in.GetKind()), IncludeErrorMessage: in.GetIncludeErrorMessage(),
	}, notify.Secrets{URL: sec.GetUrl(), Headers: sec.GetHeaders(), SigningSecret: sec.GetSigningSecret(), Clear: sec.GetClear()})
	if err != nil {
		return &queravuev1.SaveChannelResponse{Error: channelTaskError(err)}, nil
	}
	return &queravuev1.SaveChannelResponse{Channel: channelToProto(saved)}, nil
}

// DeleteChannel removes a channel, its secrets and the job rules that use it.
func (c *taskChannels) DeleteChannel(ctx context.Context, req *queravuev1.DeleteChannelRequest) (*queravuev1.DeleteChannelResponse, error) {
	svc, err := c.service()
	if err != nil {
		return nil, err
	}
	if err := svc.Delete(ctx, req.GetChannelId()); err != nil {
		if errors.Is(err, notify.ErrChannelNotFound) {
			return nil, status.Error(codes.NotFound, "channel not found")
		}
		return nil, status.Error(codes.Internal, "could not delete the channel")
	}
	return &queravuev1.DeleteChannelResponse{}, nil
}

// TestChannel sends a sample event through a channel.
func (c *taskChannels) TestChannel(ctx context.Context, req *queravuev1.TestChannelRequest) (*queravuev1.TestChannelResponse, error) {
	svc, err := c.service()
	if err != nil {
		return nil, err
	}
	result, err := svc.Test(ctx, req.GetChannelId())
	if errors.Is(err, notify.ErrChannelNotFound) {
		return nil, status.Error(codes.NotFound, "channel not found")
	}
	if err != nil {
		return nil, status.Error(codes.Internal, "could not test the channel")
	}
	resp := &queravuev1.TestChannelResponse{Delivered: result.Delivered, HttpStatus: uint32(max(result.HTTPStatus, 0))} //nolint:gosec // an HTTP status
	if result.Err != nil {
		resp.Error = channelTaskError(result.Err)
	}
	return resp, nil
}
