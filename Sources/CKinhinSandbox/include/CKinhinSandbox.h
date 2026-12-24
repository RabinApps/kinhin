// Two system calls macOS has but does not declare in a public header: `sandbox_check` (variadic, so Swift cannot call
// it) and `csops`. On Linux, `openat2` and Landlock, which Glibc does not wrap. The macOS calls return -1 where the
// platform lacks them; `kinhin_open_without_links` returns -1 with errno ENOSYS; the Landlock calls return a negative
// errno, -ENOSYS on a Mac.
#ifndef CKINHIN_SANDBOX_H
#define CKINHIN_SANDBOX_H

#include <stdint.h>
#include <sys/types.h>

/// Whether the sandbox of process `pid` lets it read `path`: 1 yes, 0 no, -1 unknown. `path` must exist and be free of
/// symbolic links; a process that is not sandboxed may read everything.
int kinhin_sandbox_may_read(pid_t pid, const char *path);

/// Sets CS_RESTRICT on this process (CS_OPS_MARKRESTRICT): other processes of the same user no longer get its
/// environment from `sysctl(KERN_PROCARGS2)`, unless System Integrity Protection is off. 0 on success.
int kinhin_mark_restricted(void);

/// Moves the environment to the heap and zeroes the strings the process started with. `sysctl(KERN_PROCARGS2)` reads
/// that memory, so it then has no values to give, with System Integrity Protection on or off. `getenv` is unchanged.
/// Call while no other thread uses the environment. 0 on success, -1 when a variable could not be copied.
int kinhin_scrub_initial_environment(void);

/// 1 when this process has CS_RESTRICT, 0 when not, -1 unknown.
int kinhin_is_restricted(void);

/// Linux: `openat2(dirfd, path, {flags, mode, RESOLVE_NO_SYMLINKS | RESOLVE_NO_MAGICLINKS})`, an open that fails with
/// ELOOP when any part of `path` is a symbolic link. Glibc has no wrapper, and `syscall` is variadic, so Swift cannot
/// call it. -1 with ENOSYS on a kernel before 5.6 and on other systems; never falls back to a plain open.
int kinhin_open_without_links(int dirfd, const char *path, int flags, mode_t mode);

/// What a Landlock rule grants beneath a path. Each kind includes reading.
typedef enum {
    KINHIN_LANDLOCK_READ = 0,
    KINHIN_LANDLOCK_EXECUTE = 1,
    KINHIN_LANDLOCK_WRITE = 2,
} kinhin_landlock_kind;

/// The kernel's Landlock ABI version, at least 1, or a negative errno when it has none or has it turned off.
int kinhin_landlock_abi(void);

/// A ruleset that handles every file system right `abi` knows, and TCP bind and connect from ABI 4 on: a file descriptor,
/// or a negative errno.
int kinhin_landlock_ruleset(int abi);

/// Grants `kind` beneath `path`, which symbolic links may lead to; only the rights a file can have when it is not a
/// folder. 0, or a negative errno.
int kinhin_landlock_allow_path(int ruleset, int abi, const char *path, kinhin_landlock_kind kind);

/// Grants binding and connecting to TCP `port`. 0, or a negative errno; -EOPNOTSUPP below ABI 4.
int kinhin_landlock_allow_port(int ruleset, int abi, uint16_t port);

/// Sets `PR_SET_NO_NEW_PRIVS` and restricts this thread, and every process it starts, to the ruleset, which it closes.
/// Call before any other thread exists. 0, or a negative errno.
int kinhin_landlock_enforce(int ruleset);

#endif
