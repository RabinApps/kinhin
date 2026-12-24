import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../i18n/translations.g.dart';
import '../../state/runtimes_controller.dart';
import '../components/app_sheet.dart';
import '../components/basics.dart';
import '../theme/colors.dart';
import '../words/common_words.dart';
import '../words/runtimes_text.dart';

/// Asks how this Mac should run Linux jobs. Answers with the runtime, where Tart means a Linux VM in it; null when the
/// user changes their mind.
Future<RuntimeId?> chooseLinuxRuntime(BuildContext context) =>
    showSheet<RuntimeId>(context, (_) => const _LinuxRuntimeSheet());

class _LinuxRuntimeSheet extends StatelessWidget {
  const _LinuxRuntimeSheet();

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final words = t.runtimesPage.linux;
    return AppSheet(
      title: words.title,
      subtitle: words.subtitle,
      maxWidth: 720,
      actions: [AppButton(t.common.cancel, onPressed: () => Navigator.pop(context))],
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final choices = [
              _Choice(RuntimeId.appleContainer, t.runtimeShortName(RuntimeId.appleContainer), [
                words.containerSummary,
                words.containerNeeds,
              ]),
              _Choice(RuntimeId.docker, t.runtimeName(RuntimeId.docker), [words.dockerSummary, words.dockerNeeds]),
              _Choice(RuntimeId.tart, words.tart, [words.tartSummary, words.tartNeeds]),
            ];
            if (constraints.maxWidth < 560) return Column(spacing: 12, children: choices);
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [for (final choice in choices) Expanded(child: choice)],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice(this.runtime, this.name, this.lines);

  final RuntimeId runtime;
  final String name;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final t = context.t.runtimesPage;
    final colors = context.colors;
    final text = Theme.of(context).textTheme;
    final tool = context.select((RuntimesController runtimes) => runtimes.value?.tools[runtime]);
    final installed = tool?.installed ?? false;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(color: colors.line),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(name, style: text.titleSmall),
              if (installed) AppBadge(t.tool.installed, color: colors.ok),
            ],
          ),
          for (final line in lines) Text(line, style: text.bodySmall),
          if (tool?.status.blocked case final blocked?)
            Text(
              t.tool.unsupported(reason: blocked),
              style: text.bodySmall!.copyWith(color: colors.warn),
            ),
          AppButton(
            installed ? t.linux.useIt : t.linux.startInstall,
            kind: ButtonKind.primary,
            onPressed: tool == null || tool.status.blocked != null ? null : () => Navigator.pop(context, runtime),
          ),
        ],
      ),
    );
  }
}
