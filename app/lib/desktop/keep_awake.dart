/// Keeps the machine from going to sleep by itself. The screen may still turn off.
abstract interface class KeepAwake {
  /// Keeps it awake until [release]. The system may show [reason] to the user.
  void hold(String reason);

  /// Lets it sleep again.
  void release();
}
