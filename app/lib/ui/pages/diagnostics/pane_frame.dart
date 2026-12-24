import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../schema/host_info.dart';
import '../../../state/host_controller.dart';
import '../../../state/live_controller.dart';
import '../../components/live.dart';
import '../../components/page_layout.dart';
import '../../theme/width_class.dart';

/// What all panes share: the page's head with the [choice] of the pane under it.
class PaneFrame {
  /// Creates the frame.
  const PaneFrame({required this.widthClass, required this.choice});

  /// The window's class.
  final WidthClass widthClass;

  /// The control that chooses the pane.
  final Widget choice;

  /// A page of cards. The cards go into one column, or into as many as the class has and there are lists.
  Widget cards(BuildContext context, {List<Widget> banners = const [], required List<List<Widget>> columns}) => _page(
    context,
    banners: banners,
    columns: switch (widthClass) {
      WidthClass.narrow || WidthClass.compact || WidthClass.regular => [columns.expand((cards) => cards).toList()],
      WidthClass.wide => [columns.first, columns.skip(1).expand((cards) => cards).toList()],
      WidthClass.extraWide => columns,
    },
  );

  /// A page that [body] fills.
  Widget filled(BuildContext context, {List<Widget> banners = const [], required Widget body}) =>
      _page(context, banners: banners, body: body);

  /// The banners of [controllers] whose last look failed. The first one with a failure speaks.
  List<Widget> failures(BuildContext context, List<LiveController<Object>> controllers) => connectionBanners(context, [
    for (final controller in controllers)
      if (controller.failure != null) controller,
  ], widthClass: widthClass);

  Widget _page(
    BuildContext context, {
    required List<Widget> banners,
    List<List<Widget>> columns = const [],
    Widget? body,
  }) => PageLayout(
    widthClass: widthClass,
    title: context.t.sections.diagnostics,
    subtitle: context.t.diagnostics.subtitle,
    banners: [choice, ...banners],
    columns: columns,
    body: body,
  );
}

/// Whether the daemon runs on a Mac. Until it says so, whether this app does.
bool daemonOnMac(BuildContext context) => switch (context.select((HostController host) => host.value?.system)) {
  final system? => system == HostSystem.macos,
  null => defaultTargetPlatform == TargetPlatform.macOS,
};
