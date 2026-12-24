//go:build linux

package main

import "golang.org/x/sys/unix"

// Added by kinhin: a job of this runner runs as the same user, without CAP_SYS_PTRACE, and must not read the
// runner's memory, where its credential is.
func init() {
	if err := unix.Prctl(unix.PR_SET_DUMPABLE, 0, 0, 0, 0); err != nil {
		panic("kinhin: cannot make gitea-runner non-dumpable: " + err.Error())
	}
}
