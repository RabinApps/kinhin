import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../desktop/app_window.dart';
import '../../desktop/system_services.dart';
import '../../i18n/translations.g.dart';
import '../../state/app_preferences.dart';
import '../../state/failure_record.dart';
import '../../state/fleet_controller.dart';
import '../../state/host_controller.dart';
import 'tray_access.dart';
import 'window_memory.dart';
import 'window_rules.dart';

/// Decides what happens to the window, for as long as the app runs.
///
/// A hidden window draws no frames, so nothing here waits for one.
class WindowHost extends StatefulWidget {
  /// Creates the host of [window].
  const WindowHost(this.window, {super.key, required this.child});

  /// The window.
  final AppWindow window;

  /// What is in it.
  final Widget child;

  @override
  State<WindowHost> createState() => _WindowHostState();
}

class _WindowHostState extends State<WindowHost> {
  late final AppPreferences _preferences = context.read<AppPreferences>();
  late final HostController _host;
  late final FailureRecord _failures = context.read<FailureRecord>();
  late final FleetController _fleet = context.read<FleetController>();
  late final WindowMemory _memory = WindowMemory(widget.window, _preferences);
  late final AppLifecycleListener _lifecycle;
  late final StreamSubscription<AppLocale> _locales;
  bool _isOpen = false;
  bool _isInView = true;
  bool _isPutBack = false;
  bool? _isInDock;

  @override
  void initState() {
    super.initState();
    _host = context.read<HostController>();
    widget.window.listen(onOpen: _opening, onChange: _memory.changed, onClose: _close, onQuit: _quitting);
    _preferences.addListener(_updateDock);
    // The system can end the app, too: at logout, or from the Dock.
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        // Inactive is a window behind another one, which may still be in view.
        _isInView = state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
        _tellFleet();
      },
      onExitRequested: () async {
        _quitting();
        return AppExitResponse.exit;
      },
    );
    _locales = LocaleSettings.getLocaleStream().listen((_) => Timer.run(_drawHidden));
    unawaited(_launch());
  }

  void _quitting() {
    _memory.store();
    _failures.clear();
  }

  Future<void> _launch() async {
    final canComeBack = await _canComeBack();
    if (!mounted || _isOpen) return;
    _putBack();
    if (opensAtLaunch(_preferences.launchMode, canComeBack: canComeBack)) {
      await widget.window.openWhenDrawn();
    } else {
      _tellFleet();
      _updateDock();
      _host.addListener(_openForSetup);
      _openForSetup();
    }
  }

  /// Setup needs the window, whatever the launch mode.
  void _openForSetup() {
    if (_host.value?.setupComplete == false) widget.window.open();
  }

  /// Whether the user has a way to open a hidden window.
  Future<bool> _canComeBack() => canReachTray(context.read<SystemServices>().tray);

  void _putBack() {
    if (_isPutBack) return;
    _isPutBack = true;
    _memory.restore();
  }

  void _opening() {
    if (_isOpen) return;
    _putBack();
    _isOpen = true;
    _tellFleet();
    _host.removeListener(_openForSetup);
    _updateDock();
    _memory.opened();
  }

  Future<void> _close() async {
    if (hidesOnClose(_preferences.launchMode, canComeBack: await _canComeBack())) {
      _memory.store();
      widget.window.hide();
      _isOpen = false;
      _tellFleet();
      _updateDock();
    } else {
      widget.window.quit();
    }
  }

  /// Its poll is slow while nobody sees the window.
  void _tellFleet() => _fleet.windowShown = _isOpen && _isInView;

  void _updateDock() {
    final isIn = isInDock(_preferences.launchMode, isOpen: _isOpen);
    if (isIn == _isInDock) return;
    widget.window.isInDock = _isInDock = isIn;
  }

  /// The menus outside the window get their words when the widgets are built, and nothing builds them while the window is
  /// hidden or minimized.
  void _drawHidden() {
    if (mounted && !(_isOpen && WidgetsBinding.instance.framesEnabled)) WidgetsBinding.instance.scheduleWarmUpFrame();
  }

  @override
  void dispose() {
    unawaited(_locales.cancel());
    _lifecycle.dispose();
    _host.removeListener(_openForSetup);
    _preferences.removeListener(_updateDock);
    _memory.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
