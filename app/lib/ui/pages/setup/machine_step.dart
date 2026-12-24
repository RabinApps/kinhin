import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/setup_plan.dart';
import '../../../schema/accounts.dart';
import '../../../state/setup_form.dart';
import '../../components/app_card.dart';
import '../../components/app_dialog.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/job_panel.dart';
import '../../components/run_action.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import '../../words/common_words.dart';
import '../accounts/accounts_words.dart';
import 'install_question.dart';
import 'setup_words.dart';

/// How much disk the macOS image takes, in GB.
const imageGigabytes = 60;

/// The second step for macOS jobs: tart and its image.
class MacJobsCard extends StatelessWidget {
  /// Creates the card.
  const MacJobsCard(this.form, this.plan, {super.key, required this.widthClass, required this.enabled});

  /// What the user does.
  final SetupForm form;

  /// What is ready.
  final SetupPlan plan;

  /// The window's class.
  final WidthClass widthClass;

  /// Whether the user can change anything.
  final bool enabled;

  Future<void> _build(BuildContext context) async {
    final t = context.t.setup;
    final sure =
        plan.status.imageState != SetupImageState.ready ||
        await confirmDanger(
          context,
          title: t.mac.rebuildTitle,
          message: t.mac.rebuildMessage,
          confirm: t.mac.rebuildConfirm,
        );
    if (!sure || !context.mounted) return;
    await runAction(context, () => form.buildImage(RuntimeId.tart), failureTitle: t.buildFailed);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t.setup;
    final tart = plan.tool(RuntimeId.tart)!;
    final installed = plan.isInstalled(RuntimeId.tart);
    final ready = plan.status.imageState == SetupImageState.ready;
    final free = enabled && !form.isWorking;
    final image = plan.status.image;
    return AppCard(
      widthClass: widthClass,
      title: t.mac.title,
      subtitle: t.mac.subtitle,
      children: [
        AppRow(
          title: t.mac.tart,
          lines: [context.t.toolState(tart)],
          buttons: [
            if (tart.state == ToolState.missing)
              AppButton(t.tools.install, small: true, onPressed: free ? () => form.installing = RuntimeId.tart : null),
          ],
        ),
        if (form.installing == RuntimeId.tart)
          InstallQuestion(form, tart, hasHomebrew: plan.status.hasHomebrew, enabled: free),
        AppRow(
          title: t.mac.baseImage,
          lines: [
            if (plan.buildingImage)
              t.mac.imageBuilding
            else if (!installed)
              t.mac.needsTart
            else if (ready)
              t.mac.imageReady(image: image)
            else
              t.mac.imageMissing(image: image),
          ],
          buttons: [
            AppButton(
              ready ? t.mac.rebuild : t.mac.prepare,
              small: true,
              onPressed: free && installed && !plan.buildingImage ? () => _build(context) : null,
            ),
          ],
        ),
        if (!ready) Note(t.mac.cost(gb: imageGigabytes, time: t.mac.costTime)),
        if (form.workedOn == RuntimeId.tart) const JobPanel(SetupForm.work),
      ],
    );
  }
}

/// The second step for Linux jobs: which runtimes run them.
class LinuxJobsCard extends StatelessWidget {
  /// Creates the card.
  const LinuxJobsCard(this.form, this.plan, {super.key, required this.widthClass, required this.enabled});

  /// What the user does.
  final SetupForm form;

  /// What is ready.
  final SetupPlan plan;

  /// The window's class.
  final WidthClass widthClass;

  /// Whether the user can change anything.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final t = context.t.setup;
    final colors = context.colors;
    final onMac = context.onMac;
    final free = enabled && !form.isWorking;
    final none = plan.activeContainers.isEmpty && !plan.tartRunsLinux;
    final installing = form.installing == RuntimeId.tart ? null : form.installing;
    return AppCard(
      widthClass: widthClass,
      title: t.linux.title,
      subtitle: onMac ? t.linux.subtitle.mac : t.linux.subtitle.computer,
      children: [
        if (none && plan.linuxChoices.length > 1) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppButton(
                t.linux.setUp,
                kind: ButtonKind.primary,
                onPressed: free ? () => form.isChoosingLinux = !form.isChoosingLinux : null,
              ),
              Text(t.linux.none, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
          if (form.isChoosingLinux) _Chooser(form, plan, enabled: free),
        ],
        if (form.switchedOn case final choice?)
          Note(
            onMac
                ? t.linux.switchedOn.mac(runtime: context.t.linuxName(choice))
                : t.linux.switchedOn.computer(runtime: context.t.linuxName(choice)),
            color: colors.ok,
          ),
        const SizedBox(height: 8),
        for (final choice in const [LinuxChoice.tart, LinuxChoice.appleContainer, LinuxChoice.docker])
          if (plan.tool(choice.runtime) case final tool?) _Runtime(form, plan, choice, tool, enabled: free),
        if (installing != null)
          InstallQuestion(
            key: ValueKey(installing),
            form,
            plan.tool(installing)!,
            hasHomebrew: plan.status.hasHomebrew,
            enabled: free,
          ),
        if (plan.sendsMacJobsToLinux) Note(t.linux.macosLabel, color: colors.warn),
        if (form.imageIsOutdated) Note(t.linux.tartImage, color: colors.warn),
        if (form.failure case final failure?)
          Note(t.notSaved(reason: context.t.failureReason(failure)), color: colors.error),
        if (form.workedOn case final runtime? when runtime != RuntimeId.tart) const JobPanel(SetupForm.work),
      ],
    );
  }
}

/// One thing that can run Linux jobs, with its switch and what it still needs.
class _Runtime extends StatelessWidget {
  const _Runtime(this.form, this.plan, this.choice, this.tool, {required this.enabled});

  final SetupForm form;
  final SetupPlan plan;
  final LinuxChoice choice;
  final SetupTool tool;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final t = context.t.setup;
    final isTart = choice == LinuxChoice.tart;
    final isOn = plan.isOn(choice);
    final possible = isTart ? plan.isInstalled(RuntimeId.tart) : tool.state != ToolState.unsupported;
    final button = switch (tool.state) {
      ToolState.missing when !isTart => AppButton(
        t.tools.install,
        small: true,
        onPressed: enabled ? () => form.installing = tool.runtime : null,
      ),
      ToolState.stopped when !isTart => AppButton(
        t.tools.startService,
        small: true,
        onPressed: enabled
            ? () => runAction(context, () => form.startService(tool.runtime), failureTitle: t.install.failed)
            : null,
      ),
      ToolState.installed when isOn => AppButton(
        t.linux.buildImage,
        small: true,
        onPressed: enabled
            ? () => runAction(context, () => form.buildImage(tool.runtime), failureTitle: t.buildFailed)
            : null,
      ),
      _ => null,
    };
    final box = AppCheckbox(
      context.t.linuxName(choice),
      detail: isTart && !possible ? t.linux.unavailable : context.t.toolState(tool),
      value: isOn,
      onChanged: enabled && possible ? (on) => form.turn(choice, on: on) : null,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: LayoutBuilder(
        builder: (context, constraints) => constraints.maxWidth >= MediaQuery.textScalerOf(context).scale(300)
            ? Row(
                spacing: 12,
                children: [
                  Expanded(child: box),
                  ?button,
                ],
              )
            : Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [box, ?button]),
      ),
    );
  }
}

/// Helps to choose: what each one is good at, and what it needs.
class _Chooser extends StatelessWidget {
  const _Chooser(this.form, this.plan, {required this.enabled});

  final SetupForm form;
  final SetupPlan plan;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final t = context.t.setup;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.linux.chooseTitle, style: text.labelLarge),
          Text(t.linux.chooseHint, style: text.bodySmall),
          for (final choice in plan.linuxChoices)
            AppRow(
              title: context.t.linuxName(choice),
              lines: [
                switch (choice) {
                  LinuxChoice.appleContainer => t.linux.summaries.appleContainer,
                  LinuxChoice.docker => t.linux.summaries.docker,
                  LinuxChoice.tart => t.linux.summaries.tart,
                },
                switch (choice) {
                  LinuxChoice.appleContainer => t.linux.needs.appleContainer,
                  LinuxChoice.docker => t.linux.needs.docker,
                  LinuxChoice.tart => t.linux.needs.tart,
                },
              ],
              buttons: [
                AppButton(
                  switch (plan.tool(choice.runtime)!.state) {
                    ToolState.missing => t.linux.installAndUse,
                    ToolState.stopped => t.linux.startAndUse,
                    _ => t.linux.use,
                  },
                  small: true,
                  onPressed: enabled
                      ? () => runAction(context, () => form.use(choice), failureTitle: t.install.failed)
                      : null,
                ),
              ],
            ),
        ],
      ),
    );
  }
}
