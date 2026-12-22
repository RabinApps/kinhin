import Foundation

/// The `tart` and `sshpass` that Atlassian's scripts find first on their PATH. Each hands its arguments to the helper.
enum OutsideRunnerShims {
    static let tools = ["tart", "sshpass"]
    static let relay = "relay"

    static func script(tool: String, layout: OutsideRunnerLayout) -> String {
        let relay = ShellWord.quoted("\(layout.link.path)/shims/\(relay)")
        let socket = ShellWord.quoted("\(layout.link.path)/control/broker")
        return "#!/bin/bash\nexec \(relay) \(OutsideRunnerRelay.command) \(socket) \(tool) \"$@\"\n"
    }

    /// `cli` is copied, not linked: an update replaces kinhin while this runner goes on. On one volume the copy takes no
    /// space.
    static func install(_ layout: OutsideRunnerLayout, cli: URL) throws {
        let manager = FileManager.default
        if manager.fileExists(atPath: layout.shims.path) { try manager.removeItem(at: layout.shims) }
        try Paths.createPrivateDirectory(layout.shims)
        let copy = layout.shims.appendingPathComponent(relay)
        try manager.copyItem(at: cli.resolvingSymlinksInPath(), to: copy)
        try manager.setAttributes([.posixPermissions: 0o500], ofItemAtPath: copy.path)
        for tool in tools {
            let file = layout.shims.appendingPathComponent(tool)
            try Paths.writePrivateFile(Data(script(tool: tool, layout: layout).utf8), to: file)
            try manager.setAttributes([.posixPermissions: 0o500], ofItemAtPath: file.path)
        }
    }
}
