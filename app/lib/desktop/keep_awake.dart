/// Keeps the machine from going to sleep by itself. The screen may still turn off.
abstract interface class KeepAwake {
  /// Keeps it awake until [release]. The system may show [reason] to the user. Call it again now and then: it does
  /// nothing while the machine is kept awake, and starts anew what the system ended.
  void hold(String reason);

  /// Lets it sleep again.
  void release();
}
