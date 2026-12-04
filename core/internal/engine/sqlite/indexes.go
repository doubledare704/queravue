package sqlite

import (
	"context"
	"database/sql"
	"fmt"
	"strconv"
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
)

const listIndexesQuery = `SELECT il.seq, il.name, il."unique", il.origin, il.partial,
       ix.seqno, ix.cid, ix.name, ix."desc"
FROM pragma_index_list(?, ?) il
LEFT JOIN pragma_index_xinfo(il.name, ?) ix ON ix.key != 0
ORDER BY il.seq, ix.seqno`

// ListIndexes implements engine.IndexManager. SQLite keeps no usage statistics.
func (c *Conn) ListIndexes(ctx context.Context, database, schema, table string) ([]engine.IndexInfo, error) {
	db, err := c.live("list indexes")
	if err != nil {
		return nil, err
	}
	target := schemaOf(database, schema)
	rows, err := db.QueryContext(ctx, listIndexesQuery, table, target, target)
	if err != nil {
		return nil, classify("list indexes", err)
	}
	var out []engine.IndexInfo
	var partialIdx []int
	var names []string
	lastSeq := -1
	for rows.Next() {
		var seq, unique, partial int
		var name, origin string
		var seqno, cid, desc sql.NullInt64
		var colName sql.NullString
		if err := rows.Scan(&seq, &name, &unique, &origin, &partial, &seqno, &cid, &colName, &desc); err != nil {
			_ = rows.Close()
			return nil, classify("list indexes", err)
		}
		if len(out) == 0 || seq != lastSeq {
			lastSeq = seq
			if partial == 1 {
				partialIdx = append(partialIdx, len(out))
			}
			names = append(names, name)
			out = append(out, engine.IndexInfo{
				IsPrimary: origin == "pk",
				Spec:      engine.IndexSpec{Name: name, Unique: unique == 1},
			})
		}
		if !seqno.Valid {
			continue
		}
		k := engine.IndexKey{Name: colName.String, IsExpression: cid.Int64 == -2}
		if cid.Int64 == -2 {
			k.Name = "<expression>"
		}
		if desc.Int64 == 1 {
			k.Kind = engine.IndexKeyDescending
		}
		last := &out[len(out)-1]
		last.Spec.Keys = append(last.Spec.Keys, k)
	}
	if err := rows.Err(); err != nil {
		_ = rows.Close()
		return nil, classify("list indexes", err)
	}
	_ = rows.Close()

	if len(out) == 0 {
		if err := c.requireTable(ctx, db, target, table); err != nil {
			return nil, err
		}
		return out, nil
	}
	if len(partialIdx) > 0 {
		predicates := c.partialPredicates(ctx, db, target, table)
		for _, i := range partialIdx {
			out[i].Spec.PartialPredicate = predicates[out[i].Spec.Name]
		}
	}
	if sizes := c.indexSizes(ctx, db, target, names); len(sizes) > 0 {
		for i := range out {
			if sz, ok := sizes[out[i].Spec.Name]; ok {
				out[i].SizeBytes = &sz
			}
		}
	}
	return out, nil
}

func (c *Conn) requireTable(ctx context.Context, db *sql.DB, target, table string) error {
	var one int
	err := db.QueryRowContext(ctx, fmt.Sprintf(`SELECT 1 FROM %s.sqlite_master WHERE name = ? AND type IN ('table', 'view')`, quoteIdent(target)), table).Scan(&one)
	if err == sql.ErrNoRows {
		return &engine.Error{Kind: engine.KindNotFound, Engine: ID, Op: "list indexes", Msg: fmt.Sprintf("table %q not found", table)}
	}
	if err != nil {
		return classify("list indexes", err)
	}
	return nil
}

// SQLite does not expose predicates, so they are cut from stored CREATE INDEX text.
func (c *Conn) partialPredicates(ctx context.Context, db *sql.DB, target, table string) map[string]string {
	query := fmt.Sprintf(`SELECT name, sql FROM %s.sqlite_master WHERE type = 'index' AND tbl_name = ?`, quoteIdent(target)) //nolint:gosec // target is quoted identifier
	rows, err := db.QueryContext(ctx, query, table)
	if err != nil {
		return nil
	}
	defer func() { _ = rows.Close() }()
	predicates := map[string]string{}
	for rows.Next() {
		var name string
		var ddl sql.NullString
		if rows.Scan(&name, &ddl) != nil {
			return predicates
		}
		if !ddl.Valid {
			continue
		}
		at := strings.LastIndex(strings.ToUpper(ddl.String), " WHERE ")
		if at < 0 {
			continue
		}
		predicates[name] = strings.TrimSpace(ddl.String[at+len(" WHERE "):])
	}
	return predicates
}

// dbstat is a compile-time option: without it sizes stay unknown.
func (c *Conn) indexSizes(ctx context.Context, db *sql.DB, target string, objects []string) map[string]uint64 {
	if len(objects) == 0 {
		return nil
	}
	placeholders := strings.Repeat("?,", len(objects))
	placeholders = placeholders[:len(placeholders)-1]
	args := make([]any, 0, len(objects)+1)
	args = append(args, target)
	for _, obj := range objects {
		args = append(args, obj)
	}
	query := fmt.Sprintf(`SELECT name, SUM(pgsize) FROM dbstat WHERE schema = ? AND name IN (%s) GROUP BY name`, placeholders) //nolint:gosec // placeholders contain only question marks
	rows, err := db.QueryContext(ctx, query, args...)
	if err != nil {
		return nil
	}
	defer func() { _ = rows.Close() }()
	sizes := map[string]uint64{}
	for rows.Next() {
		var name string
		var size sql.NullInt64
		if rows.Scan(&name, &size) != nil {
			return sizes
		}
		if size.Valid {
			sizes[name] = uint64(max(size.Int64, 0))
		}
	}
	return sizes
}

// TableStats implements engine.StatsProvider.
func (c *Conn) TableStats(ctx context.Context, database, schema, table string) (engine.TableStats, error) {
	db, err := c.live("table stats")
	if err != nil {
		return engine.TableStats{}, err
	}
	target := schemaOf(database, schema)
	if err := c.requireTable(ctx, db, target, table); err != nil {
		return engine.TableStats{}, err
	}
	var st engine.TableStats
	if sizes := c.indexSizes(ctx, db, target, []string{table}); len(sizes) > 0 {
		if sz, ok := sizes[table]; ok {
			st.DataBytes = &sz
		}
	}
	if indexes, err := c.ListIndexes(ctx, database, schema, table); err == nil {
		var total uint64
		var hasIndexSize bool
		for _, ix := range indexes {
			if ix.SizeBytes != nil && !ix.IsPrimary {
				total += *ix.SizeBytes
				hasIndexSize = true
			}
		}
		if hasIndexSize {
			st.IndexBytes = &total
		}
	}
	var stat sql.NullString
	err = db.QueryRowContext(ctx, fmt.Sprintf(`SELECT stat FROM %s.sqlite_stat1 WHERE tbl = ? ORDER BY idx IS NULL DESC LIMIT 1`, quoteIdent(target)), table).Scan(&stat)
	if err == nil && stat.Valid {
		if n, perr := strconv.ParseInt(strings.Fields(stat.String)[0], 10, 64); perr == nil {
			st.EstimatedRows = &n
		}
	}
	var pageSize, pageCount int64
	if db.QueryRowContext(ctx, fmt.Sprintf(`PRAGMA %s.page_size;`, quoteIdent(target))).Scan(&pageSize) == nil {
		st.Extras = append(st.Extras, engine.StatEntry{Key: "page_size", Label: "Page size", Value: strconv.FormatInt(pageSize, 10)})
	}
	if db.QueryRowContext(ctx, fmt.Sprintf(`PRAGMA %s.page_count;`, quoteIdent(target))).Scan(&pageCount) == nil {
		st.Extras = append(st.Extras, engine.StatEntry{Key: "page_count", Label: "Pages in database", Value: strconv.FormatInt(pageCount, 10)})
	}
	return st, nil
}
