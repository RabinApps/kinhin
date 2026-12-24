import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../desktop/keep_awake.dart';
import '../../i18n/translations.g.dart';
import '../../state/fleet_controller.dart';

/// Keeps the machine awake while the fleet takes jobs: a machine that sleeps drops its runners in the middle of a job.
///
/// A hidden window draws no frames, so this listens to the fleet itself.
class KeepAwakeHost extends StatefulWidget {
  /// Creates the host.
  const KeepAwakeHost(this.keepAwake, {super.key, required this.child});

  /// Keeps the machine awake.
  final KeepAwake keepAwake;

  /// What is in the window.
  final Widget child;

  @override
  State<KeepAwakeHost> createState() => _KeepAwakeHostState();
}

class _KeepAwakeHostState extends State<KeepAwakeHost> {
  late final FleetController _fleet = context.read<FleetController>();
  bool _isHeld = false;

  @override
  void initState() {
    super.initState();
    _fleet.addListener(_update);
  }

  void _update() => _hold(_fleet.isServing);

  void _hold(bool hold) {
    if (!hold && !_isHeld) return;
    _isHeld = hold;
    hold ? widget.keepAwake.hold(t.system.servingJobs) : widget.keepAwake.release();
  }

  @override
  void dispose() {
    _fleet.removeListener(_update);
    _hold(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
