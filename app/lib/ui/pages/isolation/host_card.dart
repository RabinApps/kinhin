import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/isolation_overview.dart';
import '../../components/app_banner.dart';
import '../../components/app_card.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import 'isolation_text.dart';

/// Everything that is configured to run on the machine itself.
class HostCard extends StatelessWidget {
  /// Creates the card.
  const HostCard(this.overview, {super.key, required this.widthClass, required this.onMac});

  /// The settings.
  final IsolationOverview overview;

  /// The window's class.
  final WidthClass widthClass;

  /// Whether the daemon runs on a Mac.
  final bool onMac;

  @override
  Widget build(BuildContext context) {
    final t = context.t.isolation.host;
    final colors = context.colors;
    final names = [...overview.hostRoutes, ...overview.unisolatedTasks];
    final (:isolation, :route) = overview.hostIsolation;
    return AppCard(
      widthClass: widthClass,
      title: onMac ? t.title : t.titleMachine,
      subtitle: onMac ? t.subtitle : t.subtitleMachine,
      children: [
        for (final name in names)
          AppRow(
            title: name,
            trailing: AppBadge(t.unisolated, color: colors.error),
          ),
        if (names.isEmpty) Note(onMac ? t.nothing : t.nothingMachine),
        // A Mac keeps the tokens in the Keychain, away from what runs as the user.
        if (names.isNotEmpty && !onMac) Note(context.t.runtimesPage.host.rights, color: colors.warn),
        ...switch (isolation) {
          HostRouteIsolation.asChosen => const <Widget>[],
          HostRouteIsolation.refused => [
            const SizedBox(height: 10),
            AppBanner(
              t.refused(route: t.refusedRoute(pattern: route!)),
              widthClass: widthClass,
              color: colors.error,
            ),
          ],
          HostRouteIsolation.unisolatedForNow => [
            const SizedBox(height: 10),
            AppBanner(t.warning, widthClass: widthClass, color: colors.warn),
            for (final line in context.t.hostSandboxBlocks(onMac: onMac)) Note('• $line'),
          ],
        },
      ],
    );
  }
}
