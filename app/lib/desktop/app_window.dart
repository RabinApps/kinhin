import 'dart:ui';

/// What the window looks like now.
enum WindowState {
  /// It has the size and the position that the user gave it.
  normal,

  /// It fills the screen, and goes back to its normal size after that.
  maximized,

  /// It is hidden, minimized or in full screen, so its frame says nothing.
  away,
}

/// The app's one window, and the program behind it. A hidden window keeps the program running.
///
/// It starts hidden: the runner shows it by itself only when nobody calls [listen] in time.
abstract interface class AppWindow {
  /// Brings the window to the front, also when it was hidden.
  void open();

  /// Opens the window for the first time, as soon as there is something to see in it.
  Future<void> openWhenDrawn();

  /// Hides the window.
  void hide();

  /// Takes charge of the window. [onOpen] is told each time before it opens, [onChange] after it moved or changed its
  /// size, and [onQuit] before the app ends. [onClose] is asked each time the user closes the window, which then stays
  /// as it is.
  void listen({
    required void Function() onOpen,
    required void Function() onChange,
    required void Function() onClose,
    required void Function() onQuit,
  });

  /// What it looks like now.
  WindowState get state;

  /// Its top left corner in logical pixels; null where the system does not tell (Wayland).
  Offset? get position;

  /// Its size in logical pixels.
  Size get size;

  /// The part of each screen that a window may use, in logical pixels. The main screen comes first.
  List<Rect> get screens;

  /// Moves the window. If [isMaximized], this is the frame that it goes back to. A null [position] leaves that to the
  /// system.
  void place(Size size, {required Offset? position, required bool isMaximized});

  /// Whether the app has an icon in the Dock (macOS only).
  set isInDock(bool isInDock);

  /// Ends the app. The daemon keeps running.
  void quit();
}
