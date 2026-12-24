/// What the SwiftUI app stored on this Mac, for the first start of the app that replaces it.
abstract interface class OldPreferences {
  /// The name of its launch mode; null when the user never chose one. Throws an [Exception] when it cannot be read.
  Future<String?> launchMode();
}
