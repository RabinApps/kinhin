/// The app outside its window: the item in the menu bar of macOS, or in the tray of Windows and Linux.
abstract interface class Tray {
  /// Puts the item there with [menu], or gives the one that is there a new menu.
  void show(TrayMenu menu);

  /// Tells [onMenu] each time the menu opens or closes, where the system tells.
  void listen(void Function({required bool isOpen}) onMenu);

  /// Takes the item away. The next [show] puts it back.
  void remove();

  /// Whether the user can see an item here. Some Linux desktops show none.
  Future<bool> isReachable();
}

/// What the item shows.
final class TrayMenu {
  /// Creates the menu.
  const TrayMenu({required this.label, required this.entries, required this.onOpen, this.title = ''});

  /// A few characters beside the icon, where the system has room for them (macOS only).
  final String title;

  /// The state in words, for the tooltip.
  final String label;

  /// The rows, from the top.
  final List<TrayEntry> entries;

  /// Opens the app, where a click on the item does that instead of showing the rows (Windows).
  final void Function() onOpen;

  /// Every row in reading order; the rows of a submenu come after it.
  List<TrayEntry> get rows => _flat(entries).toList();

  /// Whether [other] has the same rows but for what they say and do. Then an open menu can become that one in place.
  bool hasShapeOf(TrayMenu other) => _sameShape(entries, other.entries);

  /// Whether [other] looks the same. What its rows do is left out.
  bool looksLike(TrayMenu other) => title == other.title && label == other.label && _sameLooks(entries, other.entries);
}

Iterable<TrayEntry> _flat(List<TrayEntry> entries) sync* {
  for (final entry in entries) {
    yield entry;
    if (entry case TraySubmenu(:final entries)) yield* _flat(entries);
  }
}

bool _sameShape(List<TrayEntry> a, List<TrayEntry> b) =>
    a.length == b.length &&
    a.indexed.every(
      (row) => switch ((row.$2, b[row.$1])) {
        (TraySeparator(), TraySeparator()) => true,
        (final TrayAction a, final TrayAction b) => a.shortcut == b.shortcut,
        (final TraySubmenu a, final TraySubmenu b) => _sameShape(a.entries, b.entries),
        _ => false,
      },
    );

bool _sameLooks(List<TrayEntry> a, List<TrayEntry> b) {
  if (a.length != b.length) return false;
  for (final (index, entry) in a.indexed) {
    final same = switch ((entry, b[index])) {
      (TraySeparator(), TraySeparator()) => true,
      (final TrayAction a, final TrayAction b) =>
        a.text == b.text && a.shortcut == b.shortcut && (a.onChosen == null) == (b.onChosen == null),
      (final TraySubmenu a, final TraySubmenu b) => a.text == b.text && _sameLooks(a.entries, b.entries),
      _ => false,
    };
    if (!same) return false;
  }
  return true;
}

/// A row of the menu.
sealed class TrayEntry {
  const TrayEntry();
}

/// A line between two groups.
final class TraySeparator extends TrayEntry {
  /// Creates the line.
  const TraySeparator();
}

/// A row that does something. Without [onChosen] it only says something, in grey.
final class TrayAction extends TrayEntry {
  /// Creates the row.
  const TrayAction(this.text, {this.onChosen, this.shortcut});

  /// What it says.
  final String text;

  /// What it does.
  final void Function()? onChosen;

  /// The key that chooses it together with Command while the menu is open (macOS only).
  final String? shortcut;
}

/// A row that opens more rows.
final class TraySubmenu extends TrayEntry {
  /// Creates the row.
  const TraySubmenu(this.text, this.entries);

  /// What it says.
  final String text;

  /// The rows in it.
  final List<TrayEntry> entries;
}
