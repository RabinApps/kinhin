#include "CKinhinSandbox.h"

#ifdef __APPLE__

#include <crt_externs.h>
#include <dlfcn.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

// From xnu's <sys/codesign.h>.
#define KINHIN_CS_OPS_STATUS 0
#define KINHIN_CS_OPS_MARKRESTRICT 8
#define KINHIN_CS_RESTRICT 0x00000800
// SANDBOX_FILTER_PATH.
#define KINHIN_SANDBOX_FILTER_PATH 1

int sandbox_check(pid_t pid, const char *operation, int type, ...);
int csops(pid_t pid, unsigned int ops, void *useraddr, size_t usersize);

int kinhin_sandbox_may_read(pid_t pid, const char *path) {
    // SANDBOX_CHECK_NO_REPORT: without it every denied check is logged as a sandbox violation.
    const int *no_report = (const int *)dlsym(RTLD_DEFAULT, "SANDBOX_CHECK_NO_REPORT");
    int type = KINHIN_SANDBOX_FILTER_PATH | (no_report ? *no_report : 0);
    int result = sandbox_check(pid, "file-read-data", type, path);
    if (result < 0) return -1;
    return result == 0 ? 1 : 0;
}

int kinhin_mark_restricted(void) {
    return csops(0, KINHIN_CS_OPS_MARKRESTRICT, NULL, 0);
}

int kinhin_scrub_initial_environment(void) {
    int result = 0;
    for (char **entry = *_NSGetEnviron(); *entry != NULL; entry++) {
        char *original = *entry;
        char *copy = strdup(original);
        if (copy == NULL) {
            result = -1;
            continue;
        }
        *entry = copy;
        memset(original, 0, strlen(original));
    }
    // `environ` no longer points at the strings the process started with once anything has called `setenv` or
    // `unsetenv` on that name: the kernel still reports those from the original `envp` array, which follows `argv` on
    // the stack. Every live entry was copied above, so what is left there is safe to erase. Until something calls
    // `setenv`, though, `environ` is that same array and already holds the copies: erasing them would leave this
    // process without `PATH`, tokens or settings.
    char **argv = *_NSGetArgv();
    int argc = *_NSGetArgc();
    if (argv != NULL && argv + argc + 1 != *_NSGetEnviron()) {
        for (char **entry = argv + argc + 1; *entry != NULL; entry++) {
            memset(*entry, 0, strlen(*entry));
        }
    }
    return result;
}

int kinhin_is_restricted(void) {
    uint32_t flags = 0;
    if (csops(getpid(), KINHIN_CS_OPS_STATUS, &flags, sizeof flags) != 0) return -1;
    return (flags & KINHIN_CS_RESTRICT) != 0;
}

#else

int kinhin_sandbox_may_read(pid_t pid, const char *path) {
    (void)pid;
    (void)path;
    return -1;
}

int kinhin_mark_restricted(void) { return -1; }

int kinhin_scrub_initial_environment(void) { return -1; }

int kinhin_is_restricted(void) { return -1; }

#endif
