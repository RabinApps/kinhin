import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../../schema/queue_eta.dart';
import '../../components/app_card.dart';
import '../../components/basics.dart';
import '../../components/line_icon.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import 'fleet_text.dart';

/// When the queue will be clear, or why there is no estimate.
class EtaCard extends StatelessWidget {
  /// Creates the card.
  const EtaCard(this.eta, {super.key, required this.widthClass});

  /// The estimate.
  final QueueEta eta;

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final text = Theme.of(context).textTheme;
    final headline = t.etaHeadline(eta);
    final confidence = switch (eta.confidence) {
      _ when eta.state != EtaState.ready => null,
      EtaConfidence.low => t.fleet.eta.confidence.low,
      EtaConfidence.medium => t.fleet.eta.confidence.medium,
      EtaConfidence.high => t.fleet.eta.confidence.high,
      // A newer daemon has a word that this version does not know.
      _ => null,
    };
    return AppCard(
      widthClass: widthClass,
      leading: const _ClockTile(),
      title: t.fleet.eta.title,
      subtitle: t.etaSummary(eta),
      trailing: _HelpButton(widthClass),
      children: [
        if (headline != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(headline, style: text.titleMedium),
          ),
        if (eta.state == EtaState.building)
          Container(
            constraints: const BoxConstraints(maxWidth: 280),
            padding: const EdgeInsets.only(top: 8),
            child: ShareBar(eta.samples / eta.minSamples, label: headline!),
          ),
        Note(t.etaHint(eta)),
        if (confidence != null) Padding(padding: const EdgeInsets.only(top: 8), child: AppBadge(confidence)),
      ],
    );
  }
}

class _ClockTile extends StatelessWidget {
  const _ClockTile();

  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 36,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: context.colors.ink.withValues(alpha: 0.07),
      borderRadius: BorderRadius.circular(9),
    ),
    child: const LineIconView(LineIcon.clock),
  );
}

/// Explains the estimate: in a box under the button, or in Narrow in a dialog.
class _HelpButton extends StatelessWidget {
  const _HelpButton(this.widthClass);

  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MenuAnchor(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(colors.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        alignment: AlignmentDirectional.bottomEnd,
        padding: const WidgetStatePropertyAll(EdgeInsets.all(14)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: colors.line),
          ),
        ),
      ),
      menuChildren: const [SizedBox(width: 292, child: _Help())],
      builder: (context, menu, _) => IconButton(
        tooltip: context.t.fleet.eta.help.title,
        onPressed: () => switch (menu.isOpen) {
          _ when widthClass.isNarrow => _showDialog(context),
          true => menu.close(),
          false => menu.open(),
        },
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 28, height: 28),
        style: const ButtonStyle(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
        icon: const LineIconView(LineIcon.info),
      ),
    );
  }

  void _showDialog(BuildContext context) => showDialog<void>(
    context: context,
    barrierColor: context.colors.scrim,
    builder: (context) => Dialog(
      backgroundColor: context.colors.surface,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: context.colors.line),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            const _Help(),
            AppButton(context.t.common.close, onPressed: () => Navigator.pop(context)),
          ],
        ),
      ),
    ),
  );
}

class _Help extends StatelessWidget {
  const _Help();

  @override
  Widget build(BuildContext context) {
    final help = context.t.fleet.eta.help;
    final text = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Semantics(
          header: true,
          child: Text(help.title, style: text.labelLarge!.copyWith(fontWeight: FontWeight.w600)),
        ),
        for (final paragraph in [help.recording, help.mean, help.slots, help.steps, help.excluded, help.confidence])
          Text(paragraph, style: text.bodySmall),
      ],
    );
  }
}
