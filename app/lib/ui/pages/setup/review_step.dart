import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/setup_plan.dart';
import '../../../state/accounts_form.dart';
import '../../../state/setup_form.dart';
import '../../components/app_card.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/code_box.dart';
import '../../components/fields.dart';
import '../../components/line_icon.dart';
import '../../components/on_mac.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import '../../words/common_words.dart';
import '../accounts/accounts_words.dart';
import '../isolation/account_level.dart';
import 'machine_step.dart';
import 'setup_words.dart';
import 'toolchains_guide.dart';

/// What the fleet will serve and where it will run.
class ReviewCard extends StatelessWidget {
  /// Creates the card.
  const ReviewCard(this.accounts, this.plan, {super.key, required this.widthClass, required this.enabled});

  /// The accounts.
  final AccountsForm accounts;

  /// What is ready.
  final SetupPlan plan;

  /// The window's class. In Narrow the summary is rows, since long lines do not fit.
  final WidthClass widthClass;

  /// Whether the user can change anything.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final t = context.t.setup.review;
    final onMac = context.onMac;
    final serving = [
      for (final account in [
        ...accounts.cards.where((account) => account.isConnected),
        ...accounts.others.where((account) => account.hasToken),
      ])
        (
          target: account.server.isEmpty ? account.scope : '${account.scope} @ ${account.server}',
          forge: context.t.forgeName(account.forge),
          name: account.name,
        ),
    ];
    final runsOn = context.t.runsOn(plan, onMac: onMac);
    final capacity = context.t.capacity(plan);
    final needed = [
      for (final blocker in plan.blockers(SetupStep.review)) context.t.blocker(blocker, accounts, onMac: onMac),
    ];
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      children: [
        ...widthClass.isNarrow
            ? [
                AppRow(
                  title: t.labels.serving,
                  lines: [
                    if (serving.isEmpty) t.nothingChosen,
                    for (final it in serving) t.accountShort(target: it.target, forge: it.forge, name: it.name),
                  ],
                ),
                AppRow(title: t.labels.runsOn, lines: [runsOn]),
                if (plan.buildingImage)
                  AppRow(
                    title: t.labels.image,
                    lines: [t.imageShort(gb: imageGigabytes)],
                  ),
                if (capacity.isNotEmpty) AppRow(title: t.labels.capacity, lines: [capacity]),
                if (needed.isNotEmpty) AppRow(title: t.labels.needed, lines: needed),
              ]
            : [
                CodeBox(
                  [
                    if (serving.isEmpty) t.servingNothing else t.serving,
                    for (final it in serving) t.account(target: it.target, forge: it.forge, name: it.name),
                    t.runsOn(runtimes: runsOn),
                    if (plan.buildingImage) t.image(gb: imageGigabytes),
                    if (capacity.isNotEmpty) t.capacity(shares: capacity),
                    if (needed.isNotEmpty) ...['', t.needed, for (final what in needed) t.item(what: what)],
                  ].join('\n'),
                ),
              ],
        RefusedAccounts(accounts, enabled: enabled),
      ],
    );
  }
}

/// Whether the fleet starts by itself.
class AutostartRow extends StatelessWidget {
  /// Creates the row.
  const AutostartRow(this.form, {super.key});

  /// Knows the choice.
  final SetupForm form;

  @override
  Widget build(BuildContext context) {
    final label = context.t.setup.review.autostart;
    return Row(
      spacing: 12,
      children: [
        Expanded(
          child: ExcludeSemantics(child: Text(label, style: Theme.of(context).textTheme.bodyMedium)),
        ),
        AppSwitch(label: label, value: form.autostart, onChanged: (on) => form.autostart = on),
      ],
    );
  }
}

/// "Tune it (optional)": the split of the machine, and how toolchains work.
class TuneCard extends StatelessWidget {
  /// Creates the card.
  const TuneCard(this.form, this.plan, {super.key, required this.widthClass, required this.enabled});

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
    final text = Theme.of(context).textTheme;
    return AppCard(
      widthClass: widthClass,
      title: t.tune.title,
      subtitle: t.tune.subtitle,
      trailing: Semantics(
        expanded: form.isTuning,
        child: IconButton(
          tooltip: t.tune.title,
          onPressed: () => form.isTuning = !form.isTuning,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 28, height: 28),
          style: const ButtonStyle(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
          icon: LineIconView(form.isTuning ? LineIcon.down : LineIcon.forward),
        ),
      ),
      children: [
        if (form.isTuning) ...[
          if (plan.pools.length > 1)
            ..._shares(context)
          else
            Note(context.onMac ? t.tune.single.mac : t.tune.single.computer),
          if (form.failure case final failure?)
            Note(t.notSaved(reason: context.t.failureReason(failure)), color: context.colors.error),
          const SizedBox(height: 16),
          DefaultTextStyle.merge(style: text.bodyMedium, child: const ToolchainsGuide()),
        ],
      ],
    );
  }

  List<Widget> _shares(BuildContext context) {
    final t = context.t.setup.tune;
    final shares = plan.shares;
    final rest = plan.remainderPool;
    return [
      Note(t.shares(runtime: context.t.toolName(rest), percent: shares[rest]!)),
      const SizedBox(height: 8),
      Wrap(
        spacing: 16,
        runSpacing: 12,
        children: [
          for (final MapEntry(key: runtime, value: share) in shares.entries)
            if (runtime != rest)
              AppStepper(
                label: t.share(runtime: context.t.toolName(runtime)),
                value: share,
                step: 5,
                // What the other ones leave.
                max: share + shares[rest]!,
                onChanged: enabled ? (percent) => form.share(runtime, percent) : null,
              ),
        ],
      ),
    ];
  }
}
