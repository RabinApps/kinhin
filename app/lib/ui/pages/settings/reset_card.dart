import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../schema/host_info.dart';
import '../../../schema/settings.dart';
import '../../../state/host_controller.dart';
import '../../../state/jobs_controller.dart';
import '../../../state/settings_controller.dart';
import '../../components/app_card.dart';
import '../../components/app_dialog.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/fields.dart';
import '../../components/job_panel.dart';
import '../../components/on_mac.dart';
import '../../components/run_action.dart';
import '../../components/sandbox_removal.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import '../../words/common_words.dart';
import 'app_cards.dart';

/// Erases kinhin's things, after three confirmations.
class ResetCard extends StatefulWidget {
  /// Creates the card.
  const ResetCard({super.key, required this.widthClass});

  /// The window's class.
  final WidthClass widthClass;

  @override
  State<ResetCard> createState() => _ResetCardState();
}

class _ResetCardState extends State<ResetCard> {
  bool _asking = false;

  Future<void> _start() async {
    setState(() => _asking = true);
    // The page is built anew when the window crosses a breakpoint; its navigator stays.
    final onMac = context.read<HostController>().value?.system == HostSystem.macos;
    await _reset(Navigator.of(context).context, context.read<SettingsController>(), onMac: onMac);
    if (mounted) setState(() => _asking = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t.settings.reset;
    final settings = context.watch<SettingsController>();
    context.watch<JobsController>();
    final asRow = widget.widthClass == WidthClass.regular;
    final button = AppButton(
      t.action,
      kind: ButtonKind.danger,
      small: asRow,
      onPressed: _asking || settings.resetting ? null : _start,
    );
    return AppCard(
      widthClass: widget.widthClass,
      title: t.title,
      subtitle: asRow ? null : t.detail,
      children: [
        if (asRow) AppRow(title: t.action, lines: [t.detail], buttons: [button]) else CardButtons(buttons: [button]),
        if (_asking) Note(t.preparing),
        for (final scope in ResetScope.values)
          // No job removes the sandbox users alone.
          if (scope != ResetScope.sandbox) JobPanel(scope),
      ],
    );
  }
}

/// Asks what to erase, shows what that is, has the user type a word, and only then starts.
Future<void> _reset(BuildContext context, SettingsController settings, {required bool onMac}) async {
  final t = context.t.settings.reset;
  final scope = await showAppDialog<ResetScope>(context, (context) => _ScopeDialog(sandbox: onMac));
  if (scope == null || !context.mounted) return;
  if (scope == ResetScope.sandbox) return showAppDialog<void>(context, (context) => const _RemovalDialog());
  ResetPlan? plan;
  await runAction(context, () async => plan = await settings.resetPlan(scope), failureTitle: t.failed);
  if (plan == null || !context.mounted) return;
  // Where the system asks for no password they go too, and never without a question of their own.
  if (scope == ResetScope.all && plan!.hasSandboxUsers) {
    final words = t.sandboxToo;
    final sure = await confirmDanger(context, title: words.title, message: words.message, confirm: words.confirm);
    if (!sure || !context.mounted) return;
  }
  final agreed = await showAppDialog<bool>(context, (context) => _PlanDialog(scope, plan!));
  if (agreed != true || !context.mounted) return;
  final typed = await showAppDialog<bool>(context, (context) => const _WordDialog());
  if (typed != true || !context.mounted) return;
  await runAction(context, () => settings.reset(scope), failureTitle: t.failed);
}

String _nameOf(Translations t, ResetScope scope) => switch (scope) {
  ResetScope.config => t.settings.reset.scopes.config,
  ResetScope.daemon => t.settings.reset.scopes.daemon,
  ResetScope.sandbox => t.settings.reset.scopes.sandbox,
  ResetScope.all => t.settings.reset.scopes.all,
};

/// The first question: what to erase. Nothing is chosen for the user.
class _ScopeDialog extends StatefulWidget {
  const _ScopeDialog({required this.sandbox});

  /// Whether this machine can have sandbox users.
  final bool sandbox;

  @override
  State<_ScopeDialog> createState() => _ScopeDialogState();
}

class _ScopeDialogState extends State<_ScopeDialog> {
  ResetScope? _scope;

  @override
  Widget build(BuildContext context) {
    final t = context.t.settings.reset;
    final text = Theme.of(context).textTheme;
    return AppDialog(
      title: t.scopeTitle,
      message: t.scopeMessage,
      buttons: [
        AppButton(context.t.common.cancel, onPressed: () => Navigator.pop(context)),
        AppButton(
          t.next,
          kind: ButtonKind.primary,
          onPressed: _scope == null ? null : () => Navigator.pop(context, _scope),
        ),
      ],
      children: [
        for (final scope in ResetScope.values)
          if (widget.sandbox || scope != ResetScope.sandbox)
            ChoiceBox(
              single: true,
              selected: scope == _scope,
              onTap: () => setState(() => _scope = scope),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(_nameOf(context.t, scope), style: text.labelLarge),
                  Text(
                    switch (scope) {
                      ResetScope.config => context.onMac ? t.summaries.config : t.summaries.configMachine,
                      ResetScope.daemon => t.summaries.daemon,
                      ResetScope.sandbox => t.summaries.sandbox,
                      ResetScope.all => widget.sandbox ? t.summaries.allMac : t.summaries.all,
                    }.withoutTicks,
                    style: text.bodySmall,
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

/// The second question: whether exactly this may go.
class _PlanDialog extends StatelessWidget {
  const _PlanDialog(this.scope, this.plan);

  final ResetScope scope;
  final ResetPlan plan;

  @override
  Widget build(BuildContext context) {
    final t = context.t.settings.reset;
    final text = Theme.of(context).textTheme;
    return AppDialog(
      title: t.planTitle(scope: _nameOf(context.t, scope)),
      message: t.planMessage,
      buttons: [
        AppButton(context.t.common.cancel, onPressed: () => Navigator.pop(context)),
        AppButton(t.next, kind: ButtonKind.danger, onPressed: () => Navigator.pop(context, true)),
      ],
      children: [
        for (final line in plan.removes) Text('• $line', style: text.bodyMedium),
        for (final note in plan.notes) Text(note, style: text.bodySmall),
        for (final problem in plan.problems) Text(problem, style: text.bodySmall!.copyWith(color: context.colors.warn)),
        if (plan.hasSandboxUsers) SandboxUsersRemoval(why: t.sandboxByHand),
      ],
    );
  }
}

/// How the sandbox users alone are removed.
class _RemovalDialog extends StatelessWidget {
  const _RemovalDialog();

  @override
  Widget build(BuildContext context) => AppDialog(
    title: context.t.settings.reset.scopes.sandbox,
    buttons: [AppButton(context.t.common.close, onPressed: () => Navigator.pop(context))],
    children: const [SandboxUsersRemoval()],
  );
}

/// The last question, which a click alone cannot answer.
class _WordDialog extends StatefulWidget {
  const _WordDialog();

  @override
  State<_WordDialog> createState() => _WordDialogState();
}

class _WordDialogState extends State<_WordDialog> {
  /// What to type. It is the same in every language.
  static const _word = 'reset';

  String _typed = '';

  @override
  Widget build(BuildContext context) {
    final t = context.t.settings.reset;
    void erase() => Navigator.pop(context, true);
    return AppDialog(
      title: t.wordTitle,
      message: t.wordMessage,
      buttons: [
        AppButton(context.t.common.cancel, onPressed: () => Navigator.pop(context)),
        AppButton(t.erase, kind: ButtonKind.danger, onPressed: _typed == _word ? erase : null),
      ],
      children: [
        AppTextField(
          label: '',
          semanticLabel: t.wordTitle,
          hint: t.wordHint(word: _word),
          value: _typed,
          mono: true,
          onChanged: (typed) => setState(() => _typed = typed),
          onSubmitted: (typed) => typed == _word ? erase() : null,
        ),
      ],
    );
  }
}
