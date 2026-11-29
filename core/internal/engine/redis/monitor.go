package redis

import (
	"context"
	"strconv"
	"strings"
	"time"

	goredis "github.com/redis/go-redis/v9"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
)

const primaryIOIdle = "redis.primary_io_idle_seconds"

// MetricCatalog describes metrics for the connected Redis or Valkey node.
func (c *Conn) MetricCatalog() []engine.MetricDescriptor {
	return []engine.MetricDescriptor{
		monitorutil.Gauge(engine.MetricConnectionsOpen, "Connected clients", engine.MetricCount, engine.MetricGroupConnections),
		monitorutil.Gauge(engine.MetricConnectionsMax, "Client limit", engine.MetricCount, engine.MetricGroupConnections),
		monitorutil.Counter(engine.MetricOpsPerSec, "Commands processed", engine.MetricGroupThroughput),
		monitorutil.Gauge(engine.MetricCacheHitRatio, "Key lookup hit ratio", engine.MetricPercent, engine.MetricGroupCache),
		monitorutil.Gauge(engine.MetricMemoryUsedBytes, "Used memory", engine.MetricBytes, engine.MetricGroupMemory),
		monitorutil.Gauge(primaryIOIdle, "Time since primary contact", engine.MetricSeconds, engine.MetricGroupReplication),
	}
}

// SampleMetrics reads one INFO response for all metrics.
func (c *Conn) SampleMetrics(ctx context.Context) (engine.MetricSample, error) {
	client, _, err := c.monitorClient(ctx)
	if err != nil {
		return engine.MetricSample{}, err
	}
	info, err := client.Info(ctx).Result()
	if err != nil {
		return engine.MetricSample{}, c.monitorError("sample metrics", "+info", err)
	}
	fields := infoFields(info)
	values := make(map[string]float64)
	for field, key := range map[string]string{
		"connected_clients": engine.MetricConnectionsOpen, "maxclients": engine.MetricConnectionsMax,
		"total_commands_processed": engine.MetricOpsPerSec, "used_memory": engine.MetricMemoryUsedBytes,
		"master_last_io_seconds_ago": primaryIOIdle,
	} {
		monitorutil.Put(values, key, nonNegativeNumber(fields[field]))
	}
	monitorutil.PutHitRatio(values, nonNegativeNumber(fields["keyspace_hits"]), nonNegativeNumber(fields["keyspace_misses"]))
	return engine.MetricSample{Values: values}, nil
}

func nonNegativeNumber(text string) *float64 {
	v, err := strconv.ParseFloat(text, 64)
	if err != nil || v < 0 {
		return nil
	}
	return &v
}

// ListActivity uses blocked-client flags because Redis reports only the last command.
func (c *Conn) ListActivity(ctx context.Context, includeIdle bool) ([]engine.Activity, error) {
	client, node, err := c.monitorClient(ctx)
	if err != nil {
		return nil, err
	}
	list, err := client.ClientList(ctx).Result()
	if err != nil {
		return nil, c.monitorError("list activity", "+client|list", err)
	}
	var result []engine.Activity
	for line := range strings.SplitSeq(list, "\n") {
		fields := make(map[string]string)
		for _, pair := range strings.Fields(line) {
			k, v, ok := strings.Cut(pair, "=")
			if ok {
				fields[k] = v
			}
		}
		blocked := strings.Contains(fields["flags"], "b")
		if fields["id"] == "" || fields["name"] == monitorutil.ApplicationName || !includeIdle && !blocked {
			continue
		}
		a := engine.Activity{ID: fields["id"], User: fields["user"], Client: fields["addr"],
			Database: fields["db"], Cancellable: true, State: "idle"}
		if node != "" {
			a.ID = node + "/" + a.ID
		}
		if blocked {
			a.State, a.Query = "blocked", fields["cmd"]
			if idle := nonNegativeNumber(fields["idle"]); idle != nil {
				duration := time.Duration(*idle * float64(time.Second))
				started := time.Now().Add(-duration)
				a.Duration, a.StartedAt = &duration, &started
			}
		}
		result = append(result, a)
	}
	return result, nil
}

// CancelActivity requires termination because CLIENT KILL closes the connection.
func (c *Conn) CancelActivity(ctx context.Context, id string, terminate bool) error {
	if !terminate {
		return engine.Errorf(engine.KindUnsupported, c.id, "cancel activity", "Redis requires client termination")
	}
	client, node, err := c.monitorClient(ctx)
	if err != nil {
		return err
	}
	if node != "" {
		address, clientID, found := strings.Cut(id, "/")
		if !found || address != node {
			return engine.Errorf(engine.KindNotFound, c.id, "cancel activity", "client node changed")
		}
		id = clientID
	}
	clientID, err := strconv.ParseUint(id, 10, 64)
	if err != nil || clientID == 0 {
		return engine.Errorf(engine.KindNotFound, c.id, "cancel activity", "invalid client ID")
	}
	count, err := client.ClientKillByFilter(ctx, "ID", strconv.FormatUint(clientID, 10), "SKIPME", "YES").Result()
	if err != nil {
		return c.monitorError("cancel activity", "+client|kill", err)
	}
	if count == 0 {
		return engine.Errorf(engine.KindNotFound, c.id, "cancel activity", "client is no longer available")
	}
	return nil
}

func (c *Conn) monitorClient(ctx context.Context) (goredis.UniversalClient, string, error) {
	client, err := c.client(c.topo.defaultDB)
	if err != nil {
		return nil, "", err
	}
	if cluster, ok := client.(*goredis.ClusterClient); ok {
		node, err := cluster.MasterForKey(ctx, monitorutil.ApplicationName)
		if err != nil {
			return nil, "", c.fail("select monitoring node", err)
		}
		return node, node.Options().Addr, nil
	}
	return client, "", nil
}

func (c *Conn) monitorError(op, grant string, err error) error {
	if isServerReply(err) && strings.HasPrefix(err.Error(), "NOPERM") {
		return &monitorutil.GrantError{Hint: grant}
	}
	return c.fail(op, err)
}
