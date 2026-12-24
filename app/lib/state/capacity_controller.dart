import 'package:flutter/foundation.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

import '../models/runtimes/capacity_draft.dart';
import '../models/runtimes/idle_floors.dart';
import '../models/runtimes/runtime_settings.dart';
import '../models/runtimes/strict_sharing.dart';
import '../rpc/rpc_failure.dart';
import '../schema/config_file.dart';
import 'config_controller.dart';
import 'host_controller.dart';

/// The numbers of the Runtimes page that wait for Apply. They outlive the page, and a file that changes meanwhile.
final class CapacityController extends ChangeNotifier {
  /// Creates the controller of the changes to [_config], for the machine of [_host].
  CapacityController(this._config, this._host) {
    _config.addListener(_onChange);
    _host.addListener(_onChange);
    _look();
  }

  final ConfigController _config;
  final HostController _host;
  final CapacityDraft _draft = CapacityDraft();
  bool _disposed = false;

  CapacityValues? _onDisk;
  CapacityValues? _staged;
  List<ConfigEdit> _edits = const [];
  List<IdleIssue> _issues = const [];
  StrictSharing? _sharing;
  bool _applied = false;
  RpcFailure? _failure;

  /// How many changes wait.
  int get pendingCount => _edits.length;

  /// Whether a change waits.
  bool get hasPending => _edits.isNotEmpty;

  /// What would be wrong with the file after Apply. Nothing while no change waits.
  List<IdleIssue> get issues => _issues;

  /// What the jobs per VM on screen mean for strict isolation.
  StrictSharing? get sharing => _sharing;

  /// Whether the last Apply worked and nothing changed since.
  bool get applied => _applied;

  /// Why the last Apply did not work; null once something changed since.
  RpcFailure? get failure => _failure;

  /// Whether Apply can be pressed.
  bool get canApply => hasPending && _issues.isEmpty && _config.canAct;

  /// Whether the numbers can be changed.
  bool get canEdit => _staged != null;

  /// A number as it stands on the page. [image] names the Tart image for the fields that are about one.
  int number(CapacityField field, {String? image}) => _staged?.number(field, image: image) ?? field.usual;

  /// A checkbox as it stands on the page.
  bool flag(CapacitySwitch field) => _staged?.flag(field) ?? field.usual;

  /// The first issue on one of [floors]; [name] is the image or the pool.
  IdleIssue? issueOf(Set<IdleFloor> floors, {String? name}) =>
      _issues.where((issue) => floors.contains(issue.floor) && issue.name == name).firstOrNull;

  /// Changes a number on the page.
  void set(CapacityField field, int value, {String? image}) => _change(() => _draft.set(field, value, image: image));

  /// Changes a checkbox on the page.
  void setSwitch(CapacitySwitch field, {required bool on}) => _change(() => _draft.setSwitch(field, on: on));

  /// Goes back to what the file says.
  void revert() => _change(_draft.clear);

  /// Writes all changes at once. The file takes all of them or none.
  Future<void> apply() async {
    if (!canApply) return;
    _failure = null;
    try {
      await _config.edit(_edits);
      _draft.clear();
      _applied = true;
    } on RpcFailure catch (failure) {
      _failure = failure;
    }
    _refresh();
  }

  void _change(VoidCallback change) {
    _applied = false;
    _failure = null;
    change();
    _refresh();
  }

  void _onChange() {
    _look();
    if (!_disposed) notifyListeners();
  }

  void _refresh() {
    if (_disposed) return;
    _look();
    notifyListeners();
  }

  void _look() {
    // A file that does not load has no numbers; the page says so. What waits is kept until it loads again.
    final config = _config.value?.config;
    if (config == null) {
      _onDisk = _staged = null;
      _edits = const [];
      _issues = const [];
      _sharing = null;
      return;
    }
    final onDisk = identical(_onDisk?.config, config) ? _onDisk! : CapacityValues(config);
    _onDisk = onDisk;
    _edits = _draft.editsFor(onDisk);
    final staged = _staged = hasPending ? CapacityValues(_draft.stagedOn(onDisk)) : onDisk;
    final settings = RuntimeSettings(staged.config, hasTart: _host.value?.runtimes.contains(RuntimeId.tart) ?? true);
    _issues = hasPending ? idleIssues(settings) : const [];
    _sharing = strictSharing(settings);
  }

  @override
  void dispose() {
    _disposed = true;
    _config.removeListener(_onChange);
    _host.removeListener(_onChange);
    super.dispose();
  }
}
