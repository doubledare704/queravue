package api

import queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"

// TaskService implements queravuev1.TaskServiceServer. Every RPC is
// UNIMPLEMENTED until the scheduler lands.
type TaskService struct {
	queravuev1.UnimplementedTaskServiceServer
}

// NewTaskService returns the stub TaskService.
func NewTaskService() *TaskService { return &TaskService{} }
