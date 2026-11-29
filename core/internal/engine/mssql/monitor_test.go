package mssql

import (
	"errors"
	"testing"

	mssqldb "github.com/microsoft/go-mssqldb"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
)

func TestMonitorKillErrors(t *testing.T) {
	c := &Conn{}
	const grant = "ALTER ANY CONNECTION"
	for _, tc := range []struct {
		number     int32
		kind       engine.Kind
		permission bool
	}{{6101, engine.KindNotFound, false}, {6102, engine.KindUnknown, true},
		{6104, engine.KindUnsupported, false}, {6106, engine.KindNotFound, false}} {
		err := c.monitorError(t.Context(), nil, "cancel activity", grant, mssqldb.Error{Number: tc.number})
		var missing *monitorutil.GrantError
		permission := errors.As(err, &missing)
		if got := engine.KindOf(err); got != tc.kind || permission != tc.permission || permission && missing.Hint != grant {
			t.Errorf("KILL error %d = %v; kind %v, permission %t", tc.number, err, got, permission)
		}
	}
}
