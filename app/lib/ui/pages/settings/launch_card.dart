import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../desktop/system_services.dart';
import '../../../i18n/translations.g.dart';
import '../../../models/config_values.dart';
import '../../../schema/config_file.dart';
import '../../../state/app_preferences.dart';
import '../../../state/config_controller.dart';
import '../../components/app_card.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/fields.dart';
import '../../components/on_mac.dart';
import '../../components/run_action.dart';
import '../../system/login_item_host.dart';
import '../../system/login_switch.dart';
import '../../system/tray_access.dart';
import '../../theme/width_class.dart';

/// What the app shows when it opens, and what happens at login. Only the last switch needs the daemon.
class LaunchCard extends StatefulWidget {
  /// Creates the card.
  const LaunchCard({super.key, required this.widthClass});

  /// The window's class.
  final WidthClass widthClass;

  @override
  State<LaunchCard> createState() => _LaunchCardState();
}

class _LaunchCardState extends State<LaunchCard> {
  late final AppLifecycleListener _listener;
  late bool _hasTray = context.read<SystemServices>().tray != null;

  @override
  void initState() {
    super.initState();
    // The user may come back from the system's settings, where both can change.
    _listener = AppLifecycleListener(onResume: _look);
    _look();
  }

  void _look() {
    unawaited(context.read<LoginSwitch>().look());
    unawaited(_lookForTray());
  }

  Future<void> _lookForTray() async {
    final isReachable = await canReachTray(context.read<SystemServices>().tray);
    if (mounted && isReachable != _hasTray) setState(() => _hasTray = isReachable);
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t.settings;
    final login = context.watch<LoginSwitch>();
    final config = context.watch<ConfigController>();
    final file = config.value?.config;
    return AppCard(
      widthClass: widget.widthClass,
      title: t.launch.title,
      children: [
        _ModeChoice(hasTray: _hasTray),
        AppRow(
          title: t.launch.atLogin,
          lines: [
            if (!login.isSupported) context.onMac ? t.launch.notInstalled : t.launch.notInstalledMachine,
            if (login.needsApproval) t.launch.loginFailed.needsApproval,
          ],
          muted: !login.isSupported,
          trailing: AppSwitch(
            label: t.launch.atLogin,
            value: login.isOn,
            // The card is built anew when the window crosses a breakpoint; its navigator stays.
            onChanged: login.isSupported
                ? (on) => unawaited(changeLoginItem(Navigator.of(context).context, on: on))
                : null,
          ),
        ),
        AppRow(
          title: t.launch.startFleet,
          muted: file == null || config.failure != null,
          trailing: AppSwitch(
            label: t.launch.startFleet,
            value: isOn(file?.autostart, otherwise: true),
            onChanged: config.canAct && file != null
                ? (on) => runAction(
                    context,
                    () => config.edit([
                      SetValues({'autostart': on}),
                    ]),
                    failureTitle: t.notApplied,
                  )
                : null,
          ),
        ),
      ],
    );
  }
}

/// The choice of what the app shows. Segments beside the text or under it, or a menu, by the room in the card.
class _ModeChoice extends StatelessWidget {
  const _ModeChoice({required this.hasTray});

  /// The narrowest card with the segments beside the text, at the normal text size.
  static const _roomBeside = 640.0;

  /// The narrowest card with segments at all.
  static const _roomForSegments = 440.0;

  /// Whether the user can see an item in the menu bar. Without one, an app that shows only that would be out of reach.
  final bool hasTray;

  @override
  Widget build(BuildContext context) {
    final t = context.t.settings.launch;
    final onMac = context.onMac;
    final text = Theme.of(context).textTheme;
    final preferences = context.watch<AppPreferences>();
    final names = {
      LaunchMode.windowAndMenuBar: onMac ? t.modes.windowAndMenuBar : t.modes.windowAndMenuBarMachine,
      LaunchMode.windowOnly: t.modes.windowOnly,
      if (hasTray) LaunchMode.menuBarOnly: onMac ? t.modes.menuBarOnly : t.modes.menuBarOnlyMachine,
    };
    // The stored choice stays: the user may have a menu bar again tomorrow.
    final mode = names.containsKey(preferences.launchMode) ? preferences.launchMode : LaunchMode.windowAndMenuBar;
    void choose(LaunchMode mode) => preferences.launchMode = mode;
    final effects = [
      ?switch (mode) {
        LaunchMode.windowAndMenuBar when !hasTray => null,
        LaunchMode.windowAndMenuBar => onMac ? t.effects.windowAndMenuBar : t.effects.windowAndMenuBarMachine,
        LaunchMode.windowOnly => onMac ? t.effects.windowOnly : t.effects.windowOnlyMachine,
        LaunchMode.menuBarOnly => t.effects.menuBarOnly,
      },
      if (!hasTray) onMac ? t.noMenuBar : t.noMenuBarMachine,
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaler = MediaQuery.textScalerOf(context);
        if (constraints.maxWidth < scaler.scale(_roomForSegments)) {
          return Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppSelect(label: t.show, semanticLabel: t.shows, value: mode, options: names, onChanged: choose),
                const SizedBox(height: 4),
                for (final effect in effects)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(effect, style: text.bodySmall),
                  ),
              ],
            ),
          );
        }
        final words = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 3,
          children: [
            Text(t.show, style: text.labelLarge),
            for (final effect in effects) Text(effect, style: text.bodySmall),
          ],
        );
        final segments = Semantics(
          container: true,
          label: t.shows,
          child: AppSegments(value: mode, options: names, onChanged: choose),
        );
        return RowBox(
          child: constraints.maxWidth >= scaler.scale(_roomBeside)
              ? Row(
                  spacing: 16,
                  children: [
                    Expanded(child: words),
                    segments,
                  ],
                )
              : Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [words, segments]),
        );
      },
    );
  }
}
