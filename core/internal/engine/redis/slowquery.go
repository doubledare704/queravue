package redis

import (
	"context"
	"errors"
	"strconv"
	"strings"
	"sync"
	"time"

	goredis "github.com/redis/go-redis/v9"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
)

const (
	slowlogSourceName  = "SLOWLOG"
	slowlogEntryLimit  = 128
	slowlogEnableHint  = "CONFIG SET slowlog-log-slower-than 10000"
	slowlogDisabledMsg = "the slow log is disabled"
)

// SlowQuerySources reports SLOWLOG.
func (c *Conn) SlowQuerySources(ctx context.Context) ([]engine.SlowQuerySource, error) {
	return monitorutil.ProbeSources(ctx, monitorutil.SourceProbe{Kind: engine.SlowQuerySlowlog, Name: slowlogSourceName, Check: c.probeSlowlog})
}

func (c *Conn) probeSlowlog(ctx context.Context) error {
	client, _, err := c.monitorClient(ctx)
	if err != nil {
		return err
	}
	if err := client.SlowLogGet(ctx, 1).Err(); err != nil {
		return c.monitorError("check slow log", "+slowlog|get", err)
	}
	return slowlogDisabled(ctx, client)
}

func slowlogDisabled(ctx context.Context, client goredis.Cmdable) error {
	threshold, err := client.ConfigGet(ctx, "slowlog-log-slower-than").Result()
	if err != nil {
		return nil
	}
	if value, parseErr := strconv.ParseInt(threshold["slowlog-log-slower-than"], 10, 64); parseErr == nil && value < 0 {
		return &monitorutil.UnavailableError{Message: slowlogDisabledMsg, Hint: slowlogEnableHint}
	}
	return nil
}

// ListSlowQueries reads SLOWLOG from every master of a cluster, otherwise from the connected node.
func (c *Conn) ListSlowQueries(ctx context.Context, req engine.SlowQueryRequest) ([]engine.SlowQuery, error) {
	return monitorutil.ReadSlowQueries(ctx, req, monitorutil.SlowQueryReader{Kind: engine.SlowQuerySlowlog, Read: c.readSlowlog})
}

func (c *Conn) readSlowlog(ctx context.Context) ([]engine.SlowQuery, error) {
	root, err := c.client(c.topo.defaultDB)
	if err != nil {
		return nil, err
	}
	if err := slowlogDisabled(ctx, root); err != nil {
		return nil, err
	}
	cluster, isCluster := root.(*goredis.ClusterClient)
	if !isCluster {
		return c.slowlogOf(ctx, root, "")
	}
	var mu sync.Mutex
	var all []engine.SlowQuery
	var failures []error
	succeeded := 0
	err = cluster.ForEachMaster(ctx, func(ctx context.Context, node *goredis.Client) error {
		rows, err := c.slowlogOf(ctx, node, node.Options().Addr)
		mu.Lock()
		defer mu.Unlock()
		if err != nil {
			failures = append(failures, err)
			return nil
		}
		succeeded++
		all = append(all, rows...)
		return nil
	})
	if err != nil {
		return nil, c.fail("read slow log", err)
	}
	if succeeded == 0 && len(failures) > 0 {
		return nil, errors.Join(failures...)
	}
	return all, nil
}

func (c *Conn) slowlogOf(ctx context.Context, client goredis.Cmdable, node string) ([]engine.SlowQuery, error) {
	entries, err := client.SlowLogGet(ctx, slowlogEntryLimit).Result()
	if err != nil {
		return nil, c.monitorError("read slow log", "+slowlog|get", err)
	}
	out := make([]engine.SlowQuery, 0, len(entries))
	for _, e := range entries {
		out = append(out, slowlogEntryToSlowQuery(e, node))
	}
	return out, nil
}

func slowlogEntryToSlowQuery(e goredis.SlowLog, node string) engine.SlowQuery {
	ms := float64(e.Duration) / float64(time.Millisecond)
	one := uint64(1)
	at := e.Time
	id := strconv.FormatInt(e.ID, 10)
	text := strings.Join(e.Args, " ")
	q := engine.SlowQuery{Source: engine.SlowQuerySlowlog, Fingerprint: id, Text: text, Sample: text,
		Calls: &one, TotalMs: &ms, MeanMs: &ms, MaxMs: &ms, FirstSeen: &at, LastSeen: &at}
	if node != "" {
		q.Fingerprint = node + "/" + id
		q.Details = append(q.Details, engine.StatEntry{Key: "node", Label: "Node", Value: node})
	}
	if e.ClientAddr != "" {
		q.Details = append(q.Details, engine.StatEntry{Key: "client_addr", Label: "Client address", Value: e.ClientAddr})
	}
	if e.ClientName != "" {
		q.Details = append(q.Details, engine.StatEntry{Key: "client_name", Label: "Client name", Value: e.ClientName})
	}
	return q
}
