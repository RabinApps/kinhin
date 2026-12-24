import 'package:flutter/foundation.dart';

/// The app's pages, in the order of the sidebar.
enum Section {
  /// The fleet and its jobs.
  fleet,

  /// Scheduled and one-off tasks.
  tasks,

  /// Where jobs run, and how many.
  runtimes,

  /// The forges and their tokens.
  accounts,

  /// The tools in the images.
  toolchains,

  /// How jobs are kept apart.
  isolation,

  /// Health, logs, benchmarks.
  diagnostics,

  /// The app and the daemon.
  settings,
}

/// Where the user is in the window. One object instead of a stack of routes, so a resize never loses the place.
final class ShellModel extends ChangeNotifier {
  Section _section = Section.fleet;
  bool _sidebarFolded = false;

  /// The page on screen.
  Section get section => _section;

  /// Whether the user folded the sidebar to its icons. Only the classes from Regular up have one to fold.
  bool get sidebarFolded => _sidebarFolded;

  /// Goes to [section].
  void select(Section section) {
    if (section == _section) return;
    _section = section;
    notifyListeners();
  }

  /// Folds the sidebar, or opens it again.
  void toggleSidebar() {
    _sidebarFolded = !_sidebarFolded;
    notifyListeners();
  }
}
