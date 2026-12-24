import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/models/setup_plan.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

import '../support/plain_edits.dart';

SetupToolStatus _tool(RuntimeId runtime, SetupToolState state, [RunnerImageState image = RunnerImageState.missing]) =>
    SetupToolStatus(
      runtime: runtime,
      state: state,
      options: const [],
      image: RunnerImage(name: 'image', state: image),
    );

SetupPlan _plan({
  Map<String, Object?> config = const {},
  SetupToolState tart = SetupToolState.missing,
  SetupToolState container = SetupToolState.missing,
  SetupToolState docker = SetupToolState.missing,
  RunnerImageState image = RunnerImageState.missing,
  bool connected = true,
  bool building = false,
  List<RuntimeId> runtimes = const [RuntimeId.tart, RuntimeId.appleContainer, RuntimeId.docker, RuntimeId.host],
}) => SetupPlan(
  host: HostInfo(
    system: HostSystem.macos,
    name: 'mac',
    chip: 'M2',
    cpus: 8,
    memoryGb: 16,
    runtimes: runtimes,
    setupComplete: false,
    daemonVersion: '1',
  ),
  config: Config.fromJson(config),
  status: SetupStatusReply(
    homebrew: true,
    tools: [
      _tool(RuntimeId.tart, tart, image),
      _tool(RuntimeId.appleContainer, container),
      _tool(RuntimeId.docker, docker),
    ],
  ),
  connected: connected,
  buildingImage: building,
);

void main() {
  test('each step says what it still needs, and the last one all of it', () {
    final nothing = _plan(connected: false);
    expect(nothing.blockers(SetupStep.connect), [SetupBlocker.connect]);
    expect(nothing.blockers(SetupStep.machine), [SetupBlocker.runtime]);
    expect(nothing.blockers(SetupStep.review), [SetupBlocker.connect, SetupBlocker.runtime]);
  });

  test('something to run jobs on: tart with its image, or a runtime that is on and installed', () {
    bool ready(SetupPlan plan) => plan.blockers(SetupStep.machine).isEmpty;
    expect(ready(_plan(tart: SetupToolState.installed)), isFalse, reason: 'no image');
    expect(ready(_plan(tart: SetupToolState.installed, image: RunnerImageState.ready)), isTrue);
    expect(ready(_plan(tart: SetupToolState.installed, building: true)), isTrue, reason: 'it goes on');
    const on = {
      'docker': {'enabled': true},
    };
    expect(ready(_plan(docker: SetupToolState.installed)), isFalse, reason: 'it is off');
    expect(ready(_plan(config: on)), isFalse, reason: 'it is not installed');
    expect(ready(_plan(config: on, docker: SetupToolState.stopped)), isTrue);
  });

  test('offers what the machine can run', () {
    expect(_plan(container: SetupToolState.unsupported).linuxChoices, [LinuxChoice.docker, LinuxChoice.tart]);
    expect(_plan(runtimes: const [RuntimeId.docker]).linuxChoices, [LinuxChoice.docker]);
    expect(_plan(runtimes: const [RuntimeId.docker]).tool(RuntimeId.tart), isNull);
  });

  test('switches on the only thing there is', () {
    expect(
      _plan(docker: SetupToolState.installed, container: SetupToolState.installed).obviousChoice,
      LinuxChoice.docker,
    );
    expect(_plan(container: SetupToolState.stopped).obviousChoice, LinuxChoice.appleContainer);
    expect(_plan().obviousChoice, isNull);
    expect(_plan(docker: SetupToolState.installed, tart: SetupToolState.installed).obviousChoice, isNull);
    expect(
      _plan(docker: SetupToolState.installed, config: const {'container': <String, Object?>{}}).obviousChoice,
      isNull,
    );
  });

  test('a section without a switch is on, and a switch can be text', () {
    bool on(Object? enabled) => _plan(
      config: {
        'docker': {'enabled': ?enabled},
      },
    ).isOn(LinuxChoice.docker);
    expect([on(null), on(true), on('yes'), on(false), on('no')], [true, true, true, false, false]);
  });

  test('a switch is one key, and the daemon fills in a new section', () {
    expect(
      plainEdits([
        for (final choice in const [LinuxChoice.docker, LinuxChoice.appleContainer])
          for (final on in [true, false]) _plan().switchEdit(choice, on: on),
      ]),
      [
        {'docker.enabled': true},
        {'docker.enabled': false},
        {'container.enabled': true},
        {'container.enabled': false},
      ],
    );
  });

  test('tart runs Linux with a Linux image', () {
    expect(
      plainEdits([
        for (final on in [true, false]) _plan().switchEdit(LinuxChoice.tart, on: on),
      ]),
      [
        {'base_image': SetupPlan.linuxVmImage},
        {'base_image': null},
      ],
    );
    final linux = _plan(
      config: const {
        'base_image': SetupPlan.linuxVmImage,
        'labels': ['self-hosted', 'macOS'],
      },
    );
    expect([linux.isOn(LinuxChoice.tart), linux.sendsMacJobsToLinux], [true, true]);
    expect(_plan(config: const {'base_image': SetupPlan.linuxVmImage}).sendsMacJobsToLinux, isFalse);
    expect(_plan(config: const {'base_image': 'ghcr.io/cirruslabs/macos-tahoe-base:latest'}).tartRunsLinux, isFalse);
  });

  test('the default runtime gets what the others leave', () {
    const docker = {
      'docker': {'enabled': true},
    };
    final whole = _plan(tart: SetupToolState.installed, docker: SetupToolState.installed, config: docker);
    expect([whole.isSplit, whole.remainderPool], [false, RuntimeId.tart]);
    expect(whole.shares, {RuntimeId.tart: 100, RuntimeId.docker: 0});
    expect(plainEdits([whole.shareEdit(RuntimeId.docker, 30), whole.shareEdit(RuntimeId.docker, 100)]), [
      {
        'runtimes.budget': {'tart': 0.7, 'docker': 0.3},
      },
      {
        'runtimes.budget': {'docker': 1.0}, // no zero
      },
    ]);

    final split = _plan(
      tart: SetupToolState.installed,
      docker: SetupToolState.installed,
      config: const {
        ...docker,
        'runtimes': {
          'default': 'docker',
          'budget': {'tart': 0.4, 'docker': 0.6},
        },
      },
    );
    expect([split.isSplit, split.remainderPool], [true, RuntimeId.docker]);
    expect(split.shares, {RuntimeId.tart: 40, RuntimeId.docker: 60});
    expect(_plan(docker: SetupToolState.installed, config: docker).remainderPool, RuntimeId.docker);
  });
}
