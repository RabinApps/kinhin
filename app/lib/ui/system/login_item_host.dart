import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../desktop/login_item.dart';
import '../../i18n/translations.g.dart';
import '../../state/settings_controller.dart';
import '../components/app_dialog.dart';
import 'login_switch.dart';

/// Puts the app on the list of what opens at login, or takes it off, and says when that did not work.
Future<void> changeLoginItem(BuildContext context, {required bool on}) async {
  final failure = await context.read<LoginSwitch>().turn(on: on);
  if (failure == null || !context.mounted) return;
  final t = context.t.settings.launch.loginFailed;
  await showFailure(
    context,
    title: t.title,
    message: switch (failure) {
      LoginItemNeedsApproval() => t.needsApproval,
      LoginItemRefused(:final reason) => on ? t.notAdded(reason: reason) : t.notRemoved(reason: reason),
    },
  );
}

/// Takes the app off that list when a reset erased the settings: an app that was reset must not open by itself.
class LoginItemHost extends StatefulWidget {
  /// Creates the host.
  const LoginItemHost({super.key, required this.child});

  /// What is in the window.
  final Widget child;

  @override
  State<LoginItemHost> createState() => _LoginItemHostState();
}

class _LoginItemHostState extends State<LoginItemHost> {
  late final SettingsController _settings = context.read<SettingsController>();

  @override
  void initState() {
    super.initState();
    // Made here, it knows the answer before the page that shows it opens.
    final login = context.read<LoginSwitch>();
    _settings.onSettingsErased = () {
      if (login.isSupported) unawaited(changeLoginItem(context, on: false));
    };
  }

  @override
  void dispose() {
    _settings.onSettingsErased = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
