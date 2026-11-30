package mysql

import (
	"context"
	"database/sql"
	"errors"
	"net"
	"strconv"
	"strings"

	drv "github.com/go-sql-driver/mysql"

	"github.com/doubledare704/queravue/core/internal/engine"
)

const (
	errParseError = 1064
	selfMemberID  = "self"
)

type serverIdentity struct {
	serverID, address, version string
}

func firstOf(row map[string]string, keys ...string) string {
	for _, k := range keys {
		if v, ok := row[k]; ok && v != "" {
			return v
		}
	}
	return ""
}

func buildTopology(self serverIdentity, replicas, status []map[string]string) engine.Topology {
	group := engine.TopologyGroup{Name: "replication", Kind: engine.TopologyGroupReplicaSet}
	current := engine.TopologyMember{ID: selfMemberID, Address: self.address, Version: self.version, Healthy: true,
		IsCurrent: true, Role: engine.TopologyPrimary, State: "source",
		Details: []engine.StatEntry{{Key: "server_id", Label: "Server ID", Value: self.serverID}}}
	if len(status) > 0 {
		current.Role = engine.TopologyReplica
		current.State, current.Healthy, current.LagSeconds, current.SyncSource = replicaState(status[0])
		group.Members = append(group.Members, engine.TopologyMember{ID: "source", Address: current.SyncSource, Role: engine.TopologyPrimary,
			State: "source", Healthy: current.Healthy})
	}
	group.Members = append(group.Members, current)
	for _, r := range replicas {
		host, port := firstOf(r, "host"), firstOf(r, "port")
		address := host
		if host != "" && port != "" {
			address = net.JoinHostPort(host, port)
		}
		id := firstOf(r, "server_id")
		member := engine.TopologyMember{ID: "replica-" + id, Address: address, Role: engine.TopologyReplica, State: "connected", Healthy: true,
			SyncSource: self.address, Details: []engine.StatEntry{{Key: "server_id", Label: "Server ID", Value: id}}}
		group.Members = append(group.Members, member)
	}
	kind := engine.TopologyPrimaryReplica
	if len(status) == 0 && len(replicas) == 0 {
		kind = engine.TopologyStandalone
	}
	return engine.Topology{Kind: kind, Groups: []engine.TopologyGroup{group}, CurrentMemberID: selfMemberID}
}

func replicaState(row map[string]string) (state string, healthy bool, lag *float64, source string) {
	io, sqlThread := firstOf(row, "replica_io_running", "slave_io_running"), firstOf(row, "replica_sql_running", "slave_sql_running")
	healthy = io == "Yes" && sqlThread == "Yes"
	state = "replicating"
	if !healthy {
		state = "stopped (IO " + io + ", SQL " + sqlThread + ")"
	}
	if v, err := strconv.ParseFloat(firstOf(row, "seconds_behind_source", "seconds_behind_master"), 64); err == nil {
		lag = &v
	}
	host, port := firstOf(row, "source_host", "master_host"), firstOf(row, "source_port", "master_port")
	source = host
	if host != "" && port != "" {
		source = net.JoinHostPort(host, port)
	}
	return state, healthy, lag, source
}

// Topology reads SHOW REPLICAS and SHOW REPLICA STATUS.
func (c *Conn) Topology(ctx context.Context) (engine.Topology, error) {
	conn, err := c.live("read topology")
	if err != nil {
		return engine.Topology{}, err
	}
	var self serverIdentity
	var host, port string
	err = conn.QueryRowContext(ctx, "SELECT @@server_id, @@hostname, @@port, @@version").Scan(&self.serverID, &host, &port, &self.version)
	if err != nil {
		return engine.Topology{}, c.monitorError("read server identity", "REPLICATION CLIENT", err)
	}
	self.address = net.JoinHostPort(host, port)
	statusQuery, replicasQuery := "SHOW REPLICA STATUS", "SHOW REPLICAS"
	statusGrant, replicasGrant := "REPLICATION CLIENT", "REPLICATION SLAVE"
	if c.variant == VariantMariaDB {
		replicasQuery = "SHOW SLAVE HOSTS"
		statusGrant, replicasGrant = "REPLICA MONITOR", "REPLICATION MASTER ADMIN"
	}
	status, err := c.readRows(ctx, conn, statusQuery, "SHOW SLAVE STATUS", statusGrant)
	if err != nil {
		return engine.Topology{}, err
	}
	replicas, err := c.readRows(ctx, conn, replicasQuery, "SHOW SLAVE HOSTS", replicasGrant)
	if err != nil {
		return engine.Topology{}, err
	}
	return buildTopology(self, replicas, status), nil
}

func (c *Conn) readRows(ctx context.Context, conn *sql.Conn, query, legacy, grant string) ([]map[string]string, error) {
	var rows []map[string]string
	collect := func(row map[string]string) {
		copied := make(map[string]string, len(row))
		for k, v := range row {
			copied[k] = v
		}
		rows = append(rows, copied)
	}
	err := readMonitorRows(ctx, conn, query, collect)
	var serverErr *drv.MySQLError
	if errors.As(err, &serverErr) && serverErr.Number == errParseError && !strings.EqualFold(query, legacy) {
		err = readMonitorRows(ctx, conn, legacy, collect)
	}
	return rows, c.monitorError("read replication", grant, err)
}
