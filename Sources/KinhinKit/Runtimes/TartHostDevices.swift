import Foundation

/// What Tart connects a VM to on this Mac unless told not to, also with `--no-graphics`: the clipboard (a SPICE agent
/// port any process of the guest can speak to) and the microphone and speakers. A headless runner needs neither, and a
/// job could read what the user copies, replace it, or listen in.
///
/// `--no-usb-accessories` is not among them: it only swaps the virtual keyboard and pointer for other virtual ones.
enum TartHostDevices {
    static let refusals = ["--no-clipboard", "--no-audio"]

    /// The `refusals` that `help` (`tart run --help`) lists.
    static func refusals(supportedBy help: String) -> [String] {
        refusals.filter { help.contains($0) }
    }
}

extension TartController {
    /// The flags that keep a VM off this Mac's clipboard and sound devices. A Tart from before May 2024 rejects them,
    /// and the VM would not boot, so without `required` a Tart whose help does not list one boots without it, with a
    /// warning. A sealed VM always gets them: it needs a Tart newer than that anyway (`--net-softnet-block`).
    func hostDeviceRefusals(required: Bool) async throws -> [String] {
        guard !required else { return TartHostDevices.refusals }
        let help: ShellResult
        do {
            help = try await exec(["run", "--help"], timeout: 20)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            Log.warn("tart", "could not ask tart for its options: \(error.localizedDescription)")
            return TartHostDevices.refusals
        }
        // Cancelled while asking: the caller must not boot a VM nothing waits for.
        try Task.checkCancellation()
        guard help.succeeded else { return TartHostDevices.refusals }
        let supported = TartHostDevices.refusals(supportedBy: help.stdout)
        if supported != TartHostDevices.refusals {
            Log.warn(
                "tart",
                "this tart is too old to keep VMs off this Mac's clipboard and microphone: upgrade it "
                    + "(brew upgrade openai/tools/tart)")
        }
        return supported
    }
}
