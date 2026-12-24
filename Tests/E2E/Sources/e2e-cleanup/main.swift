import E2ESupport
import Foundation

// Called by scripts/e2e-sweep.sh, which explains it.
// Prompt progress lines in a pipe. Glibc's `stdout` is not usable under strict concurrency; exit flushes it there.
#if canImport(Darwin)
    setvbuf(stdout, nil, _IOLBF, 0)
#endif
exit(await RemoteCleanup.run(everything: CommandLine.arguments.contains("--all")) ? 0 : 1)
