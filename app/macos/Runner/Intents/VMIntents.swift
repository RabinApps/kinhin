import AppIntents

// The actions on one runner VM, and the list to pick it from. The names of the types and parameters must never change;
// see FleetIntents.swift.

/// One runner VM as the picker of Shortcuts shows it: the id with its phase, so a stalled VM is recognizable before it
/// is picked.
@available(macOS 13.0, *)
struct VMEntity: Hashable, Sendable, AppEntity {
  static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Runner VM")
  static let defaultQuery = VMEntityQuery()

  var id: String
  /// The daemon's name for it ("busy", "failed", …).
  var phase: String

  var displayRepresentation: DisplayRepresentation {
    DisplayRepresentation(title: "\(id)", subtitle: "\(phase)")
  }
}

/// Serves the picker from the fleet's current VMs, and looks up the one of a saved shortcut. An id that no longer
/// exists resolves to nothing, and the intent then says so, rather than failing the shortcut.
@available(macOS 13.0, *)
struct VMEntityQuery: EntityQuery {
  func entities(for identifiers: [String]) async throws -> [VMEntity] {
    try await suggestedEntities().filter { identifiers.contains($0.id) }
  }

  func suggestedEntities() async throws -> [VMEntity] {
    try await IntentChannel.shared.instances()
  }
}

@available(macOS 13.0, *)
struct DeleteVMIntent: AppIntent {
  static let title: LocalizedStringResource = "Delete VM"
  /// Destructive: Siri and imported shortcuts must not run it on a locked session.
  static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
  static let description = IntentDescription(
    "Deletes a stalled runner VM without opening the window. Pauses first so autoscale can't recreate it.")

  @Parameter(title: "VM") var vm: VMEntity?

  /// On by default: autoscale undoes a plain delete within one poll when demand remains.
  @Parameter(title: "Pause Fleet First", default: true) var pauseFirst: Bool

  @MainActor
  func perform() async throws -> some IntentResult & ProvidesDialog {
    var arguments: [String: Any] = ["pauseFirst": pauseFirst]
    arguments["id"] = vm?.id
    let text = try await IntentChannel.shared.ask("delete", arguments)
    return .result(dialog: IntentDialog(stringLiteral: text))
  }
}

@available(macOS 13.0, *)
struct DiagnoseVMIntent: AppIntent {
  static let title: LocalizedStringResource = "Diagnose VM"
  static let description = IntentDescription(
    "Reports one runner VM's phase, assigned job, and last error — useful before deleting a stalled VM.")

  @Parameter(title: "VM") var vm: VMEntity?

  @MainActor
  func perform() async throws -> some IntentResult & ProvidesDialog {
    var arguments: [String: Any] = [:]
    arguments["id"] = vm?.id
    let text = try await IntentChannel.shared.ask("diagnose", arguments)
    return .result(dialog: IntentDialog(stringLiteral: text))
  }
}
