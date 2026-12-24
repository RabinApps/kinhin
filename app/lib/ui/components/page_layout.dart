import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';
import '../theme/width_class.dart';

/// The frame of every page: title, actions and banners across the top, then the cards in columns. It scrolls as one,
/// only up and down.
class PageLayout extends StatelessWidget {
  /// Creates a page.
  const PageLayout({
    super.key,
    required this.widthClass,
    required this.title,
    this.subtitle,
    this.badges = const [],
    this.actions = const [],
    this.banners = const [],
    this.columns = const [],
    this.body,
    this.footer,
  });

  /// The window's class.
  final WidthClass widthClass;

  /// The page's name. In Narrow the header shows it instead.
  final String title;

  /// What the page is for, under the title or the Narrow header.
  final String? subtitle;

  /// Beside the title.
  final List<Widget> badges;

  /// The page's buttons.
  final List<Widget> actions;

  /// Messages over the cards.
  final List<Widget> banners;

  /// The cards of each column. Screen readers and the Tab key go through one column after the other.
  final List<List<Widget>> columns;

  /// In place of [columns], for a page that fills the height and scrolls by itself: a log, or a list beside its detail.
  final Widget? body;

  /// Under everything, always in view: the bar with Apply.
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final top = [
      if (!widthClass.isNarrow) _Head(this),
      if (widthClass.isNarrow && subtitle != null) _Subtitle(subtitle!),
      if (widthClass.isNarrow && actions.isNotEmpty) _Actions(actions),
      if (banners.isNotEmpty) Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: banners),
    ];
    final padding = EdgeInsets.all(widthClass.pagePadding);
    return Column(
      children: [
        Expanded(
          child: body == null
              ? SingleChildScrollView(
                  // Keeps the place when the layout around it changes at a breakpoint.
                  key: const PageStorageKey('page'),
                  padding: padding,
                  child: _centred(
                    Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [...top, _columns()]),
                  ),
                )
              : Padding(
                  padding: padding,
                  child: _centred(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 14,
                      children: [
                        ...top,
                        Expanded(child: body!),
                      ],
                    ),
                  ),
                ),
        ),
        if (footer case final footer?) Padding(padding: padding.copyWith(top: 8), child: _centred(footer)),
      ],
    );
  }

  Widget _centred(Widget child) => Align(
    alignment: Alignment.topCenter,
    heightFactor: body == null ? 1 : null,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: widthClass.maxPageWidth),
      child: child,
    ),
  );

  Widget _columns() => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 16,
    children: [
      for (final cards in columns)
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: cards),
        ),
    ],
  );
}

class _Actions extends StatelessWidget {
  const _Actions(this.actions);

  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: actions);
}

class _Subtitle extends StatelessWidget {
  const _Subtitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: context.colors.textMuted));
}

/// The title with its badges, and the actions beside it.
class _Head extends StatelessWidget {
  const _Head(this.page);

  final PageLayout page;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        spacing: 12,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Semantics(header: true, child: Text(page.title, style: text.headlineSmall)),
                    ...page.badges,
                  ],
                ),
                if (page.subtitle case final subtitle?) _Subtitle(subtitle),
              ],
            ),
          ),
          // Large text makes the buttons wrap, so that the title keeps its room.
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.65),
            child: _Actions(page.actions),
          ),
        ],
      ),
    );
  }
}
