package main

import (
	"bufio"
	"fmt"
	"os"
	"strconv"
	"time"
)

func main() {
	f, _ := os.Create(os.Args[1])
	w := bufio.NewWriterSize(f, 64<<10)
	start := time.Now()
	w.WriteString("id,name,email,amount,created\n")
	for i := 0; i < 1_000_000; i++ {
		w.WriteString(strconv.Itoa(i))
		w.WriteString(",user number ")
		w.WriteString(strconv.Itoa(i * 7919 % 100003))
		w.WriteString(",user")
		w.WriteString(strconv.Itoa(i))
		w.WriteString("@example.com,")
		w.WriteString(strconv.FormatFloat(float64(i)*1.37, 'f', 2, 64))
		w.WriteString(",2026-01-01T00:00:00Z\n")
	}
	w.Flush()
	f.Sync()
	f.Close()
	fmt.Printf("elapsed=%s\n", time.Since(start).Round(time.Millisecond))
}
