/// The app's actions in Shortcuts, Siri and Spotlight. The system may start the app for one of them, without a window.
abstract interface class AppIntents {
  /// Lets [actions] carry out what is asked from now on. Before that, the system's requests wait.
  void connect(IntentActions actions);
}

/// What the actions do. Each answers with the sentence that the system says or shows, or throws an [IntentFailed].
abstract interface class IntentActions {
  /// How the fleet is.
  Future<String> status();

  /// Starts the fleet.
  Future<String> start();

  /// Stops the fleet.
  Future<String> stop();

  /// Pauses the fleet.
  Future<String> pause();

  /// Ends a pause.
  Future<String> resume();

  /// Checks the machine.
  Future<String> doctor();

  /// Deletes the instance [id], after a pause if [pauseFirst]. Null when the user chose none.
  Future<String> deleteInstance(String? id, {required bool pauseFirst});

  /// Tells how the instance [id] is. Null when the user chose none.
  Future<String> diagnoseInstance(String? id);

  /// Turns auto-resume on or off.
  Future<String> setAutoResume({required bool on});

  /// The instances to choose from: each one's id and its phase, by the daemon's name.
  Future<Map<String, String>> instances();
}

/// An action that did not work.
final class IntentFailed implements Exception {
  /// Creates the failure.
  const IntentFailed(this.message);

  /// Why, as a sentence for the user.
  final String message;

  @override
  String toString() => 'IntentFailed: $message';
}
