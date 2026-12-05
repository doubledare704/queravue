package main

import (
	"context"
	"fmt"
	"os"
	"strings"
	"time"

	"github.com/jackc/pglogrepl"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgproto3"
)

type counts struct {
	begins, commits, relations, inserts, updates, deletes, truncates int
	oldTypes                                                         map[string]int
	unchanged                                                        int
	relCols                                                          map[string]int
	relNames                                                         map[uint32]string
	perRel                                                           map[string]map[string]int
	lastCommitLSN                                                    pglogrepl.LSN
	kinds                                                            map[string]int
	doneTx                                                           int
}

func newCounts() *counts {
	return &counts{oldTypes: map[string]int{}, relCols: map[string]int{}, relNames: map[uint32]string{}, perRel: map[string]map[string]int{}, kinds: map[string]int{}}
}

func (c *counts) bump(rel uint32, kind string) {
	n := c.relNames[rel]
	if c.perRel[n] == nil {
		c.perRel[n] = map[string]int{}
	}
	c.perRel[n][kind]++
}

func (c *counts) handle(msg pglogrepl.Message) {
	c.kinds[fmt.Sprintf("%T", msg)]++
	switch m := msg.(type) {
	case *pglogrepl.BeginMessage:
		c.begins++
	case *pglogrepl.CommitMessage:
		c.commits++
		c.lastCommitLSN = m.TransactionEndLSN
		if c.inserts+c.updates+c.deletes+c.truncates > 0 {
			c.doneTx++
		}
	case *pglogrepl.RelationMessage:
		c.relations++
		c.relNames[m.RelationID] = m.RelationName
		c.relCols[m.RelationName] = len(m.Columns)
	case *pglogrepl.InsertMessage:
		c.inserts++
		c.bump(m.RelationID, "insert")
		c.noteUnchanged(m.Tuple)
	case *pglogrepl.UpdateMessage:
		c.updates++
		c.bump(m.RelationID, "update")
		if m.OldTuple != nil {
			c.oldTypes[fmt.Sprintf("%s:%c", c.relNames[m.RelationID], m.OldTupleType)]++
		}
		c.noteUnchanged(m.NewTuple)
	case *pglogrepl.DeleteMessage:
		c.deletes++
		c.bump(m.RelationID, "delete")
		c.oldTypes[fmt.Sprintf("%s:%c", c.relNames[m.RelationID], m.OldTupleType)]++
	case *pglogrepl.TruncateMessage:
		c.truncates++
		for _, id := range m.RelationIDs {
			c.bump(id, "truncate")
		}
	}
}

func (c *counts) noteUnchanged(t *pglogrepl.TupleData) {
	if t == nil {
		return
	}
	for _, col := range t.Columns {
		if col.DataType == pglogrepl.TupleDataTypeToast {
			c.unchanged++
		}
	}
}

type stream struct {
	conn *pgconn.PgConn
	c    *counts
	last pglogrepl.LSN
}

func (s *stream) pump(ctx context.Context, until func(*counts) bool, ack bool, maxWait time.Duration) (int, error) {
	deadline := time.Now().Add(maxWait)
	n := 0
	for time.Now().Before(deadline) {
		rctx, cancel := context.WithTimeout(ctx, 500*time.Millisecond)
		raw, err := s.conn.ReceiveMessage(rctx)
		cancel()
		if err != nil {
			if pgconn.Timeout(err) {
				if until(s.c) {
					return n, nil
				}
				continue
			}
			return n, err
		}
		if e, ok := raw.(*pgproto3.ErrorResponse); ok {
			return n, fmt.Errorf("server error: %s (%s)", e.Message, e.Code)
		}
		cd, ok := raw.(*pgproto3.CopyData)
		if !ok {
			continue
		}
		switch cd.Data[0] {
		case pglogrepl.PrimaryKeepaliveMessageByteID:
			ka, _ := pglogrepl.ParsePrimaryKeepaliveMessage(cd.Data[1:])
			if ka.ReplyRequested || ack {
				_ = pglogrepl.SendStandbyStatusUpdate(ctx, s.conn, pglogrepl.StandbyStatusUpdate{WALWritePosition: s.last, WALFlushPosition: flushPos(s.last), WALApplyPosition: flushPos(s.last)})
			}
		case pglogrepl.XLogDataByteID:
			xld, err := pglogrepl.ParseXLogData(cd.Data[1:])
			if err != nil {
				return n, err
			}
			msg, err := pglogrepl.Parse(xld.WALData)
			if err != nil {
				return n, err
			}
			s.c.handle(msg)
			n++
			if _, ok := msg.(*pglogrepl.CommitMessage); ok {
				s.last = s.c.lastCommitLSN
				if ack {
					_ = pglogrepl.SendStandbyStatusUpdate(ctx, s.conn, pglogrepl.StandbyStatusUpdate{WALWritePosition: s.last, WALFlushPosition: flushPos(s.last), WALApplyPosition: flushPos(s.last)})
				}
			}
		}
		if until(s.c) {
			return n, nil
		}
	}
	return n, fmt.Errorf("timeout waiting (counts %+v)", *s.c)
}

func pgSpike(port string) {
	ctx := context.Background()
	dsn := fmt.Sprintf("postgres://postgres:spike@127.0.0.1:%s/postgres", port)
	conn, err := pgx.Connect(ctx, dsn)
	must(err)
	defer conn.Close(ctx)
	var ver string
	must(conn.QueryRow(ctx, "show server_version").Scan(&ver))
	result("server_version=%s", ver)
	exec := func(sql string, args ...any) {
		_, err := conn.Exec(ctx, sql, args...)
		must(err)
	}
	for _, s := range []string{
		"select pg_drop_replication_slot(slot_name) from pg_replication_slots where slot_name like 'qv_%'",
		"drop publication if exists qv_pub",
		"drop table if exists t_pk, t_nopk, t_full, t_uniq, t_big cascade",
		"create table t_pk (id bigserial primary key, name text, big text, n numeric(12,2))",
		"create table t_nopk (a int, b text)",
		"create table t_full (a int, b text)",
		"alter table t_full replica identity full",
		"create table t_uniq (a int not null unique, b text)",
		"alter table t_uniq replica identity using index t_uniq_a_key",
		"create table t_big (id bigserial primary key, v text)",
		"create publication qv_pub for table t_pk, t_nopk, t_full, t_uniq, t_big",
		"insert into t_pk (name, big, n) select 'row'||g, (select string_agg(md5(random()::text||k::text||g::text), '') from generate_series(1,400) k), g::numeric/3 from generate_series(1,1000) g",
		"insert into t_nopk values (1,'a'),(2,'b')",
		"insert into t_full values (1,'a')",
		"insert into t_uniq values (1,'a')",
	} {
		exec(s)
	}
	var wal, maxSlots, maxSenders, keep string
	must(conn.QueryRow(ctx, "select current_setting('wal_level'), current_setting('max_replication_slots'), current_setting('max_wal_senders'), coalesce(current_setting('max_slot_wal_keep_size'),'')").Scan(&wal, &maxSlots, &maxSenders, &keep))
	result("wal_level=%s max_replication_slots=%s max_wal_senders=%s max_slot_wal_keep_size=%s", wal, maxSlots, maxSenders, keep)

	repl, err := pgconn.Connect(ctx, dsn+"?replication=database")
	must(err)
	defer repl.Close(ctx)
	slot, err := pglogrepl.CreateReplicationSlot(ctx, repl, "qv_slot", "pgoutput", pglogrepl.CreateReplicationSlotOptions{SnapshotAction: "EXPORT_SNAPSHOT"})
	must(err)
	result("slot created: consistent_point=%s snapshot=%s", slot.ConsistentPoint, slot.SnapshotName)

	exec("insert into t_pk (name, big, n) select 'late'||g, 'x', 1 from generate_series(1,500) g")
	exec("update t_pk set name='upd' where id<=100")

	tx, err := conn2(ctx, dsn)
	must(err)
	must(tx.begin(ctx, slot.SnapshotName))
	var snapRows int
	must(tx.conn.QueryRow(ctx, "select count(*) from t_pk").Scan(&snapRows))
	var snapBytes int
	must(tx.conn.QueryRow(ctx, "select sum(length(big)) from t_pk").Scan(&snapBytes))
	must(tx.commit(ctx))
	result("snapshot read after 500 later inserts: rows=%d (expect 1000) big_bytes=%d", snapRows, snapBytes)

	consistent, err := pglogrepl.ParseLSN(slot.ConsistentPoint)
	must(err)
	must(pglogrepl.StartReplication(ctx, repl, "qv_slot", consistent, pglogrepl.StartReplicationOptions{
		PluginArgs: []string{"proto_version '1'", "publication_names 'qv_pub'"},
	}))
	st := &stream{conn: repl, c: newCounts(), last: consistent}
	start := time.Now()
	_, err = st.pump(ctx, func(c *counts) bool { return c.inserts >= 500 && c.updates >= 100 }, true, 20*time.Second)
	must(err)
	result("stream after consistent point: inserts=%d updates=%d (expect 500, 100) in %s; snapshot+stream rows=%d (expect 1500)", st.c.inserts, st.c.updates, time.Since(start).Round(time.Millisecond), snapRows+st.c.inserts)
	result("update of non-key, non-toast column on rows with TOAST big text: unchanged-toast markers=%d", st.c.unchanged)

	reset := func() {
		old := st.c
		st.c = newCounts()
		st.c.relNames, st.c.relCols = old.relNames, old.relCols
	}
	reset()
	exec("update t_pk set id=id+100000 where id=2")
	exec("delete from t_pk where id=3")
	exec("update t_full set b='z' where a=1")
	exec("update t_uniq set b='z' where a=1")
	_, err = st.pump(ctx, func(c *counts) bool { return c.updates >= 3 && c.deletes >= 1 }, true, 10*time.Second)
	must(err)
	result("old-tuple types (K=key, O=full row): %v", st.c.oldTypes)

	_, nerr := conn.Exec(ctx, "update t_nopk set b='z' where a=1")
	result("update on table with no replica identity: %v", errText(nerr))
	_, nerr = conn.Exec(ctx, "delete from t_nopk where a=1")
	result("delete on table with no replica identity: %v", errText(nerr))

	reset()
	exec("alter table t_pk add column extra int")
	exec("insert into t_pk (name, extra) values ('afterddl', 7)")
	_, err = st.pump(ctx, func(c *counts) bool { return c.inserts >= 1 }, true, 10*time.Second)
	must(err)
	result("DDL: relation messages=%d, columns in t_pk relation after ALTER=%d (old 4, new 5), no DDL message type exists", st.c.relations, st.c.relCols["t_pk"])

	reset()
	exec("truncate t_full")
	_, err = st.pump(ctx, func(c *counts) bool { return c.truncates >= 1 }, true, 10*time.Second)
	must(err)
	result("truncate message received: %v", st.c.perRel)

	reset()
	open, err := conn.Begin(ctx)
	must(err)
	_, err = open.Exec(ctx, "insert into t_big (v) select md5(g::text) from generate_series(1,100000) g")
	must(err)
	pre, _ := st.pump(ctx, func(c *counts) bool { return false }, true, 3*time.Second)
	result("changes delivered while a 100000-row transaction is still open: %d messages of kinds %v (the single message is the commit of the previous transaction; no row changes before commit)", pre, st.c.kinds)
	must(open.Commit(ctx))
	_, err = st.pump(ctx, func(c *counts) bool { return c.doneTx >= 1 && c.inserts >= 100000 }, true, 60*time.Second)
	must(err)
	reset()
	exec("insert into t_big (v) select md5(g::text) from generate_series(1,200000) g")
	t0 := time.Now()
	n, err := st.pump(ctx, func(c *counts) bool { return c.doneTx >= 1 && c.inserts >= 200000 }, true, 120*time.Second)
	must(err)
	el := time.Since(t0)
	result("large txn 200000 rows: %d messages decoded in %s (%.0f changes/s through pglogrepl+Parse, single goroutine)", n, el.Round(time.Millisecond), float64(st.c.inserts)/el.Seconds())

	var confirmed, restart string
	var retained int64
	must(conn.QueryRow(ctx, "select confirmed_flush_lsn::text, restart_lsn::text, pg_wal_lsn_diff(pg_current_wal_lsn(), restart_lsn)::bigint from pg_replication_slots where slot_name='qv_slot'").Scan(&confirmed, &restart, &retained))
	result("slot after acks: last acked=%s confirmed_flush=%s restart_lsn=%s retained_bytes=%d", st.last, confirmed, restart, retained)

	reset()
	exec("insert into t_full values (10,'replay-a'),(11,'replay-b')")
	_, err = st.pump(ctx, func(c *counts) bool { return c.inserts >= 2 }, false, 10*time.Second)
	must(err)
	repl.Close(ctx)
	repl2, err := pgconn.Connect(ctx, dsn+"?replication=database")
	must(err)
	defer repl2.Close(ctx)
	must(pglogrepl.StartReplication(ctx, repl2, "qv_slot", 0, pglogrepl.StartReplicationOptions{
		PluginArgs: []string{"proto_version '1'", "publication_names 'qv_pub'"},
	}))
	st2 := &stream{conn: repl2, c: newCounts(), last: 0}
	_, err = st2.pump(ctx, func(c *counts) bool { return c.inserts >= 2 }, false, 10*time.Second)
	must(err)
	result("unacked transaction redelivered after reconnect (at-least-once): inserts=%d per relation %v, relation messages resent on the new connection=%d, relations %v, kinds %v", st2.c.inserts, st2.c.perRel, st2.c.relations, st2.c.relNames, st2.c.kinds)
	repl2.Close(ctx)

	lagTest(ctx, conn, dsn)
	exec("select pg_drop_replication_slot('qv_slot')")
	exec("drop publication qv_pub")
	result("cleanup: slot and publication dropped")
}

func lagTest(ctx context.Context, conn *pgx.Conn, dsn string) {
	exec := func(sql string) {
		_, err := conn.Exec(ctx, sql)
		must(err)
	}
	exec("alter system set max_slot_wal_keep_size='32MB'")
	exec("select pg_reload_conf()")
	time.Sleep(time.Second)
	exec("select pg_create_logical_replication_slot('qv_lag','pgoutput')")
	exec("drop table if exists t_lag")
	exec("create table t_lag (id serial primary key, v text)")
	for i := 0; i < 6; i++ {
		exec("insert into t_lag (v) select repeat(md5(g::text),32) from generate_series(1,30000) g")
		exec("checkpoint")
	}
	var status, reason string
	err := conn.QueryRow(ctx, "select wal_status, coalesce(invalidation_reason::text,'(col absent)') from pg_replication_slots where slot_name='qv_lag'").Scan(&status, &reason)
	if err != nil {
		err = conn.QueryRow(ctx, "select wal_status, '(no invalidation_reason column)' from pg_replication_slots where slot_name='qv_lag'").Scan(&status, &reason)
	}
	must(err)
	result("idle slot with max_slot_wal_keep_size=32MB after ~200MB of WAL: wal_status=%s invalidation=%s", status, reason)
	repl, err := pgconn.Connect(ctx, dsn+"?replication=database")
	must(err)
	defer repl.Close(ctx)
	serr := pglogrepl.StartReplication(ctx, repl, "qv_lag", 0, pglogrepl.StartReplicationOptions{PluginArgs: []string{"proto_version '1'", "publication_names 'qv_pub'"}})
	result("start replication on invalidated slot: %v", errText(serr))
	exec("alter system reset max_slot_wal_keep_size")
	exec("select pg_reload_conf()")
	exec("select pg_drop_replication_slot('qv_lag')")
}

type snapConn struct{ conn *pgx.Conn }

func conn2(ctx context.Context, dsn string) (*snapConn, error) {
	c, err := pgx.Connect(ctx, dsn)
	if err != nil {
		return nil, err
	}
	return &snapConn{conn: c}, nil
}

func (s *snapConn) begin(ctx context.Context, snapshot string) error {
	if _, err := s.conn.Exec(ctx, "begin isolation level repeatable read"); err != nil {
		return err
	}
	_, err := s.conn.Exec(ctx, "set transaction snapshot '"+snapshot+"'")
	return err
}

func (s *snapConn) commit(ctx context.Context) error {
	_, err := s.conn.Exec(ctx, "commit")
	return err
}

func errText(err error) string {
	if err == nil {
		return "no error"
	}
	return strings.ReplaceAll(err.Error(), "\n", " ")
}

func must(err error) {
	if err != nil {
		fmt.Fprintln(os.Stderr, "FATAL:", err)
		os.Exit(1)
	}
}

func flushPos(l pglogrepl.LSN) pglogrepl.LSN {
	if os.Getenv("ACKFLUSH") == "1" {
		return l
	}
	return 0
}
