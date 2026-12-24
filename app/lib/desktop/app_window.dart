/// The app's one window, and the program behind it. A hidden window keeps the program running.
abstract interface class AppWindow {
  /// Brings the window to the front, also when it was hidden.
  void open();

  /// Hides the window.
  void hide();

  /// Asks [onClose] each time the user closes the window, which then stays as it is.
  void listen({required void Function() onClose});

  /// Ends the app. The daemon keeps running.
  void quit();
}
