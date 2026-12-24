import 'tray.dart';

/// A tray for tests: it notes what it was asked to do, and chooses rows.
final class FakeTray implements Tray {
  /// Every menu it was given, in order.
  final List<TrayMenu> menus = [];

  /// Whether the item is there.
  bool isThere = false;

  /// What [isReachable] answers.
  bool reachable = true;

  /// The menu that is there.
  TrayMenu get menu => menus.last;

  /// Every row of the menu that says something, with the rows of its submenus.
  List<TrayEntry> get rows => [
    for (final entry in menu.entries)
      if (entry case TraySubmenu(:final entries)) ...[entry, ...entries] else if (entry is TrayAction) entry,
  ];

  /// What the rows say.
  List<String> get texts => [
    for (final row in rows)
      if (row case TrayAction(:final text) || TraySubmenu(:final text)) text,
  ];

  /// Chooses the row that says [text]. It must be there and do something.
  void choose(String text) => rows.whereType<TrayAction>().firstWhere((row) => row.text == text).onChosen!();

  @override
  void show(TrayMenu menu) {
    menus.add(menu);
    isThere = true;
  }

  @override
  void remove() => isThere = false;

  @override
  Future<bool> isReachable() async => reachable;
}
