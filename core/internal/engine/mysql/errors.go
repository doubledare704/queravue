package mysql

import (
	"database/sql/driver"
	"errors"
	"strings"

	drv "github.com/go-sql-driver/mysql"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// Server error numbers we map. See
// https://dev.mysql.com/doc/mysql-errors/8.4/en/server-error-reference.html.
const (
	errDBAccessDenied       = 1044
	errAccessDenied         = 1045
	errUnknownDB            = 1049
	errTooManyConns         = 1040
	errHostNotAllowed       = 1130
	errTableAccessDenied    = 1142
	errSpecificAccessDenied = 1227
	errQueryInterrupt       = 1317
	errBadTable             = 1051
	errMaxExecTime          = 3024 // MySQL max_execution_time
	errMaxStatementMS       = 1969 // MariaDB max_statement_time
	errConnKilled           = 1927
	errServerGoneAway       = 2006
	errServerLost           = 2013
	errLockWaitTimeout      = 1205
)

var errorKinds = map[uint16]engine.Kind{
	errDBAccessDenied:       engine.KindAuth,
	errAccessDenied:         engine.KindAuth,
	errHostNotAllowed:       engine.KindAuth,
	errTableAccessDenied:    engine.KindAuth,
	errSpecificAccessDenied: engine.KindAuth,
	errUnknownDB:            engine.KindNotFound,
	errTooManyConns:         engine.KindNetwork,
	errMaxExecTime:          engine.KindTimeout,
	errMaxStatementMS:       engine.KindTimeout,
}

// classify turns a driver error into a typed *engine.Error with a message
// free of secrets.
func classify(id, op string, err error, secret engine.Secret) *engine.Error {
	kind := engine.KindUnknown
	msg := err.Error()
	var me *drv.MySQLError
	if errors.As(err, &me) {
		if k, ok := errorKinds[me.Number]; ok {
			kind = k
		}
		msg = me.Message
	} else {
		kind = engine.ClassifyCommon(err)
	}
	if kind == engine.KindUnknown {
		switch {
		case strings.Contains(msg, "TLS") || strings.Contains(msg, "tls:") || strings.Contains(msg, "x509"):
			kind = engine.KindTLS
		case errors.Is(err, drv.ErrInvalidConn) || errors.Is(err, driver.ErrBadConn):
			kind, msg = engine.KindConnectionLost, "connection lost"
		}
	}
	return &engine.Error{Kind: kind, Engine: id, Op: op, Msg: engine.Redact(msg, secret), Err: err}
}

// redactQualifier redacts a "no such table" message but keeps its leading
// configured database name, which may equal the password.
func redactQualifier(me *drv.MySQLError, database, msg string, secret engine.Secret) string {
	if database == "" || (me.Number != errNoSuchTable && me.Number != errBadTable) {
		return msg
	}
	for _, lead := range []string{"Table '", "Unknown table '"} {
		if rest, ok := strings.CutPrefix(me.Message, lead+database+"."); ok {
			return lead + database + "." + engine.Redact(rest, secret)
		}
	}
	return msg
}
