import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/runtimes/budget.dart';
import '../../../state/capacity_controller.dart';
import '../../../state/split_controller.dart';
import '../../components/app_card.dart';
import '../../components/basics.dart';
import '../../components/runtime_tile.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import '../../words/common_words.dart';
import '../../words/runtimes_text.dart';
import 'commit_field.dart';

/// How the machine is split between the runtimes.
class SplitCard extends StatelessWidget {
  /// Creates the card.
  const SplitCard({super.key, required this.widthClass});

  /// The narrowest card that has a runtime's controls in one line.
  static const _roomForOneLine = 620.0;

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final words = t.runtimesPage.split;
    final split = context.watch<SplitController>();
    final waits = context.select((CapacityController capacity) => capacity.hasPending);
    final budget = split.budget;
    final caps = split.caps;
    if (budget == null || budget.pools.length < 2) {
      return AppCard(widthClass: widthClass, title: words.title, children: [Note(words.single)]);
    }
    return AppCard(
      widthClass: widthClass,
      title: words.title,
      subtitle: words.subtitle,
      children: [
        // The caps on this card count with the numbers in the file, not with those that wait for Apply.
        if (waits) Note(words.afterApply),
        _AllocationBar(budget),
        LayoutBuilder(
          builder: (context, constraints) => Column(
            children: [
              for (final runtime in budget.pools)
                _ShareRow(
                  runtime,
                  share: budget[runtime],
                  cap: caps?[runtime],
                  isDefault: runtime == budget.defaultRuntime,
                  oneLine: constraints.maxWidth >= _roomForOneLine,
                ),
            ],
          ),
        ),
        if (split.capped case final capped?)
          Note(switch (capped.locked) {
            [final one] => words.cappedOne(limit: percentText(capped.limit), name: t.runtimeName(one)),
            final many => words.cappedMany(limit: percentText(capped.limit), names: many.map(t.runtimeName).join(', ')),
          }, color: context.colors.warn),
        if (split.failure case final failure?)
          Note(t.runtimesPage.apply.notApplied(reason: t.failureReason(failure)), color: context.colors.error),
      ],
    );
  }
}

Color _colorOf(RuntimeId runtime, KinhinColors colors) => switch (runtime) {
  RuntimeId.tart => colors.accent,
  RuntimeId.appleContainer => colors.warn,
  RuntimeId.docker => colors.teal,
  _ => colors.textMuted,
};

/// The whole machine as one bar, with a piece for each runtime that has a share.
class _AllocationBar extends StatelessWidget {
  const _AllocationBar(this.budget);

  final Budget budget;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final pieces = [
      for (final runtime in budget.pools)
        if (budget[runtime] > 0) runtime,
    ];
    return Semantics(
      label: t.runtimesPage.split.summary(
        parts: [for (final runtime in pieces) '${t.runtimeName(runtime)} ${percentText(budget[runtime])}'].join(', '),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Row(
          spacing: 2,
          children: [
            for (final runtime in pieces)
              Expanded(
                flex: (budget[runtime] * 100).round(),
                child: Container(
                  height: 8,
                  decoration: BoxDecoration(
                    color: _colorOf(runtime, context.colors),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One runtime's share: a slider, a number to type, the lock, and how many instances that makes.
class _ShareRow extends StatelessWidget {
  const _ShareRow(
    this.runtime, {
    required this.share,
    required this.cap,
    required this.isDefault,
    required this.oneLine,
  });

  final RuntimeId runtime;
  final double share;
  final int? cap;

  /// Whether jobs without a route go there, and it keeps the share that the others leave.
  final bool isDefault;
  final bool oneLine;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final words = t.runtimesPage.split;
    final colors = context.colors;
    final text = Theme.of(context).textTheme;
    final split = context.read<SplitController>();
    final name = t.runtimeName(runtime);
    final locked = split.isLocked(runtime);
    final canMove = split.canMove(runtime);

    final title = Expanded(
      flex: 3,
      child: Wrap(
        spacing: 8,
        runSpacing: 2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(name, style: text.labelLarge),
          if (isDefault) AppBadge(t.runtimesPage.card.kDefault, color: colors.accentText),
        ],
      ),
    );
    final lock = Tooltip(
      message: locked ? words.unlockHint(name: name) : words.lockHint(name: name),
      excludeFromSemantics: true,
      child: AppButton(
        locked ? words.unlock : words.lock,
        semanticLabel: locked ? words.unlockShare(name: name) : words.lockShare(name: name),
        small: true,
        onPressed: () => split.toggleLock(runtime),
      ),
    );
    final slider = Expanded(
      flex: 3,
      child: SliderTheme(
        data: SliderThemeData(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          trackHeight: 6,
          activeTrackColor: colors.accent,
          inactiveTrackColor: colors.ink.withValues(alpha: 0.1),
          disabledActiveTrackColor: colors.accent.withValues(alpha: 0.5),
          disabledInactiveTrackColor: colors.ink.withValues(alpha: 0.1),
          thumbColor: colors.accent,
          disabledThumbColor: colors.textMuted,
          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7, disabledThumbRadius: 5, elevation: 0),
          overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
        ),
        child: Semantics(
          label: words.share(name: name),
          child: Slider(
            value: share,
            semanticFormatterCallback: percentText,
            onChangeStart: (_) => split.startDrag(),
            onChanged: canMove ? (share) => split.drag(runtime, share) : null,
            onChangeEnd: (_) => split.endDrag(),
          ),
        ),
      ),
    );
    final percent = SizedBox(
      width: 52,
      child: CommitField(
        semanticLabel: words.percent(name: name),
        value: '${(share * 100).round()}',
        onCommit: canMove ? (text) async => split.type(runtime, text) : null,
      ),
    );
    final capText = Text(
      '% · ${cap == null ? words.noCap : words.cap(n: cap!)}',
      style: text.bodySmall!.copyWith(color: cap == 0 ? colors.error : null),
    );
    final tile = RuntimeTile(runtime, small: true);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: oneLine
          ? Row(
              spacing: 10,
              children: [
                tile,
                title,
                lock,
                slider,
                percent,
                SizedBox(width: 72, child: capText),
              ],
            )
          : Column(
              spacing: 2,
              children: [
                Row(spacing: 8, children: [tile, title, percent, capText]),
                Row(spacing: 8, children: [slider, lock]),
              ],
            ),
    );
  }
}
