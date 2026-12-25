import 'package:flutter/services.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../desktop/desktop.dart';
import '../../i18n/translations.g.dart';
import '../../schema/runtimes_status.dart';
import '../../state/job_places.dart';
import '../../state/runtimes_controller.dart';
import '../components/app_sheet.dart';
import '../components/basics.dart';
import '../components/choices.dart';
import '../components/open_target.dart';
import '../components/run_action.dart';
import '../theme/theme.dart';
import '../words/runtimes_text.dart';

/// Offers to install the tool of [runtime], or Homebrew first when nothing works without it. The install itself is a
/// job; a `JobPanel` with [JobPlaces.install] shows it. [tartImage] is the image that can follow Tart.
Future<void> showInstall(BuildContext context, RuntimeId runtime, RuntimesStatus status, {required String tartImage}) {
  final all = status.tools[runtime]?.status.installOptions ?? const <InstallChoice>[];
  final works = [
    for (final option in all)
      if (status.homebrew || !option.needsHomebrew) option,
  ];
  return showSheet<void>(
    context,
    (_) => works.isEmpty
        ? _HomebrewSheet(runtime, manualUrl: all.firstOrNull?.manualUrl)
        : _InstallSheet(runtime, all, first: works.first, hasHomebrew: status.homebrew, tartImage: tartImage),
  );
}

const _homebrew = 'https://brew.sh';

class _InstallSheet extends StatefulWidget {
  const _InstallSheet(
    this.runtime,
    this.options, {
    required this.first,
    required this.hasHomebrew,
    required this.tartImage,
  });

  final RuntimeId runtime;
  final List<InstallChoice> options;

  /// The best one that works now.
  final InstallChoice first;
  final bool hasHomebrew;
  final String tartImage;

  @override
  State<_InstallSheet> createState() => _InstallSheetState();
}

class _InstallSheetState extends State<_InstallSheet> {
  late InstallChoice _option = widget.first;
  bool _prepareImage = false;
  bool _copied = false;

  Future<void> _install() async {
    final controller = context.read<RuntimesController>();
    final started = await runAction(
      context,
      () => controller.install(widget.runtime, _option, thenImage: _prepareImage ? widget.tartImage : null),
      failureTitle: context.t.runtimesPage.install.startFailed,
    );
    if (started && mounted) Navigator.pop(context);
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _option.command!));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final words = t.runtimesPage.install;
    final text = Theme.of(context).textTheme;
    final tool = t.toolName(widget.runtime);
    final manualUrl = _option.manualUrl;
    final RuntimesController(:canInstall, :canBuild) = context.read<RuntimesController>();
    final lacksHomebrew = _option.needsHomebrew && !widget.hasHomebrew;
    return AppSheet(
      title: words.title(tool: tool),
      subtitle: lacksHomebrew
          ? t.runtimesPage.homebrew.message(tool: tool)
          : !canInstall
          ? words.byHand(tool: tool)
          : _option.needsTerminal
          ? words.inTerminal
          : words.withHomebrew,
      maxWidth: 480,
      actions: [
        AppButton(t.common.cancel, onPressed: () => Navigator.pop(context)),
        if (lacksHomebrew)
          AppButton(
            t.runtimesPage.homebrew.get,
            kind: ButtonKind.primary,
            onPressed: () => openAddress(context, _homebrew),
          )
        else if (canInstall && !_option.needsTerminal)
          AppButton(words.install, kind: ButtonKind.primary, onPressed: _install),
      ],
      children: [
        for (final option in widget.options)
          ChoiceBox(
            single: true,
            selected: option == _option,
            onTap: () => setState(() {
              _option = option;
              _copied = false;
            }),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 2,
              children: [
                Text(option.title, style: text.labelLarge),
                if (option.command case final command?)
                  Text(command, style: monoStyle(context).copyWith(color: text.bodySmall!.color)),
              ],
            ),
          ),
        Text(_option.detail, style: text.bodySmall),
        if (widget.runtime == RuntimeId.tart && canInstall && canBuild)
          AppCheckbox(
            words.prepareImage,
            detail: words.prepareImageCost,
            value: _prepareImage,
            onChanged: (on) => setState(() => _prepareImage = on),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (_option.command != null) AppButton(_copied ? words.copied : words.copyCommand, onPressed: _copy),
            if ((_option.needsTerminal || !canInstall) && manualUrl != null)
              AppButton(words.openGuide, onPressed: () => openAddress(context, manualUrl)),
          ],
        ),
      ],
    );
  }
}

class _HomebrewSheet extends StatelessWidget {
  const _HomebrewSheet(this.runtime, {required this.manualUrl});

  final RuntimeId runtime;
  final String? manualUrl;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final words = t.runtimesPage.homebrew;
    final tool = t.toolName(runtime);
    void open(String address) {
      context.read<Desktop>().openLink(Uri.parse(address)).ignore();
      Navigator.pop(context);
    }

    return AppSheet(
      title: words.title,
      subtitle: words.message(tool: tool),
      maxWidth: 440,
      actions: [
        AppButton(t.common.cancel, onPressed: () => Navigator.pop(context)),
        if (manualUrl case final manualUrl?) AppButton(words.download(tool: tool), onPressed: () => open(manualUrl)),
        AppButton(words.get, kind: ButtonKind.primary, onPressed: () => open(_homebrew)),
      ],
      children: const [],
    );
  }
}
