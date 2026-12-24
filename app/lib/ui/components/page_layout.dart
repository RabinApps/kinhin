import 'package:material_ui/material_ui.dart';

import '../theme/width_class.dart';

/// The frame of every page: title, actions and banners across the top, then the cards in columns. It scrolls as one,
/// only up and down.
class PageLayout extends StatelessWidget {
  /// Creates a page.
  const PageLayout({
    super.key,
    required this.widthClass,
    required this.title,
    this.badges = const [],
    this.actions = const [],
    this.banners = const [],
    this.columns = const [],
  });

  /// The window's class.
  final WidthClass widthClass;

  /// The page's name. In Narrow the header shows it instead.
  final String title;

  /// Beside the title.
  final List<Widget> badges;

  /// The page's buttons.
  final List<Widget> actions;

  /// Messages over the cards.
  final List<Widget> banners;

  /// The cards of each column. Screen readers and the Tab key go through one column after the other.
  final List<List<Widget>> columns;

  @override
  Widget build(BuildContext context) {
    final buttons = Wrap(spacing: 8, runSpacing: 8, children: actions);
    return SingleChildScrollView(
      // Keeps the place when the layout around it changes at a breakpoint.
      key: const PageStorageKey('page'),
      padding: EdgeInsets.all(widthClass.pagePadding),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: widthClass.maxPageWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              if (!widthClass.isNarrow)
                Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.headlineSmall)),
                          ...badges,
                        ],
                      ),
                    ),
                    buttons,
                  ],
                )
              else if (actions.isNotEmpty)
                buttons,
              if (banners.isNotEmpty)
                Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: banners),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 16,
                children: [
                  for (final cards in columns)
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: cards),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
