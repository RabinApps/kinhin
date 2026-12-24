import 'dart:async';

import '../../desktop/app_window.dart';
import '../../models/window_place.dart';
import '../../state/app_preferences.dart';

/// Puts the window where the user left it, and keeps where the user puts it.
final class WindowMemory {
  /// Creates the memory of [_window] in [_preferences].
  WindowMemory(this._window, this._preferences);

  /// How long the window must be at rest before its place is kept. The system also gets this long to follow an order.
  static const pause = Duration(milliseconds: 500);

  final AppWindow _window;
  final AppPreferences _preferences;

  /// Runs while the window is on its way to where [restore] sent it, which is not the user's choice.
  Timer? _settling;
  Timer? _resting;

  /// Where it was when it came to rest last.
  WindowPlace? _known;

  /// Where it goes back to when it is no longer maximized.
  late WindowPlace _normal;

  /// Puts the window where it was in the last run.
  void restore() {
    final place = _normal = restoredPlace(_preferences.windowPlace, _window.screens);
    _window.place(place.size, position: place.position, isMaximized: place.isMaximized);
  }

  /// Call this when the window opens.
  void opened() {
    _settling?.cancel();
    _settling = Timer(pause, () => _known = _look() ?? _known);
  }

  /// Call this when the window moved or changed its size.
  void changed() {
    if (_isSettling) return;
    _resting?.cancel();
    _resting = Timer(pause, store);
  }

  /// Keeps where the window is, if the user changed that.
  void store() {
    _resting?.cancel();
    if (_isSettling) return;
    final place = _look();
    if (place == null || place == _known) return;
    _preferences.windowPlace = _known = place;
  }

  bool get _isSettling => _settling?.isActive ?? false;

  WindowPlace? _look() => switch (_window.state) {
    WindowState.away => null,
    WindowState.maximized => _normal.maximized(isMaximized: true),
    WindowState.normal => _normal = WindowPlace(size: _window.size, position: _window.position),
  };

  /// Stops its timers.
  void dispose() {
    _settling?.cancel();
    _resting?.cancel();
  }
}
