import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/alert_settings.dart';
import '../../../schema/host_info.dart';
import '../../../state/config_controller.dart';
import '../../../state/host_controller.dart';
import '../../../state/isolation_controller.dart';
import '../../../state/settings_controller.dart';
import '../../../state/telemetry_controller.dart';
import '../../components/app_banner.dart';
import '../../components/daemon_banners.dart';
import '../../components/live.dart';
import '../../components/page_layout.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import 'alerts_card.dart';
import 'app_cards.dart';
import 'daemon_cards.dart';
import 'language.dart';
import 'launch_card.dart';
import 'reset_card.dart';
import 'telemetry_card.dart';
import 'updates_card.dart';

/// The app and the daemon themselves: login, updates, files, telemetry, alerts, the daemon, reset and support.
///
/// What a card needs and nobody could tell yet leaves the card out; a banner says why.
class SettingsPage extends StatelessWidget {
  /// Creates the page.
  const SettingsPage({super.key, required this.widthClass, this.now = DateTime.now});

  /// The window's class.
  final WidthClass widthClass;

  /// The clock that the age of a problem counts to.
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) {
    final config = context.watch<ConfigController>();
    final settings = context.watch<SettingsController>();
    final isolation = context.watch<IsolationController>();
    final file = config.value;
    final installation = settings.value;
    final onMac = context.select((HostController host) => host.value?.system == HostSystem.macos);
    // What the daemon said last stays on screen, greyed, while it does not answer.
    Widget fromDaemon(Widget card) => Opacity(opacity: config.failure == null ? 1 : 0.5, child: card);
    final app = [
      LanguageCard(widthClass: widthClass),
      LaunchCard(widthClass: widthClass),
      UpdatesCard(widthClass: widthClass),
      if (installation?.commandLine case final tool?) CommandLineCard(tool, widthClass: widthClass),
      if (file != null || installation != null)
        FilesCard(widthClass: widthClass, config: file?.path, logs: installation?.logsFolder),
    ];
    final reporting = [
      fromDaemon(TelemetryCard(widthClass: widthClass, now: now)),
      if (file != null && !file.lacksSettings)
        fromDaemon(AlertsCard(file.config == null ? null : AlertSettings(file.config!), widthClass: widthClass)),
    ];
    final daemon = [
      DaemonCard(widthClass: widthClass),
      if (onMac)
        if (isolation.value?.users case final users?)
          Opacity(
            opacity: isolation.failure == null ? 1 : 0.5,
            child: SandboxCard(users, widthClass: widthClass),
          )
        else if (isolation.value != null || isolation.failure != null)
          UnknownSandboxCard(widthClass: widthClass),
      if (installation != null) ResetCard(widthClass: widthClass),
    ];
    final feedback = feedbackCards(context, widthClass: widthClass);
    final notices = daemonBanners(context, widthClass: widthClass);
    return WhileShown(
      controllers: [config, settings, if (onMac) isolation, context.read<TelemetryController>()],
      child: PageLayout(
        widthClass: widthClass,
        title: context.t.sections.settings,
        banners: [
          // The daemon's own card says it then.
          if (!settings.isChangingDaemon) ...connectionBanners(context, [config, settings], widthClass: widthClass),
          if (file?.problem case final reason?)
            AppBanner(
              context.t.settings.unreadableConfig(reason: reason),
              widthClass: widthClass,
              color: context.colors.error,
            ),
          ...notAppliedBanner(context, widthClass: widthClass),
          if (widthClass != WidthClass.regular) ...notices,
        ],
        columns: switch (widthClass) {
          WidthClass.regular => [
            [...app, ...reporting, ...notices, ...daemon, ...feedback],
          ],
          WidthClass.narrow || WidthClass.compact => [
            [...app, ...reporting, ...daemon, ...feedback],
          ],
          WidthClass.wide => [
            [...app, ...feedback],
            [...reporting, ...daemon],
          ],
          WidthClass.extraWide => [
            app,
            reporting,
            [...daemon, ...feedback],
          ],
        },
      ),
    );
  }
}
