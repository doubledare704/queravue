package tasks

import (
	"context"
	"errors"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/dataformat"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/transfer"
)

func lookupConnection(ctx context.Context, conns ScriptConnections, id string) (connections.Connection, engine.Descriptor, bool, error) {
	conn, err := conns.Get(ctx, id)
	if err != nil {
		return connections.Connection{}, engine.Descriptor{}, false, &RunError{Kind: ErrorMapping, Message: "the job's connection no longer exists"}
	}
	for _, d := range conns.Engines() {
		if d.ID == conn.EngineID {
			return conn, d, true, nil
		}
	}
	return conn, engine.Descriptor{}, false, nil
}

func requireCapabilities(ctx context.Context, conns ScriptConnections, id, unsupportedMsg string, caps ...engine.Capability) error {
	_, desc, found, err := lookupConnection(ctx, conns, id)
	if err != nil {
		return err
	}
	if !found {
		return nil
	}
	for _, cap := range caps {
		if !desc.HasCapability(cap) {
			return &RunError{Kind: ErrorUnsupported, Message: unsupportedMsg}
		}
	}
	return nil
}

func openJobConnection(ctx context.Context, conns ScriptConnections, id string) (engine.Conn, engine.Descriptor, func(), error) {
	conn, desc, release, err := conns.OpenReleasing(ctx, id)
	if err != nil {
		return nil, engine.Descriptor{}, nil, err
	}
	cleanup := func() {
		_ = conn.Close()
		if release != nil {
			release()
		}
	}
	return conn, desc, cleanup, nil
}

func classifyRunError(ctx context.Context, err error, what string) *RunError {
	var runErr *RunError
	switch {
	case errors.As(err, &runErr):
		return runErr
	case errors.Is(err, context.Canceled) || errors.Is(ctx.Err(), context.Canceled):
		return &RunError{Kind: ErrorCanceled, Message: what + " was canceled"}
	case errors.Is(err, context.DeadlineExceeded) || errors.Is(ctx.Err(), context.DeadlineExceeded):
		return &RunError{Kind: ErrorTimeout, Message: what + " timed out"}
	}
	var te *transfer.Error
	if errors.As(err, &te) {
		return transferRunError(te)
	}
	var pe *dataformat.ParseError
	if errors.As(err, &pe) {
		return transferRunError(transfer.Classify(err))
	}
	var ee *engine.Error
	if errors.As(err, &ee) {
		kind := runErrorKindOfEngine(ee.Kind)
		return &RunError{Kind: kind, Message: what + " failed (" + string(kind) + ")"}
	}
	return &RunError{Kind: ErrorServer, Message: what + " failed"}
}

func runErrorKindOfEngine(k engine.Kind) ErrorKind {
	switch k {
	case engine.KindAuth:
		return ErrorAuth
	case engine.KindNetwork, engine.KindTLS, engine.KindConnectionLost:
		return ErrorNetwork
	case engine.KindTunnelLost, engine.KindSSHHostKeyUnknown, engine.KindSSHHostKeyChanged, engine.KindSSHAuth:
		return ErrorTunnelLost
	case engine.KindTimeout:
		return ErrorTimeout
	case engine.KindCanceled:
		return ErrorCanceled
	case engine.KindConfirmationRequired:
		return ErrorConfirmationRequired
	case engine.KindConstraint, engine.KindSQL, engine.KindParse, engine.KindConflict, engine.KindNotFound, engine.KindInvalidConfig, engine.KindUnsupported:
		return ErrorConstraint
	}
	return ErrorServer
}

var transferErrorKinds = map[transfer.ErrorKind]ErrorKind{
	transfer.KindServer: ErrorServer, transfer.KindParse: ErrorParse, transfer.KindMapping: ErrorMapping,
	transfer.KindConstraint: ErrorConstraint, transfer.KindConfirmationRequired: ErrorConfirmationRequired,
	transfer.KindAuth: ErrorAuth, transfer.KindNetwork: ErrorNetwork, transfer.KindTimeout: ErrorTimeout,
	transfer.KindCanceled: ErrorCanceled, transfer.KindUnsupported: ErrorUnsupported,
}

func transferRunError(e *transfer.Error) *RunError {
	return &RunError{Kind: transferErrorKinds[e.Kind], Message: e.Message}
}
