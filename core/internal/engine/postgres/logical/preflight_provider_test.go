package logical

import (
	"errors"
	"testing"
)

func TestProviderFromHost(t *testing.T) {
	tests := []struct {
		host string
		want providerKind
		ok   bool
	}{
		{"mydb.abc123xyz.eu-west-1.rds.amazonaws.com", providerRDS, true},
		{"mypg.postgres.database.azure.com", providerAzure, true},
		{"ep-cool-darkness-123456.eu-central-1.aws.neon.tech", providerNeon, true},
		{"ep-cool-123456-pooler.eu-central-1.aws.neon.tech", providerNeon, true},
		{"db.abcdefghijklmnop.supabase.co", providerSupabase, true},
		{"aws-0-eu-west-1.pooler.supabase.com", providerSupabase, true},
		{"DB.ABC.SUPABASE.CO", providerSupabase, true},
		{"10.20.30.40", providerSelfHosted, false},
		{"203.0.113.7", providerSelfHosted, false},
	}
	for _, tt := range tests {
		got, ok := providerFromHost(tt.host)
		if got != tt.want || ok != tt.ok {
			t.Errorf("providerFromHost(%q) = %v, %v; want %v, %v", tt.host, got, ok, tt.want, tt.ok)
		}
	}
}

func TestProviderProbes(t *testing.T) {
	tests := []struct {
		name   string
		probes providerProbes
		want   providerKind
	}{
		{"RDS behind a custom domain: rds_replication role", providerProbes{rdsReplicationRole: true}, providerRDS},
		{"RDS: only rds.logical_replication setting", providerProbes{rdsLogicalSetting: true}, providerRDS},
		{"Cloud SQL: cloudsql.logical_decoding flag", providerProbes{cloudSQLDecodingFlag: true}, providerCloudSQL},
		{"RDS wins over Cloud SQL", providerProbes{rdsReplicationRole: true, cloudSQLDecodingFlag: true}, providerRDS},
		{"nothing provider specific", providerProbes{}, providerSelfHosted},
	}
	for _, tt := range tests {
		if got := tt.probes.provider(); got != tt.want {
			t.Errorf("%s: provider = %v, want %v", tt.name, got, tt.want)
		}
	}
}

func TestWALLevelCheckFixPerProvider(t *testing.T) {
	const (
		rds       = "In your RDS DB parameter group, set rds.logical_replication = 1 and reboot the DB instance."
		cloudSQL  = "In Cloud SQL, set the database flag cloudsql.logical_decoding = on and restart the instance."
		azure     = "In Azure Database for PostgreSQL, set server parameter azure.replication_support = LOGICAL and restart the server."
		neon      = "Enable logical replication in the Neon project Settings > Logical Replication."
		selfHosts = "Run ALTER SYSTEM SET wal_level = logical; and restart PostgreSQL."
	)
	tests := []struct {
		name     string
		provider providerKind
		walLevel string
		failed   bool
		fix      string
	}{
		{"RDS replica", providerRDS, "replica", true, rds},
		{"Cloud SQL minimal", providerCloudSQL, "minimal", true, cloudSQL},
		{"Azure replica", providerAzure, "replica", true, azure},
		{"Neon replica", providerNeon, "replica", true, neon},
		{"Supabase replica uses the generic fix", providerSupabase, "replica", true, selfHosts},
		{"self-hosted replica", providerSelfHosted, "replica", true, selfHosts},
		{"RDS ready", providerRDS, "logical", false, ""},
		{"Neon ready", providerNeon, "logical", false, ""},
	}
	for _, tt := range tests {
		c := walLevelCheck(tt.walLevel, tt.provider)
		if c.Failed != tt.failed || c.Warning || c.Fix != tt.fix || c.Name != "wal_level" {
			t.Errorf("%s: got failed=%v warning=%v fix=%q", tt.name, c.Failed, c.Warning, c.Fix)
		}
	}
}

func TestReplicationRoleCheckFixPerProvider(t *testing.T) {
	tests := []struct {
		name     string
		provider providerKind
		ok       bool
		fix      string
	}{
		{"RDS user without rds_replication", providerRDS, false, "Run GRANT rds_replication TO <user>; using your RDS master user."},
		{"Cloud SQL user without REPLICATION", providerCloudSQL, false, "Run ALTER ROLE <user> WITH REPLICATION; as a superuser."},
		{"Azure user without REPLICATION", providerAzure, false, "Run ALTER ROLE <user> WITH REPLICATION; as a superuser."},
		{"Supabase user without REPLICATION", providerSupabase, false, "Run ALTER ROLE <user> WITH REPLICATION; as a superuser."},
		{"RDS member of rds_replication", providerRDS, true, ""},
	}
	for _, tt := range tests {
		c := replicationRoleCheck(tt.ok, tt.provider)
		if c.Failed == tt.ok || c.Fix != tt.fix {
			t.Errorf("%s: got failed=%v fix=%q", tt.name, c.Failed, c.Fix)
		}
	}
}

func TestWALKeepSizeCheckIsAWarningNeverBlocking(t *testing.T) {
	for _, val := range []string{"-1", ""} {
		c := walKeepSizeCheck(val)
		if c.Failed || !c.Warning || c.Fix == "" {
			t.Errorf("max_slot_wal_keep_size=%q: failed=%v warning=%v fix=%q", val, c.Failed, c.Warning, c.Fix)
		}
	}
	if c := walKeepSizeCheck("2GB"); c.Failed || c.Warning {
		t.Errorf("bounded value flagged: %+v", c)
	}
}

func TestPoolerErrorsGetProviderSpecificFix(t *testing.T) {
	tests := []struct {
		name     string
		err      string
		provider providerKind
		pooler   bool
		fix      string
	}{
		{"Supavisor", "ERROR: unsupported startup parameter: replication (SQLSTATE 08P01)", providerSupabase, true, "Connect using Supabase's direct database host (db.<ref>.supabase.co:5432) instead of the Supavisor pooler."},
		{"Neon pooler", "failed to connect: unsupported startup parameter in options: replication", providerNeon, true, "Connect using the direct (non-pooler) Neon endpoint hostname instead of the '-pooler' hostname."},
		{"RDS Proxy", "rdsproxy: replication connections are not supported", providerRDS, true, "Connect directly to the RDS instance endpoint rather than an RDS Proxy endpoint."},
		{"PgBouncer self-hosted", "pgbouncer cannot connect to server", providerSelfHosted, true, "Connect directly to PostgreSQL instead of PgBouncer or another connection pooler."},
		{"Cloud SQL via auth proxy pooler", "pooler rejected the startup packet", providerCloudSQL, true, "Connect directly to PostgreSQL instead of PgBouncer or another connection pooler."},
		{"plain auth failure is not a pooler error", "password authentication failed for user", providerRDS, false, ""},
		{"pg_hba rejection is not a pooler error", "no pg_hba.conf entry for replication connection", providerAzure, false, ""},
	}
	for _, tt := range tests {
		if got := isPoolerError(errors.New(tt.err)); got != tt.pooler {
			t.Errorf("%s: isPoolerError = %v, want %v", tt.name, got, tt.pooler)
			continue
		}
		if tt.pooler {
			if got := poolerFixMessage(tt.provider); got != tt.fix {
				t.Errorf("%s: fix = %q, want %q", tt.name, got, tt.fix)
			}
		}
	}
}
