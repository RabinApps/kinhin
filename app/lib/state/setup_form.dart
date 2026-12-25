import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

import '../models/fleet_overview.dart';
import '../models/setup_plan.dart';
import '../rpc/rpc_failure.dart';
import '../schema/background_job.dart';
import '../schema/config_file.dart';
import 'accounts_form.dart';
import 'config_controller.dart';
import 'edit_when_idle.dart';
import 'fleet_controller.dart';
import 'host_controller.dart';
import 'jobs_controller.dart';
import 'setup_controller.dart';
import 'setup_edits.dart';

/// Where the user is in the setup wizard, and what they chose in its last two steps.
final class SetupForm extends ChangeNotifier {
  /// Creates the form at the first step. [_accounts] is the form of that step.
  SetupForm(this._accounts, this._host, this._config, this._fleet, this._setup, this._jobs) {
    for (final source in _sources) {
      source.addListener(_follow);
    }
  }

  /// The place of the wizard's installs and builds. One runs at a time.
  static const work = #setupWizard;

  final AccountsForm _accounts;
  final HostController _host;
  final ConfigController _config;
  final FleetController _fleet;
  final SetupController _setup;
  final JobsController _jobs;

  late final List<ChangeNotifier> _sources = [_accounts, _host, _config, _setup, _jobs];
  SetupStep _step = SetupStep.connect;
  bool _autostart = true;
  bool _isTuning = false;
  bool _isChoosingLinux = false;
  RuntimeId? _installing;
  LinuxChoice? _switchedOn;
  bool _looked = false;
  bool _imageIsOutdated = false;
  bool _wasWorking = false;
  RpcFailure? _failure;
  bool _isFinishing = false;
  bool _disposed = false;

  /// The step on screen.
  SetupStep get step => _step;

  /// Whether the fleet starts by itself at login. On from the start: a CI runner should run.
  bool get autostart => _autostart;
  set autostart(bool on) => _set(() => _autostart = on);

  /// Whether the optional part of the last step is open.
  bool get isTuning => _isTuning;
  set isTuning(bool open) => _set(() => _isTuning = open);

  /// Whether the user is choosing what runs Linux jobs.
  bool get isChoosingLinux => _isChoosingLinux;
  set isChoosingLinux(bool open) => _set(() => _isChoosingLinux = open);

  /// The runtime whose install the user is asked about; null when there is no question.
  RuntimeId? get installing => _installing;
  set installing(RuntimeId? runtime) => _set(() {
    _installing = runtime;
    _isChoosingLinux = false;
  });

  /// What was switched on without being asked, because it was the only thing to run jobs on.
  LinuxChoice? get switchedOn => _switchedOn;

  /// Whether tart changed between macOS and Linux since its image was last built here.
  bool get imageIsOutdated => _imageIsOutdated;

  /// Why the last change to `config.yaml` was not saved.
  RpcFailure? get failure => _failure;

  /// Whether the fleet is being started.
  bool get isFinishing => _isFinishing;

  /// Whether the app can install tools here. Otherwise the user does it in a terminal.
  bool get canInstall => _jobs.canStart(JobKind.installTool);

  /// Whether the app can start the service of [runtime], whose tool is installed. Docker starts its own.
  bool canStartService(RuntimeId runtime) =>
      runtime == RuntimeId.appleContainer && _jobs.canStart(JobKind.startContainerService);

  /// Whether the app can build images here.
  bool get canBuild => _jobs.canStart(JobKind.buildImage);

  /// Whether an install or a build runs.
  bool get isWorking => _jobs[work]?.isRunning ?? false;

  /// The runtime that the last install or build was for; null when there was none.
  RuntimeId? get workedOn => switch (_jobs[work]?.request.arguments['runtime']) {
    final String runtime => RuntimeId(runtime),
    _ => null,
  };

  /// What is ready, and what is missing. Null until the daemon has answered.
  SetupPlan? get plan => switch ((_host.value, _config.value?.draft, _setup.value)) {
    (final host?, final config?, final status?) => SetupPlan(
      host: host,
      config: config,
      status: status,
      connected: _accounts.isConnected,
      buildingImage: isWorking && _jobs[work]!.request.kind == JobKind.buildImage && workedOn == RuntimeId.tart,
    ),
    _ => null,
  };

  /// Goes to [step].
  void show(SetupStep step) {
    _step = step;
    // Work can go on that the app started before it was opened again.
    if (step == SetupStep.machine) unawaited(_jobs.look((_) => work));
    _follow();
  }

  /// Switches [choice] in `config.yaml`. When it was not saved, [failure] says why.
  Future<void> turn(LinuxChoice choice, {required bool on}) async {
    await _save((plan) => [plan.switchEdit(choice, on: on)]);
    if (choice == LinuxChoice.tart && _failure == null) _set(() => _imageIsOutdated = true);
  }

  /// Makes [choice] run the Linux jobs: switches it on, and then starts its service or asks how to install it.
  Future<void> use(LinuxChoice choice) async {
    isChoosingLinux = false;
    final state = plan?.tool(choice.runtime)?.state;
    await turn(choice, on: true);
    if (_failure != null) return;
    if (state == SetupToolState.missing) installing = choice.runtime;
    // Without the job the list says how to do it.
    if (state == SetupToolState.stopped && canStartService(choice.runtime)) await startService(choice.runtime);
  }

  /// Gives [runtime] a share of [percent] of the machine.
  Future<void> share(RuntimeId runtime, int percent) => _save((plan) => [plan.shareEdit(runtime, percent)]);

  Future<void> _save(List<ConfigEdit> Function(SetupPlan plan) edits) async {
    _switchedOn = null;
    RpcFailure? failure;
    try {
      await editInSetup(_config, (_) => edits(plan!));
    } on RpcFailure catch (error) {
      failure = error;
    }
    _set(() => _failure = failure);
  }

  /// The first time the step asks for a runtime, switches on what is there when that is the only thing to run jobs on.
  /// After that the user's choice stands.
  Future<void> _switchOnTheObvious(SetupPlan plan) async {
    _looked = true;
    final choice = plan.obviousChoice;
    if (choice == null) return;
    await turn(choice, on: true);
    if (_failure == null) _set(() => _switchedOn = choice);
  }

  /// Installs the tool of [runtime] in the way called [method]. Throws an [RpcFailure] when it does not start.
  Future<void> install(RuntimeId runtime, String method) {
    installing = null;
    return _jobs.start(work, JobRequest(JobKind.installTool, arguments: {'runtime': runtime.raw, 'method': method}));
  }

  /// Starts the background service of [runtime], whose tool is installed. Throws an [RpcFailure] when that does not
  /// start.
  Future<void> startService(RuntimeId runtime) =>
      _jobs.start(work, JobRequest(JobKind.startContainerService, arguments: {'runtime': runtime.raw}));

  /// Builds the image of [runtime]. Throws an [RpcFailure] when it does not start.
  Future<void> buildImage(RuntimeId runtime) async {
    await _jobs.start(work, JobRequest(JobKind.buildImage, arguments: {'runtime': runtime.raw}));
    if (runtime == RuntimeId.tart) _set(() => _imageIsOutdated = false);
  }

  /// Saves the choice of [autostart], starts the fleet and ends the setup. Throws an [RpcFailure] when a part of it did
  /// not work; the setup goes on then.
  Future<void> finish() async {
    if (_isFinishing) return;
    _set(() => _isFinishing = true);
    try {
      await editWhenIdle(
        _config,
        (_) => [
          SetValues({'autostart': _autostart}),
        ],
      );
      // With the choice in the file the daemon may have started its fleet already. Then this changes nothing.
      await _fleet.start();
      // One that goes on with older settings is not the one that was set up.
      if (configAlert(_fleet.value) case final problem?) throw DaemonRefused(problem);
      _config.fleetBeganAgain();
      _setup.finished();
    } finally {
      _set(() => _isFinishing = false);
    }
  }

  void _follow() {
    // Show at once what an install or a build brought.
    if (_wasWorking && !isWorking) _setup.refresh().ignore();
    _wasWorking = isWorking;
    if (_step == SetupStep.machine && !_looked) {
      if (plan case final plan?) unawaited(_switchOnTheObvious(plan));
    }
    _set(() {});
  }

  void _set(void Function() change) {
    if (_disposed) return;
    change();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final source in _sources) {
      source.removeListener(_follow);
    }
    super.dispose();
  }
}
