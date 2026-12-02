package api

import queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"

// taskChannels is the extension point for ListChannels, SaveChannel,
// DeleteChannel and TestChannel. PR 8 (notifications) replaces this file: it
// defines these four methods on *taskChannels and adds its own fields. The
// embedded Unimplemented server also answers GetOutputRoots and SetOutputRoots
// until PR 5 defines them on *TaskService, whose methods win over this embed.
type taskChannels struct {
	queravuev1.UnimplementedTaskServiceServer
}
