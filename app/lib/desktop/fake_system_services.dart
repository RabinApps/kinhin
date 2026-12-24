import 'app_window.dart';
import 'keep_awake.dart';
import 'login_item.dart';
import 'notifier.dart';

/// A window for tests: it notes what happened to it.
final class FakeAppWindow implements AppWindow {
  /// How often it was asked to come to the front.
  int opened = 0;

  /// Whether it was hidden, and not opened since.
  bool isHidden = false;

  /// Whether the app was ended.
  bool hasQuit = false;

  /// Closes the window, as the user does.
  late void Function() close;

  @override
  void open() {
    opened++;
    isHidden = false;
  }

  @override
  void hide() => isHidden = true;

  @override
  void listen({required void Function() onClose}) => close = onClose;

  @override
  void quit() => hasQuit = true;
}

/// Notifications for tests.
final class FakeNotifier implements Notifier {
  /// Everything that was shown, in order.
  final List<Notice> notices = [];

  @override
  Future<void> show(Notice notice) async => notices.add(notice);
}

/// Keeps nothing awake, and notes why it would.
final class FakeKeepAwake implements KeepAwake {
  /// Why the machine is kept awake; null when it is not.
  String? reason;

  @override
  void hold(String reason) => this.reason = reason;

  @override
  void release() => reason = null;
}

/// A list of login items for tests.
final class FakeLoginItem implements LoginItem {
  /// Creates the list. The app is on it if [on].
  FakeLoginItem({this.on = false, this.isSupported = true});

  /// Whether the app is on it.
  bool on;

  /// What the next change throws; null when it works.
  LoginItemFailure? failure;

  @override
  final bool isSupported;

  @override
  Future<bool> isOn() async => on;

  @override
  Future<void> turn({required bool on}) async {
    if (failure case final LoginItemRefused refused) throw refused;
    this.on = on;
    if (failure case final failure?) throw failure;
  }
}
