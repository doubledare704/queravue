package mongo

import (
	"cmp"
	"context"
	"slices"
	"strconv"
	"strings"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"

	"github.com/doubledare704/queravue/core/internal/engine"
)

const (
	chunkCollectionCap   = 50
	chunkDetailsPerShard = 20
	stateNamePrimary     = 1
)

type helloReply struct {
	Msg               string
	SetName           string `bson:"setName"`
	Me                string
	IsWritablePrimary bool `bson:"isWritablePrimary"`
}

type replStatus struct {
	Set     string
	Members []replStatusMember
}

type replStatusMember struct {
	ID             int32 `bson:"_id"`
	Name           string
	Health         float64
	State          int32
	StateStr       string `bson:"stateStr"`
	Uptime         int64
	OptimeDate     time.Time `bson:"optimeDate"`
	SyncSourceHost string    `bson:"syncSourceHost"`
}

type replConfig struct {
	Members []replConfigMember
}

type replConfigMember struct {
	ID                 int32 `bson:"_id"`
	Host               string
	ArbiterOnly        bool `bson:"arbiterOnly"`
	Hidden             bool
	Priority           float64
	Votes              int32
	SecondaryDelaySecs *int64 `bson:"secondaryDelaySecs"`
	SlaveDelay         *int64 `bson:"slaveDelay"`
}

func memberRole(state int32, cfg replConfigMember) engine.TopologyRole {
	delay := cmp.Or(cfg.SecondaryDelaySecs, cfg.SlaveDelay)
	switch {
	case cfg.ArbiterOnly:
		return engine.TopologyArbiter
	case state == stateNamePrimary:
		return engine.TopologyPrimary
	case delay != nil && *delay > 0:
		return engine.TopologyDelayed
	case cfg.Hidden:
		return engine.TopologyHidden
	}
	return engine.TopologySecondary
}

func buildReplicaSetGroup(status replStatus, config replConfig, currentHost string) (engine.TopologyGroup, string) {
	configByHost := make(map[string]replConfigMember, len(config.Members))
	for _, m := range config.Members {
		configByHost[m.Host] = m
	}
	var primaryOptime time.Time
	hasOptime := func(t time.Time) bool { return t.Unix() > 0 }
	for _, m := range status.Members {
		if m.State == stateNamePrimary && m.Health == 1 {
			primaryOptime = m.OptimeDate
		}
	}
	group := engine.TopologyGroup{Name: status.Set, Kind: engine.TopologyGroupReplicaSet}
	currentID := ""
	for _, m := range status.Members {
		cfg := configByHost[m.Name]
		member := engine.TopologyMember{ID: m.Name, Address: m.Name, Role: memberRole(m.State, cfg), State: m.StateStr,
			Healthy: m.Health == 1, SyncSource: m.SyncSourceHost, IsCurrent: m.Name == currentHost}
		if member.IsCurrent {
			currentID = m.Name
		}
		if m.Health == 1 {
			uptime := uint64(max(m.Uptime, 0))
			member.UptimeSeconds = &uptime
		}
		if m.Health == 1 && hasOptime(primaryOptime) && hasOptime(m.OptimeDate) && m.State != stateNamePrimary {
			lag := max(0, primaryOptime.Sub(m.OptimeDate).Seconds())
			member.LagSeconds = &lag
		}
		if m.State == stateNamePrimary && hasOptime(primaryOptime) {
			zero := 0.0
			member.LagSeconds = &zero
		}
		if _, configured := configByHost[m.Name]; configured {
			priority, votes := cfg.Priority, uint32(max(cfg.Votes, 0))
			member.Priority, member.Votes = &priority, &votes
			member.Details = replicaMemberDetails(cfg)
		}
		group.Members = append(group.Members, member)
	}
	return group, currentID
}

func replicaMemberDetails(cfg replConfigMember) []engine.StatEntry {
	var details []engine.StatEntry
	if cfg.Hidden {
		details = append(details, engine.StatEntry{Key: "hidden", Label: "Hidden", Value: "true"})
	}
	if delay := cmp.Or(cfg.SecondaryDelaySecs, cfg.SlaveDelay); delay != nil && *delay > 0 {
		details = append(details, engine.StatEntry{Key: "delay_secs", Label: "Delay (seconds)", Value: strconv.FormatInt(*delay, 10)})
	}
	return details
}

// Topology reads a replica set, a sharded cluster through mongos, or a standalone server.
func (c *Conn) Topology(ctx context.Context) (engine.Topology, error) {
	client, err := c.live("read topology")
	if err != nil {
		return engine.Topology{}, err
	}
	admin := client.Database("admin")
	var hello helloReply
	if err := admin.RunCommand(ctx, bson.D{{Key: "hello", Value: 1}}).Decode(&hello); err != nil {
		return engine.Topology{}, c.monitorError("read topology", "clusterMonitor", err)
	}
	var topology engine.Topology
	switch {
	case hello.Msg == "isdbgrid":
		topology, err = c.shardedTopology(ctx, client)
	case hello.SetName == "":
		topology = c.standaloneTopology(ctx, admin)
	default:
		topology, err = c.replicaSetTopology(ctx, admin, hello)
	}
	topology.ReadPreference = c.readPreference
	return topology, err
}

func (c *Conn) serverVersion(ctx context.Context, admin *mongo.Database) string {
	var info struct{ Version string }
	if err := admin.RunCommand(ctx, bson.D{{Key: "buildInfo", Value: 1}}).Decode(&info); err != nil {
		return ""
	}
	return info.Version
}

func (c *Conn) standaloneTopology(ctx context.Context, admin *mongo.Database) engine.Topology {
	member := engine.TopologyMember{ID: "standalone", Role: engine.TopologyPrimary, State: "standalone", Healthy: true,
		IsCurrent: true, Version: c.serverVersion(ctx, admin)}
	return engine.Topology{Kind: engine.TopologyStandalone, CurrentMemberID: member.ID,
		Groups: []engine.TopologyGroup{{Name: "standalone", Kind: engine.TopologyGroupReplicaSet, Members: []engine.TopologyMember{member}}}}
}

func (c *Conn) replicaSetTopology(ctx context.Context, admin *mongo.Database, hello helloReply) (engine.Topology, error) {
	group, currentID, err := c.readReplicaSet(ctx, admin, hello.Me)
	if err != nil {
		return engine.Topology{}, err
	}
	if version := c.serverVersion(ctx, admin); version != "" {
		for i := range group.Members {
			if group.Members[i].IsCurrent {
				group.Members[i].Version = version
			}
		}
	}
	return engine.Topology{Kind: engine.TopologyReplicaSet, Groups: []engine.TopologyGroup{group}, CurrentMemberID: currentID}, nil
}

func (c *Conn) readReplicaSet(ctx context.Context, db *mongo.Database, currentHost string) (engine.TopologyGroup, string, error) {
	var status replStatus
	if err := db.RunCommand(ctx, bson.D{{Key: "replSetGetStatus", Value: 1}}).Decode(&status); err != nil {
		return engine.TopologyGroup{}, "", c.monitorError("replica set status", "clusterMonitor (replSetGetStatus)", err)
	}
	var config struct{ Config replConfig }
	if err := db.RunCommand(ctx, bson.D{{Key: "replSetGetConfig", Value: 1}}).Decode(&config); err != nil {
		return engine.TopologyGroup{}, "", c.monitorError("replica set configuration", "clusterMonitor (replSetGetConfig)", err)
	}
	group, currentID := buildReplicaSetGroup(status, config.Config, currentHost)
	return group, currentID, nil
}

type shardInfo struct {
	ID    string `bson:"_id"`
	Host  string
	State int32
}

type routerInfo struct {
	ID      string `bson:"_id"`
	Version string `bson:"mongoVersion"`
	Up      int64
}

type shardedLayout struct {
	shards        []shardInfo
	routers       []routerInfo
	configDB      string
	currentRouter string
	balancerMode  string
	chunks        map[string]map[string]int64
}

func splitReplicaSetHosts(spec string) (string, []string) {
	set, hosts, found := strings.Cut(spec, "/")
	if !found {
		return "", strings.Split(spec, ",")
	}
	return set, strings.Split(hosts, ",")
}

func buildShardedTopology(layout shardedLayout) engine.Topology {
	topology := engine.Topology{Kind: engine.TopologySharded}
	if layout.balancerMode != "" {
		topology.Details = append(topology.Details, engine.StatEntry{Key: "balancer_mode", Label: "Balancer", Value: layout.balancerMode})
	}
	routers := engine.TopologyGroup{Name: "mongos", Kind: engine.TopologyGroupRouters}
	for _, r := range layout.routers {
		up := uint64(max(r.Up, 0))
		member := engine.TopologyMember{ID: r.ID, Address: r.ID, Role: engine.TopologyRouter, State: "router", Healthy: true,
			Version: r.Version, UptimeSeconds: &up, IsCurrent: r.ID == layout.currentRouter}
		if member.IsCurrent {
			topology.CurrentMemberID = r.ID
		}
		routers.Members = append(routers.Members, member)
	}
	if len(routers.Members) > 0 {
		topology.Groups = append(topology.Groups, routers)
	}
	if layout.configDB != "" {
		set, hosts := splitReplicaSetHosts(layout.configDB)
		group := engine.TopologyGroup{Name: set, Kind: engine.TopologyGroupConfig}
		for _, h := range hosts {
			group.Members = append(group.Members, engine.TopologyMember{ID: h, Address: h, Role: engine.TopologyConfig, Healthy: true})
		}
		topology.Groups = append(topology.Groups, group)
	}
	for _, s := range layout.shards {
		_, hosts := splitReplicaSetHosts(s.Host)
		group := engine.TopologyGroup{Name: s.ID, Kind: engine.TopologyGroupShard}
		for _, h := range hosts {
			group.Members = append(group.Members, engine.TopologyMember{ID: h, Address: h, Healthy: true})
		}
		group.Details = shardChunkDetails(layout.chunks[s.ID])
		topology.Groups = append(topology.Groups, group)
	}
	return topology
}

func shardChunkDetails(byNamespace map[string]int64) []engine.StatEntry {
	if len(byNamespace) == 0 {
		return nil
	}
	var total int64
	namespaces := make([]string, 0, len(byNamespace))
	for ns, n := range byNamespace {
		total += n
		namespaces = append(namespaces, ns)
	}
	slices.SortFunc(namespaces, func(a, b string) int {
		return cmp.Or(cmp.Compare(byNamespace[b], byNamespace[a]), strings.Compare(a, b))
	})
	details := []engine.StatEntry{{Key: "chunks", Label: "Chunks", Value: strconv.FormatInt(total, 10)}}
	for _, ns := range namespaces[:min(len(namespaces), chunkDetailsPerShard)] {
		details = append(details, engine.StatEntry{Key: "chunks." + ns, Label: "Chunks in " + ns, Value: strconv.FormatInt(byNamespace[ns], 10)})
	}
	return details
}

func (c *Conn) shardedTopology(ctx context.Context, client *mongo.Client) (engine.Topology, error) {
	admin := client.Database("admin")
	var layout shardedLayout
	var shards struct{ Shards []shardInfo }
	if err := admin.RunCommand(ctx, bson.D{{Key: "listShards", Value: 1}}).Decode(&shards); err != nil {
		return engine.Topology{}, c.monitorError("list shards", "clusterMonitor (listShards)", err)
	}
	layout.shards = shards.Shards
	cursor, err := client.Database("config").Collection("mongos").Find(ctx, bson.D{}, options.Find().SetSort(bson.D{{Key: "_id", Value: 1}}))
	if err != nil {
		return engine.Topology{}, c.monitorError("list routers", "read on config.mongos", err)
	}
	if err := cursor.All(ctx, &layout.routers); err != nil {
		return engine.Topology{}, c.monitorError("list routers", "read on config.mongos", err)
	}
	var status struct{ Host string }
	if admin.RunCommand(ctx, bson.D{{Key: "serverStatus", Value: 1}, {Key: "metrics", Value: 0}}).Decode(&status) == nil {
		layout.currentRouter = status.Host
	}
	var cmdLine struct {
		Parsed struct {
			Net struct {
				Port int32
			}
			Sharding struct {
				ConfigDB string `bson:"configDB"`
			}
		}
	}
	if admin.RunCommand(ctx, bson.D{{Key: "getCmdLineOpts", Value: 1}}).Decode(&cmdLine) == nil {
		layout.configDB = cmdLine.Parsed.Sharding.ConfigDB
		if cmdLine.Parsed.Net.Port != 0 && layout.currentRouter != "" && !strings.Contains(layout.currentRouter, ":") {
			layout.currentRouter += ":" + strconv.Itoa(int(cmdLine.Parsed.Net.Port))
		}
	}
	var balancer struct{ Mode string }
	if admin.RunCommand(ctx, bson.D{{Key: "balancerStatus", Value: 1}}).Decode(&balancer) == nil {
		layout.balancerMode = balancer.Mode
	}
	layout.chunks = c.chunkCounts(ctx, client.Database("config"))
	return buildShardedTopology(layout), nil
}

func (c *Conn) chunkCounts(ctx context.Context, config *mongo.Database) map[string]map[string]int64 {
	namespaces := map[string]string{}
	cursor, err := config.Collection("collections").Find(ctx, bson.D{{Key: "dropped", Value: bson.D{{Key: "$ne", Value: true}}}},
		options.Find().SetLimit(chunkCollectionCap))
	if err != nil {
		return nil
	}
	var collections []struct {
		ID   string        `bson:"_id"`
		UUID bson.RawValue `bson:"uuid"`
	}
	if cursor.All(ctx, &collections) != nil || len(collections) == 0 {
		return nil
	}
	uuids := make(bson.A, 0, len(collections))
	nsList := make(bson.A, 0, len(collections))
	for _, coll := range collections {
		namespaces[chunkKey(coll.UUID, coll.ID)] = coll.ID
		if _, _, ok := coll.UUID.BinaryOK(); ok {
			uuids = append(uuids, coll.UUID)
		} else {
			nsList = append(nsList, coll.ID)
		}
	}
	grouped, err := config.Collection("chunks").Aggregate(ctx, mongo.Pipeline{
		{{Key: "$match", Value: chunkMatchFilter(uuids, nsList)}},
		{{Key: "$group", Value: bson.D{{Key: "_id", Value: bson.D{{Key: "uuid", Value: "$uuid"}, {Key: "ns", Value: "$ns"}, {Key: "shard", Value: "$shard"}}},
			{Key: "n", Value: bson.D{{Key: "$sum", Value: 1}}}}}},
	})
	if err != nil {
		return nil
	}
	var rows []struct {
		ID struct {
			UUID  bson.RawValue `bson:"uuid"`
			NS    string        `bson:"ns"`
			Shard string        `bson:"shard"`
		} `bson:"_id"`
		N int64
	}
	if grouped.All(ctx, &rows) != nil {
		return nil
	}
	out := map[string]map[string]int64{}
	for _, r := range rows {
		ns, known := namespaces[chunkKey(r.ID.UUID, r.ID.NS)]
		if !known {
			continue
		}
		if out[r.ID.Shard] == nil {
			out[r.ID.Shard] = map[string]int64{}
		}
		out[r.ID.Shard][ns] += r.N
	}
	return out
}

func chunkMatchFilter(uuids, nsList bson.A) bson.D {
	switch {
	case len(uuids) > 0 && len(nsList) > 0:
		return bson.D{{Key: "$or", Value: bson.A{
			bson.D{{Key: "uuid", Value: bson.D{{Key: "$in", Value: uuids}}}},
			bson.D{{Key: "ns", Value: bson.D{{Key: "$in", Value: nsList}}}},
		}}}
	case len(uuids) > 0:
		return bson.D{{Key: "uuid", Value: bson.D{{Key: "$in", Value: uuids}}}}
	default:
		return bson.D{{Key: "ns", Value: bson.D{{Key: "$in", Value: nsList}}}}
	}
}

func chunkKey(uuid bson.RawValue, ns string) string {
	if _, data, ok := uuid.BinaryOK(); ok {
		return "uuid:" + string(data)
	}
	return "ns:" + ns
}
