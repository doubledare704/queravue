package main

import (
	"fmt"
	"os"
)

func main() {
	if len(os.Args) < 3 {
		fmt.Println("usage: sync pg <port>")
		os.Exit(2)
	}
	switch os.Args[1] {
	case "pg":
		pgSpike(os.Args[2])
	case "mongo":
		mongoSpike(os.Args[2], os.Args[3])
	case "mongolost":
		mongoLostSpike(os.Args[2])
	case "tunnel":
		tunnelSpike(os.Args[2])
	case "matrix":
		matrixSpike(os.Args[2], os.Args[3], os.Args[4])
	case "spill":
		spillSpike(os.Args[2])
	default:
		fmt.Println("unknown spike", os.Args[1])
		os.Exit(2)
	}
}

func result(format string, args ...any) { fmt.Printf("RESULT: "+format+"\n", args...) }
