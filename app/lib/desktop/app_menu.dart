/// The app's menus in the menu bar of macOS, beside the Apple menu.
abstract interface class AppMenu {
  /// Replaces the menus with [sections]. The first one is the app's own, which macOS titles with the app's name.
  void show(List<AppMenuSection> sections);
}

/// One menu.
final class AppMenuSection {
  /// Creates the menu.
  const AppMenuSection(this.title, this.entries, {this.role});

  /// Its title.
  final String title;

  /// Its rows, from the top.
  final List<AppMenuEntry> entries;

  /// What macOS adds rows of its own to; null when nothing.
  final AppMenuRole? role;
}

/// A menu that macOS knows.
enum AppMenuRole {
  /// Gets the open windows.
  window,

  /// Gets the search field.
  help,
}

/// A row of a menu.
sealed class AppMenuEntry {
  const AppMenuEntry();
}

/// A line between two groups.
final class AppMenuLine extends AppMenuEntry {
  /// Creates the line.
  const AppMenuLine();
}

/// A row that does something.
final class AppMenuRow extends AppMenuEntry {
  /// Creates a row that the app answers.
  const AppMenuRow(this.text, {required void Function() this.onChosen, this.shortcut})
    : command = null,
      withOption = false,
      withShift = false;

  /// Creates a row that macOS answers.
  const AppMenuRow.system(
    this.text,
    SystemCommand this.command, {
    this.shortcut,
    this.withOption = false,
    this.withShift = false,
  }) : onChosen = null;

  /// What it says.
  final String text;

  /// What it does in the app.
  final void Function()? onChosen;

  /// What it does in macOS.
  final SystemCommand? command;

  /// The key that chooses it together with Command.
  final String? shortcut;

  /// Whether the shortcut needs Option, too.
  final bool withOption;

  /// Whether the shortcut needs Shift, too.
  final bool withShift;
}

/// What macOS does by itself. `AppMenu.swift` in the runner has the action for each name.
enum SystemCommand {
  /// Shows the panel with the version.
  about,

  /// Hides the app.
  hide,

  /// Hides the other apps.
  hideOthers,

  /// Shows every app again.
  showAll,

  /// Takes back the last change to a text.
  undo,

  /// Makes it again.
  redo,

  /// Moves the selection to the clipboard.
  cut,

  /// Copies the selection.
  copy,

  /// Inserts the clipboard.
  paste,

  /// Selects everything.
  selectAll,

  /// Puts the window in the Dock.
  minimize,

  /// Closes the window.
  close,
}
