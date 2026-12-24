import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/app_version.dart';
import '../../components/app_card.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../system/update_controller.dart';
import '../../theme/width_class.dart';

/// Which version this is, whether there is a newer one, and the button that checks for it or installs it.
class UpdatesCard extends StatelessWidget {
  /// Creates the card.
  const UpdatesCard({super.key, required this.widthClass});

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) {
    final t = context.t.settings.updates;
    final updates = context.watch<UpdateController>();
    final state = updates.state;
    final version = context.read<AppVersion>().text;
    final current = version.isEmpty ? t.unversioned : version;
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      children: [
        Semantics(
          liveRegion: true,
          child: AppRow(
            title: switch (state) {
              UpdateIdle(:final lastChecked?) => t.lastChecked(current: current, when: _moment(context, lastChecked)),
              NoUpdater() || UpdateIdle() => t.version(current: current),
              UpdateChecking() => t.checking(current: current),
              UpToDate(:final lastChecked?) => t.upToDateSince(current: current, when: _moment(context, lastChecked)),
              UpToDate() => t.upToDate(current: current),
              UpdateAvailable(:final version) => t.available(version: version, current: current),
              UpdateFailed(:final reason) => t.failed(reason: reason),
            },
            lines: [if (!updates.canUpdate) t.elsewhere],
            buttons: [
              if (updates.canUpdate)
                AppButton(
                  state is UpdateAvailable ? t.install : t.check,
                  small: true,
                  onPressed: state is UpdateChecking ? null : updates.check,
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// "Dec 24, 2026, 9:10 AM", as the language writes it.
  static String _moment(BuildContext context, DateTime time) {
    final words = MaterialLocalizations.of(context);
    final clock = words.formatTimeOfDay(
      TimeOfDay.fromDateTime(time),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return '${words.formatShortDate(time)}, $clock';
  }
}
