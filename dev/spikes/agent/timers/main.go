package main

import (
	"fmt"
	"os"
	"time"
)

func main() {
	out := os.Stdout
	total, _ := time.ParseDuration(os.Args[1])
	start := time.Now()
	deadline := start.Add(total)
	fmt.Fprintf(out, "start wall=%s\n", start.Format(time.RFC3339))
	timer := time.NewTimer(total)
	slice := time.NewTicker(30 * time.Second)
	go func() {
		last := time.Now()
		for t := range slice.C {
			now := time.Now()
			fmt.Fprintf(out, "slice tick wall=%s gap_wall=%s gap_mono=%s\n", now.Format("15:04:05"), now.Round(0).Sub(last.Round(0)).Round(time.Second), now.Sub(last).Round(time.Second))
			last = now
			_ = t
		}
	}()
	// slice loop that compares wall clock to the target
	sliceFired := make(chan time.Time, 1)
	go func() {
		for {
			time.Sleep(30 * time.Second)
			if now := time.Now().Round(0); !now.Before(deadline.Round(0)) {
				sliceFired <- now
				return
			}
		}
	}()
	var first string
	var firedAt time.Time
	select {
	case firedAt = <-timer.C:
		first = "long timer"
	case firedAt = <-sliceFired:
		first = "wall-clock slice loop"
	}
	time.Sleep(time.Second)
	fmt.Fprintf(out, "target wall=%s\nfirst=%s at wall=%s late=%s\n", deadline.Format("15:04:05"), first, firedAt.Round(0).Format("15:04:05"), time.Now().Round(0).Sub(deadline.Round(0)).Round(time.Second))
	select {
	case t := <-timer.C:
		fmt.Fprintf(out, "long timer fired wall=%s late=%s\n", t.Round(0).Format("15:04:05"), t.Round(0).Sub(deadline.Round(0)).Round(time.Second))
	case t := <-sliceFired:
		fmt.Fprintf(out, "slice loop fired wall=%s late=%s\n", t.Format("15:04:05"), t.Sub(deadline.Round(0)).Round(time.Second))
	case <-time.After(5 * time.Minute):
		fmt.Fprintln(out, "second never fired in 5 min")
	}
}
