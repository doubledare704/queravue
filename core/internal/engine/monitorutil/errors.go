// Package monitorutil supplies metric descriptors and error classification for monitoring drivers.
package monitorutil

import (
	"context"
	"database/sql"
	"database/sql/driver"
	"errors"
	"io"
	"net"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// GrantError names the server privilege needed by a monitoring source.
type GrantError struct {
	Hint string
}

func (e *GrantError) Error() string { return "monitoring requires " + e.Hint }

// IsNetwork reports connection failures that end a watch.
func IsNetwork(err error) bool {
	if errors.Is(err, context.Canceled) || errors.Is(err, context.DeadlineExceeded) {
		return false
	}
	return errors.Is(err, &engine.Error{Kind: engine.KindNetwork}) ||
		errors.Is(err, &engine.Error{Kind: engine.KindConnectionLost}) ||
		errors.Is(err, &engine.Error{Kind: engine.KindTunnelLost}) || errors.Is(err, io.EOF) || errors.Is(err, io.ErrUnexpectedEOF) ||
		errors.Is(err, net.ErrClosed) || errors.Is(err, sql.ErrConnDone) ||
		errors.Is(err, driver.ErrBadConn) || engine.ClassifyCommon(err) == engine.KindNetwork
}
