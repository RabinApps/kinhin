import 'dart:ui';

import 'app_intents.dart';
import 'app_menu.dart';
import 'app_restart.dart';
import 'app_window.dart';
import 'keep_awake.dart';
import 'login_item.dart';
import 'notifier.dart';

/// A window for tests: it notes what happened to it.
final class FakeAppWindow implements AppWindow {
  /// How often it was asked to come to the front. The start of the app does not count.
  int opened = 0;

  /// Whether it is on screen.
  bool isOpen = false;

  /// Whether it was hidden, or not opened yet.
  bool get isHidden => !isOpen;

  /// Whether the app was ended.
  bool hasQuit = false;

  /// Whether the app is in the Dock; null until somebody decided it.
  bool? dock;

  /// How often it was put somewhere.
  int placed = 0;

  /// Closes the window, as the user does.
  late void Function() close;
  late void Function() _onOpen;
  late void Function() _onChange;
  late void Function() _onQuit;

  bool _isMaximized = false;

  /// Whether the user minimized it.
  bool isMinimized = false;

  @override
  Offset? position = Offset.zero;

  @override
  Size size = const Size(1000, 680);

  @override
  List<Rect> screens = [const Rect.fromLTWH(0, 0, 1920, 1080)];

  /// Moves the window, as the user does.
  void move({Offset? to, Size? size, bool isMaximized = false}) {
    position = to ?? position;
    this.size = size ?? this.size;
    _isMaximized = isMaximized;
    _onChange();
  }

  @override
  WindowState get state => switch ((isOpen && !isMinimized, _isMaximized)) {
    (false, _) => WindowState.away,
    (_, true) => WindowState.maximized,
    _ => WindowState.normal,
  };

  @override
  void open() {
    opened++;
    _show();
  }

  @override
  Future<void> openWhenDrawn() async => _show();

  void _show() {
    _onOpen();
    isOpen = true;
  }

  @override
  void hide() => isOpen = false;

  @override
  void listen({
    required void Function() onOpen,
    required void Function() onChange,
    required void Function() onClose,
    required void Function() onQuit,
  }) {
    _onOpen = onOpen;
    _onChange = onChange;
    close = onClose;
    _onQuit = onQuit;
  }

  @override
  void place(Size size, {required Offset? position, required bool isMaximized}) {
    placed++;
    this.size = size;
    this.position = position;
    _isMaximized = isMaximized;
  }

  @override
  set isInDock(bool isInDock) => dock = isInDock;

  @override
  void quit() {
    _onQuit();
    hasQuit = true;
  }
}

/// Shortcuts and Siri for tests.
final class FakeAppIntents implements AppIntents {
  /// What the app does for them. Not set until it is ready.
  late IntentActions actions;

  @override
  void connect(IntentActions actions) => this.actions = actions;
}

/// The menu bar of macOS for tests.
final class FakeAppMenu implements AppMenu {
  /// What is in it, in order.
  List<AppMenuSection> sections = [];

  /// The rows of the section at [index]; a line is null.
  List<String?> texts(int index) => [
    for (final entry in sections[index].entries)
      switch (entry) {
        AppMenuLine() => null,
        AppMenuRow(:final text) => text,
      },
  ];

  /// The row that says [text].
  AppMenuRow row(String text) =>
      sections.expand((section) => section.entries).whereType<AppMenuRow>().firstWhere((row) => row.text == text);

  @override
  void show(List<AppMenuSection> sections) => this.sections = sections;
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
  void hold(String reason) => this.reason ??= reason;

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
  Future<LoginItemState> state() async =>
      on && failure is LoginItemNeedsApproval ? LoginItemState.needsApproval : LoginItemState.from(on);

  @override
  Future<void> turn({required bool on}) async {
    if (failure case final LoginItemRefused refused) throw refused;
    this.on = on;
    if (failure case final failure?) throw failure;
  }
}

/// Restarts nothing.
final class FakeAppRestart implements AppRestart {
  /// How often the next copy was started.
  int starts = 0;

  /// While set, the next copy does not start, for this reason.
  String? problem;

  @override
  Future<void> startNext() async {
    if (problem case final problem?) throw AppRestartFailure(problem);
    starts++;
  }
}
