// Update-glance resets the checkout in /repo to the main branch of its origin.
package main

import (
	"log"
	"os"
	"os/exec"
	"syscall"
)

const repo = "/repo"

func git(args ...string) {
	cmd := exec.Command("git", append([]string{"-C", repo}, args...)...)
	cmd.Stdout = os.Stdout
	cmd.Stderr = os.Stderr
	if err := cmd.Run(); err != nil {
		log.Fatalf("git %v: %v", args, err)
	}
}

func main() {
	// Wait for a running update instead of skipping, because it may have fetched
	// before the latest push. The kernel drops the lock when this exits.
	dir, err := os.Open(repo)
	if err != nil {
		log.Fatal(err)
	}
	defer dir.Close()
	if err := syscall.Flock(int(dir.Fd()), syscall.LOCK_EX); err != nil {
		log.Fatalf("lock %s: %v", repo, err)
	}

	// Give up on a stalled fetch, so it can't block later updates.
	git("-c", "http.lowSpeedLimit=1", "-c", "http.lowSpeedTime=60", "fetch", "origin", "main")
	git("reset", "--hard", "FETCH_HEAD")
}
