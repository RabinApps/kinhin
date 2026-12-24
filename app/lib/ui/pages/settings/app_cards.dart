import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/config_values.dart';
import '../../../schema/config_file.dart';
import '../../../schema/settings.dart';
import '../../../state/config_controller.dart';
import '../../../state/settings_controller.dart';
import '../../components/app_card.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/open_target.dart';
import '../../components/run_action.dart';
import '../../sheets/support_sheet.dart';
import '../../theme/width_class.dart';

/// Buttons in a line of their own in a card, with a [hint] after them.
class CardButtons extends StatelessWidget {
  /// Creates the line.
  const CardButtons({super.key, required this.buttons, this.hint});

  /// The buttons.
  final List<Widget> buttons;

  /// What happens, in small text.
  final String? hint;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ...buttons,
        if (hint case final hint?) Text(hint, style: Theme.of(context).textTheme.bodySmall),
      ],
    ),
  );
}

/// What happens at login.
class LaunchCard extends StatelessWidget {
  /// Creates the card.
  const LaunchCard({super.key, required this.widthClass});

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) {
    final t = context.t.settings;
    final config = context.watch<ConfigController>();
    return AppCard(
      widthClass: widthClass,
      title: t.launch.title,
      children: [
        AppRow(
          title: t.launch.startFleet,
          trailing: AppSwitch(
            label: t.launch.startFleet,
            value: isOn(config.value?.config?.autostart, otherwise: true),
            onChanged: config.canAct && config.value?.config != null
                ? (on) => runAction(
                    context,
                    () => config.edit([
                      SetValue(const ['autostart'], on),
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

/// Whether the command `kinhin` works in a terminal.
class CommandLineCard extends StatelessWidget {
  /// Creates the card for [tool].
  const CommandLineCard(this.tool, {super.key, required this.widthClass});

  /// What is installed.
  final CommandLineTool tool;

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) {
    final t = context.t.settings.commandLine;
    final settings = context.watch<SettingsController>();
    final CommandLineTool(:path, :source) = tool;
    final (title, detail, action) = switch (tool.state) {
      CommandLineState.installed => (t.installed, path, null),
      CommandLineState.otherCopy => (t.otherCopy, path, t.useThisCopy),
      CommandLineState.foreign => (
        t.foreign,
        source == null ? t.foreignAt(path: path) : t.foreignFrom(path: path, source: source),
        null,
      ),
      CommandLineState.notInstalled => (t.notInstalled, t.linksInto(folder: path), t.install),
      CommandLineState.noWritableFolder => (t.notInstalled, t.noFolder, null),
      CommandLineState.needsMove => (t.notInstalled, t.needsMove, null),
      CommandLineState.notBundled => (t.notInstalled, t.notBundled, null),
    };
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      subtitle: t.subtitle,
      children: [
        AppRow(
          title: title,
          lines: [detail],
          buttons: [
            if (action != null)
              AppButton(
                action,
                small: true,
                onPressed: settings.canAct
                    ? () => runAction(context, settings.installCommandLineTool, failureTitle: t.failed)
                    : null,
              ),
          ],
        ),
        if (tool.needsPath) Note(t.pathHint),
      ],
    );
  }
}

/// The files of kinhin that a person may want to read. One of the two may be unknown.
class FilesCard extends StatelessWidget {
  /// Creates the card.
  const FilesCard({super.key, required this.widthClass, this.config, this.logs});

  /// The window's class.
  final WidthClass widthClass;

  /// Where `config.yaml` is.
  final String? config;

  /// The folder of the logs.
  final String? logs;

  @override
  Widget build(BuildContext context) {
    final t = context.t.settings.files;
    final asRows = widthClass == WidthClass.regular;
    AppButton open(String label, String path) =>
        AppButton(label, small: asRows, onPressed: () => openFileAt(context, path));
    final files = [
      if (config case final path?) ('config.yaml', open(t.openConfig, path)),
      if (logs case final path?) (t.logs, open(t.openLogs, path)),
    ];
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      subtitle: t.subtitle,
      children: asRows
          ? [
              for (final (name, button) in files) AppRow(title: name, buttons: [button]),
            ]
          : [
              CardButtons(buttons: [for (final (_, button) in files) button]),
            ],
    );
  }
}

/// Where to tell us what is wrong, and how to support kinhin. Regular shows them as two cards.
List<Widget> feedbackCards(BuildContext context, {required WidthClass widthClass}) {
  final Translations$settings$en(:feedback, :support) = context.t.settings;
  final report = AppButton(
    feedback.report,
    onPressed: () => openAddress(context, 'https://github.com/RabinApps/kinhin/issues/new/choose'),
  );
  final donate = AppButton(support.open, onPressed: () => showSupport(context));
  if (widthClass != WidthClass.regular) {
    return [
      AppCard(
        widthClass: widthClass,
        title: feedback.withSupport,
        subtitle: support.subtitle,
        children: [
          CardButtons(buttons: [report, donate]),
        ],
      ),
    ];
  }
  return [
    AppCard(
      widthClass: widthClass,
      title: feedback.title,
      children: [
        CardButtons(buttons: [report], hint: feedback.hint),
      ],
    ),
    AppCard(
      widthClass: widthClass,
      title: support.title,
      subtitle: support.subtitle,
      children: [
        CardButtons(buttons: [donate], hint: support.hint),
      ],
    ),
  ];
}
