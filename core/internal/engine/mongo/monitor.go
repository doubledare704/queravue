package mongo

import (
	"context"
	"errors"
	"fmt"
	"strconv"
	"strings"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
)

// MetricCatalog describes metrics for the connected MongoDB server.
func (c *Conn) MetricCatalog() []engine.MetricDescriptor {
	return []engine.MetricDescriptor{
		monitorutil.Gauge(engine.MetricConnectionsActive, "Active connections", engine.MetricCount, engine.MetricGroupConnections),
		monitorutil.Gauge(engine.MetricConnectionsOpen, "Open connections", engine.MetricCount, engine.MetricGroupConnections),
		monitorutil.Gauge(engine.MetricConnectionsMax, "Connection limit", engine.MetricCount, engine.MetricGroupConnections),
		monitorutil.Counter(engine.MetricOpsPerSec, "Database operations", engine.MetricGroupThroughput),
		monitorutil.Gauge(engine.MetricMemoryUsedBytes, "Resident server memory", engine.MetricBytes, engine.MetricGroupMemory),
		monitorutil.Gauge(engine.MetricReplicationLagSeconds, "Replica optime lag", engine.MetricSeconds, engine.MetricGroupReplication),
	}
}

// SampleMetrics supplements server status with replica optime lag when available.
func (c *Conn) SampleMetrics(ctx context.Context) (engine.MetricSample, error) {
	client, err := c.live("sample metrics")
	if err != nil {
		return engine.MetricSample{}, err
	}
	db := client.Database("admin")
	var status struct {
		Connections struct {
			Active, Current, Available *float64
		}
		Opcounters map[string]float64
		Mem        struct{ Resident *float64 }
		Repl       struct {
			SetName string `bson:"setName"`
		}
	}
	command := bson.D{{Key: "serverStatus", Value: 1}, {Key: "metrics", Value: 0},
		{Key: "wiredTiger", Value: 0}, {Key: "tcmalloc", Value: 0}, {Key: "locks", Value: 0}}
	if err := db.RunCommand(ctx, command).Decode(&status); err != nil {
		return engine.MetricSample{}, c.monitorError("server status", "clusterMonitor (serverStatus)", err)
	}
	values := make(map[string]float64)
	monitorutil.Put(values, engine.MetricConnectionsActive, status.Connections.Active)
	monitorutil.Put(values, engine.MetricConnectionsOpen, status.Connections.Current)
	if status.Connections.Current != nil && status.Connections.Available != nil {
		values[engine.MetricConnectionsMax] = *status.Connections.Current + *status.Connections.Available
	}
	if status.Mem.Resident != nil {
		values[engine.MetricMemoryUsedBytes] = *status.Mem.Resident * (1 << 20)
	}
	if count, known := sumOpCounters(status.Opcounters); known {
		values[engine.MetricOpsPerSec] = count
	}
	if status.Repl.SetName != "" {
		err = c.sampleReplicaLag(ctx, db, values)
	}
	return engine.MetricSample{Values: values}, err
}

func sumOpCounters(counters map[string]float64) (float64, bool) {
	var count float64
	for _, key := range []string{"insert", "query", "update", "delete", "getmore", "command"} {
		value, known := counters[key]
		if !known {
			return 0, false
		}
		count += value
	}
	return count, true
}

func (c *Conn) sampleReplicaLag(ctx context.Context, db *mongo.Database, values map[string]float64) error {
	var status struct {
		Members []struct {
			State      int
			Health     float64
			OptimeDate time.Time `bson:"optimeDate"`
		}
	}
	if err := db.RunCommand(ctx, bson.D{{Key: "replSetGetStatus", Value: 1}}).Decode(&status); err != nil {
		return c.monitorError("replica status", "clusterMonitor (replSetGetStatus)", err)
	}
	var primary, earliestSecondary time.Time
	for _, member := range status.Members {
		if member.Health != 1 || member.OptimeDate.IsZero() || member.OptimeDate.Unix() == 0 {
			continue
		}
		switch member.State {
		case 1:
			primary = member.OptimeDate
		case 2:
			if earliestSecondary.IsZero() || member.OptimeDate.Before(earliestSecondary) {
				earliestSecondary = member.OptimeDate
			}
		}
	}
	if !primary.IsZero() && !earliestSecondary.IsZero() {
		values[engine.MetricReplicationLagSeconds] = max(0, primary.Sub(earliestSecondary).Seconds())
	}
	return nil
}

// ListActivity falls back to the current user’s operations when cluster-wide access is denied.
func (c *Conn) ListActivity(ctx context.Context, includeIdle bool) ([]engine.Activity, error) {
	client, err := c.live("list activity")
	if err != nil {
		return nil, err
	}
	db := client.Database("admin")
	activities, err := listCurrentOps(ctx, db, includeIdle, true)
	failure := c.monitorError("list activity", "clusterMonitor (inprog)", err)
	var grant *monitorutil.GrantError
	if errors.As(failure, &grant) {
		activities, err = listCurrentOps(ctx, db, includeIdle, false)
		if err != nil {
			return activities, c.monitorError("list activity", "clusterMonitor (inprog)", err)
		}
	}
	return activities, failure
}

func listCurrentOps(ctx context.Context, db *mongo.Database, includeIdle, allUsers bool) ([]engine.Activity, error) {
	pipeline := mongo.Pipeline{
		{{Key: "$currentOp", Value: bson.D{{Key: "allUsers", Value: allUsers}, {Key: "idleConnections", Value: includeIdle}}}},
		{{Key: "$match", Value: bson.D{{Key: "appName", Value: bson.D{{Key: "$ne", Value: monitorutil.ApplicationName}}}}}},
	}
	cursor, err := db.Aggregate(ctx, pipeline)
	if err != nil {
		return nil, fmt.Errorf("aggregate current operations: %w", err)
	}
	defer func() { _ = cursor.Close(ctx) }()
	var result []engine.Activity
	for cursor.Next(ctx) {
		var entry struct {
			OpID         bson.RawValue `bson:"opid"`
			ConnectionID *int64        `bson:"connectionId"`
			Micros       *int64        `bson:"microsecs_running"`
			NS           string        `bson:"ns"`
			Client       string
			RouterClient string `bson:"client_s"`
			Op           string
			Active       bool
			Waiting      bool `bson:"waitingForLock"`
			Command      bson.Raw
			Users        []struct{ User string } `bson:"effectiveUsers"`
		}
		if err := cursor.Decode(&entry); err != nil {
			return result, fmt.Errorf("decode current operation: %w", err)
		}
		a := engine.Activity{Client: entry.Client, State: "idle"}
		if a.Client == "" {
			a.Client = entry.RouterClient
		}
		a.Database, _, _ = strings.Cut(entry.NS, ".")
		if len(entry.Users) > 0 {
			a.User = entry.Users[0].User
		}
		if entry.Active {
			a.State = "active"
		}
		if entry.Waiting {
			a.Wait = "lock"
		}
		a.ID, a.Cancellable = mongoActivityID(entry.OpID, entry.Op, entry.Active)
		if a.ID == "" && entry.ConnectionID != nil {
			a.ID = "idle/" + strconv.FormatInt(*entry.ConnectionID, 10)
		}
		if a.ID == "" || !includeIdle && !entry.Active {
			continue
		}
		if entry.Micros != nil && entry.Active {
			duration := time.Duration(*entry.Micros) * time.Microsecond
			started := time.Now().Add(-duration)
			a.Duration, a.StartedAt = &duration, &started
		}
		if len(entry.Command) != 0 {
			query, err := bson.MarshalExtJSON(entry.Command, false, false)
			if err != nil {
				return result, fmt.Errorf("format current operation: %w", err)
			}
			a.Query = string(query)
		}
		result = append(result, a)
	}
	if err := cursor.Err(); err != nil {
		return result, fmt.Errorf("read current operations: %w", err)
	}
	return result, nil
}

func mongoActivityID(id bson.RawValue, op string, active bool) (string, bool) {
	if number, ok := id.Int32OK(); ok {
		return strconv.FormatInt(int64(number), 10), active
	}
	if number, ok := id.Int64OK(); ok {
		id := strconv.FormatInt(number, 10)
		_, valid := mongoOperationID(id)
		return id, active && valid
	}
	if id, ok := id.StringValueOK(); ok {
		_, valid := mongoOperationID(id)
		return id, active && valid && (op == "query" || op == "getmore" || op == "command")
	}
	return "", false
}

// CancelActivity cancels an operation through killOp.
func (c *Conn) CancelActivity(ctx context.Context, id string, terminate bool) error {
	if terminate {
		return engine.Errorf(engine.KindUnsupported, c.id, "cancel activity", "MongoDB can cancel an operation only")
	}
	opID, ok := mongoOperationID(id)
	if !ok {
		return engine.Errorf(engine.KindNotFound, c.id, "cancel activity", "invalid operation ID")
	}
	client, err := c.live("cancel activity")
	if err != nil {
		return err
	}
	err = client.Database("admin").RunCommand(ctx, bson.D{{Key: "killOp", Value: 1}, {Key: "op", Value: opID}}).Err()
	return c.monitorError("cancel activity", "killop on the cluster resource", err)
}

func mongoOperationID(id string) (any, bool) {
	if shard, number, routed := strings.Cut(id, ":"); routed {
		_, err := strconv.ParseInt(number, 10, 32)
		return id, shard != "" && err == nil
	}
	number, err := strconv.ParseInt(id, 10, 32)
	if err != nil {
		return nil, false
	}
	return int32(number), true
}

func (c *Conn) monitorError(op, grant string, err error) error {
	if err == nil {
		return nil
	}
	failure := relabel(classify(op, err, c.secret), c.id)
	if failure.Code == codeUnauthorized {
		return &monitorutil.GrantError{Hint: grant}
	}
	return failure
}
