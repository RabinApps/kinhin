import Foundation

enum TaskOutput {
    /// The most of a task's stdout and stderr each, kept in memory by the shell that runs it. The log streams
    /// through `TaskLogBuffer`; only an exit code and a failed launch's stderr are read from the result.
    static let retainedLimit = 64 * 1024
}
