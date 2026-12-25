import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/isolation_overview.dart';
import '../../../state/config_controller.dart';
import '../../../state/health_controller.dart';
import '../../components/on_mac.dart';
import 'check_card.dart';
import 'health_text.dart';
import 'pane_frame.dart';

/// Whether the walls between jobs hold.
class IsolationPane extends StatelessWidget {
  /// Creates the pane.
  const IsolationPane(this.frame, {super.key});

  /// The page around it.
  final PaneFrame frame;

  @override
  Widget build(BuildContext context) {
    final health = context.watch<HealthController>();
    final report = health.value;
    final config = context.select((ConfigController config) => config.value?.config);
    return frame.cards(
      context,
      banners: frame.failures(context, [health]),
      columns: [
        [
          CheckCard(
            widthClass: frame.widthClass,
            title: context.t.diagnostics.health.posture,
            checks: report == null
                ? const []
                : context.t.isolationChecks(
                    report,
                    onMac: context.onMac,
                    unisolatedTasks: config == null
                        ? const []
                        : IsolationOverview(config, hasTart: false).unisolatedTasks,
                  ),
          ),
        ],
        const [],
      ],
    );
  }
}
