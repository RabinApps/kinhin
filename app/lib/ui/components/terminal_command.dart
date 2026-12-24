import 'package:material_ui/material_ui.dart';

import 'basics.dart';
import 'code_box.dart';
import 'copy_button.dart';

/// Work that the app cannot do here: why, and the command that does it in a terminal, ready to be copied.
class TerminalCommand extends StatelessWidget {
  /// Creates the part for [command]. [name] says to a screen reader what the command is for.
  const TerminalCommand(this.command, {super.key, required this.why, required this.name});

  /// The command.
  final String command;

  /// Why it is needed.
  final String why;

  /// What the command is for.
  final String name;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Note(why),
      CodeBox(command),
      const SizedBox(height: 8),
      CopyButton(command, name: name),
    ],
  );
}
