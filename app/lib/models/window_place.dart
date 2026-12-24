import 'dart:math' as math;
import 'dart:ui';

/// Where the window is, in logical pixels.
final class WindowPlace {
  /// Creates the place.
  const WindowPlace({required this.size, this.position, this.isMaximized = false});

  /// Reads what [toJson] wrote. Null for anything else.
  static WindowPlace? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    double? number(String key) => switch (json[key]) {
      final num value when value.isFinite => value.toDouble(),
      _ => null,
    };
    final (width, height, x, y) = (number('width'), number('height'), number('x'), number('y'));
    if (width == null || height == null || width <= 0 || height <= 0) return null;
    return WindowPlace(
      size: Size(width, height),
      position: x == null || y == null ? null : Offset(x, y),
      isMaximized: json['maximized'] == true,
    );
  }

  /// The smallest window. Each runner sets it too (flutter-design.md, "Window size").
  static const smallest = Size(350, 500);

  /// The window of the first run.
  static const usual = Size(1000, 680);

  /// Its size. While it is maximized, the size that it goes back to.
  final Size size;

  /// Its top left corner; null where the system does not tell (Wayland).
  final Offset? position;

  /// Whether it fills the screen.
  final bool isMaximized;

  /// As a value for the preferences.
  Map<String, Object?> toJson() => {
    if (position case final position?) ...{'x': position.dx, 'y': position.dy},
    'width': size.width,
    'height': size.height,
    'maximized': isMaximized,
  };

  /// The same place, with the window [isMaximized] or not.
  WindowPlace maximized({required bool isMaximized}) =>
      WindowPlace(size: size, position: position, isMaximized: isMaximized);

  @override
  bool operator ==(Object other) =>
      other is WindowPlace && other.size == size && other.position == position && other.isMaximized == isMaximized;

  @override
  int get hashCode => Object.hash(size, position, isMaximized);

  @override
  String toString() => 'WindowPlace(${toJson()})';
}

/// How much of the title bar must be on a screen for the user to take hold of it.
const _grip = Size(100, 20);

/// The top of the window, where the user takes hold of it.
const _titleBarHeight = 40.0;

/// Where to put the window at the start: where it was ([saved]) if that still fits [screens], the free areas of the
/// screens with the main one first.
///
/// It is never smaller than [WindowPlace.smallest], and otherwise never larger than its screen. A window that the user
/// could not take hold of moves to the main screen. Without [saved] it is in the middle.
WindowPlace restoredPlace(WindowPlace? saved, List<Rect> screens) {
  Size fit(Size size, Size room) => Size(
    math.max(WindowPlace.smallest.width, math.min(size.width, room.width)),
    math.max(WindowPlace.smallest.height, math.min(size.height, room.height)),
  );
  final wanted = saved?.size ?? WindowPlace.usual;
  final isMaximized = saved?.isMaximized ?? false;
  // A system that names no screen places the window itself.
  if (screens.isEmpty) return WindowPlace(size: fit(wanted, Size.infinite), isMaximized: isMaximized);

  final position = saved?.position;
  if (position == null) {
    final screen = screens.first;
    final size = fit(wanted, screen.size);
    final middle = screen.center - size.center(Offset.zero);
    return WindowPlace(size: size, position: _inside(screen, size, middle), isMaximized: isMaximized);
  }

  final frame = position & wanted;
  final titleBar = position & Size(wanted.width, _titleBarHeight);
  final reachable = screens.where((screen) {
    final seen = screen.intersect(titleBar);
    return seen.width >= _grip.width && seen.height >= _grip.height;
  });
  if (reachable.isEmpty) {
    final screen = screens.first;
    final size = fit(wanted, screen.size);
    return WindowPlace(size: size, position: _inside(screen, size, position), isMaximized: isMaximized);
  }
  final screen = reachable.reduce((a, b) => _shared(b, frame) > _shared(a, frame) ? b : a);
  return WindowPlace(size: fit(wanted, screen.size), position: position, isMaximized: isMaximized);
}

/// The nearest corner to [corner] from which a window of [size] is all on [screen], or starts at its top left.
Offset _inside(Rect screen, Size size, Offset corner) => Offset(
  math.max(screen.left, math.min(corner.dx, screen.right - size.width)).roundToDouble(),
  math.max(screen.top, math.min(corner.dy, screen.bottom - size.height)).roundToDouble(),
);

/// How much of [frame] is on [screen].
double _shared(Rect screen, Rect frame) {
  final both = screen.intersect(frame);
  return math.max(0, both.width) * math.max(0, both.height);
}
