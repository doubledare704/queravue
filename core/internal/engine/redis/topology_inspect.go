package redis

import (
	"context"
	"net"
	"slices"
	"strconv"
	"strings"

	goredis "github.com/redis/go-redis/v9"

	"github.com/doubledare704/queravue/core/internal/engine"
)

const (
	unknownSubcommand = "unknown subcommand"
	shardNamePrefix   = 8
)

func parseInfo(text string) map[string]string {
	out := map[string]string{}
	for line := range strings.SplitSeq(text, "\n") {
		line = strings.TrimSpace(line)
		if key, value, ok := strings.Cut(line, ":"); ok && !strings.HasPrefix(line, "#") {
			out[key] = value
		}
	}
	return out
}

func slotRangeText(ranges []goredis.SlotRange) string {
	parts := make([]string, 0, len(ranges))
	for _, r := range ranges {
		if r.Start == r.End {
			parts = append(parts, strconv.FormatInt(r.Start, 10))
		} else {
			parts = append(parts, strconv.FormatInt(r.Start, 10)+"-"+strconv.FormatInt(r.End, 10))
		}
	}
	return strings.Join(parts, ",")
}

func buildClusterTopology(shards []goredis.ClusterShard, currentAddr string) engine.Topology {
	topology := engine.Topology{Kind: engine.TopologyRedisCluster}
	for _, shard := range shards {
		master := ""
		group := engine.TopologyGroup{Kind: engine.TopologyGroupShard}
		for _, n := range shard.Nodes {
			port := n.Port
			if port == 0 {
				port = n.TLSPort
			}
			address := net.JoinHostPort(cmpOr(n.IP, n.Endpoint, n.Hostname), strconv.FormatInt(port, 10))
			member := engine.TopologyMember{ID: n.ID, Address: address, Role: engine.TopologyReplica, State: n.Health,
				Healthy: n.Health == "online", IsCurrent: address == currentAddr,
				Details: []engine.StatEntry{{Key: "replication_offset", Label: "Replication offset", Value: strconv.FormatInt(n.ReplicationOffset, 10)}}}
			if n.Role == "master" {
				member.Role = engine.TopologyPrimary
				master = n.ID
			}
			if member.IsCurrent {
				topology.CurrentMemberID = n.ID
			}
			group.Members = append(group.Members, member)
		}
		slices.SortStableFunc(group.Members, func(a, b engine.TopologyMember) int {
			return roleRank(a.Role) - roleRank(b.Role)
		})
		for i := range group.Members {
			if group.Members[i].Role == engine.TopologyReplica {
				group.Members[i].SyncSource = addressOf(group.Members, master)
			}
		}
		group.Name = "shard " + master[:min(len(master), shardNamePrefix)]
		group.Details = []engine.StatEntry{{Key: "slots", Label: "Slots", Value: slotRangeText(shard.Slots)}}
		topology.Groups = append(topology.Groups, group)
	}
	return topology
}

func roleRank(r engine.TopologyRole) int {
	if r == engine.TopologyPrimary {
		return 0
	}
	return 1
}

func addressOf(members []engine.TopologyMember, id string) string {
	for _, m := range members {
		if m.ID == id {
			return m.Address
		}
	}
	return ""
}

func cmpOr(values ...string) string {
	for _, v := range values {
		if v != "" {
			return v
		}
	}
	return ""
}

func parseClusterNodes(text string) ([]goredis.ClusterShard, string) {
	type nodeLine struct {
		node  goredis.Node
		slots []goredis.SlotRange
		of    string
	}
	var lines []nodeLine
	myself := ""
	for raw := range strings.SplitSeq(text, "\n") {
		fields := strings.Fields(raw)
		if len(fields) < 8 {
			continue
		}
		address, _, _ := strings.Cut(fields[1], "@")
		host, port, err := net.SplitHostPort(address)
		if err != nil {
			continue
		}
		portNumber, _ := strconv.ParseInt(port, 10, 64)
		flags := strings.Split(fields[2], ",")
		role := "replica"
		if slices.Contains(flags, "master") {
			role = "master"
		}
		health := "online"
		if slices.Contains(flags, "fail") || slices.Contains(flags, "fail?") || fields[7] != "connected" {
			health = "failed"
		}
		line := nodeLine{node: goredis.Node{ID: fields[0], IP: host, Port: portNumber, Role: role, Health: health}}
		if slices.Contains(flags, "myself") {
			myself = net.JoinHostPort(host, port)
		}
		if fields[3] != "-" {
			line.of = fields[3]
		}
		for _, slot := range fields[8:] {
			if strings.HasPrefix(slot, "[") {
				continue
			}
			start, end, _ := strings.Cut(slot, "-")
			s, errStart := strconv.ParseInt(start, 10, 64)
			e, errEnd := strconv.ParseInt(cmpOr(end, start), 10, 64)
			if errStart == nil && errEnd == nil {
				line.slots = append(line.slots, goredis.SlotRange{Start: s, End: e})
			}
		}
		lines = append(lines, line)
	}
	var shards []goredis.ClusterShard
	index := map[string]int{}
	for _, l := range lines {
		if l.node.Role == "master" {
			index[l.node.ID] = len(shards)
			shards = append(shards, goredis.ClusterShard{Slots: l.slots, Nodes: []goredis.Node{l.node}})
		}
	}
	for _, l := range lines {
		if i, ok := index[l.of]; ok && l.node.Role != "master" {
			shards[i].Nodes = append(shards[i].Nodes, l.node)
		}
	}
	return shards, myself
}

func buildReplicationTopology(info map[string]string, selfAddr string) engine.Topology {
	const selfID = "self"
	self := engine.TopologyMember{ID: selfID, Address: selfAddr, Role: engine.TopologyPrimary, State: "master", Healthy: true, IsCurrent: true}
	group := engine.TopologyGroup{Name: "replication", Kind: engine.TopologyGroupReplicaSet}
	topology := engine.Topology{Kind: engine.TopologyStandalone, CurrentMemberID: selfID}
	if info["role"] == "slave" {
		topology.Kind = engine.TopologyPrimaryReplica
		self.Role = engine.TopologyReplica
		self.State = "link " + info["master_link_status"]
		self.Healthy = info["master_link_status"] == "up"
		self.SyncSource = net.JoinHostPort(info["master_host"], info["master_port"])
		if seconds, err := strconv.ParseFloat(info["master_last_io_seconds_ago"], 64); err == nil && seconds >= 0 {
			self.LagSeconds = &seconds
		}
		group.Members = append(group.Members, engine.TopologyMember{ID: "master", Address: self.SyncSource, Role: engine.TopologyPrimary,
			State: "master", Healthy: self.Healthy})
		group.Members = append(group.Members, self)
		topology.Groups = []engine.TopologyGroup{group}
		return topology
	}
	group.Members = append(group.Members, self)
	for i := 0; ; i++ {
		line, ok := info["slave"+strconv.Itoa(i)]
		if !ok {
			break
		}
		fields := map[string]string{}
		for pair := range strings.SplitSeq(line, ",") {
			if k, v, found := strings.Cut(pair, "="); found {
				fields[k] = v
			}
		}
		member := engine.TopologyMember{ID: "replica-" + strconv.Itoa(i), Address: net.JoinHostPort(fields["ip"], fields["port"]),
			Role: engine.TopologyReplica, State: fields["state"], Healthy: fields["state"] == "online", SyncSource: selfAddr,
			Details: []engine.StatEntry{{Key: "replication_offset", Label: "Replication offset", Value: fields["offset"]}}}
		if lag, err := strconv.ParseFloat(fields["lag"], 64); err == nil {
			member.LagSeconds = &lag
		}
		group.Members = append(group.Members, member)
		topology.Kind = engine.TopologyPrimaryReplica
	}
	topology.Groups = []engine.TopologyGroup{group}
	return topology
}

func sentinelAddress(row map[string]string) string {
	return net.JoinHostPort(row["ip"], row["port"])
}

func buildSentinelTopology(masterName string, master map[string]string, replicas, sentinels []map[string]string, queried string) engine.Topology {
	group := engine.TopologyGroup{Name: masterName, Kind: engine.TopologyGroupReplicaSet}
	masterAddress := sentinelAddress(master)
	group.Members = append(group.Members, engine.TopologyMember{ID: masterAddress, Address: masterAddress, Role: engine.TopologyPrimary,
		State: cmpOr(master["flags"], "master"), Healthy: !flagged(master["flags"], "s_down", "o_down"),
		Details: []engine.StatEntry{{Key: "quorum", Label: "Quorum", Value: master["quorum"]}}})
	for _, r := range replicas {
		member := engine.TopologyMember{ID: sentinelAddress(r), Address: sentinelAddress(r), Role: engine.TopologyReplica,
			State: cmpOr(r["flags"], "slave"), SyncSource: masterAddress,
			Healthy: !flagged(r["flags"], "s_down", "o_down", "disconnected") && r["master-link-status"] != "err",
			Details: []engine.StatEntry{{Key: "replication_offset", Label: "Replication offset", Value: r["slave-repl-offset"]}}}
		if priority, err := strconv.ParseFloat(r["slave-priority"], 64); err == nil {
			member.Priority = &priority
		}
		group.Members = append(group.Members, member)
	}
	peers := engine.TopologyGroup{Name: "sentinels", Kind: engine.TopologyGroupSentinels}
	peers.Members = append(peers.Members, engine.TopologyMember{ID: queried, Address: queried, Role: engine.TopologySentinelNode,
		State: "sentinel", Healthy: true, IsCurrent: true})
	for _, s := range sentinels {
		peers.Members = append(peers.Members, engine.TopologyMember{ID: sentinelAddress(s), Address: sentinelAddress(s), Role: engine.TopologySentinelNode,
			State: cmpOr(s["flags"], "sentinel"), Healthy: !flagged(s["flags"], "s_down", "o_down")})
	}
	return engine.Topology{Kind: engine.TopologySentinel, Groups: []engine.TopologyGroup{group, peers}, CurrentMemberID: queried,
		Details: []engine.StatEntry{{Key: "master_name", Label: "Master name", Value: masterName}}}
}

func flagged(flags string, names ...string) bool {
	return slices.ContainsFunc(strings.Split(flags, ","), func(f string) bool { return slices.Contains(names, f) })
}

// Topology reads cluster shards, Sentinel groups or replication state, by connection mode.
func (c *Conn) Topology(ctx context.Context) (engine.Topology, error) {
	switch c.topo.mode {
	case ModeCluster:
		return c.clusterTopology(ctx)
	case ModeSentinel:
		return c.sentinelTopology(ctx)
	}
	return c.replicationTopology(ctx)
}

func (c *Conn) clusterTopology(ctx context.Context) (engine.Topology, error) {
	client, node, err := c.monitorClient(ctx)
	if err != nil {
		return engine.Topology{}, err
	}
	shards, err := client.ClusterShards(ctx).Result()
	if err == nil {
		return buildClusterTopology(shards, node), nil
	}
	if !strings.Contains(strings.ToLower(err.Error()), unknownSubcommand) && !isServerReply(err) {
		return engine.Topology{}, c.monitorError("read cluster shards", "+cluster|shards", err)
	}
	text, err := client.ClusterNodes(ctx).Result()
	if err != nil {
		return engine.Topology{}, c.monitorError("read cluster nodes", "+cluster|nodes", err)
	}
	parsed, myself := parseClusterNodes(text)
	return buildClusterTopology(parsed, cmpOr(myself, node)), nil
}

func (c *Conn) replicationTopology(ctx context.Context) (engine.Topology, error) {
	client, err := c.client(c.topo.defaultDB)
	if err != nil {
		return engine.Topology{}, err
	}
	text, err := client.Info(ctx, "replication").Result()
	if err != nil {
		return engine.Topology{}, c.monitorError("read replication", "+info", err)
	}
	return buildReplicationTopology(parseInfo(text), c.topo.addrs[0]), nil
}

func (c *Conn) sentinelTopology(ctx context.Context) (engine.Topology, error) {
	var failure error
	for _, addr := range c.topo.addrs {
		sentinel := goredis.NewSentinelClient(&goredis.Options{Addr: addr, Username: c.topo.username, Password: c.secret.Reveal(),
			Protocol: 3, Dialer: c.dial, DisableIdentity: true, DialTimeout: dialTimeout, ReadTimeout: ioTimeout, WriteTimeout: ioTimeout, PoolSize: 1})
		topology, err := c.readSentinel(ctx, sentinel, addr)
		_ = sentinel.Close()
		if err == nil {
			return topology, nil
		}
		failure = err
	}
	return engine.Topology{}, failure
}

func (c *Conn) readSentinel(ctx context.Context, sentinel *goredis.SentinelClient, addr string) (engine.Topology, error) {
	name := c.topo.masterName
	master, err := sentinel.Master(ctx, name).Result()
	if err != nil {
		return engine.Topology{}, c.monitorError("read Sentinel master", "+sentinel|master", err)
	}
	replicas, err := sentinel.Replicas(ctx, name).Result()
	if err != nil {
		return engine.Topology{}, c.monitorError("read Sentinel replicas", "+sentinel|replicas", err)
	}
	sentinels, err := sentinel.Sentinels(ctx, name).Result()
	if err != nil {
		return engine.Topology{}, c.monitorError("read Sentinel peers", "+sentinel|sentinels", err)
	}
	return buildSentinelTopology(name, master, replicas, sentinels, addr), nil
}
