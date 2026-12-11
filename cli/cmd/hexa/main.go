package main

import (
	"os"

	"hexa/internal/cmd"
)

func main() {
	os.Exit(cmd.Execute())
}
