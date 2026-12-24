import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../state/benchmarks_controller.dart';
import '../../../state/containers_controller.dart';
import '../../../state/healing_controller.dart';
import '../../../state/health_controller.dart';
import '../../../state/logs_controller.dart';
import '../../../state/shell_model.dart';
import '../../components/choices.dart';
import '../../components/fields.dart';
import '../../components/live.dart';
import '../../theme/width_class.dart';
import 'benchmarks_pane.dart';
import 'containers_pane.dart';
import 'health_pane.dart';
import 'isolation_pane.dart';
import 'logs_pane.dart';
import 'pane_frame.dart';
import 'tools_pane.dart';

/// The Diagnostics page: one of its panes, and the control that chooses it.
class DiagnosticsPage extends StatefulWidget {
  /// Creates the page.
  const DiagnosticsPage({super.key, required this.widthClass});

  /// The window's class.
  final WidthClass widthClass;

  @override
  State<DiagnosticsPage> createState() => _DiagnosticsPageState();
}

class _DiagnosticsPageState extends State<DiagnosticsPage> {
  /// Keeps the keyboard's focus on the control when another pane takes the place of the last one.
  final _choiceKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    // After the first frame, because a check tells its listeners at once.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<HealthController>().check().ignore();
    });
  }

  @override
  Widget build(BuildContext context) {
    final widthClass = widget.widthClass;
    final pane = context.select((ShellModel shell) => shell.diagnosticsPane);
    final frame = PaneFrame(
      widthClass: widthClass,
      choice: _PaneChoice(pane, key: _choiceKey, widthClass: widthClass),
    );
    return KeyedSubtree(
      // Each pane has its own scroll position.
      key: PageStorageKey(pane),
      child: switch (pane) {
        DiagnosticsPane.health => WhileShown(
          controllers: [context.read<HealingController>()],
          child: HealthPane(frame),
        ),
        DiagnosticsPane.logs => WhileShown(controllers: [context.read<LogsController>()], child: LogsPane(frame)),
        DiagnosticsPane.benchmarks => WhileShown(
          controllers: [context.read<BenchmarksController>()],
          child: BenchmarksPane(frame),
        ),
        DiagnosticsPane.containers => WhileShown(
          controllers: [context.read<ContainersController>()],
          child: ContainersPane(frame),
        ),
        DiagnosticsPane.tools => ToolsPane(frame),
        DiagnosticsPane.isolation => IsolationPane(frame),
      },
    );
  }
}

/// The control that chooses the pane: segments, or in Narrow a menu.
class _PaneChoice extends StatelessWidget {
  const _PaneChoice(this.pane, {super.key, required this.widthClass});

  final DiagnosticsPane pane;
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) {
    final t = context.t.diagnostics;
    final show = context.read<ShellModel>().showDiagnostics;
    final names = {
      DiagnosticsPane.health: t.panes.health,
      DiagnosticsPane.logs: t.panes.logs,
      DiagnosticsPane.benchmarks: t.panes.benchmarks,
      DiagnosticsPane.containers: t.panes.containers,
      DiagnosticsPane.tools: t.panes.tools,
      DiagnosticsPane.isolation: t.panes.isolation,
    };
    if (widthClass.isNarrow) {
      return AppSelect(label: '', semanticLabel: t.sections, value: pane, options: names, onChanged: show);
    }
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Semantics(
        container: true,
        label: t.sections,
        child: AppSegments(value: pane, options: names, onChanged: show),
      ),
    );
  }
}
