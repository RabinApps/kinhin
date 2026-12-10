import Foundation

/// An Actions-service JWT exchanged for an account's registration token.
struct ScaleSetAdminToken: Sendable {
    let token: String
    let actionsURL: URL
    let expiresAt: Date
    let sourceToken: String
}

/// Attached forges by account name, plus the bookkeeping that changes with
/// them.
struct ForgeState: Sendable {
    var byPlatform: [String: Forge] = [:]
    /// Actions-service JWTs exchanged from account PAT registration tokens.
    var scaleSetAdminTokens: [String: ScaleSetAdminToken] = [:]
    /// Registration-token caches, one per account (created on first use).
    var accountRegistrationTokens: [String: RegistrationTokenCache] = [:]
    /// Listeners (scale-set message sessions) attached to running accounts.
    var scaleSetListeners: [String: [any ForgeListener]] = [:]
    /// Retry schedule for forges that failed at startup (FleetForgeRetry.swift).
    var retry = ForgeRetryState()
}

/// Deletes in progress, behind the engine's `deletes` lock.
struct DeleteState: Sendable {
    /// Instances a `deleteVMRecord` is tearing down right now (from any caller).
    var inFlight: Set<String> = []
    /// Instances the idle reclaim holds while it clears their runner registrations. A reconcile pass sees them as
    /// `.deleting` but must not tear them down: only the reclaim decides.
    var reclaiming: Set<String> = []
    /// Instances whose teardown failed and is being retried. Their `.deleting` records may never go, so they do not
    /// count as a teardown in flight (see `fleetIsIdle`). In memory only: a restart retries each one first.
    var failed: Set<String> = []
    /// The background task of each delete the reconcile pass started, by instance id.
    var tasks: [String: Task<Void, Never>] = [:]
}

/// The engine's serving flags, read by the reconcile loop and forge retry.
struct RunState: Sendable {
    var running = false
    var paused = false
    /// The reconcile loop should run its next pass now (`pollSoon()`).
    var pollNow = false
}
