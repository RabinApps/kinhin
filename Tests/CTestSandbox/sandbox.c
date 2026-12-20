// Points the test process at a private support folder and Tart home before any test code runs.
//
// kinhin reads KINHIN_SUPPORT_DIR once, the first time anything asks for the support folder, and TART_HOME whenever it
// builds a tart command. A test that reaches either without them set would read and write the user's real
// `Application Support/Kinhin` (state, known-hosts, host-instances) and talk to their real Tart fleet. A constructor
// runs at load, before XCTest picks a test, so the variables are in place for every test and every child process.
// Each test process (`swift test --parallel` starts several) gets its own folder. The Swift half, which also stops a
// real tart, container or docker from being launched, is `TestSandbox` in KinhinTestSupport.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

// Defined in KinhinTestSupport. Weak so this object links even where that module is not part of the image.
extern void kinhin_test_sandbox_install(const char *root, const char *supportDir) __attribute__((weak));

__attribute__((constructor)) static void enterSandbox(void) {
    // Not TMPDIR: on macOS that path is long, and the daemon socket inside the support folder is limited to ~100 bytes.
    char root[] = "/tmp/kinhin-test-XXXXXX";
    if (mkdtemp(root) == NULL) {
        fprintf(stderr, "kinhin tests: cannot create a sandbox folder under /tmp; refusing to run against the real support folder\n");
        _exit(70);
    }
    char support[sizeof(root) + 16];
    char tartHome[sizeof(root) + 16];
    snprintf(support, sizeof(support), "%s/Kinhin", root);
    snprintf(tartHome, sizeof(tartHome), "%s/tart", root);
    if (mkdir(support, 0700) != 0 || mkdir(tartHome, 0700) != 0) {
        fprintf(stderr, "kinhin tests: cannot create %s; refusing to run against the real support folder\n", support);
        _exit(70);
    }
    setenv("KINHIN_SUPPORT_DIR", support, 1);
    // Kept for the live attack tests, which are about this Mac's own VM images.
    const char *original = getenv("TART_HOME");
    if (original != NULL) setenv("KINHIN_ORIGINAL_TART_HOME", original, 1);
    setenv("TART_HOME", tartHome, 1);
    char agents[sizeof(root) + 16];
    snprintf(agents, sizeof(agents), "%s/LaunchAgents", root);
    setenv("KINHIN_LAUNCH_AGENTS_DIR", agents, 1);
    if (kinhin_test_sandbox_install != NULL) kinhin_test_sandbox_install(root, support);
}
