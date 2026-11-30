package postgres

import (
	"errors"
	"testing"

	"github.com/jackc/pgx/v5/pgconn"

	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
)

func TestStatementsErrorMapsMissingExtension(t *testing.T) {
	c := &Conn{}
	cases := []struct {
		code string
		hint string
	}{
		{undefinedTable, statementsMissingHint},
		{objectNotInPrerequisite, statementsPreloadHint},
		{undefinedColumn, statementsVersionHint},
	}
	for _, tc := range cases {
		err := c.statementsError(&pgconn.PgError{Code: tc.code})
		var unavailable *monitorutil.UnavailableError
		if !errors.As(err, &unavailable) || unavailable.Hint != tc.hint {
			t.Errorf("code %s: err = %v", tc.code, err)
		}
	}
}
