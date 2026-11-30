package mongo

import (
	"context"
	"crypto/sha1" //nolint:gosec // a short stable fingerprint, not a security hash
	"encoding/hex"
	"errors"
	"fmt"
	"strconv"
	"strings"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
)

const (
	profilerSourceName = "Database profiler"
	runningSourceName  = "Running operations"
	profilerEntryLimit = 1000
	profilerHint       = "db.setProfilingLevel(1, { slowms: 100 })"
	profilerRouterHint = "The profiler is configured on each shard; connect to a shard member and run db.setProfilingLevel(1, { slowms: 100 })"
	runningThreshold   = time.Second
)

var profilerSkippedDatabases = map[string]bool{"local": true}

// SlowQuerySources reports the database profiler and running operations.
func (c *Conn) SlowQuerySources(ctx context.Context) ([]engine.SlowQuerySource, error) {
	return monitorutil.ProbeSources(ctx,
		monitorutil.SourceProbe{Kind: engine.SlowQueryProfiler, Name: profilerSourceName, Check: c.probeProfiler},
		monitorutil.SourceProbe{Kind: engine.SlowQueryRunning, Name: runningSourceName, Check: c.probeRunning},
	)
}

func (c *Conn) probeProfiler(ctx context.Context) error {
	names, err := c.profiledDatabases(ctx, "")
	if err != nil {
		return err
	}
	if len(names) == 0 {
		return &monitorutil.UnavailableError{Message: "the profiler is off in every database", Hint: profilerHint}
	}
	return nil
}

func (c *Conn) probeRunning(ctx context.Context) error {
	client, err := c.live("check running operations")
	if err != nil {
		return err
	}
	cursor, err := client.Database("admin").Aggregate(ctx, mongo.Pipeline{
		{{Key: "$currentOp", Value: bson.D{{Key: "allUsers", Value: true}}}}, {{Key: "$limit", Value: 1}}})
	if err != nil {
		return c.monitorError("check running operations", "clusterMonitor (inprog)", err)
	}
	if err := cursor.Close(ctx); err != nil {
		return fmt.Errorf("mongo: close current operations: %w", err)
	}
	return nil
}

func (c *Conn) profiledDatabases(ctx context.Context, only string) ([]string, error) {
	client, err := c.live("read profiler")
	if err != nil {
		return nil, err
	}
	names := []string{only}
	if only == "" {
		names, err = client.ListDatabaseNames(ctx, bson.D{})
		if err != nil {
			return nil, c.monitorError("list databases", "listDatabases", err)
		}
	}
	var profiled []string
	var denied error
	checked := 0
	for _, name := range names {
		if profilerSkippedDatabases[name] {
			continue
		}
		var level struct{ Was int32 }
		err := client.Database(name).RunCommand(ctx, bson.D{{Key: "profile", Value: -1}}).Decode(&level)
		var commandErr mongo.CommandError
		switch {
		case errors.As(err, &commandErr) && commandErr.Code == codeCommandNotFound:
			return nil, &monitorutil.UnavailableError{Message: "the profiler is not available through a router", Hint: profilerRouterHint}
		case err != nil:
			failure := c.monitorError("read profiler level", "dbAdmin on "+name, err)
			var grant *monitorutil.GrantError
			if only != "" || !errors.As(failure, &grant) {
				return nil, failure
			}
			denied = failure
			continue
		case level.Was > 0:
			profiled = append(profiled, name)
		}
		checked++
	}
	if checked == 0 && denied != nil {
		return nil, denied
	}
	return profiled, nil
}

// ListSlowQueries reads profiler entries and long-running operations.
func (c *Conn) ListSlowQueries(ctx context.Context, req engine.SlowQueryRequest) ([]engine.SlowQuery, error) {
	return monitorutil.ReadSlowQueries(ctx, req,
		monitorutil.SlowQueryReader{Kind: engine.SlowQueryProfiler, Read: func(ctx context.Context) ([]engine.SlowQuery, error) {
			return c.readProfiler(ctx, req.Database)
		}},
		monitorutil.SlowQueryReader{Kind: engine.SlowQueryRunning, Read: func(ctx context.Context) ([]engine.SlowQuery, error) {
			return c.readRunning(ctx, req.Database)
		}},
	)
}

type profileEntry struct {
	Op                 string
	NS                 string
	Command            bson.Raw
	Millis             float64
	TS                 time.Time
	User               string
	NReturned          *int64 `bson:"nreturned"`
	DocsExamined       *int64 `bson:"docsExamined"`
	QueryHash          string `bson:"queryHash"`
	PlanCacheShapeHash string `bson:"planCacheShapeHash"`
	QueryShapeHash     string `bson:"queryShapeHash"`
	PlanSummary        string `bson:"planSummary"`
}

func (c *Conn) readProfiler(ctx context.Context, database string) ([]engine.SlowQuery, error) {
	names, err := c.profiledDatabases(ctx, database)
	if err != nil {
		return nil, err
	}
	if len(names) == 0 {
		return nil, &monitorutil.UnavailableError{Message: "the profiler is off", Hint: profilerHint}
	}
	client, err := c.live("read profiler")
	if err != nil {
		return nil, err
	}
	var out []engine.SlowQuery
	for _, name := range names {
		entries, err := c.profileEntries(ctx, client.Database(name))
		if err != nil {
			return nil, err
		}
		out = append(out, groupProfileEntries(name, entries)...)
	}
	return out, nil
}

func (c *Conn) profileEntries(ctx context.Context, db *mongo.Database) ([]profileEntry, error) {
	filter := bson.D{{Key: "ns", Value: bson.D{{Key: "$not", Value: bson.Regex{Pattern: `\.system\.profile$`}}}}}
	cursor, err := db.Collection("system.profile").Find(ctx, filter,
		options.Find().SetSort(bson.D{{Key: "ts", Value: -1}}).SetLimit(profilerEntryLimit))
	if err != nil {
		return nil, c.monitorError("read profiler", "read on system.profile", err)
	}
	defer func() { _ = cursor.Close(ctx) }()
	var entries []profileEntry
	for cursor.Next(ctx) {
		var e profileEntry
		if err := cursor.Decode(&e); err != nil {
			return nil, fmt.Errorf("mongo: decode profiler entry: %w", err)
		}
		entries = append(entries, e)
	}
	return entries, c.monitorError("read profiler", "read on system.profile", cursor.Err())
}

func profileFingerprint(e profileEntry) string {
	for _, hash := range []string{e.QueryHash, e.PlanCacheShapeHash, e.QueryShapeHash} {
		if hash != "" {
			return hash
		}
	}
	sum := sha1.Sum([]byte(e.Op + "|" + e.NS)) //nolint:gosec // see import
	return hex.EncodeToString(sum[:6])
}

func collectionOf(ns string) string {
	_, collection, _ := strings.Cut(ns, ".")
	return collection
}

func commandSample(command bson.Raw) string {
	if len(command) == 0 {
		return ""
	}
	text, err := bson.MarshalExtJSON(command, false, false)
	if err != nil {
		return ""
	}
	return string(text)
}

func groupProfileEntries(database string, entries []profileEntry) []engine.SlowQuery {
	type group struct {
		query   engine.SlowQuery
		slowest float64
		count   uint64
		total   float64
		rows    uint64
		docs    uint64
	}
	groups := map[string]*group{}
	var order []string
	for _, e := range entries {
		key := profileFingerprint(e)
		g := groups[key]
		if g == nil {
			g = &group{query: engine.SlowQuery{Source: engine.SlowQueryProfiler, Fingerprint: key, Database: database,
				Collection: collectionOf(e.NS), Text: strings.TrimSpace(e.Op + " " + e.NS), User: e.User}}
			groups[key] = g
			order = append(order, key)
		}
		g.count++
		g.total += e.Millis
		if e.NReturned != nil {
			g.rows += uint64(max(*e.NReturned, 0))
		}
		if e.DocsExamined != nil {
			g.docs += uint64(max(*e.DocsExamined, 0))
		}
		if g.query.Sample == "" || e.Millis > g.slowest {
			g.slowest = e.Millis
			g.query.Sample = commandSample(e.Command)
			g.query.Details = nil
			if e.PlanSummary != "" {
				g.query.Details = []engine.StatEntry{{Key: "plan_summary", Label: "Plan summary", Value: e.PlanSummary}}
			}
		}
		if !e.TS.IsZero() {
			ts := e.TS
			if g.query.FirstSeen == nil || ts.Before(*g.query.FirstSeen) {
				g.query.FirstSeen = &ts
			}
			if g.query.LastSeen == nil || ts.After(*g.query.LastSeen) {
				g.query.LastSeen = &ts
			}
		}
	}
	out := make([]engine.SlowQuery, 0, len(order))
	for _, key := range order {
		g := groups[key]
		calls, rows, total, mean, slowest := g.count, g.rows, g.total, g.total/float64(g.count), g.slowest
		g.query.Calls, g.query.Rows, g.query.TotalMs, g.query.MeanMs, g.query.MaxMs = &calls, &rows, &total, &mean, &slowest
		g.query.Details = append(g.query.Details, engine.StatEntry{Key: "docs_examined", Label: "Documents examined", Value: strconv.FormatUint(g.docs, 10)})
		out = append(out, g.query)
	}
	return out
}

type currentOpEntry struct {
	OpID    bson.RawValue `bson:"opid"`
	Micros  int64         `bson:"microsecs_running"`
	NS      string        `bson:"ns"`
	Op      string        `bson:"op"`
	Command bson.Raw      `bson:"command"`
	Users   []struct {
		User string
	} `bson:"effectiveUsers"`
	PlanSummary string `bson:"planSummary"`
}

func runningToSlowQuery(e currentOpEntry, now time.Time) engine.SlowQuery {
	database, collection, _ := strings.Cut(e.NS, ".")
	elapsed := float64(e.Micros) / 1000
	started := now.Add(-time.Duration(e.Micros) * time.Microsecond)
	one := uint64(1)
	q := engine.SlowQuery{Source: engine.SlowQueryRunning, Fingerprint: rawValueText(e.OpID), Database: database, Collection: collection,
		Text: strings.TrimSpace(e.Op + " " + e.NS), Sample: commandSample(e.Command),
		Calls: &one, TotalMs: &elapsed, MeanMs: &elapsed, MaxMs: &elapsed, FirstSeen: &started, LastSeen: &started}
	if len(e.Users) > 0 {
		q.User = e.Users[0].User
	}
	if e.PlanSummary != "" {
		q.Details = []engine.StatEntry{{Key: "plan_summary", Label: "Plan summary", Value: e.PlanSummary}}
	}
	return q
}

func rawValueText(v bson.RawValue) string {
	if n, ok := v.Int32OK(); ok {
		return strconv.FormatInt(int64(n), 10)
	}
	if n, ok := v.Int64OK(); ok {
		return strconv.FormatInt(n, 10)
	}
	if s, ok := v.StringValueOK(); ok {
		return s
	}
	return ""
}

func (c *Conn) readRunning(ctx context.Context, database string) ([]engine.SlowQuery, error) {
	client, err := c.live("read running operations")
	if err != nil {
		return nil, err
	}
	admin := client.Database("admin")
	queries, err := c.currentOpQueries(ctx, admin, database, true)
	var commandErr mongo.CommandError
	if errors.As(err, &commandErr) && commandErr.Code == codeUnauthorized {
		queries, err = c.currentOpQueries(ctx, admin, database, false)
	}
	return queries, c.monitorError("read running operations", "clusterMonitor (inprog)", err)
}

func (c *Conn) currentOpQueries(ctx context.Context, admin *mongo.Database, database string, allUsers bool) ([]engine.SlowQuery, error) {
	namespace := bson.D{{Key: "$exists", Value: true}, {Key: "$ne", Value: ""}}
	if database != "" {
		namespace = bson.D{{Key: "$regex", Value: "^" + regexQuote(database) + `\.`}}
	}
	match := bson.D{
		{Key: "active", Value: true},
		{Key: "ns", Value: namespace},
		{Key: "microsecs_running", Value: bson.D{{Key: "$gte", Value: runningThreshold.Microseconds()}}},
		{Key: "appName", Value: bson.D{{Key: "$ne", Value: monitorutil.ApplicationName}}},
	}
	cursor, err := admin.Aggregate(ctx, mongo.Pipeline{
		{{Key: "$currentOp", Value: bson.D{{Key: "allUsers", Value: allUsers}}}},
		{{Key: "$match", Value: match}},
		{{Key: "$limit", Value: profilerEntryLimit}},
	})
	if err != nil {
		return nil, fmt.Errorf("mongo: aggregate current operations: %w", err)
	}
	defer func() { _ = cursor.Close(ctx) }()
	var out []engine.SlowQuery
	now := time.Now()
	for cursor.Next(ctx) {
		var e currentOpEntry
		if err := cursor.Decode(&e); err != nil {
			return nil, fmt.Errorf("mongo: decode current operation: %w", err)
		}
		out = append(out, runningToSlowQuery(e, now))
	}
	if err := cursor.Err(); err != nil {
		return nil, fmt.Errorf("mongo: read current operations: %w", err)
	}
	return out, nil
}

func regexQuote(s string) string {
	return strings.NewReplacer(`\`, `\\`, `.`, `\.`, `*`, `\*`, `+`, `\+`, `?`, `\?`, `(`, `\(`, `)`, `\)`,
		`[`, `\[`, `]`, `\]`, `{`, `\{`, `}`, `\}`, `|`, `\|`, `^`, `\^`, `$`, `\$`).Replace(s)
}
