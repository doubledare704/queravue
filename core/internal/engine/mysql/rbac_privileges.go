package mysql

import (
	"slices"

	"github.com/doubledare704/queravue/core/internal/engine"
)

var resourceLimits = []struct{ key, column, clause string }{
	{"max_queries_per_hour", "max_questions", "MAX_QUERIES_PER_HOUR"},
	{"max_updates_per_hour", "max_updates", "MAX_UPDATES_PER_HOUR"},
	{"max_connections_per_hour", "max_connections", "MAX_CONNECTIONS_PER_HOUR"},
	{"max_user_connections", "max_user_connections", "MAX_USER_CONNECTIONS"},
}

var (
	columnPrivileges   = []string{"INSERT", "REFERENCES", "SELECT", "UPDATE"}
	routinePrivileges  = []string{"ALTER ROUTINE", "EXECUTE"}
	tablePrivileges    = []string{"ALTER", "CREATE", "CREATE VIEW", "DELETE", "DROP", "INDEX", "INSERT", "REFERENCES", "SELECT", "SHOW VIEW", "TRIGGER", "UPDATE"}
	databasePrivileges = slices.Concat(tablePrivileges, []string{"ALTER ROUTINE", "CREATE ROUTINE", "CREATE TEMPORARY TABLES", "EVENT", "EXECUTE", "LOCK TABLES"})
	globalPrivileges   = slices.Concat(databasePrivileges, []string{
		"CREATE ROLE", "CREATE TABLESPACE", "CREATE USER", "DROP ROLE", "FILE", "PROCESS", "RELOAD",
		"REPLICATION CLIENT", "REPLICATION SLAVE", "SHOW DATABASES", "SHUTDOWN", "SUPER", "USAGE",
	})
	mysqlDynamicPrivileges = []string{
		"APPLICATION_PASSWORD_ADMIN", "AUDIT_ABORT_EXEMPT", "AUDIT_ADMIN", "AUTHENTICATION_POLICY_ADMIN", "BACKUP_ADMIN",
		"BINLOG_ADMIN", "BINLOG_ENCRYPTION_ADMIN", "CLONE_ADMIN", "CONNECTION_ADMIN", "ENCRYPTION_KEY_ADMIN",
		"FIREWALL_ADMIN", "FIREWALL_EXEMPT", "FIREWALL_USER", "FLUSH_OPTIMIZER_COSTS", "FLUSH_STATUS", "FLUSH_TABLES",
		"FLUSH_USER_RESOURCES", "GROUP_REPLICATION_ADMIN", "GROUP_REPLICATION_STREAM", "INNODB_REDO_LOG_ARCHIVE",
		"INNODB_REDO_LOG_ENABLE", "MASKING_DICTIONARIES_ADMIN", "NDB_STORED_USER", "PASSWORDLESS_USER_ADMIN",
		"PERSIST_RO_VARIABLES_ADMIN", "REPLICATION_APPLIER", "REPLICATION_SLAVE_ADMIN", "RESOURCE_GROUP_ADMIN",
		"RESOURCE_GROUP_USER", "ROLE_ADMIN", "SENSITIVE_VARIABLES_OBSERVER", "SERVICE_CONNECTION_ADMIN",
		"SESSION_VARIABLES_ADMIN", "SET_ANY_DEFINER", "SET_USER_ID", "SHOW_ROUTINE", "SYSTEM_USER",
		"SYSTEM_VARIABLES_ADMIN", "TABLE_ENCRYPTION_ADMIN", "TELEMETRY_LOG_ADMIN", "TP_CONNECTION_ADMIN",
		"TRANSACTION_GTID_TAG", "VERSION_TOKEN_ADMIN", "XA_RECOVER_ADMIN",
	}
	mariadbGlobalPrivileges = []string{
		"BINLOG ADMIN", "BINLOG MONITOR", "BINLOG REPLAY", "CONNECTION ADMIN", "DELETE HISTORY", "FEDERATED ADMIN",
		"READ_ONLY ADMIN", "REPLICA MONITOR", "REPLICATION MASTER ADMIN", "REPLICATION SLAVE ADMIN", "SET USER",
		"SHOW CREATE ROUTINE", "SLAVE MONITOR",
	}
)

func allowedPrivileges(v Variant, kind engine.GrantObjectKind) []string {
	mariadb := v == VariantMariaDB
	switch kind {
	case engine.GrantColumn:
		return columnPrivileges
	case engine.GrantRoutine:
		if mariadb {
			return append(slices.Clone(routinePrivileges), "SHOW CREATE ROUTINE")
		}
		return routinePrivileges
	case engine.GrantTable:
		if mariadb {
			return append(slices.Clone(tablePrivileges), "DELETE HISTORY")
		}
		return tablePrivileges
	case engine.GrantDatabase:
		if mariadb {
			return append(slices.Clone(databasePrivileges), "DELETE HISTORY")
		}
		return databasePrivileges
	case engine.GrantGlobal:
		if mariadb {
			return slices.Concat(globalPrivileges, mariadbGlobalPrivileges)
		}
		return slices.Concat(globalPrivileges, mysqlDynamicPrivileges)
	}
	return nil
}

var pathLengths = map[engine.GrantObjectKind]int{
	engine.GrantGlobal: 0, engine.GrantDatabase: 1, engine.GrantTable: 2, engine.GrantColumn: 3, engine.GrantRoutine: 2,
}

var privilegeColumnNames = map[string]string{
	"create_tmp_table": "CREATE TEMPORARY TABLES", "repl_slave": "REPLICATION SLAVE", "repl_client": "REPLICATION CLIENT",
	"show_db": "SHOW DATABASES",
}
