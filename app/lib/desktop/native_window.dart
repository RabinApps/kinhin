import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:nativeapi/nativeapi.dart' as native;

import 'app_window.dart';

/// The real window. Every line here calls the system, so no test can run it: it is left out of the coverage gate
/// (coverage-exclusions.json) and holds nothing that could be decided elsewhere.
final class NativeWindow implements AppWindow {
  /// To and from the runner, which keeps the window hidden until this side takes charge of it.
  static const _runner = MethodChannel('kinhin/window');

  native.Window? _window;
  void Function()? _onOpen;
  void Function()? _onQuit;

  /// Places the window on Linux. GTK forgets the position of a hidden window as soon as the answer to its resize
  /// arrives, so this runs just before the window opens, and no sooner.
  void Function()? _placeOnLinux;

  @override
  void listen({
    required void Function() onOpen,
    required void Function() onChange,
    required void Function() onClose,
    required void Function() onQuit,
  }) {
    // Before the tray exists, because on Windows its item brings a hidden window of its own. Only the window's own
    // listener is asked before it closes, and it hears of no other window.
    final window = _window = native.WindowManager.instance.getCurrent();
    if (window == null) return;
    _onOpen = onOpen;
    _onQuit = onQuit;
    window.addListener((event) {
      switch (event) {
        case native.WindowCloseRequestedEvent(:final request):
          request.defer()?.cancel();
          onClose();
        case native.WindowMovedEvent() ||
            native.WindowResizedEvent() ||
            native.WindowMaximizedEvent() ||
            native.WindowRestoredEvent():
          onChange();
        case _:
      }
    });
    // A click on the Dock icon (macOS).
    _runner.setMethodCallHandler((_) async => open());
    unawaited(_runner.invokeMethod<void>('ready'));
  }

  @override
  void open() {
    _onOpen?.call();
    _placeOnLinux?.call();
    _placeOnLinux = null;
    _window
      ?..show()
      ..focus();
  }

  @override
  Future<void> openWhenDrawn() async {
    // The engine draws the first picture also for a hidden window. If it ever does not, an empty window is better than
    // none.
    await WidgetsBinding.instance.waitUntilFirstFrameRasterized.timeout(const Duration(seconds: 2), onTimeout: () {});
    open();
  }

  @override
  void hide() => _window?.hide();

  @override
  WindowState get state {
    final window = _window;
    if (window == null || !window.isVisible || window.isMinimized || window.isFullScreen) return WindowState.away;
    return window.isMaximized ? WindowState.maximized : WindowState.normal;
  }

  /// GTK takes Wayland where there is one, unless it is told not to.
  static final _onWayland =
      Platform.isLinux &&
      (Platform.environment['WAYLAND_DISPLAY'] ?? '').isNotEmpty &&
      !(Platform.environment['GDK_BACKEND'] ?? '').startsWith('x11');

  @override
  Offset? get position {
    if (_onWayland) return null;
    final position = _window!.position;
    return Offset(position.x, position.y);
  }

  /// On Linux without the title bar, whose height is not known before the window is on screen.
  @override
  Size get size {
    final size = Platform.isLinux ? _window!.contentSize : _window!.size;
    return Size(size.width, size.height);
  }

  @override
  List<Rect> get screens {
    final all = native.DisplayManager.instance.getAll();
    return [
      for (final isMain in const [true, false])
        for (final display in all)
          if (display.isPrimary == isMain)
            if (display.workArea case final area) Rect.fromLTWH(area.x, area.y, area.width, area.height),
    ];
  }

  @override
  void place(Size size, {required Offset? position, required bool isMaximized}) {
    final window = _window;
    if (window == null) return;
    if (Platform.isLinux) {
      _placeOnLinux = () {
        window.contentSize = native.Size(width: size.width, height: size.height);
        if (position != null) window.position = native.Point(x: position.dx, y: position.dy);
        if (isMaximized) window.maximize();
      };
      return;
    }
    final corner = position ?? this.position!;
    window.bounds = native.Rectangle(x: corner.dx, y: corner.dy, width: size.width, height: size.height);
    if (isMaximized) window.maximize();
  }

  @override
  set isInDock(bool isInDock) {
    if (Platform.isMacOS) native.Application.instance.setDockIconVisible(isInDock);
  }

  @override
  void quit() {
    _onQuit?.call();
    native.Application.instance.quit(0);
  }
}
