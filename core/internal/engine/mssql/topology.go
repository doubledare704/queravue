package mssql

import (
	"context"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// Topology reports a standalone server; Availability Groups are out of scope.
func (c *Conn) Topology(ctx context.Context) (engine.Topology, error) {
	conn, err := c.live("read topology")
	if err != nil {
		return engine.Topology{}, err
	}
	var name, version string
	var uptime *uint64
	err = conn.QueryRowContext(ctx, `
		SELECT CONVERT(nvarchar(256), SERVERPROPERTY('ServerName')), CONVERT(nvarchar(128), SERVERPROPERTY('ProductVersion')),
		       (SELECT DATEDIFF(second, create_date, SYSDATETIME()) FROM sys.databases WHERE name = 'tempdb')`).
		Scan(&name, &version, &uptime)
	if err != nil {
		return engine.Topology{}, c.monitorError(ctx, conn, "read topology", "", err)
	}
	return standaloneTopology(name, version, uptime), nil
}

func standaloneTopology(name, version string, uptime *uint64) engine.Topology {
	member := engine.TopologyMember{ID: name, Address: name, Role: engine.TopologyPrimary, State: "online", Healthy: true,
		IsCurrent: true, Version: version, UptimeSeconds: uptime}
	return engine.Topology{Kind: engine.TopologyStandalone, CurrentMemberID: name,
		Groups: []engine.TopologyGroup{{Name: name, Kind: engine.TopologyGroupReplicaSet, Members: []engine.TopologyMember{member}}}}
}
