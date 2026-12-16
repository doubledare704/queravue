package assistant

import (
	"context"
	"fmt"
	"strings"

	"github.com/doubledare704/queravue/core/internal/completion"
	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/diagram"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/session"
)

const (
	mongoParamDatabase = "database"
	maxMongoSampled    = 12
	maxMongoFields     = 60
)

// Source reads the cached catalogs of a session.
type Source struct {
	Connections *connections.Service
	Catalogs    *completion.Manager
	Graphs      *diagram.Store
}

// Load returns the schema metadata of the session and the scrubber for its connection.
func (s Source) Load(ctx context.Context, sess *session.Session, q Question) (Catalog, Scrubber, error) {
	var scrub Scrubber
	var conn connections.Connection
	if s.Connections != nil {
		if c, err := s.Connections.Get(ctx, sess.ConnectionID); err == nil {
			conn, scrub = c, ScrubberFor(c)
		}
	}
	if sess.Dialect != nil {
		return s.sqlCatalog(ctx, sess), scrub, nil
	}
	cat, err := s.mongoCatalog(ctx, sess, conn.Params[mongoParamDatabase], q, scrub)
	return cat, scrub, err
}

func (s Source) sqlCatalog(ctx context.Context, sess *session.Session) Catalog {
	snap := s.Catalogs.Snapshot(sess.ID, "")
	if snap.State() == completion.StateCold {
		s.Catalogs.Start(sess, "")
	}
	cat := Catalog{Dialect: sess.Desc.ID, DefaultSchema: snap.DefaultSchema("")}
	recency := s.Catalogs.Recency(sess.ID)
	keys := map[string]*Table{}
	for _, t := range snap.Tables() {
		tbl := Table{Schema: t.Schema, Name: t.Name, View: t.View, Recent: recency.Bucket(t.Name)}
		for _, c := range t.Columns {
			tbl.Columns = append(tbl.Columns, Column{Name: c.Name, Type: c.Type})
		}
		cat.Tables = append(cat.Tables, tbl)
	}
	for i := range cat.Tables {
		keys[strings.ToLower(cat.Tables[i].Name)] = &cat.Tables[i]
	}
	if s.Graphs == nil {
		return cat
	}
	graph, err := s.Graphs.Get(ctx, sess, diagram.Scope{Schema: cat.DefaultSchema}, false)
	if err != nil {
		return cat
	}
	for _, gt := range graph.Tables {
		t, ok := keys[strings.ToLower(gt.Name)]
		if !ok {
			cat.Tables = append(cat.Tables, graphTable(gt, cat.DefaultSchema, recency))
			continue
		}
		mergeGraph(t, gt)
	}
	return cat
}

func graphTable(gt diagram.Table, schema string, recency *completion.Recency) Table {
	t := Table{Schema: schema, Name: gt.Name, View: gt.Type == engine.ObjectTypeView, Recent: recency.Bucket(gt.Name)}
	for _, c := range gt.Columns {
		t.Columns = append(t.Columns, Column{Name: c.Name, Type: c.TypeName, PK: c.PrimaryKeyOrder > 0})
	}
	mergeGraph(&t, gt)
	return t
}

func mergeGraph(t *Table, gt diagram.Table) {
	pk := map[string]bool{}
	for _, c := range gt.Columns {
		pk[c.Name] = c.PrimaryKeyOrder > 0
	}
	for i := range t.Columns {
		t.Columns[i].PK = pk[t.Columns[i].Name]
	}
	for _, r := range gt.Relations {
		t.ForeignKeys = append(t.ForeignKeys, ForeignKey{Columns: r.Columns, RefTable: r.ReferencedTable, RefColumns: r.ReferencedColumns})
	}
}

func (s Source) mongoCatalog(ctx context.Context, sess *session.Session, database string, q Question, scrub Scrubber) (Catalog, error) {
	cat := Catalog{Dialect: "mongodb"}
	if database == "" {
		return cat, nil
	}
	names, err := s.Catalogs.Mongo().Collections(ctx, sess, database)
	if err != nil {
		return cat, fmt.Errorf("assistant: list collections: %w", err)
	}
	recency := s.Catalogs.Recency(sess.ID)
	for _, n := range names {
		cat.Tables = append(cat.Tables, Table{Name: n, Recent: recency.Bucket(n)})
	}
	words := Words(q.Prompt + " " + scrub.Query(q.Query))
	sampled := 0
	for _, i := range Mentioned(names, words) {
		if sampled == maxMongoSampled {
			break
		}
		sample, err := s.Catalogs.Mongo().FieldPaths(ctx, sess, completion.PathsRequest{Database: database, Collection: names[i]})
		if err != nil {
			continue
		}
		sampled++
		for _, p := range sample.Paths[:min(len(sample.Paths), maxMongoFields)] {
			cat.Tables[i].Columns = append(cat.Tables[i].Columns, Column{Name: p.Path, Type: fieldTypes(p.Types)})
		}
	}
	return cat, nil
}

func fieldTypes(types []engine.FieldType) string {
	names := make([]string, len(types))
	for i, t := range types {
		names[i] = t.Type
	}
	return strings.Join(names, "|")
}
