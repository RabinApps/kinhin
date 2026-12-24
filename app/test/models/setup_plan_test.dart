import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/models/setup_plan.dart';
import 'package:kinhin_app/schema/accounts.dart';
import 'package:kinhin_app/schema/config_file.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

SetupPlan _plan({
  Map<String, Object?> config = const {},
  ToolState tart = ToolState.missing,
  ToolState container = ToolState.missing,
  ToolState docker = ToolState.missing,
  SetupImageState image = SetupImageState.missing,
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
  status: SetupStatus(
    tools: [
      SetupTool(runtime: RuntimeId.tart, state: tart),
      SetupTool(runtime: RuntimeId.appleContainer, state: container),
      SetupTool(runtime: RuntimeId.docker, state: docker),
    ],
    image: 'tahoe-base',
    imageState: image,
  ),
  connected: connected,
  buildingImage: building,
);

List<List<Object?>> _shown(List<ConfigEdit> edits) => [
  for (final edit in edits) [edit.path.join('.'), edit is SetValue ? edit.value : null],
];

void main() {
  test('each step says what it still needs, and the last one all of it', () {
    final nothing = _plan(connected: false);
    expect(nothing.blockers(SetupStep.connect), [SetupBlocker.connect]);
    expect(nothing.blockers(SetupStep.machine), [SetupBlocker.runtime]);
    expect(nothing.blockers(SetupStep.review), [SetupBlocker.connect, SetupBlocker.runtime]);
  });

  test('something to run jobs on: tart with its image, or a runtime that is on and installed', () {
    bool ready(SetupPlan plan) => plan.blockers(SetupStep.machine).isEmpty;
    expect(ready(_plan(tart: ToolState.installed)), isFalse, reason: 'no image');
    expect(ready(_plan(tart: ToolState.installed, image: SetupImageState.ready)), isTrue);
    expect(
      ready(_plan(tart: ToolState.installed, image: SetupImageState.building)),
      isTrue,
      reason: 'it goes on',
    );
    expect(ready(_plan(tart: ToolState.installed, building: true)), isTrue);
    const on = {
      'docker': {'enabled': true},
    };
    expect(ready(_plan(docker: ToolState.installed)), isFalse, reason: 'it is off');
    expect(ready(_plan(config: on)), isFalse, reason: 'it is not installed');
    expect(ready(_plan(config: on, docker: ToolState.stopped)), isTrue);
  });

  test('offers what the machine can run', () {
    expect(_plan(container: ToolState.unsupported).linuxChoices, [LinuxChoice.docker, LinuxChoice.tart]);
    expect(_plan(runtimes: const [RuntimeId.docker]).linuxChoices, [LinuxChoice.docker]);
    expect(_plan(runtimes: const [RuntimeId.docker]).tool(RuntimeId.tart), isNull);
  });

  test('switches on the only thing there is', () {
    expect(_plan(docker: ToolState.installed, container: ToolState.installed).obviousChoice, LinuxChoice.docker);
    expect(_plan(container: ToolState.stopped).obviousChoice, LinuxChoice.appleContainer);
    expect(_plan().obviousChoice, isNull);
    expect(_plan(docker: ToolState.installed, tart: ToolState.installed).obviousChoice, isNull);
    expect(_plan(docker: ToolState.installed, config: const {'container': <String, Object?>{}}).obviousChoice, isNull);
  });

  test('a section without a switch is on, and a switch can be text', () {
    bool on(Object? enabled) => _plan(
      config: {
        'docker': {'enabled': ?enabled},
      },
    ).isOn(LinuxChoice.docker);
    expect([on(null), on(true), on('yes'), on(false), on('no')], [true, true, true, false, false]);
  });

  test('a switch keeps the settings of a section that is there', () {
    final fresh = _plan();
    expect(_shown(fresh.switchEdits(LinuxChoice.docker, on: true)).single.first, 'docker');
    expect(_shown(fresh.switchEdits(LinuxChoice.appleContainer, on: true)).single.first, 'container');
    expect(fresh.switchEdits(LinuxChoice.docker, on: false), isEmpty);
    final there = _plan(
      config: const {
        'docker': {'cpus': 8},
      },
    );
    expect(_shown(there.switchEdits(LinuxChoice.docker, on: false)), [
      ['docker.enabled', false],
    ]);
  });

  test('tart runs Linux with a Linux image', () {
    final edits = _plan().switchEdits(LinuxChoice.tart, on: true);
    expect(_shown(edits), [
      ['base_image', SetupPlan.linuxVmImage],
    ]);
    expect(_shown(_plan().switchEdits(LinuxChoice.tart, on: false)), [
      ['base_image', null],
    ]);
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
    final whole = _plan(tart: ToolState.installed, docker: ToolState.installed, config: docker);
    expect([whole.isSplit, whole.remainderPool], [false, RuntimeId.tart]);
    expect(whole.shares, {RuntimeId.tart: 100, RuntimeId.docker: 0});
    expect(_shown([whole.shareEdit(RuntimeId.docker, 30)]), [
      [
        'runtimes.budget',
        {'tart': 0.7, 'docker': 0.3},
      ],
    ]);
    expect(_shown([whole.shareEdit(RuntimeId.docker, 100)]).single.last, {'docker': 1.0}, reason: 'no zero');

    final split = _plan(
      tart: ToolState.installed,
      docker: ToolState.installed,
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
    expect(_plan(docker: ToolState.installed, config: docker).remainderPool, RuntimeId.docker);
  });
}
