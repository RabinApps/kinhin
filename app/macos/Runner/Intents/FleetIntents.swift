import AppIntents

// The actions on the whole fleet. A saved shortcut finds its action by the app's bundle id and the name of the type, so
// the names here, and those of the parameters, must never change.

@available(macOS 13.0, *)
struct FleetStatusIntent: AppIntent {
  static let title: LocalizedStringResource = "Fleet Status"
  static let description = IntentDescription(
    "Reports whether the runner fleet is running, how busy it is and how many jobs are queued.")

  @MainActor
  func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
    let text = try await IntentChannel.shared.ask("status")
    return .result(value: text, dialog: IntentDialog(stringLiteral: text))
  }
}

@available(macOS 13.0, *)
struct StartFleetIntent: AppIntent {
  static let title: LocalizedStringResource = "Start Fleet"
  static let description = IntentDescription("Starts the runner fleet so queued jobs can begin.")

  @MainActor
  func perform() async throws -> some IntentResult & ProvidesDialog {
    let text = try await IntentChannel.shared.ask("start")
    return .result(dialog: IntentDialog(stringLiteral: text))
  }
}

@available(macOS 13.0, *)
struct StopFleetIntent: AppIntent {
  /// Stopping tears every runner VM down; require an authenticated session.
  static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
  static let title: LocalizedStringResource = "Stop Fleet"
  static let description = IntentDescription("Stops the runner fleet. Running jobs finish before the VMs go down.")

  @MainActor
  func perform() async throws -> some IntentResult & ProvidesDialog {
    let text = try await IntentChannel.shared.ask("stop")
    return .result(dialog: IntentDialog(stringLiteral: text))
  }
}

@available(macOS 13.0, *)
struct PauseFleetIntent: AppIntent {
  static let title: LocalizedStringResource = "Pause Fleet"
  static let description = IntentDescription("Stops the fleet from starting new runner VMs. Running jobs finish.")

  @MainActor
  func perform() async throws -> some IntentResult & ProvidesDialog {
    let text = try await IntentChannel.shared.ask("pause")
    return .result(dialog: IntentDialog(stringLiteral: text))
  }
}

@available(macOS 13.0, *)
struct ResumeFleetIntent: AppIntent {
  static let title: LocalizedStringResource = "Resume Fleet"
  static let description = IntentDescription("Lets a paused fleet start runner VMs again.")

  @MainActor
  func perform() async throws -> some IntentResult & ProvidesDialog {
    let text = try await IntentChannel.shared.ask("resume")
    return .result(dialog: IntentDialog(stringLiteral: text))
  }
}

@available(macOS 13.0, *)
struct RunDoctorIntent: AppIntent {
  static let title: LocalizedStringResource = "Run Diagnostics"
  static let description = IntentDescription(
    "Checks that Tart, the container runtimes, credentials and the base image are ready.")

  @MainActor
  func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
    let text = try await IntentChannel.shared.ask("doctor")
    return .result(value: text, dialog: IntentDialog(stringLiteral: text))
  }
}

@available(macOS 13.0, *)
struct EnableAutoResumeIntent: AppIntent {
  static let title: LocalizedStringResource = "Enable Auto-Resume"
  static let description = IntentDescription("Lets a paused fleet resume on its own once the job queue is empty.")

  @MainActor
  func perform() async throws -> some IntentResult & ProvidesDialog {
    let text = try await IntentChannel.shared.ask("autoResume", ["on": true])
    return .result(dialog: IntentDialog(stringLiteral: text))
  }
}

@available(macOS 13.0, *)
struct DisableAutoResumeIntent: AppIntent {
  static let title: LocalizedStringResource = "Disable Auto-Resume"
  static let description = IntentDescription("Makes a pause hold until the fleet is resumed by hand.")

  @MainActor
  func perform() async throws -> some IntentResult & ProvidesDialog {
    let text = try await IntentChannel.shared.ask("autoResume", ["on": false])
    return .result(dialog: IntentDialog(stringLiteral: text))
  }
}
