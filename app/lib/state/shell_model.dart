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

/// The parts of the Diagnostics page.
enum DiagnosticsPane {
  /// What works and what does not.
  health,

  /// What the daemon wrote.
  logs,

  /// How fast this machine is.
  benchmarks,

  /// The containers on this machine.
  containers,

  /// The tools kinhin uses.
  tools,

  /// Whether the walls between jobs hold.
  isolation,
}

/// Where the user is in the window. One object instead of a stack of routes, so a resize never loses the place.
final class ShellModel extends ChangeNotifier {
  /// Starts at [_section], with the sidebar as the user left it.
  ShellModel({this._section = Section.fleet, this._sidebarFolded = false});

  Section _section;
  DiagnosticsPane _diagnosticsPane = DiagnosticsPane.health;
  String? _openTask;
  bool _galleryOpen = false;
  bool _sidebarFolded;

  /// The page on screen.
  Section get section => _section;

  /// The part of Diagnostics on screen when that section is.
  DiagnosticsPane get diagnosticsPane => _diagnosticsPane;

  /// The name of the task that is open in Tasks; null for the list.
  String? get openTask => _openTask;

  /// Whether the gallery of ready-made tasks is open in Tasks, in place of the list.
  bool get galleryOpen => _galleryOpen;

  /// Whether Tasks shows something in place of its list.
  bool get isDeepInTasks => _openTask != null || _galleryOpen;

  /// Whether the user folded the sidebar to its icons. Only the classes from Regular up have one to fold.
  bool get sidebarFolded => _sidebarFolded;

  /// Goes to [section]. Choosing Tasks again goes back to its list.
  void select(Section section) {
    if (section == _section) {
      backToTasks();
      return;
    }
    _section = section;
    notifyListeners();
  }

  /// Goes to [pane] of Diagnostics, from anywhere.
  void showDiagnostics(DiagnosticsPane pane) {
    _section = Section.diagnostics;
    _diagnosticsPane = pane;
    notifyListeners();
  }

  /// Opens the task [name], from anywhere.
  void showTask(String name) {
    _section = Section.tasks;
    _openTask = name;
    _galleryOpen = false;
    notifyListeners();
  }

  /// Opens the gallery of ready-made tasks.
  void showGallery() {
    _section = Section.tasks;
    _openTask = null;
    _galleryOpen = true;
    notifyListeners();
  }

  /// Goes back to the list of tasks.
  void backToTasks() {
    if (!isDeepInTasks) return;
    _openTask = null;
    _galleryOpen = false;
    notifyListeners();
  }

  /// Folds the sidebar, or opens it again.
  void toggleSidebar() {
    _sidebarFolded = !_sidebarFolded;
    notifyListeners();
  }
}
