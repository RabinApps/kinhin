import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/setup_plan.dart';
import '../../../state/accounts_controller.dart';
import '../../../state/accounts_form.dart';
import '../../../state/config_controller.dart';
import '../../../state/host_controller.dart';
import '../../../state/isolation_controller.dart';
import '../../../state/live_controller.dart';
import '../../../state/setup_controller.dart';
import '../../../state/setup_form.dart';
import '../../../state/shell_model.dart';
import '../../components/basics.dart';
import '../../components/default_button.dart';
import '../../components/live.dart';
import '../../components/run_action.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import '../accounts/accounts_words.dart';
import '../accounts/config_problem.dart';
import '../accounts/forge_card.dart';
import '../accounts/forge_picker.dart';
import '../isolation/account_level.dart';
import 'machine_step.dart';
import 'review_step.dart';
import 'setup_words.dart';

/// The setup wizard, which is the whole window until setup is done: connect a forge, get the machine ready, look over it
/// and start. Every choice is saved as it is made, so leaving at any point keeps it.
class SetupWizard extends StatefulWidget {
  /// Creates the wizard.
  const SetupWizard({super.key, required this.widthClass});

  /// The window's class.
  final WidthClass widthClass;

  @override
  State<SetupWizard> createState() => _SetupWizardState();
}

class _SetupWizardState extends State<SetupWizard> {
  late final AccountsForm _accounts = AccountsForm(context.read(), context.read(), isSetup: true);
  late final SetupForm _form = SetupForm(
    _accounts,
    context.read(),
    context.read(),
    context.read(),
    context.read(),
    context.read(),
  );

  @override
  void dispose() {
    _form.dispose();
    _accounts.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final (host, shell) = (context.read<HostController>(), context.read<ShellModel>());
    final done = await runAction(context, _form.finish, failureTitle: context.t.setup.startFailed);
    if (!done) return;
    shell.select(Section.fleet);
    await host.refresh();
  }

  @override
  Widget build(BuildContext context) => WhileShown(
    controllers: [
      context.read<ConfigController>(),
      context.read<AccountsController>(),
      context.read<SetupController>(),
      // Why strict refuses an account. Without an answer the wizard goes on as well.
      context.read<IsolationController>(),
    ],
    child: ListenableBuilder(
      listenable: Listenable.merge([_form, _accounts]),
      builder: (context, _) => Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Head(_form.step, widthClass: widget.widthClass),
            Expanded(child: _body(context)),
            _Foot(_form, _accounts, widthClass: widget.widthClass, onStart: _start),
          ],
        ),
      ),
    ),
  );

  /// Whether there is no `config.yaml` yet, which is no problem here: the first choice makes it. The daemon has another
  /// reason for a file that it may not read.
  bool _makesFile(BuildContext context) =>
      context.select((ConfigController config) => config.value?.isMissing ?? false) &&
      context.select(
        (HostController host) => (host.value?.setupProblem ?? SetupProblem.configMissing) == SetupProblem.configMissing,
      );

  Widget _body(BuildContext context) {
    final widthClass = widget.widthClass;
    final controllers = <LiveController<Object>>[
      context.watch<ConfigController>(),
      context.watch<AccountsController>(),
      context.watch<SetupController>(),
    ];
    final enabled = controllers.every((controller) => controller.failure == null);
    final plan = _form.plan;
    return SingleChildScrollView(
      // Each step starts at its top.
      key: ValueKey(_form.step),
      padding: EdgeInsets.fromLTRB(widthClass.pagePadding, widthClass.isNarrow ? 12 : 0, widthClass.pagePadding, 16),
      child: _Centred(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            if (widthClass.isNarrow)
              Text(
                context.t.stepSubtitle(_form.step, onMac: context.onMac),
                style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: context.colors.textMuted),
              ),
            ...connectionBanners(context, controllers, widthClass: widthClass),
            if (!_makesFile(context)) ...configProblemBanner(context, widthClass: widthClass),
            if (plan != null)
              for (final part in switch (_form.step) {
                SetupStep.connect => [
                  ForgePicker(_accounts, enabled: enabled),
                  for (final account in _accounts.cards)
                    ForgeCard(_accounts, account, widthClass: widthClass, enabled: enabled),
                ],
                SetupStep.machine => [
                  if (plan.tool(RuntimeId.tart) != null)
                    MacJobsCard(_form, plan, widthClass: widthClass, enabled: enabled),
                  LinuxJobsCard(_form, plan, widthClass: widthClass, enabled: enabled),
                ],
                SetupStep.review => [
                  ReviewCard(_accounts, plan, widthClass: widthClass, enabled: enabled),
                  AutostartRow(_form),
                  TuneCard(_form, plan, widthClass: widthClass, enabled: enabled),
                ],
              })
                Opacity(opacity: enabled ? 1 : 0.5, child: part),
          ],
        ),
      ),
    );
  }
}

class _Centred extends StatelessWidget {
  const _Centred(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    heightFactor: 1,
    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 744), child: child),
  );
}

/// Where the user is, and what the step is for. In Narrow it is one bar.
class _Head extends StatelessWidget {
  const _Head(this.step, {required this.widthClass});

  final SetupStep step;
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final colors = context.colors;
    final text = Theme.of(context).textTheme;
    final title = t.stepTitle(step, onMac: context.onMac);
    final (n, total) = (step.index + 1, SetupStep.values.length);
    if (widthClass.isNarrow) {
      return Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: colors.surfaceMuted,
          border: Border(bottom: BorderSide(color: colors.line)),
        ),
        child: Row(
          spacing: 8,
          children: [
            Expanded(
              child: Semantics(header: true, child: Text(title, style: text.titleLarge)),
            ),
            AppBadge(t.setup.badge(n: n, total: total)),
          ],
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(widthClass.pagePadding, widthClass.pagePadding, widthClass.pagePadding, 14),
      child: _Centred(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              spacing: 8,
              children: [
                for (final it in SetupStep.values)
                  ExcludeSemantics(
                    child: Container(
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: it == step ? colors.accent : colors.line,
                      ),
                      child: Text(
                        '${it.index + 1}',
                        // The circle does not grow with the text.
                        textScaler: TextScaler.noScaling,
                        style: text.labelMedium!.copyWith(color: it == step ? colors.onAccent : colors.textMuted),
                      ),
                    ),
                  ),
                const SizedBox(width: 2),
                Expanded(
                  child: Text(
                    t.setup.header(n: n, total: total, title: title),
                    style: text.labelMedium!.copyWith(color: colors.textMuted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Semantics(header: true, child: Text(title, style: text.headlineSmall)),
            Text(
              t.stepSubtitle(step, onMac: context.onMac),
              style: text.bodyMedium!.copyWith(color: colors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

/// The wizard's buttons, always in view, with what keeps the user from going on.
class _Foot extends StatelessWidget {
  const _Foot(this.form, this.accounts, {required this.widthClass, required this.onStart});

  final SetupForm form;
  final AccountsForm accounts;
  final WidthClass widthClass;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final colors = context.colors;
    final step = form.step;
    final isLast = step == SetupStep.review;
    final plan = form.plan;
    final onMac = context.onMac;
    final reasons = [
      for (final blocker in plan?.blockers(step) ?? const <SetupBlocker>[]) t.blocker(blocker, accounts, onMac: onMac),
    ];
    void go(int by) => form.show(SetupStep.values[step.index + by]);
    final note = reasons.isNotEmpty
        ? Semantics(
            label: t.setup.blockers.label(reasons: reasons.join(' ')),
            excludeSemantics: true,
            child: Note(reasons.join('\n'), color: colors.warn),
          )
        // The review says then that jobs will wait.
        : isLast && plan != null && !hasRefusedAccounts(context, accounts)
        ? Note(t.setup.blockers.none, color: colors.ok)
        : null;
    final skip = isLast ? null : AppButton(t.setup.buttons.skip, onPressed: () => go(1));
    // There is no file until the first account or runtime is saved.
    final hasConfig = !context.select((ConfigController config) => config.value?.isMissing ?? true);
    final openConfig = AppButton(
      t.setup.buttons.openConfig,
      onPressed: hasConfig ? () => openConfigFile(context) : null,
    );
    final back = step == SetupStep.connect ? null : AppButton(t.common.back, onPressed: () => go(-1));
    final next = AppButton(
      isLast ? t.setup.buttons.start : t.setup.buttons.next,
      kind: ButtonKind.primary,
      onPressed: plan == null || reasons.isNotEmpty || form.isFinishing ? null : (isLast ? onStart : () => go(1)),
    );
    // While the step asks how to install something, Return answers that.
    final continues = form.installing == null ? DefaultButton(next) : next;
    final padding = widthClass.pagePadding;
    return Container(
      // With large text in a small window this scrolls, from the buttons up, so that the step keeps half of the room.
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height / 2),
      decoration: widthClass.isNarrow
          ? BoxDecoration(
              color: colors.surface,
              border: Border(top: BorderSide(color: colors.line)),
            )
          : null,
      child: SingleChildScrollView(
        primary: false,
        reverse: true,
        padding: EdgeInsets.fromLTRB(padding, note == null ? 12 : 0, padding, widthClass.isNarrow ? 12 : 20),
        child: _Centred(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              ?note,
              if (widthClass.isNarrow)
                Wrap(spacing: 8, runSpacing: 8, children: [?back, ?skip, continues, openConfig])
              else
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Wrap(spacing: 8, runSpacing: 8, children: [?skip, openConfig]),
                    Wrap(spacing: 8, runSpacing: 8, children: [?back, continues]),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
