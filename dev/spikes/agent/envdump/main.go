package main

import (
	"fmt"
	"os"
	"sort"
	"strings"
)

func main() {
	for _, k := range []string{"SSH_AUTH_SOCK", "TMPDIR", "DBUS_SESSION_BUS_ADDRESS", "XDG_RUNTIME_DIR", "HOME", "PATH", "USER"} {
		v, ok := os.LookupEnv(k)
		fmt.Printf("%s set=%v value=%q\n", k, ok, v)
	}
	var names []string
	for _, e := range os.Environ() {
		names = append(names, strings.SplitN(e, "=", 2)[0])
	}
	sort.Strings(names)
	fmt.Println("all names:", strings.Join(names, " "))
}
