package tasks_test

import (
	"context"
	"fmt"
	"strings"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/tasks"
	"github.com/doubledare704/queravue/core/internal/tasks/taskstest"
)

func newLogs(t *testing.T) (*tasks.Logs, *tasks.RunStore, *taskstest.FakeClock) {
	t.Helper()
	store := openMemoryStore(t)
	clock := taskstest.NewFakeClock(epoch)
	return tasks.NewLogs(store, clock, quietLogger()), store, clock
}

func collect(t *testing.T, logs *tasks.Logs, runID string, from uint64) (lines []tasks.LogLine, gaps []uint64) {
	t.Helper()
	err := logs.Stream(context.Background(), runID, from, func(item tasks.LogItem) error {
		if item.Gap > 0 {
			gaps = append(gaps, item.Gap)
			return nil
		}
		lines = append(lines, item.Line)
		return nil
	})
	if err != nil {
		t.Fatal(err)
	}
	return lines, gaps
}

func TestLogKeepsFirst500AndLast4500LinesWithAGap(t *testing.T) {
	logs, _, _ := newLogs(t)
	logger := logs.Open("r")
	for i := 1; i <= 6000; i++ {
		logger.Log(tasks.LevelInfo, fmt.Sprintf("line %d", i))
	}
	logger.Close()
	lines, gaps := collect(t, logs, "r", 1)
	if len(lines) != 5000 || lines[0].Message != "line 1" || lines[499].Message != "line 500" ||
		lines[500].Message != "line 1501" || lines[4999].Message != "line 6000" {
		t.Fatalf("kept %d lines; first %q, last %q", len(lines), lines[0].Message, lines[len(lines)-1].Message)
	}
	if len(gaps) != 1 || gaps[0] != 1000 {
		t.Fatalf("gaps = %v, want one gap of 1000", gaps)
	}
}

func TestLogStaysWithinTheByteCap(t *testing.T) {
	logs, store, _ := newLogs(t)
	logger := logs.Open("r")
	big := strings.Repeat("y", tasks.MaxLineBytes)
	for range 1000 {
		logger.Log(tasks.LevelInfo, big)
	}
	logger.Close()
	lines, _ := store.Lines(context.Background(), "r", 1, 10000)
	total := 0
	for _, l := range lines {
		total += len(l.Message)
	}
	if total > tasks.MaxLogBytes+tasks.MaxLineBytes {
		t.Fatalf("stored %d bytes, cap %d", total, tasks.MaxLogBytes)
	}
	if lines[len(lines)-1].Seq != 1000 {
		t.Fatalf("newest line missing, last seq %d", lines[len(lines)-1].Seq)
	}
}

func TestLongLinesAreCutAtTwoKiB(t *testing.T) {
	logs, store, _ := newLogs(t)
	logger := logs.Open("r")
	logger.Log(tasks.LevelWarn, strings.Repeat("é", 3000))
	logger.Close()
	lines, _ := store.Lines(context.Background(), "r", 1, 10)
	if len(lines[0].Message) > tasks.MaxLineBytes || !strings.HasSuffix(lines[0].Message, "…") {
		t.Fatalf("line length %d, suffix ok %v", len(lines[0].Message), strings.HasSuffix(lines[0].Message, "…"))
	}
}

func TestLinesReachTheStoreInBatches(t *testing.T) {
	logs, store, clock := newLogs(t)
	logger := logs.Open("r")
	defer logger.Close()
	logger.Log(tasks.LevelInfo, "one")
	waitUntil(t, func() bool { return clock.PendingTimers() == 1 })
	if lines, _ := store.Lines(context.Background(), "r", 1, 10); len(lines) != 0 {
		t.Fatal("line stored before the flush interval")
	}
	clock.Advance(tasks.FlushInterval)
	waitUntil(t, func() bool { lines, _ := store.Lines(context.Background(), "r", 1, 10); return len(lines) == 1 })
}

func TestFiftyLinesFlushWithoutWaiting(t *testing.T) {
	logs, store, _ := newLogs(t)
	logger := logs.Open("r")
	defer logger.Close()
	for i := range tasks.FlushLines {
		logger.Log(tasks.LevelInfo, fmt.Sprint(i))
	}
	waitUntil(t, func() bool {
		lines, _ := store.Lines(context.Background(), "r", 1, 100)
		return len(lines) == tasks.FlushLines
	})
}

func TestStreamReplaysThenFollowsALiveRun(t *testing.T) {
	logs, _, _ := newLogs(t)
	logger := logs.Open("r")
	logger.Log(tasks.LevelInfo, "before")
	got := make(chan string, 16)
	done := make(chan error, 1)
	go func() {
		done <- logs.Stream(context.Background(), "r", 1, func(item tasks.LogItem) error {
			got <- item.Line.Message
			return nil
		})
	}()
	if msg := <-got; msg != "before" {
		t.Fatalf("first = %q", msg)
	}
	logger.Log(tasks.LevelInfo, "after")
	if msg := <-got; msg != "after" {
		t.Fatalf("second = %q", msg)
	}
	logger.Close()
	if err := <-done; err != nil {
		t.Fatal(err)
	}
}

func TestStreamFromASequenceSkipsEarlierLines(t *testing.T) {
	logs, _, _ := newLogs(t)
	logger := logs.Open("r")
	for i := range 5 {
		logger.Log(tasks.LevelInfo, fmt.Sprint(i))
	}
	logger.Close()
	lines, gaps := collect(t, logs, "r", 4)
	if len(lines) != 2 || lines[0].Seq != 4 || len(gaps) != 0 {
		t.Fatalf("lines = %v, gaps = %v", lines, gaps)
	}
}

func TestSlowSubscriberDropsOldestLinesAndNeverBlocksTheRunner(t *testing.T) {
	logs, _, _ := newLogs(t)
	logger := logs.Open("r")
	release := make(chan struct{})
	first := make(chan struct{})
	var seen []tasks.LogLine
	var gaps []uint64
	done := make(chan struct{})
	go func() {
		defer close(done)
		_ = logs.Stream(context.Background(), "r", 1, func(item tasks.LogItem) error {
			if item.Gap > 0 {
				gaps = append(gaps, item.Gap)
				return nil
			}
			if len(seen) == 0 {
				close(first)
				<-release
			}
			seen = append(seen, item.Line)
			return nil
		})
	}()
	logger.Log(tasks.LevelInfo, "seed")
	<-first
	finished := make(chan struct{})
	go func() {
		for i := range 2000 {
			logger.Log(tasks.LevelInfo, fmt.Sprint(i))
		}
		close(finished)
	}()
	select {
	case <-finished:
	case <-time.After(5 * time.Second):
		t.Fatal("the runner was blocked by a slow subscriber")
	}
	close(release)
	logger.Close()
	<-done
	if len(gaps) == 0 {
		t.Fatal("no gap marker after the buffer overflowed")
	}
}

func waitUntil(t *testing.T, cond func() bool) {
	t.Helper()
	deadline := time.Now().Add(5 * time.Second)
	for !cond() {
		if time.Now().After(deadline) {
			t.Fatal("timed out")
		}
		time.Sleep(time.Millisecond)
	}
}
