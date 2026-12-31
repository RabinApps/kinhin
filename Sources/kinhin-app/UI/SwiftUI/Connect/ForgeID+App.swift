import KinhinKit

extension ForgeID {
    /// The forges the app offers in its pickers, wizard and Connect cards.
    /// Kinhin Relay is left out until its screens are designed in
    /// `design/kinhin-app.fig` (see "Design first" in CONTRIBUTING.md): a Relay
    /// account is added with `kinhin auth relay`, and the fleet serves it
    /// whether or not the app shows it.
    static var appCases: [ForgeID] { allCases.filter { $0 != .kinhinRelay } }
}
