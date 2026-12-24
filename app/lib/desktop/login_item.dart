/// The system's list of what opens when the user logs in. The system is the only one who knows whether the app is on it,
/// because the user can also change it there.
abstract interface class LoginItem {
  /// Whether this copy of the app can be on the list.
  bool get isSupported;

  /// Whether the app is on it.
  Future<LoginItemState> state();

  /// Puts the app on the list, or takes it off. Throws a [LoginItemFailure].
  Future<void> turn({required bool on});
}

/// Whether the app opens at login.
enum LoginItemState {
  /// It is not on the list, or the user turned it off there.
  off,

  /// It is on the list, but the user must allow it in the system's settings first (macOS).
  needsApproval,

  /// It is on the list.
  on;

  /// [on] or [off].
  // ignore: avoid_positional_boolean_parameters
  static LoginItemState from(bool isOn) => isOn ? on : off;
}

/// Why the list did not change.
sealed class LoginItemFailure implements Exception {
  const LoginItemFailure();
}

/// The app is on the list, but the user must allow it in the system's settings first.
final class LoginItemNeedsApproval extends LoginItemFailure {
  /// Creates the failure.
  const LoginItemNeedsApproval();
}

/// The system said no.
final class LoginItemRefused extends LoginItemFailure {
  /// Creates the failure.
  const LoginItemRefused(this.reason);

  /// Why, in the system's words.
  final String reason;

  @override
  String toString() => reason;
}
