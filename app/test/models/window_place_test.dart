import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/models/window_place.dart';

void main() {
  const main = Rect.fromLTWH(0, 25, 1600, 975);
  const left = Rect.fromLTWH(-1200, 0, 1200, 900);

  WindowPlace restored(
    Offset? position,
    Size size, {
    List<Rect> screens = const [main, left],
    bool isMaximized = false,
  }) => restoredPlace(WindowPlace(size: size, position: position, isMaximized: isMaximized), screens);

  WindowPlace at(double x, double y, double width, double height, {bool isMaximized = false}) =>
      WindowPlace(position: Offset(x, y), size: Size(width, height), isMaximized: isMaximized);

  test('the first window is in the middle of the main screen', () {
    expect(restoredPlace(null, [main, left]), at(300, 173, 1000, 680));
  });

  test('a screen smaller than the first window shrinks it, down to the smallest one', () {
    expect(restoredPlace(null, [const Rect.fromLTWH(0, 30, 800, 570)]), at(0, 30, 800, 570));
    expect(restoredPlace(null, [const Rect.fromLTWH(10, 30, 300, 400)]), at(10, 30, 350, 500));
  });

  test('a window that fits comes back where it was, on any screen', () {
    expect(restored(const Offset(200, 120), const Size(820, 600)), at(200, 120, 820, 600));
    expect(restored(const Offset(-1000, 50), const Size(820, 600)), at(-1000, 50, 820, 600));
    // Partly outside is the user's choice as long as they can take hold of it.
    expect(restored(const Offset(1400, 700), const Size(820, 600)), at(1400, 700, 820, 600));
    expect(restored(const Offset(-7, 25), const Size(820, 600), screens: [main]), at(-7, 25, 820, 600));
  });

  test('the size stays between the smallest window and the screen', () {
    expect(restored(const Offset(0, 25), const Size(10, 10)), at(0, 25, 350, 500));
    expect(restored(const Offset(0, 25), const Size(9000, 9000)), at(0, 25, 1600, 975));
    // The screen that shows more of it counts.
    expect(restored(const Offset(-1100, 25), const Size(1500, 950)), at(-1100, 25, 1200, 900));
    expect(restored(const Offset(-300, 25), const Size(1500, 950)), at(-300, 25, 1500, 950));
  });

  test('a window that cannot be reached moves to the main screen', () {
    // Its screen is gone.
    expect(restored(const Offset(-1000, 50), const Size(820, 600), screens: [main]), at(0, 50, 820, 600));
    expect(restored(const Offset(5000, 5000), const Size(820, 600)), at(780, 400, 820, 600));
    // Its title bar is above every screen, below, or only a sliver of it can be seen.
    expect(restored(const Offset(200, -300), const Size(820, 600), screens: [main]), at(200, 25, 820, 600));
    expect(restored(const Offset(200, 995), const Size(820, 600)), at(200, 400, 820, 600));
    expect(restored(const Offset(1550, 100), const Size(820, 600)), at(780, 100, 820, 600));
    expect(restored(const Offset(1e300, -1e300), const Size(1e300, 1e300)), at(0, 25, 1600, 975));
  });

  test('without a position it is in the middle, in its own size', () {
    expect(restored(null, const Size(600, 575)), at(500, 225, 600, 575));
  });

  test('a maximized window keeps the size that it goes back to', () {
    expect(
      restored(const Offset(200, 120), const Size(820, 600), isMaximized: true),
      at(200, 120, 820, 600, isMaximized: true),
    );
  });

  test('without a screen the system places it', () {
    expect(restoredPlace(null, []), const WindowPlace(size: Size(1000, 680)));
    expect(restored(const Offset(9, 9), const Size(1, 1), screens: []), const WindowPlace(size: Size(350, 500)));
  });

  test('is the same after it was written and read', () {
    for (final place in [at(-5, 7.5, 820, 600, isMaximized: true), const WindowPlace(size: Size(400, 500))]) {
      expect(WindowPlace.fromJson(place.toJson()), place);
      expect(WindowPlace.fromJson(place.toJson()).hashCode, place.hashCode);
    }
    expect(at(1, 2, 3, 4).toString(), 'WindowPlace({x: 1.0, y: 2.0, width: 3.0, height: 4.0, maximized: false})');
    expect(at(1, 2, 3, 4), isNot(at(1, 2, 3, 4, isMaximized: true)));
  });

  test('nonsense reads as nothing', () {
    for (final json in <Object?>[
      null,
      'wide',
      [1, 2],
      <String, Object?>{},
      {'width': 800},
      {'width': '800', 'height': 600},
      {'width': 0, 'height': 600},
      {'width': 800, 'height': -1},
      {'width': double.nan, 'height': 600},
      {'width': 800, 'height': double.infinity},
    ]) {
      expect(WindowPlace.fromJson(json), isNull, reason: '$json');
    }
    // Half a position is none.
    expect(
      WindowPlace.fromJson(const {'width': 800, 'height': 600, 'x': 4, 'y': null, 'maximized': 'yes'}),
      const WindowPlace(size: Size(800, 600)),
    );
  });
}
