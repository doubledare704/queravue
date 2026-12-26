package mysql

import (
	"context"
	"errors"
	"testing"

	drv "github.com/go-sql-driver/mysql"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func TestExecErrorRedaction(t *testing.T) {
	c := &Conn{id: "mysql", secret: engine.NewSecret("shop"), database: "shop"}
	tests := []struct {
		name   string
		number uint16
		msg    string
		want   string
	}{
		{"missing table", errNoSuchTable, "Table 'shop.nope' doesn't exist", "Table 'shop.nope' doesn't exist"},
		{"missing table on drop", errBadTable, "Unknown table 'shop.nope'", "Unknown table 'shop.nope'"},
		{"table named like the password", errNoSuchTable, "Table 'shop.shop' doesn't exist", "Table 'shop.[REDACTED]' doesn't exist"},
		{"other database", errNoSuchTable, "Table 'shop2.nope' doesn't exist", "Table '[REDACTED]2.nope' doesn't exist"},
		{"echoed statement", 1064, "syntax error near 'IDENTIFIED BY 'shop''", "syntax error near 'IDENTIFIED BY '[REDACTED]''"},
		{"echoed dsn", 1064, "bad u:shop@tcp(h)/shop.x", "bad u:[REDACTED]@tcp(h)/[REDACTED].x"},
		{"access denied", errDBAccessDenied, "Access denied to database 'shop'", "Access denied to database '[REDACTED]'"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			err := c.execError(context.Background(), &drv.MySQLError{Number: tt.number, Message: tt.msg})
			var ee *engine.Error
			if !errors.As(err, &ee) || ee.Msg != tt.want {
				t.Errorf("err = %v, want Msg %q", err, tt.want)
			}
		})
	}
}
