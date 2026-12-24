// RuntimePool — the `runs-on:` markers a job may name on their own.
extension RuntimePool {
    /// The container and Docker markers among `labels`, lowercased: `kinhin-docker`, `kinhin-container` and a named
    /// pool's `kinhin-container-<name>`. Only this fleet's runners carry one, so a job may ask for it alone. The host
    /// marker is left out: a host job must carry the fleet's labels too.
    static func optInMarkers(in labels: [String]) -> [String] {
        let markers = [RuntimeID.appleContainer, .docker].compactMap { exclusiveMarker(for: $0) }
        return labels.map { $0.lowercased() }.filter { label in
            markers.contains { label == $0 || label.hasPrefix("\($0)-") }
        }
    }
}
