package logical

import (
	"context"
	"fmt"
	"slices"
	"strconv"
	"strings"

	"github.com/jackc/pglogrepl"
	"github.com/jackc/pgx/v5"

	"github.com/doubledare704/queravue/core/internal/changesource"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

// OrphanSlot describes an unowned queravue_* replication slot or publication.
type OrphanSlot struct {
	Name          string
	RetainedBytes uint64
}

// PreflightResult extends changesource.Report with orphan retained-WAL sizes.
type PreflightResult struct {
	Report  changesource.Report
	Orphans []OrphanSlot
}

type providerKind int

const (
	providerSelfHosted providerKind = iota
	providerRDS
	providerCloudSQL
	providerAzure
	providerNeon
	providerSupabase
)

// Preflight implements changesource.Source.
func (s *Source) Preflight(ctx context.Context, spec changesource.Spec) (changesource.Report, error) {
	res, err := s.PreflightDetailed(ctx, spec, s.cfg.OwnedHandles)
	if err != nil {
		return changesource.Report{}, err
	}
	return res.Report, nil
}

// PreflightDetailed runs all PostgreSQL logical replication checks and returns
// both the changesource.Report and orphan retained-WAL details.
func (s *Source) PreflightDetailed(ctx context.Context, spec changesource.Spec, ownedHandles []string) (PreflightResult, error) {
	conn, err := s.sqlConn(ctx)
	if err != nil {
		return PreflightResult{}, err
	}

	handle := SlotName(spec.Handle)
	provider := detectProvider(ctx, conn, s.cfg.EngineConfig.Param("host", ""))

	var checks []changesource.Check
	checks = append(checks, s.checkReplicationConn(ctx, provider))
	checks = append(checks, checkWALLevel(ctx, conn, provider))
	checks = append(checks, checkReplicationRole(ctx, conn, provider))
	checks = append(checks, checkSlots(ctx, conn, handle))
	checks = append(checks, checkWALSenders(ctx, conn))
	checks = append(checks, checkMaxSlotWALKeepSize(ctx, conn))
	checks = append(checks, checkPublicationPrivilege(ctx, conn))
	checks = append(checks, checkReplicaIdentities(ctx, conn, spec.Tables)...)

	orphans, orphanNames := scanOrphans(ctx, conn, ownedHandles, handle)
	willCreate := []string{
		fmt.Sprintf("publication %q", handle),
		fmt.Sprintf("logical replication slot %q", handle),
	}

	return PreflightResult{
		Report: changesource.Report{
			Checks:     checks,
			Orphans:    orphanNames,
			WillCreate: willCreate,
		},
		Orphans: orphans,
	}, nil
}

func detectProvider(ctx context.Context, conn *pgx.Conn, host string) providerKind {
	h := strings.ToLower(host)
	switch {
	case strings.Contains(h, ".rds.amazonaws.com"):
		return providerRDS
	case strings.Contains(h, ".database.azure.com"):
		return providerAzure
	case strings.Contains(h, ".neon.tech"):
		return providerNeon
	case strings.Contains(h, ".supabase.co"), strings.Contains(h, ".supabase.com"):
		return providerSupabase
	}
	var hasRDSRole bool
	if err := conn.QueryRow(ctx, "SELECT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'rds_replication')").Scan(&hasRDSRole); err == nil && hasRDSRole {
		return providerRDS
	}
	var dummy string
	if err := conn.QueryRow(ctx, "SHOW rds.logical_replication").Scan(&dummy); err == nil {
		return providerRDS
	}
	if err := conn.QueryRow(ctx, "SHOW cloudsql.logical_decoding").Scan(&dummy); err == nil {
		return providerCloudSQL
	}
	return providerSelfHosted
}

func (s *Source) checkReplicationConn(ctx context.Context, provider providerKind) changesource.Check {
	repl, err := s.openReplConn(ctx)
	if err != nil {
		if isPoolerError(err) {
			return changesource.Check{
				Name:    "replication_connection",
				Failed:  true,
				Message: "connection appears to go through a connection pooler that cannot carry replication=database",
				Fix:     poolerFixMessage(provider),
			}
		}
		return changesource.Check{
			Name:    "replication_connection",
			Failed:  true,
			Message: fmt.Sprintf("could not open replication connection: %v", err),
			Fix:     "Connect directly to the PostgreSQL primary host and port without a transaction pooler, and ensure pg_hba.conf allows replication connections.",
		}
	}
	defer func() {
		closeCtx, cancel := context.WithTimeout(context.Background(), closeTimeout)
		defer cancel()
		_ = repl.Close(closeCtx)
	}()

	if _, err := pglogrepl.IdentifySystem(ctx, repl); err != nil {
		if isPoolerError(err) {
			return changesource.Check{
				Name:    "replication_connection",
				Failed:  true,
				Message: "connection pooler rejected replication protocol commands",
				Fix:     poolerFixMessage(provider),
			}
		}
		return changesource.Check{
			Name:    "replication_connection",
			Failed:  true,
			Message: fmt.Sprintf("IDENTIFY_SYSTEM failed: %v", classifyPG(engineID, "identify_system", err, s.cfg.Secret)),
			Fix:     "Ensure the user has REPLICATION privilege and the connection does not pass through PgBouncer or RDS Proxy.",
		}
	}
	return changesource.Check{
		Name:    "replication_connection",
		Message: "replication protocol connection succeeded",
	}
}

func isPoolerError(err error) bool {
	if err == nil {
		return false
	}
	msg := strings.ToLower(err.Error())
	for _, needle := range []string{"pgbouncer", "pooler", "rdsproxy", "unsupported startup parameter", "replication"} {
		if strings.Contains(msg, needle) && (strings.Contains(msg, "unsupported") || strings.Contains(msg, "pooler") || strings.Contains(msg, "pgbouncer") || strings.Contains(msg, "rdsproxy")) {
			return true
		}
	}
	return false
}

func poolerFixMessage(p providerKind) string {
	switch p {
	case providerSupabase:
		return "Connect using Supabase's direct database host (db.<ref>.supabase.co:5432) instead of the Supavisor pooler."
	case providerNeon:
		return "Connect using the direct (non-pooler) Neon endpoint hostname instead of the '-pooler' hostname."
	case providerRDS:
		return "Connect directly to the RDS instance endpoint rather than an RDS Proxy endpoint."
	default:
		return "Connect directly to PostgreSQL instead of PgBouncer or another connection pooler."
	}
}

func checkWALLevel(ctx context.Context, conn *pgx.Conn, provider providerKind) changesource.Check {
	var walLevel string
	if err := conn.QueryRow(ctx, "SHOW wal_level").Scan(&walLevel); err != nil {
		return changesource.Check{
			Name:    "wal_level",
			Failed:  true,
			Message: fmt.Sprintf("failed to read wal_level: %v", classifyPG(engineID, "show wal_level", err, engine.Secret{})),
		}
	}
	if walLevel == "logical" {
		return changesource.Check{Name: "wal_level", Message: "wal_level is logical"}
	}
	return changesource.Check{
		Name:    "wal_level",
		Failed:  true,
		Message: fmt.Sprintf("wal_level is %q, must be \"logical\"", walLevel),
		Fix:     walLevelFix(provider),
	}
}

func walLevelFix(p providerKind) string {
	switch p {
	case providerRDS:
		return "In your RDS DB parameter group, set rds.logical_replication = 1 and reboot the DB instance."
	case providerCloudSQL:
		return "In Cloud SQL, set the database flag cloudsql.logical_decoding = on and restart the instance."
	case providerAzure:
		return "In Azure Database for PostgreSQL, set server parameter azure.replication_support = LOGICAL and restart the server."
	case providerNeon:
		return "Enable logical replication in the Neon project Settings > Logical Replication."
	default:
		return "Run ALTER SYSTEM SET wal_level = logical; and restart PostgreSQL."
	}
}

func checkReplicationRole(ctx context.Context, conn *pgx.Conn, provider providerKind) changesource.Check {
	var ok bool
	err := conn.QueryRow(ctx, `
		SELECT rolsuper OR rolreplication OR COALESCE(
			(SELECT pg_has_role(current_user, 'rds_replication', 'MEMBER')
			 WHERE EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'rds_replication')),
			false
		)
		FROM pg_roles
		WHERE rolname = current_user`).Scan(&ok)
	if err != nil {
		return changesource.Check{
			Name:    "replication_role",
			Failed:  true,
			Message: fmt.Sprintf("failed to check role privileges: %v", err),
		}
	}
	if ok {
		return changesource.Check{Name: "replication_role", Message: "current role has replication privilege"}
	}
	fix := "Run ALTER ROLE <user> WITH REPLICATION; as a superuser."
	if provider == providerRDS {
		fix = "Run GRANT rds_replication TO <user>; using your RDS master user."
	}
	return changesource.Check{
		Name:    "replication_role",
		Failed:  true,
		Message: "current role lacks REPLICATION privilege",
		Fix:     fix,
	}
}

func checkSlots(ctx context.Context, conn *pgx.Conn, handle string) changesource.Check {
	var maxStr string
	if err := conn.QueryRow(ctx, "SHOW max_replication_slots").Scan(&maxStr); err != nil {
		return changesource.Check{Name: "replication_slots", Failed: true, Message: fmt.Sprintf("failed to read max_replication_slots: %v", err)}
	}
	maxSlots, _ := strconv.Atoi(maxStr)
	var used int
	var hasOwn bool
	if err := conn.QueryRow(ctx, "SELECT count(*), COALESCE(bool_or(slot_name = $1), false) FROM pg_replication_slots", handle).Scan(&used, &hasOwn); err != nil {
		return changesource.Check{Name: "replication_slots", Failed: true, Message: fmt.Sprintf("failed to count replication slots: %v", err)}
	}
	if maxSlots <= 0 || (!hasOwn && used >= maxSlots) {
		return changesource.Check{
			Name:    "replication_slots",
			Failed:  true,
			Message: fmt.Sprintf("no free replication slots (%d of %d used)", used, maxSlots),
			Fix:     "Drop unused replication slots or increase max_replication_slots and restart PostgreSQL.",
		}
	}
	return changesource.Check{
		Name:    "replication_slots",
		Message: fmt.Sprintf("replication slots available (%d of %d used)", used, maxSlots),
	}
}

func checkWALSenders(ctx context.Context, conn *pgx.Conn) changesource.Check {
	var maxStr string
	if err := conn.QueryRow(ctx, "SHOW max_wal_senders").Scan(&maxStr); err != nil {
		return changesource.Check{Name: "max_wal_senders", Failed: true, Message: fmt.Sprintf("failed to read max_wal_senders: %v", err)}
	}
	maxSenders, _ := strconv.Atoi(maxStr)
	var active int
	if err := conn.QueryRow(ctx, "SELECT count(*) FROM pg_stat_replication").Scan(&active); err != nil {
		return changesource.Check{Name: "max_wal_senders", Failed: true, Message: fmt.Sprintf("failed to count active WAL senders: %v", err)}
	}
	if maxSenders <= 0 || active >= maxSenders {
		return changesource.Check{
			Name:    "max_wal_senders",
			Failed:  true,
			Message: fmt.Sprintf("no free WAL senders (%d of %d active)", active, maxSenders),
			Fix:     "Increase max_wal_senders and restart PostgreSQL.",
		}
	}
	return changesource.Check{
		Name:    "max_wal_senders",
		Message: fmt.Sprintf("WAL senders available (%d of %d active)", active, maxSenders),
	}
}

func checkMaxSlotWALKeepSize(ctx context.Context, conn *pgx.Conn) changesource.Check {
	var val string
	if err := conn.QueryRow(ctx, "SHOW max_slot_wal_keep_size").Scan(&val); err != nil {
		return changesource.Check{
			Name:    "max_slot_wal_keep_size",
			Warning: true,
			Message: "max_slot_wal_keep_size could not be read (PostgreSQL 13+ recommended)",
			Fix:     "Upgrade to PostgreSQL 13+ and set max_slot_wal_keep_size (for example 2GB) so an idle slot cannot fill the disk while Queravue is offline.",
		}
	}
	if val == "" || val == "-1" {
		return changesource.Check{
			Name:    "max_slot_wal_keep_size",
			Warning: true,
			Message: "max_slot_wal_keep_size is unlimited (-1); an idle slot can fill the source disk while Queravue is stopped",
			Fix:     "Set ALTER SYSTEM SET max_slot_wal_keep_size = '2GB'; and SELECT pg_reload_conf(); as a server-side disk backstop.",
		}
	}
	return changesource.Check{
		Name:    "max_slot_wal_keep_size",
		Message: fmt.Sprintf("max_slot_wal_keep_size is %s", val),
	}
}

func checkPublicationPrivilege(ctx context.Context, conn *pgx.Conn) changesource.Check {
	var ok bool
	err := conn.QueryRow(ctx, `
		SELECT (SELECT rolsuper FROM pg_roles WHERE rolname = current_user)
		    OR has_database_privilege(current_user, current_database(), 'CREATE')`).Scan(&ok)
	if err != nil {
		return changesource.Check{Name: "publication_privilege", Failed: true, Message: fmt.Sprintf("failed to check CREATE privilege: %v", err)}
	}
	if !ok {
		return changesource.Check{
			Name:    "publication_privilege",
			Failed:  true,
			Message: "current role lacks CREATE privilege on the database to create a publication",
			Fix:     "Run GRANT CREATE ON DATABASE <db> TO <user>; as a database owner or superuser.",
		}
	}
	return changesource.Check{Name: "publication_privilege", Message: "current role can create publications"}
}

func checkReplicaIdentities(ctx context.Context, conn *pgx.Conn, tables []changesource.Table) []changesource.Check {
	checks := make([]changesource.Check, 0, len(tables))
	for _, raw := range tables {
		t := normTable(raw)
		qName := sqldialect.Postgres.QualifyTable(t.Schema, t.Name)
		var replIdent string
		var hasPK bool
		err := conn.QueryRow(ctx, `
			SELECT c.relreplident::text,
			       EXISTS (SELECT 1 FROM pg_index i WHERE i.indrelid = c.oid AND i.indisprimary)
			FROM pg_class c
			JOIN pg_namespace n ON n.oid = c.relnamespace
			WHERE n.nspname = $1 AND c.relname = $2 AND c.relkind IN ('r', 'p')`,
			t.Schema, t.Name,
		).Scan(&replIdent, &hasPK)
		if err != nil {
			checks = append(checks, changesource.Check{
				Name:    "replica_identity:" + t.Schema + "." + t.Name,
				Failed:  true,
				Message: fmt.Sprintf("table %s was not found on the source", qName),
				Fix:     "Remove the missing table from the sync specification or create it on the source.",
			})
			continue
		}
		switch replIdent {
		case "f", "i":
			checks = append(checks, changesource.Check{
				Name:    "replica_identity:" + t.Schema + "." + t.Name,
				Message: fmt.Sprintf("%s replica identity is valid (%s)", qName, replIdentName(replIdent)),
			})
		case "d":
			if hasPK {
				checks = append(checks, changesource.Check{
					Name:    "replica_identity:" + t.Schema + "." + t.Name,
					Message: fmt.Sprintf("%s uses primary key replica identity", qName),
				})
				continue
			}
			checks = append(checks, changesource.Check{
				Name:    "replica_identity:" + t.Schema + "." + t.Name,
				Failed:  true,
				Message: fmt.Sprintf("table %s has REPLICA IDENTITY DEFAULT and no primary key; updates and deletes cannot be replicated", qName),
				Fix:     fmt.Sprintf("Add a primary key to %s or run ALTER TABLE %s REPLICA IDENTITY FULL;", qName, qName),
			})
		case "n":
			checks = append(checks, changesource.Check{
				Name:    "replica_identity:" + t.Schema + "." + t.Name,
				Failed:  true,
				Message: fmt.Sprintf("table %s has REPLICA IDENTITY NOTHING; updates and deletes cannot be replicated", qName),
				Fix:     fmt.Sprintf("Run ALTER TABLE %s REPLICA IDENTITY DEFAULT; (with a primary key) or ALTER TABLE %s REPLICA IDENTITY FULL;", qName, qName),
			})
		}
	}
	return checks
}

func replIdentName(code string) string {
	switch code {
	case "f":
		return "FULL"
	case "i":
		return "INDEX"
	case "n":
		return "NOTHING"
	default:
		return "DEFAULT"
	}
}

func scanOrphans(ctx context.Context, conn *pgx.Conn, owned []string, current string) ([]OrphanSlot, []string) {
	ownedSet := make(map[string]bool, len(owned)+1)
	for _, h := range owned {
		if h != "" {
			ownedSet[SlotName(h)] = true
		}
	}
	if current != "" {
		ownedSet[current] = true
	}

	var orphans []OrphanSlot
	var names []string
	seen := make(map[string]bool)

	rows, err := conn.Query(ctx, `
		SELECT slot_name,
		       GREATEST(COALESCE(pg_wal_lsn_diff(pg_current_wal_lsn(), restart_lsn)::bigint, 0), 0)
		FROM pg_replication_slots
		WHERE slot_name LIKE 'queravue_%'
		ORDER BY slot_name`)
	if err == nil {
		defer rows.Close()
		for rows.Next() {
			var name string
			var retained int64
			if err := rows.Scan(&name, &retained); err != nil {
				continue
			}
			if ownedSet[name] {
				continue
			}
			seen[name] = true
			orphans = append(orphans, OrphanSlot{Name: name, RetainedBytes: uint64(retained)}) //nolint:gosec // clamped via GREATEST(..., 0)
			names = append(names, name)
		}
	}

	pubRows, err := conn.Query(ctx, `
		SELECT pubname
		FROM pg_publication
		WHERE pubname LIKE 'queravue_%'
		ORDER BY pubname`)
	if err == nil {
		defer pubRows.Close()
		for pubRows.Next() {
			var name string
			if err := pubRows.Scan(&name); err != nil {
				continue
			}
			if ownedSet[name] || seen[name] {
				continue
			}
			orphans = append(orphans, OrphanSlot{Name: name})
			names = append(names, name)
		}
	}
	slices.Sort(names)
	return orphans, names
}
