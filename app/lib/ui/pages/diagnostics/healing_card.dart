import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/healing_overview.dart';
import '../../../state/healing_controller.dart';
import '../../components/app_card.dart';
import '../../components/basics.dart';
import '../../components/run_action.dart';
import '../../components/selectable.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import 'diagnostics_text.dart';

/// What kinhin repaired by itself, and what waits for the user.
class HealingCard extends StatelessWidget {
  /// Creates the card.
  const HealingCard(this.healing, {super.key, required this.widthClass});

  /// The events.
  final HealingOverview healing;

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) {
    final t = context.t.diagnostics.healing;
    final HealingSnapshot(:enabled, :automatic, :advisor) = healing.snapshot;
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      subtitle: enabled
          ? [
              if (automatic) t.automatic else t.approvalOnly,
              if (advisor == null) t.noAdvisor else t.advisor(name: advisor),
            ].join(' ')
          : null,
      children: [
        if (!enabled) Note(t.off, color: context.colors.warn),
        for (final (title, events) in [
          (t.waiting, healing.pending),
          (t.needsYou, healing.surfaced),
          (t.fixing, healing.running),
          (t.recent, healing.history),
        ])
          if (events.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                title,
                style: Theme.of(context).textTheme.labelMedium!.copyWith(color: context.colors.textMuted),
              ),
            ),
            for (final event in events) _EventRow(event, key: ValueKey(event.id)),
          ],
        if (enabled && healing.isQuiet) Note(t.quiet),
      ],
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow(this.event, {super.key});

  final HealingEvent event;

  List<Widget> _buttons(BuildContext context) {
    final t = context.t.diagnostics.healing;
    final controller = context.read<HealingController>();
    final canAct = context.select((HealingController healing) => healing.canAct);
    AppButton button(String label, Future<void> Function(String id) action, String failure, {bool primary = false}) =>
        AppButton(
          label,
          semanticLabel: context.t.common.about(action: label, name: event.detail),
          small: true,
          kind: primary ? ButtonKind.primary : ButtonKind.plain,
          onPressed: canAct ? () => runAction(context, () => action(event.id), failureTitle: failure) : null,
        );
    final waits = event.outcome == HealingEventOutcome.pending;
    return [
      if (waits) button(t.approve, controller.approve, t.approveFailed(id: event.id), primary: true),
      if (waits || event.outcome == HealingEventOutcome.surfaced)
        button(context.t.common.dismiss, controller.dismiss, t.dismissFailed(id: event.id)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t.diagnostics;
    final text = Theme.of(context).textTheme;
    final colors = context.colors;
    final (word, color) = switch (event.outcome) {
      HealingEventOutcome.pending => (t.outcomes.pending, colors.warn),
      HealingEventOutcome.running => (t.outcomes.running, colors.accentText),
      HealingEventOutcome.succeeded => (t.outcomes.succeeded, colors.ok),
      HealingEventOutcome.failed => (t.outcomes.failed, colors.error),
      HealingEventOutcome.surfaced => (t.outcomes.surfaced, colors.error),
      HealingEventOutcome.dismissed => (t.outcomes.dismissed, null),
      HealingEventOutcome.resolved => (t.outcomes.resolved, colors.ok),
      HealingEventOutcome.expired => (t.outcomes.expired, null),
      final unknown => (unknown.raw, null),
    };
    final buttons = _buttons(context);
    return RowBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    AppBadge(word, color: color),
                    Text(context.t.ago(event.updatedAt.toDateTime(), DateTime.now()), style: text.bodySmall),
                  ],
                ),
                if (buttons.isNotEmpty) Wrap(spacing: 8, runSpacing: 6, children: buttons),
              ],
            ),
          ),
          // It may hold a command to copy.
          Selectable(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Text(event.detail, style: text.bodyMedium),
                if (event.reasoning case final reasoning?)
                  Text(t.healing.reasoning(text: reasoning), style: text.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
