import KinhinKit

/// The shell the window's models look at `tart`, `container` and `docker` through: health checks and listings.
/// Tests swap in a fake before they build a model or a window (as they do with `AlertKit.runModal`), and each
/// model keeps the shell it was built with, so work it leaves running never reaches the real tools.
@MainActor
enum RuntimeProbes {
    static var shell: any ShellRunning = Shell()
}
