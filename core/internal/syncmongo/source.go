package syncmongo

import (
	"context"
	"encoding/base64"
	"fmt"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"

	"github.com/doubledare704/queravue/core/internal/changesource"
)

const (
	maxChanges    = 1000
	maxBatchBytes = 8 << 20
)

// Source reads a database-level or deployment-level change stream.
type Source struct {
	client       *mongo.Client
	close        func()
	verifyTarget func(context.Context, replicaInfo) error
}

var _ changesource.Source = (*Source)(nil)

type replicaInfo struct {
	SetName string   `bson:"setName"`
	Hosts   []string `bson:"hosts"`
}

func replica(ctx context.Context, client *mongo.Client) (replicaInfo, error) {
	var info replicaInfo
	err := client.Database("admin").RunCommand(ctx, bson.D{{Key: "hello", Value: 1}}).Decode(&info)
	return info, safeError(err)
}

// Preflight checks replica-set topology without opening the stream.
func (s *Source) Preflight(ctx context.Context, spec changesource.Spec) (changesource.Report, error) {
	info, err := replica(ctx, s.client)
	if err != nil {
		return changesource.Report{}, err
	}
	report := changesource.Report{Checks: []changesource.Check{{Name: "replica_set", Failed: info.SetName == "", Message: "Change streams require a replica set.", Fix: "Use a replica-set connection."}}, WillCreate: []string{"A change stream on the selected source collections."}}
	if info.SetName == "" {
		return report, nil
	}
	if s.verifyTarget != nil {
		if err := s.verifyTarget(ctx, info); err != nil {
			return report, err
		}
	}
	if len(spec.Tables) == 0 {
		return report, invalid("select a collection")
	}
	report.Checks = append(report.Checks, changesource.Check{Name: "change_stream", Warning: true, Message: "Starting sync requires find and changeStream privileges on the watched scope."})
	return report, nil
}

type cursorCloser interface{ Close(context.Context) error }

func closeCursor(ctx context.Context, c cursorCloser) {
	closeCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), 3*time.Second)
	defer cancel()
	_ = c.Close(closeCtx)
}

func (s *Source) watch(ctx context.Context, spec changesource.Spec, from bson.Raw, snapshot bool) (*mongo.ChangeStream, error) {
	if len(spec.Tables) == 0 {
		return nil, invalid("select a collection")
	}
	db := spec.Tables[0].Schema
	oneDB := true
	dbNames := bson.A{}
	seen := map[string]bool{}
	names := bson.A{}
	for _, t := range spec.Tables {
		if !seen[t.Schema] {
			dbNames = append(dbNames, t.Schema)
			seen[t.Schema] = true
		}
		if t.Schema != db {
			oneDB = false
		}
		names = append(names, tableFilter(t), bson.D{{Key: "to.db", Value: t.Schema}, {Key: "to.coll", Value: t.Name}})
	}
	names = append(names, bson.D{{Key: "operationType", Value: "dropDatabase"}, {Key: "ns.db", Value: bson.D{{Key: "$in", Value: dbNames}}}}, bson.D{{Key: "operationType", Value: "invalidate"}})
	pipeline := mongo.Pipeline{bson.D{{Key: "$match", Value: bson.D{{Key: "$or", Value: names}}}}}
	opts := options.ChangeStream().SetFullDocument(options.UpdateLookup).SetMaxAwaitTime(250 * time.Millisecond)
	if snapshot {
		opts.SetBatchSize(0)
	} else {
		opts.SetBatchSize(256)
	}
	if from != nil {
		opts.SetResumeAfter(from)
	}
	var cs *mongo.ChangeStream
	var err error
	if oneDB {
		cs, err = s.client.Database(db).Watch(ctx, pipeline, opts)
	} else {
		cs, err = s.client.Watch(ctx, pipeline, opts)
	}
	return cs, safeError(err)
}

func encode(raw bson.Raw) changesource.Checkpoint {
	return changesource.Checkpoint(base64.RawStdEncoding.EncodeToString(raw))
}
func decode(cp changesource.Checkpoint) (bson.Raw, error) {
	data, err := base64.RawStdEncoding.DecodeString(string(cp))
	if err != nil || bson.Raw(data).Validate() != nil || len(data) < 6 {
		return nil, changesource.ErrRecopyRequired
	}
	return bson.Raw(data), nil
}

// Snapshot captures an idle resume token before the copy begins.
func (s *Source) Snapshot(ctx context.Context, spec changesource.Spec) (changesource.Snapshot, error) {
	cs, err := s.watch(ctx, spec, nil, true)
	if err != nil {
		return changesource.Snapshot{}, err
	}
	defer closeCursor(ctx, cs)
	if len(cs.ResumeToken()) == 0 {
		return changesource.Snapshot{}, invalid("source did not supply an initial resume token")
	}
	return changesource.Snapshot{Start: encode(cs.ResumeToken()), Handle: spec.Handle}, nil
}

type streamEvent struct {
	Op string `bson:"operationType"`
	NS struct {
		Database   string `bson:"db"`
		Collection string `bson:"coll"`
	} `bson:"ns"`
	Time     bson.Timestamp `bson:"clusterTime"`
	Session  bson.Raw       `bson:"lsid"`
	Txn      *int64         `bson:"txnNumber"`
	Document bson.Raw       `bson:"fullDocument"`
	Key      bson.Raw       `bson:"documentKey"`
}

func (ev *streamEvent) change() (changesource.Change, bool, error) {
	c := changesource.Change{Table: changesource.Table{Schema: ev.NS.Database, Name: ev.NS.Collection}}
	switch ev.Op {
	case "drop", "rename", "dropDatabase", "invalidate":
		return c, false, changesource.ErrSchemaDrift
	case "delete":
		c.Op = changesource.OpDelete
	case "insert":
		c.Op = changesource.OpInsert
	case "replace", "update":
		c.Op = changesource.OpUpdate
	default:
		return c, false, nil
	}
	id, err := ev.Key.LookupErr("_id")
	if err != nil {
		return c, false, changesource.ErrSchemaDrift
	}
	c.Key = map[string]any{"_id": id}
	if c.Op != changesource.OpDelete {
		if len(ev.Document) == 0 && ev.Op == "update" {
			return c, false, nil
		}
		c.Row, err = rawFields(ev.Document)
		if err != nil {
			return c, false, err
		}
	}
	return c, true, nil
}

func rawFields(raw bson.Raw) (map[string]any, error) {
	elems, err := raw.Elements()
	if err != nil {
		return nil, changesource.ErrSchemaDrift
	}
	row := make(map[string]any, len(elems))
	for _, el := range elems {
		k := el.Key()
		if _, dup := row[k]; dup {
			return nil, changesource.ErrSchemaDrift
		}
		row[k] = el.Value()
	}
	if _, ok := row["_id"]; !ok {
		return nil, changesource.ErrSchemaDrift
	}
	return row, nil
}

// Stream groups events in commit order and marks safe resume boundaries.
func (s *Source) Stream(ctx context.Context, spec changesource.Spec, from changesource.Checkpoint, emit func(changesource.Transaction) error) error {
	token, err := decode(from)
	if err != nil {
		return err
	}
	cs, err := s.watch(ctx, spec, token, false)
	if err != nil {
		return err
	}
	defer closeCursor(ctx, cs)
	var group changesource.Transaction
	var ts bson.Timestamp
	size := 0
	flush := func(end changesource.Checkpoint) error {
		group.End = end
		group.Bytes = size
		if err := emit(group); err != nil {
			return err
		}
		group = changesource.Transaction{}
		size = 0
		return nil
	}
	last := from
	for {
		if !cs.TryNext(ctx) {
			if err := cs.Err(); err != nil {
				return safeError(err)
			}
			if ctx.Err() != nil {
				return fmt.Errorf("mongo sync: read stream: %w", ctx.Err())
			}
			if cs.ID() == 0 {
				return changesource.ErrSchemaDrift
			}
			cp := encode(cs.ResumeToken())
			if cp != "" && (group.End != "" || cp != last) {
				if err := flush(cp); err != nil {
					return err
				}
				last = cp
			}
			continue
		}
		var ev streamEvent
		if err := bson.Unmarshal(cs.Current, &ev); err != nil {
			return changesource.ErrSchemaDrift
		}
		if group.End != "" && ev.Time != ts {
			last = group.End
			if err := flush(last); err != nil {
				return err
			}
		}
		if len(group.Changes) > 0 && (len(group.Changes) >= maxChanges || size+len(cs.Current) > maxBatchBytes) {
			if err := flush(""); err != nil {
				return err
			}
		}
		change, include, err := ev.change()
		if err != nil {
			return err
		}
		ts = ev.Time
		group.CommitTime = time.Unix(int64(ts.T), 0)
		if include {
			group.Changes = append(group.Changes, change)
			size += len(cs.Current)
		}
		group.End = encode(cs.ResumeToken())
		if ev.Txn == nil {
			last = group.End
			if err := flush(last); err != nil {
				return err
			}
		}
	}
}

// Acknowledge is a no-op because MongoDB resumes from a client-held token.
func (*Source) Acknowledge(context.Context, changesource.Spec, changesource.Checkpoint) error {
	return nil
}

// RetainedBytes is zero because MongoDB keeps no oplog history on behalf of this job.
func (*Source) RetainedBytes(context.Context, changesource.Spec) (uint64, error) { return 0, nil }

// Drop has no server-side resource to remove after the stream closes.
func (*Source) Drop(context.Context, changesource.Spec) error { return nil }

// Close releases both saved connections through their owners.
func (s *Source) Close(context.Context) error {
	if s.close != nil {
		s.close()
	}
	return nil
}
