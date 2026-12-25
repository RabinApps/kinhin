import 'package:material_ui/material_ui.dart';

import '../../i18n/translations.g.dart';
import '../../schema/sandbox_status.dart';
import '../words/common_words.dart';
import 'terminal_command.dart';

/// How the sandbox users of a Mac are removed: an administrator does it in a terminal, because the app cannot ask for
/// the password. Settings, a reset and the Isolation page show it.
class SandboxUsersRemoval extends StatelessWidget {
  /// Creates the part. [why] is what comes before the command; what the removal means without one.
  const SandboxUsersRemoval({super.key, this.why});

  /// Why the command is shown.
  final String? why;

  @override
  Widget build(BuildContext context) {
    final t = context.t.settings.sandbox;
    return TerminalCommand(sandboxUninstallCommand, why: why ?? t.removeWith.withoutTicks, name: t.removal);
  }
}
