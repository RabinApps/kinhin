import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../desktop/login_item.dart';
import '../../desktop/system_services.dart';
import '../../i18n/translations.g.dart';
import '../../state/app_preferences.dart';
import '../components/app_dialog.dart';
import '../components/on_mac.dart';
import 'login_switch.dart';

/// Puts the app on the list of what opens at login, or takes it off, and says when that did not work.
Future<void> changeLoginItem(BuildContext context, {required bool on}) async {
  final failure = await context.read<LoginSwitch>().turn(on: on);
  if (failure == null || !context.mounted) return;
  final onMac = context.isOnMac;
  final t = context.t.settings.launch.loginFailed;
  await showFailure(
    context,
    title: t.title,
    message: switch (failure) {
      LoginItemNeedsApproval() => t.needsApproval,
      LoginItemRefused(:final reason) when on => onMac ? t.notAdded(reason: reason) : t.notAddedMachine(reason: reason),
      LoginItemRefused(:final reason) => onMac ? t.notRemoved(reason: reason) : t.notRemovedMachine(reason: reason),
    },
  );
}

/// Follows a reset that erased the settings: it opens the window for setup, and takes the app off that list, because an
/// app that was reset must not open by itself.
class LoginItemHost extends StatefulWidget {
  /// Creates the host.
  const LoginItemHost({super.key, required this.child});

  /// What is in the window.
  final Widget child;

  @override
  State<LoginItemHost> createState() => _LoginItemHostState();
}

class _LoginItemHostState extends State<LoginItemHost> {
  late final AppPreferences _preferences = context.read<AppPreferences>();

  @override
  void initState() {
    super.initState();
    // Made here, it knows the answer before the page that shows it opens.
    final login = context.read<LoginSwitch>();
    final window = context.read<SystemServices>().window;
    _preferences.onReset = () {
      // What comes next, setup or a failure, is in the window, which the user may have closed.
      window?.open();
      if (login.isSupported) unawaited(changeLoginItem(context, on: false));
    };
  }

  @override
  void dispose() {
    _preferences.onReset = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
