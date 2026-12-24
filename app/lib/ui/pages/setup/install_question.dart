import 'package:flutter/services.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../../state/setup_form.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/code_box.dart';
import '../../components/default_button.dart';
import '../../components/open_target.dart';
import '../../components/run_action.dart';
import 'setup_words.dart';

/// Asks how to install a tool, and shows the command before it runs.
class InstallQuestion extends StatefulWidget {
  /// Creates the question for [tool].
  const InstallQuestion(this.form, this.tool, {super.key, required this.hasHomebrew, required this.enabled});

  /// Installs it.
  final SetupForm form;

  /// The tool.
  final SetupToolStatus tool;

  /// Whether Homebrew is there.
  final bool hasHomebrew;

  /// Whether the user can start it.
  final bool enabled;

  @override
  State<InstallQuestion> createState() => _InstallQuestionState();
}

class _InstallQuestionState extends State<InstallQuestion> {
  static final _homebrew = Uri.parse('https://brew.sh');

  int _chosen = 0;
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    final t = context.t.setup.install;
    final text = Theme.of(context).textTheme;
    final name = context.t.toolName(widget.tool.runtime);
    final options = widget.tool.options;
    final option = options.elementAtOrNull(_chosen);
    final command = option?.command;
    // What the app cannot do here, or what asks for a password, is done in a terminal.
    final canInstall = widget.form.canInstall;
    final byHand = !canInstall || (option?.needsTerminal ?? false);
    final words = context.t.runtimesPage.install;
    final needsBrew = (option?.needsHomebrew ?? false) && !widget.hasHomebrew;
    return RowBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Text(needsBrew ? t.brewTitle : t.title(tool: name), style: text.labelLarge),
          if (needsBrew || byHand || command != null)
            Text(
              needsBrew
                  ? t.brewHint(tool: name)
                  : !canInstall
                  ? words.byHand(tool: name)
                  : byHand
                  ? words.inTerminal
                  : t.hint,
              style: text.bodySmall,
            ),
          if (options.length > 1)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (index, option) in options.indexed)
                  ChoiceBox(
                    selected: index == _chosen,
                    single: true,
                    onTap: () => setState(() {
                      _chosen = index;
                      _copied = false;
                    }),
                    child: Text(option.title, style: text.labelLarge),
                  ),
              ],
            ),
          if (option case final option?) Text(option.detail, style: text.bodySmall),
          if (command != null && !needsBrew) CodeBox(command),
          const SizedBox(height: 2),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (command != null && !needsBrew) ...[
                if (!byHand)
                  DefaultButton(
                    AppButton(
                      t.confirm,
                      kind: ButtonKind.primary,
                      onPressed: widget.enabled
                          ? () => runAction(
                              context,
                              () => widget.form.install(widget.tool.runtime, option!.method),
                              failureTitle: t.failed,
                            )
                          : null,
                    ),
                  ),
                AppButton(
                  _copied ? t.copied : t.copy,
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: command)).ignore();
                    setState(() => _copied = true);
                  },
                ),
              ],
              if (option?.manualUrl case final page? when command == null || needsBrew || byHand)
                AppButton(
                  byHand && !needsBrew ? words.openGuide : t.download(tool: name),
                  onPressed: () => openAddress(context, page),
                ),
              if (needsBrew) AppButton(t.getBrew, onPressed: () => openAddress(context, '$_homebrew')),
              AppButton(context.t.common.cancel, onPressed: () => widget.form.installing = null),
            ],
          ),
        ],
      ),
    );
  }
}
