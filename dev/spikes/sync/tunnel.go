package main

import (
	"context"
	"fmt"
	"net"
	"os/exec"
	"time"

	"github.com/jackc/pglogrepl"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"golang.org/x/crypto/ssh"
)

func tunnelSpike(sshPort string) {
	ctx := context.Background()
	cfg := &ssh.ClientConfig{
		User:            "tun",
		Auth:            []ssh.AuthMethod{ssh.Password("tunpass")},
		HostKeyCallback: ssh.InsecureIgnoreHostKey(),
		Timeout:         10 * time.Second,
	}
	client, err := ssh.Dial("tcp", "127.0.0.1:"+sshPort, cfg)
	must(err)
	defer client.Close()
	dial := func(_ context.Context, _, _ string) (net.Conn, error) { return client.Dial("tcp", "qv-s1-pg17:5432") }

	normal, err := pgx.ParseConfig("postgres://postgres:spike@qv-s1-pg17:5432/postgres")
	must(err)
	normal.DialFunc = dial
	normal.LookupFunc = func(_ context.Context, h string) ([]string, error) { return []string{h}, nil }
	conn, err := pgx.ConnectConfig(ctx, normal)
	must(err)
	defer conn.Close(ctx)
	for _, s := range []string{
		"select pg_drop_replication_slot(slot_name) from pg_replication_slots where slot_name='qv_tun'",
		"drop publication if exists qv_tpub",
		"drop table if exists t_tun",
		"create table t_tun (id serial primary key, v text)",
		"create publication qv_tpub for table t_tun",
	} {
		_, err = conn.Exec(ctx, s)
		must(err)
	}

	rcfg, err := pgconn.ParseConfig("postgres://postgres:spike@qv-s1-pg17:5432/postgres?replication=database")
	must(err)
	rcfg.DialFunc = dial
	rcfg.LookupFunc = normal.LookupFunc
	repl, err := pgconn.ConnectConfig(ctx, rcfg)
	must(err)
	slot, err := pglogrepl.CreateReplicationSlot(ctx, repl, "qv_tun", "pgoutput", pglogrepl.CreateReplicationSlotOptions{SnapshotAction: "EXPORT_SNAPSHOT"})
	must(err)
	consistent, err := pglogrepl.ParseLSN(slot.ConsistentPoint)
	must(err)
	must(pglogrepl.StartReplication(ctx, repl, "qv_tun", consistent, pglogrepl.StartReplicationOptions{PluginArgs: []string{"proto_version '1'", "publication_names 'qv_tpub'"}}))
	result("replication connection and slot creation through an SSH direct-tcpip tunnel: ok (snapshot %s)", slot.SnapshotName)

	st := &stream{conn: repl, c: newCounts(), last: consistent}
	_, err = conn.Exec(ctx, "insert into t_tun (v) select 'a' from generate_series(1,1000)")
	must(err)
	_, err = st.pump(ctx, func(c *counts) bool { return c.doneTx >= 1 && c.inserts >= 1000 }, true, 15*time.Second)
	must(err)
	result("1000 changes streamed through the tunnel and acknowledged")

	idle := 75 * time.Second
	result("idling %s on the tunnel (wal_sender_timeout default 60s; server keepalives every 30s)", idle)
	_, _ = st.pump(ctx, func(c *counts) bool { return false }, true, idle)
	_, err = conn.Exec(ctx, "insert into t_tun (v) values ('after-idle')")
	must(err)
	st.c = newCounts()
	_, err = st.pump(ctx, func(c *counts) bool { return c.doneTx >= 1 && c.inserts >= 1 }, true, 15*time.Second)
	result("change after the idle period: %s", errDetail2(err))

	_ = exec.Command("docker", "stop", "qv-s1-ssh").Run()
	_, err = st.pump(ctx, func(c *counts) bool { return false }, true, 8*time.Second)
	result("stream error after the tunnel (sshd) is killed: %s", errDetail2(err))
	repl.Close(context.Background())

	_ = exec.Command("docker", "start", "qv-s1-ssh").Run()
	var client2 *ssh.Client
	for i := 0; i < 30; i++ {
		time.Sleep(time.Second)
		if client2, err = ssh.Dial("tcp", "127.0.0.1:"+sshPort, cfg); err == nil {
			break
		}
	}
	must(err)
	defer client2.Close()
	rcfg.DialFunc = func(_ context.Context, _, _ string) (net.Conn, error) { return client2.Dial("tcp", "qv-s1-pg17:5432") }
	normal.DialFunc = rcfg.DialFunc
	conn3, err := pgx.ConnectConfig(ctx, normal)
	must(err)
	_, err = conn3.Exec(ctx, "insert into t_tun (v) select 'while-down' from generate_series(1,10)")
	must(err)
	repl2, err := pgconn.ConnectConfig(ctx, rcfg)
	must(err)
	defer repl2.Close(ctx)
	must(pglogrepl.StartReplication(ctx, repl2, "qv_tun", 0, pglogrepl.StartReplicationOptions{PluginArgs: []string{"proto_version '1'", "publication_names 'qv_tpub'"}}))
	st2 := &stream{conn: repl2, c: newCounts()}
	_, err = st2.pump(ctx, func(c *counts) bool { return c.inserts >= 10 }, true, 15*time.Second)
	result("reconnect through a new tunnel and resume from the slot: inserts seen=%d (10 written while down): %s", st2.c.inserts, errDetail2(err))
	repl2.Close(ctx)
	_, _ = conn3.Exec(ctx, "select pg_drop_replication_slot('qv_tun')")
	_, _ = conn3.Exec(ctx, "drop publication qv_tpub")
	fmt.Println("cleanup done")
}

func errDetail2(err error) string {
	if err == nil {
		return "ok"
	}
	return errString(err)
}
