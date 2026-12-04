package postgres

import (
	"context"
	"net"
	"strconv"

	"github.com/jackc/pgx/v5"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
)

type serverFacts struct {
	version       string
	uptimeSeconds *uint64
	address       string
	inRecovery    bool
	replayLagSecs *float64
}

type standbyRow struct {
	name, address, state, syncState string
	lagSeconds                      *float64
	lagBytes                        *int64
}

type walReceiverRow struct {
	status, senderHost string
	senderPort         int
}

func buildTopology(self serverFacts, standbys []standbyRow, receiver *walReceiverRow) engine.Topology {
	const selfID = "self"
	current := engine.TopologyMember{ID: selfID, Address: self.address, Healthy: true, IsCurrent: true,
		Version: self.version, UptimeSeconds: self.uptimeSeconds, Role: engine.TopologyPrimary, State: "primary"}
	group := engine.TopologyGroup{Name: "replication", Kind: engine.TopologyGroupReplicaSet}
	topology := engine.Topology{Kind: engine.TopologyStandalone, CurrentMemberID: selfID}
	switch {
	case self.inRecovery:
		topology.Kind = engine.TopologyPrimaryReplica
		current.Role, current.State, current.LagSeconds = engine.TopologyReplica, "standby", self.replayLagSecs
		if receiver != nil {
			current.State = receiver.status
			if receiver.senderHost != "" {
				current.SyncSource = net.JoinHostPort(receiver.senderHost, strconv.Itoa(receiver.senderPort))
				group.Members = append(group.Members, engine.TopologyMember{ID: "upstream", Address: current.SyncSource,
					Role: engine.TopologyPrimary, State: "primary", Healthy: receiver.status == "streaming"})
			}
		}
		current.Healthy = receiver != nil && receiver.status == "streaming"
		group.Members = append(group.Members, current)
	case len(standbys) > 0:
		topology.Kind = engine.TopologyPrimaryReplica
		group.Members = append(group.Members, current)
		for _, s := range standbys {
			member := engine.TopologyMember{ID: s.name + "@" + s.address, Address: s.address, Role: engine.TopologyReplica,
				State: s.state, Healthy: s.state == "streaming", LagSeconds: s.lagSeconds, SyncSource: self.address,
				Details: []engine.StatEntry{{Key: "sync_state", Label: "Sync state", Value: s.syncState}}}
			if s.lagBytes != nil {
				member.Details = append(member.Details, engine.StatEntry{Key: "replay_lag_bytes", Label: "Replay lag (bytes)", Value: strconv.FormatInt(*s.lagBytes, 10)})
			}
			group.Members = append(group.Members, member)
		}
	default:
		group.Members = append(group.Members, current)
	}
	topology.Groups = []engine.TopologyGroup{group}
	return topology
}

// Topology reads pg_stat_replication on a primary and pg_stat_wal_receiver on a standby.
func (c *Conn) Topology(ctx context.Context) (engine.Topology, error) {
	conn, err := c.live("topology")
	if err != nil {
		return engine.Topology{}, err
	}
	var member bool
	if err := conn.QueryRow(ctx, "SELECT pg_has_role(current_user, 'pg_read_all_stats', 'member')").Scan(&member); err != nil {
		return engine.Topology{}, c.monitorError("check replication grant", "pg_read_all_stats", err)
	}
	if !member {
		return engine.Topology{}, &monitorutil.GrantError{Hint: "pg_read_all_stats"}
	}
	var self serverFacts
	var host, port *string
	err = conn.QueryRow(ctx, `
		SELECT current_setting('server_version'), pg_is_in_recovery(),
		       extract(epoch FROM now() - pg_postmaster_start_time())::bigint,
		       host(inet_server_addr()), inet_server_port()::text,
		       extract(epoch FROM now() - pg_last_xact_replay_timestamp())::float8`).
		Scan(&self.version, &self.inRecovery, &self.uptimeSeconds, &host, &port, &self.replayLagSecs)
	if err != nil {
		return engine.Topology{}, c.monitorError("read server state", "pg_read_all_stats", err)
	}
	if host != nil && port != nil {
		self.address = net.JoinHostPort(*host, *port)
	}
	if self.inRecovery {
		receiver, err := c.readWalReceiver(ctx, conn)
		if err != nil {
			return engine.Topology{}, err
		}
		return buildTopology(self, nil, receiver), nil
	}
	standbys, err := c.readStandbys(ctx, conn)
	if err != nil {
		return engine.Topology{}, err
	}
	return buildTopology(self, standbys, nil), nil
}

func (c *Conn) readStandbys(ctx context.Context, conn *pgx.Conn) ([]standbyRow, error) {
	rows, err := conn.Query(ctx, `
		SELECT coalesce(application_name, ''), coalesce(host(client_addr), ''), coalesce(state, ''), coalesce(sync_state, ''),
		       extract(epoch FROM replay_lag)::float8, pg_wal_lsn_diff(sent_lsn, replay_lsn)::bigint
		  FROM pg_stat_replication
		 ORDER BY application_name, client_addr`)
	if err != nil {
		return nil, c.monitorError("read replication", "pg_read_all_stats", err)
	}
	defer rows.Close()
	var out []standbyRow
	for rows.Next() {
		var s standbyRow
		if err := rows.Scan(&s.name, &s.address, &s.state, &s.syncState, &s.lagSeconds, &s.lagBytes); err != nil {
			return nil, c.monitorError("read replication", "pg_read_all_stats", err)
		}
		out = append(out, s)
	}
	return out, c.monitorError("read replication", "pg_read_all_stats", rows.Err())
}

func (c *Conn) readWalReceiver(ctx context.Context, conn *pgx.Conn) (*walReceiverRow, error) {
	rows, err := conn.Query(ctx, "SELECT coalesce(status, ''), coalesce(sender_host, ''), coalesce(sender_port, 0) FROM pg_stat_wal_receiver")
	if err != nil {
		return nil, c.monitorError("read WAL receiver", "pg_read_all_stats", err)
	}
	defer rows.Close()
	if !rows.Next() {
		return nil, c.monitorError("read WAL receiver", "pg_read_all_stats", rows.Err())
	}
	var r walReceiverRow
	if err := rows.Scan(&r.status, &r.senderHost, &r.senderPort); err != nil {
		return nil, c.monitorError("read WAL receiver", "pg_read_all_stats", err)
	}
	return &r, nil
}
