// Two system calls macOS has but does not declare in a public header: `sandbox_check` (variadic, so Swift cannot call
// it) and `csops`. Every function returns -1 where the platform has neither.
#ifndef CKINHIN_SANDBOX_H
#define CKINHIN_SANDBOX_H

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

#endif
