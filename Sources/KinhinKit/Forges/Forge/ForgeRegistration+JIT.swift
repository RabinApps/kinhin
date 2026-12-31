extension ForgeRegistration {
    /// Whether the runner starts from a GitHub JIT config (`run.sh --jitconfig`),
    /// minted (scale sets) or pushed (Relay): one-job ephemeral runners either way.
    var carriesJITConfig: Bool {
        switch self {
        case .jitConfig, .pushed: return true
        case .sharedShortLived, .sharedLongLived, .perRunner: return false
        }
    }
}
