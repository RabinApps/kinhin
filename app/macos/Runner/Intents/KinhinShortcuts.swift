import AppIntents

/// The phrases for Siri and Spotlight, which work without any setup. macOS 13 lacks this way to declare them, and has
/// the actions in Shortcuts only.
@available(macOS 14.0, *)
struct KinhinShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: FleetStatusIntent(),
      phrases: ["How's my \(.applicationName) fleet", "\(.applicationName) status"],
      shortTitle: "Fleet Status", systemImageName: "gauge.with.dots.needle.50percent")
    AppShortcut(
      intent: StartFleetIntent(),
      phrases: ["Start \(.applicationName)"],
      shortTitle: "Start Fleet", systemImageName: "power")
    AppShortcut(
      intent: StopFleetIntent(),
      phrases: ["Stop \(.applicationName)"],
      shortTitle: "Stop Fleet", systemImageName: "stop.circle")
    AppShortcut(
      intent: PauseFleetIntent(),
      phrases: ["Pause \(.applicationName)"],
      shortTitle: "Pause Fleet", systemImageName: "pause.circle")
    AppShortcut(
      intent: ResumeFleetIntent(),
      phrases: ["Resume \(.applicationName)"],
      shortTitle: "Resume Fleet", systemImageName: "play.circle")
    AppShortcut(
      intent: RunDoctorIntent(),
      phrases: ["Run \(.applicationName) diagnostics", "Run \(.applicationName) doctor"],
      shortTitle: "Run Diagnostics", systemImageName: "stethoscope")
    AppShortcut(
      intent: DeleteVMIntent(),
      phrases: ["Delete \(.applicationName) VM"],
      shortTitle: "Delete VM", systemImageName: "trash")
    AppShortcut(
      intent: DiagnoseVMIntent(),
      phrases: ["Diagnose \(.applicationName) VM"],
      shortTitle: "Diagnose VM", systemImageName: "stethoscope")
    AppShortcut(
      intent: EnableAutoResumeIntent(),
      phrases: ["Enable \(.applicationName) auto-resume"],
      shortTitle: "Enable Auto-Resume", systemImageName: "clock.arrow.circlepath")
    AppShortcut(
      intent: DisableAutoResumeIntent(),
      phrases: ["Disable \(.applicationName) auto-resume"],
      shortTitle: "Disable Auto-Resume", systemImageName: "pause.circle")
  }
}
