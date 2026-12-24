/// The layout classes of the window. The shell picks one from the window's width and passes it down; nothing asks for
/// the system or the kind of device (`flutter-design.md`, "Responsive rules").
enum WidthClass {
  /// 350 to 649: a drawer, everything in one column.
  narrow(0),

  /// 650 to 859: a rail of icons.
  compact(650),

  /// 860 to 1239: the sidebar beside one column.
  regular(860),

  /// 1240 to 1727: two columns of cards.
  wide(1240),

  /// 1728 and up: three columns.
  extraWide(1728);

  const WidthClass(this.from);

  /// The narrowest window of this class.
  final double from;

  /// The class of a window that is [width] wide.
  static WidthClass of(double width) => values.lastWhere((it) => width >= it.from, orElse: () => narrow);

  /// Whether the page is one full-width column with its title in the header.
  bool get isNarrow => this == narrow;

  /// Whether the sidebar has room for its labels.
  bool get hasSidebar => index >= regular.index;

  /// The space around the page.
  double get pagePadding => isNarrow ? 12 : 24;

  /// The space inside a card.
  double get cardPadding => isNarrow ? 12 : 16;

  /// The widest a page gets. Extra width adds columns, not longer lines.
  double get maxPageWidth => switch (this) {
    narrow => double.infinity,
    compact || regular => 744,
    wide || extraWide => 1680,
  };
}
