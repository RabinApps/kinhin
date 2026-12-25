import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/healing_overview.dart';
import '../../../rpc/rpc_failure.dart';
import '../../../state/fleet_controller.dart';
import '../../../state/healing_controller.dart';
import '../../../state/health_controller.dart';
import '../../components/app_card.dart';
import '../../components/basics.dart';
import '../../components/on_mac.dart';
import '../../components/run_action.dart';
import '../../theme/width_class.dart';
import 'check_card.dart';
import 'healing_card.dart';
import 'health_text.dart';
import 'pane_frame.dart';

/// What works on the machine and what does not, what kinhin repairs by itself, and the access to the Keychain.
class HealthPane extends StatelessWidget {
  /// Creates the pane.
  const HealthPane(this.frame, {super.key});

  /// The page around it.
  final PaneFrame frame;

  @override
  Widget build(BuildContext context) {
    final health = context.watch<HealthController>();
    final healing = context.watch<HealingController>();
    final imageNotice = context.select((FleetController fleet) => fleet.value?.imageNotice);
    final onMac = context.onMac;
    final report = health.value;
    return frame.cards(
      context,
      // Healing first: it is asked again and again, so it knows better whether the daemon is there. One that has no
      // healing only lacks the card.
      banners: frame.failures(context, [if (healing.failure is! DaemonTooOld) healing, health]),
      columns: [
        [
          CheckCard(
            widthClass: frame.widthClass,
            title: context.t.diagnostics.health.title,
            checks: report == null ? const [] : context.t.healthChecks(report, onMac: onMac, imageNotice: imageNotice),
          ),
        ],
        [if (healing.value case final snapshot?) HealingCard(HealingOverview(snapshot), widthClass: frame.widthClass)],
        // Only a Mac has a Keychain.
        [if (onMac) _KeychainCard(widthClass: frame.widthClass)],
      ],
    );
  }
}

class _KeychainCard extends StatelessWidget {
  const _KeychainCard({required this.widthClass});

  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) {
    final t = context.t.diagnostics.keychain;
    final health = context.watch<HealthController>();
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      subtitle: t.subtitle,
      children: [
        const SizedBox(height: 8),
        AppButton(
          health.isRepairing ? t.restoring : t.restore,
          onPressed: health.isRepairing
              ? null
              : () => runAction(context, health.repairCredentials, failureTitle: t.failed),
        ),
        if (health.repair case final repair?) Note(context.t.repairOutcome(repair)),
      ],
    );
  }
}
