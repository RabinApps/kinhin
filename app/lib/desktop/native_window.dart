import 'package:nativeapi/nativeapi.dart' as native;

import 'app_window.dart';

/// The real window. Every line here calls the system, so no test can run it: it is left out of the coverage gate
/// (coverage-exclusions.json) and holds nothing that could be decided elsewhere.
final class NativeWindow implements AppWindow {
  native.Window? _window;

  @override
  void listen({required void Function() onClose}) {
    // Before the tray exists, because on Windows its item brings a hidden window of its own. Only the window's own
    // listener is asked before it closes.
    _window = native.WindowManager.instance.getCurrent()
      ?..addListener((event) {
        if (event is! native.WindowCloseRequestedEvent) return;
        event.request.defer()?.cancel();
        onClose();
      });
  }

  @override
  void open() {
    _window
      ?..show()
      ..focus();
  }

  @override
  void hide() => _window?.hide();

  @override
  void quit() => native.Application.instance.quit(0);
}
