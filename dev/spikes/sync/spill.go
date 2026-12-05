package main

import (
	"database/sql"
	"encoding/binary"
	"fmt"
	"math/rand"
	"os"
	"path/filepath"
	"strconv"
	"time"

	_ "modernc.org/sqlite"
)

func spillSpike(rowsArg string) {
	rows, err := strconv.Atoi(rowsArg)
	must(err)
	dir, err := os.MkdirTemp("", "qv-spill-")
	must(err)
	defer os.RemoveAll(dir)
	path := filepath.Join(dir, "diff.db")
	db, err := sql.Open("sqlite", path+"?_pragma=journal_mode(OFF)&_pragma=synchronous(OFF)&_pragma=cache_size(-"+cacheKB()+")&_pragma=temp_store(FILE)")
	must(err)
	defer db.Close()
	db.SetMaxOpenConns(1)
	for _, s := range []string{
		"create table a (k blob primary key, h blob not null) without rowid",
		"create table b (k blob primary key, h blob not null) without rowid",
	} {
		_, err = db.Exec(s)
		must(err)
	}
	rng := rand.New(rand.NewSource(1))
	missingB, extraB, changed := rows/1000, rows/1000, rows/500
	load := func(table string, mutate bool) time.Duration {
		t0 := time.Now()
		tx, err := db.Begin()
		must(err)
		stmt, err := tx.Prepare("insert into " + table + " (k,h) values (?,?)")
		must(err)
		key := make([]byte, 16)
		hash := make([]byte, 16)
		inserted := 0
		emit := func(i int, flip bool) {
			binary.BigEndian.PutUint64(key[:8], 7)
			binary.BigEndian.PutUint64(key[8:], uint64(i))
			binary.BigEndian.PutUint64(hash[:8], uint64(i)*2654435761)
			binary.BigEndian.PutUint64(hash[8:], uint64(i)^0x9e3779b97f4a7c15)
			if flip {
				hash[0] ^= 0xff
			}
			_, err := stmt.Exec(key, hash)
			must(err)
			inserted++
			if inserted%200000 == 0 {
				must(tx.Commit())
				tx, err = db.Begin()
				must(err)
				stmt, err = tx.Prepare("insert into " + table + " (k,h) values (?,?)")
				must(err)
			}
		}
		for i := 0; i < rows; i++ {
			if mutate {
				if i%1000 == 7 {
					continue
				}
				emit(i, i%500 == 3)
				if i%1000 == 9 {
					emit(rows+i, false)
				}
				continue
			}
			emit(i, false)
		}
		must(stmt.Close())
		must(tx.Commit())
		return time.Since(t0)
	}
	_ = rng
	ta := load("a", false)
	tb := load("b", true)
	fi, err := os.Stat(path)
	must(err)
	total := 2 * rows
	result("rows per side=%d: insert in key order a=%s (%.0f rows/s) b=%s (%.0f rows/s); file=%d MiB, %.1f bytes per key (both sides)",
		rows, ta.Round(time.Millisecond), float64(rows)/ta.Seconds(), tb.Round(time.Millisecond), float64(rows)/tb.Seconds(), fi.Size()>>20, float64(fi.Size())/float64(total))

	q := func(label, query string) int {
		t0 := time.Now()
		var n int
		must(db.QueryRow(query).Scan(&n))
		fmt.Printf("  %-14s %9d  %s\n", label, n, time.Since(t0).Round(time.Millisecond))
		return n
	}
	t0 := time.Now()
	onlyA := q("only_source", "select count(*) from a left join b on a.k=b.k where b.k is null")
	onlyB := q("only_target", "select count(*) from b left join a on a.k=b.k where a.k is null")
	diff := q("changed", "select count(*) from a join b on a.k=b.k where a.h<>b.h")
	same := rows - onlyA - diff
	result("join classification (3 queries): only_source=%d only_target=%d changed=%d same=%d in %s; expected only_source=%d only_target=%d changed~%d", onlyA, onlyB, diff, same, time.Since(t0).Round(time.Millisecond), missingB, extraB, changed)

	t1 := time.Now()
	_, err = db.Exec("create table d (k blob not null, kind int not null)")
	must(err)
	_, err = db.Exec("insert into d select a.k, 1 from a left join b on a.k=b.k where b.k is null")
	must(err)
	_, err = db.Exec("insert into d select b.k, 2 from b left join a on a.k=b.k where a.k is null")
	must(err)
	_, err = db.Exec("insert into d select a.k, 3 from a join b on a.k=b.k where a.h<>b.h")
	must(err)
	_, err = db.Exec("create index d_kind on d(kind, k)")
	must(err)
	result("diff table (only the differing keys) built in %s", time.Since(t1).Round(time.Millisecond))
	t2 := time.Now()
	var n int
	must(db.QueryRow("select count(*) from (select k from d where kind=3 order by k limit 200 offset 5000)").Scan(&n))
	result("page of 200 diff rows by kind and key (offset 5000): %s", time.Since(t2).Round(time.Microsecond))
}

func cacheKB() string {
	if v := os.Getenv("CACHEKB"); v != "" {
		return v
	}
	return "65536"
}
