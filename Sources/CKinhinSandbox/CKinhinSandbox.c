#ifdef __linux__
// For O_PATH.
#define _GNU_SOURCE
#endif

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

#ifdef __linux__

#include <errno.h>
#include <stdint.h>
#include <sys/syscall.h>
#include <unistd.h>

// The same number on every architecture: it was added after the system call tables were unified.
#ifndef SYS_openat2
#define SYS_openat2 437
#endif

// From <linux/openat2.h>, which a build without the kernel's headers lacks.
struct kinhin_open_how {
    uint64_t flags;
    uint64_t mode;
    uint64_t resolve;
};
#define KINHIN_RESOLVE_NO_MAGICLINKS 0x02
#define KINHIN_RESOLVE_NO_SYMLINKS 0x04

int kinhin_open_without_links(int dirfd, const char *path, int flags, mode_t mode) {
    struct kinhin_open_how how = {
        .flags = (uint64_t)(unsigned int)flags,
        .mode = (uint64_t)mode,
        .resolve = KINHIN_RESOLVE_NO_SYMLINKS | KINHIN_RESOLVE_NO_MAGICLINKS,
    };
    return (int)syscall(SYS_openat2, dirfd, path, &how, sizeof how);
}

#include <fcntl.h>
#include <sys/prctl.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <unistd.h>

// From <linux/landlock.h>, which older kernel headers have only in part. The numbers are the same on every
// architecture.
#define KINHIN_SYS_LANDLOCK_CREATE_RULESET 444
#define KINHIN_SYS_LANDLOCK_ADD_RULE 445
#define KINHIN_SYS_LANDLOCK_RESTRICT_SELF 446
#define KINHIN_LANDLOCK_CREATE_RULESET_VERSION (1U << 0)
#define KINHIN_LANDLOCK_RULE_PATH_BENEATH 1
#define KINHIN_LANDLOCK_RULE_NET_PORT 2

#define KINHIN_FS_EXECUTE (1ULL << 0)
#define KINHIN_FS_WRITE_FILE (1ULL << 1)
#define KINHIN_FS_READ_FILE (1ULL << 2)
#define KINHIN_FS_READ_DIR (1ULL << 3)
#define KINHIN_FS_REMOVE_DIR (1ULL << 4)
#define KINHIN_FS_REMOVE_FILE (1ULL << 5)
#define KINHIN_FS_MAKE_CHAR (1ULL << 6)
#define KINHIN_FS_MAKE_DIR (1ULL << 7)
#define KINHIN_FS_MAKE_REG (1ULL << 8)
#define KINHIN_FS_MAKE_SOCK (1ULL << 9)
#define KINHIN_FS_MAKE_FIFO (1ULL << 10)
#define KINHIN_FS_MAKE_BLOCK (1ULL << 11)
#define KINHIN_FS_MAKE_SYM (1ULL << 12)
#define KINHIN_FS_REFER (1ULL << 13)
#define KINHIN_FS_TRUNCATE (1ULL << 14)
#define KINHIN_NET_BIND_TCP (1ULL << 0)
#define KINHIN_NET_CONNECT_TCP (1ULL << 1)

struct kinhin_ruleset_attr {
    uint64_t handled_access_fs;
    uint64_t handled_access_net;
};

struct kinhin_path_beneath_attr {
    uint64_t allowed_access;
    int32_t parent_fd;
} __attribute__((packed));

struct kinhin_net_port_attr {
    uint64_t allowed_access;
    uint64_t port;
};

static uint64_t kinhin_read_rights(void) { return KINHIN_FS_READ_FILE | KINHIN_FS_READ_DIR; }

// Every right that changes the file system. REFER from ABI 2, TRUNCATE from ABI 3.
static uint64_t kinhin_write_rights(int abi) {
    uint64_t rights = KINHIN_FS_WRITE_FILE | KINHIN_FS_REMOVE_DIR | KINHIN_FS_REMOVE_FILE | KINHIN_FS_MAKE_CHAR |
        KINHIN_FS_MAKE_DIR | KINHIN_FS_MAKE_REG | KINHIN_FS_MAKE_SOCK | KINHIN_FS_MAKE_FIFO | KINHIN_FS_MAKE_BLOCK |
        KINHIN_FS_MAKE_SYM;
    if (abi >= 2) rights |= KINHIN_FS_REFER;
    if (abi >= 3) rights |= KINHIN_FS_TRUNCATE;
    return rights;
}

static uint64_t kinhin_file_rights(void) {
    return KINHIN_FS_EXECUTE | KINHIN_FS_WRITE_FILE | KINHIN_FS_READ_FILE | KINHIN_FS_TRUNCATE;
}

int kinhin_landlock_abi(void) {
    long version = syscall(KINHIN_SYS_LANDLOCK_CREATE_RULESET, NULL, 0, KINHIN_LANDLOCK_CREATE_RULESET_VERSION);
    return version < 0 ? -errno : (int)version;
}

int kinhin_landlock_ruleset(int abi) {
    if (abi < 1) return -ENOSYS;
    struct kinhin_ruleset_attr attr = {
        .handled_access_fs = KINHIN_FS_EXECUTE | kinhin_read_rights() | kinhin_write_rights(abi),
        .handled_access_net = abi >= 4 ? KINHIN_NET_BIND_TCP | KINHIN_NET_CONNECT_TCP : 0,
    };
    // Before ABI 4 the kernel knows only the first field.
    size_t size = abi >= 4 ? sizeof attr : sizeof attr.handled_access_fs;
    long fd = syscall(KINHIN_SYS_LANDLOCK_CREATE_RULESET, &attr, size, 0);
    return fd < 0 ? -errno : (int)fd;
}

int kinhin_landlock_allow_path(int ruleset, int abi, const char *path, kinhin_landlock_kind kind) {
    uint64_t rights = kinhin_read_rights();
    if (kind == KINHIN_LANDLOCK_EXECUTE) rights |= KINHIN_FS_EXECUTE;
    if (kind == KINHIN_LANDLOCK_WRITE) rights |= kinhin_write_rights(abi);
    int fd = open(path, O_PATH | O_CLOEXEC);
    if (fd < 0) return -errno;
    struct stat info;
    if (fstat(fd, &info) != 0) {
        int error = errno;
        close(fd);
        return -error;
    }
    if (!S_ISDIR(info.st_mode)) rights &= kinhin_file_rights();
    struct kinhin_path_beneath_attr attr = {.allowed_access = rights, .parent_fd = fd};
    long result = syscall(KINHIN_SYS_LANDLOCK_ADD_RULE, ruleset, KINHIN_LANDLOCK_RULE_PATH_BENEATH, &attr, 0);
    int error = errno;
    close(fd);
    return result < 0 ? -error : 0;
}

int kinhin_landlock_allow_port(int ruleset, int abi, uint16_t port) {
    if (abi < 4) return -EOPNOTSUPP;
    struct kinhin_net_port_attr attr = {
        .allowed_access = KINHIN_NET_BIND_TCP | KINHIN_NET_CONNECT_TCP, .port = port};
    long result = syscall(KINHIN_SYS_LANDLOCK_ADD_RULE, ruleset, KINHIN_LANDLOCK_RULE_NET_PORT, &attr, 0);
    return result < 0 ? -errno : 0;
}

int kinhin_landlock_enforce(int ruleset) {
    int result = 0;
    if (prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) != 0) {
        result = -errno;
    } else if (syscall(KINHIN_SYS_LANDLOCK_RESTRICT_SELF, ruleset, 0) != 0) {
        result = -errno;
    }
    close(ruleset);
    return result;
}

#else

#include <errno.h>

int kinhin_open_without_links(int dirfd, const char *path, int flags, mode_t mode) {
    (void)dirfd;
    (void)path;
    (void)flags;
    (void)mode;
    errno = ENOSYS;
    return -1;
}

int kinhin_landlock_abi(void) { return -ENOSYS; }

int kinhin_landlock_ruleset(int abi) {
    (void)abi;
    return -ENOSYS;
}

int kinhin_landlock_allow_path(int ruleset, int abi, const char *path, kinhin_landlock_kind kind) {
    (void)ruleset;
    (void)abi;
    (void)path;
    (void)kind;
    return -ENOSYS;
}

int kinhin_landlock_allow_port(int ruleset, int abi, uint16_t port) {
    (void)ruleset;
    (void)abi;
    (void)port;
    return -ENOSYS;
}

int kinhin_landlock_enforce(int ruleset) {
    (void)ruleset;
    return -ENOSYS;
}

#endif
