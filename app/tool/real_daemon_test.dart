// Every change of config.yaml that the app can make, against a real daemon and a real file.
//
//   KINHIN_RS=<path of the Rust kinhin> flutter test tool/real_daemon_test.dart      from app/, on Linux or macOS
//
// Not part of `flutter test`, because it needs the daemon. See "Test against a real daemon" in
// docs/plans/rust-flutter/flutter-architecture.md.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/cli_doctor.dart';
import 'package:kinhin_app/client/cli_reset.dart';
import 'package:kinhin_app/client/cli_runner.dart';
import 'package:kinhin_app/client/local_jobs_client.dart';
import 'package:kinhin_app/client/rpc_kinhin_client.dart';
import 'package:kinhin_app/client/update_client.dart';
import 'package:kinhin_app/desktop/process_cli.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/models/accounts.dart';
import 'package:kinhin_app/models/alert_settings.dart';
import 'package:kinhin_app/models/fleet_overview.dart';
import 'package:kinhin_app/models/isolation_overview.dart';
import 'package:kinhin_app/models/runtimes/budget.dart';
import 'package:kinhin_app/models/runtimes/capacity_draft.dart';
import 'package:kinhin_app/models/runtimes/container_pool_draft.dart';
import 'package:kinhin_app/models/runtimes/runtime_edits.dart';
import 'package:kinhin_app/models/runtimes/runtime_settings.dart';
import 'package:kinhin_app/models/setup_plan.dart';
import 'package:kinhin_app/models/task_draft.dart';
import 'package:kinhin_app/models/task_template.dart';
import 'package:kinhin_app/models/telemetry_overview.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/rpc/socket_channel.dart';
import 'package:kinhin_app/schema/background_job.dart';
import 'package:kinhin_app/schema/config_file.dart';
import 'package:kinhin_app/schema/container_action.dart';
import 'package:kinhin_app/schema/doctor_report.dart';
import 'package:kinhin_app/schema/queue_eta.dart';
import 'package:kinhin_app/schema/settings.dart';
import 'package:kinhin_app/schema/tasks.dart';
import 'package:kinhin_app/state/app_log.dart';
import 'package:kinhin_app/state/app_preferences.dart';
import 'package:kinhin_app/state/capacity_controller.dart';
import 'package:kinhin_app/state/config_controller.dart';
import 'package:kinhin_app/state/fleet_controller.dart';
import 'package:kinhin_app/state/fleet_intents.dart';
import 'package:kinhin_app/state/healing_controller.dart';
import 'package:kinhin_app/state/health_controller.dart';
import 'package:kinhin_app/state/host_controller.dart';
import 'package:kinhin_app/state/preferences_store.dart';
import 'package:kinhin_app/state/setup_controller.dart';
import 'package:kinhin_app/state/setup_edits.dart';
import 'package:kinhin_app/state/split_controller.dart';
import 'package:kinhin_app/state/task_form_controller.dart';
import 'package:kinhin_app/state/tasks_controller.dart';
import 'package:kinhin_app/state/telemetry_controller.dart';
import 'package:kinhin_app/ui/pages/accounts/accounts_words.dart';
import 'package:kinhin_app/ui/pages/diagnostics/health_text.dart';
import 'package:kinhin_app/ui/pages/fleet/fleet_text.dart';
import 'package:kinhin_app/ui/pages/isolation/account_level.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

import '../test/support/task_examples.dart';

const _secret = 'https://hooks.example.com/services/T1/hush';

const _start = '''
# ours
version: 1
autostart: false # by hand

accounts:
  # the main one
  - name: gitea
    forge: gitea
    scope: "acme/web" # one repo
    instance: "http://127.0.0.1:9"
    allow_insecure_http: true

docker: # Linux jobs
  image: "kinhin-ci-linux"
  max_slots: 3 # enough
''';

const _alerts =
    '''
alerts:
  enabled: true
  webhooks:
    - name: ops # loud
      url: "$_secret"
      format: slack
''';

/// A daemon in a folder of its own, and the app's state on it.
final class _World {
  _World(this.folder, this._daemon) : channel = SocketChannel('${folder.path}/daemon.sock');

  static Future<_World> start(String? config, {Map<String, String> environment = const {}}) async {
    final folder = Directory.systemTemp.createTempSync('kh');
    if (config != null) File('${folder.path}/config.yaml').writeAsStringSync(config);
    final daemon = await Process.start(
      Platform.environment['KINHIN_RS']!,
      ['daemon'],
      environment: {
        'KINHIN_SUPPORT_DIR': folder.path,
        'KINHIN_TOKEN_STORE': 'env',
        'KINHIN_TOKEN_GITEA': 'x',
        // Away from the containers of a real fleet.
        'KINHIN_INSTANCE_PREFIX': 'try-',
        ...environment,
      },
    );
    daemon.stdout.drain<void>().ignore();
    final said = StringBuffer();
    daemon.stderr.transform(utf8.decoder).listen(said.write);
    final world = _World(folder, daemon);
    addTearDown(world._end);
    for (var tries = 0; !File('${folder.path}/daemon.sock').existsSync() && tries < 100; tries++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    await world.config.look().onError((error, _) => fail('$error: $said'));
    await world.host.look();
    return world;
  }

  final Directory folder;
  final Process _daemon;
  final SocketChannel channel;
  late final client = RpcKinhinClient(channel);
  late final fleet = FleetController(client);
  late final host = HostController(client.host);
  late final config = ConfigController(client.config, [fleet, host]);

  RuntimeSettings get settings => RuntimeSettings(config.value!.config!);

  String get text => File('${folder.path}/config.yaml').readAsStringSync();
  set text(String text) => File('${folder.path}/config.yaml').writeAsStringSync(text);

  /// Makes [edits], and checks that nothing else changed: the file is now what [change] makes of it.
  Future<void> edit(List<ConfigEdit> edits, String Function(String before) change) async {
    final before = text;
    await config.edit(edits);
    expect(text, change(before));
    expect((config.failure, config.value!.problem), (null, null));
  }

  Future<String> refusal(Future<void> Function() change) async {
    final before = text;
    try {
      await change();
    } on DaemonRefused catch (refusal) {
      expect(text, before);
      return refusal.message;
    }
    fail('it was accepted:\n$text');
  }

  Future<void> _end() async {
    config.dispose();
    host.dispose();
    fleet.dispose();
    _daemon.kill();
    await _daemon.exitCode;
    folder.deleteSync(recursive: true);
  }
}

/// A daemon that may have one instance, with a Docker that lists the instances in the set and starts nothing. The daemon
/// takes `docker` only from the folders of the system, so this answers for the service behind it.
Future<(_World, Set<String>)> _withFullDocker() async {
  final folder = Directory.systemTemp.createTempSync('kd');
  addTearDown(() => folder.deleteSync(recursive: true));
  final names = {'try-1798138145-4985294b'};
  final address = InternetAddress('${folder.path}/docker.sock', type: InternetAddressType.unix);
  final service = await HttpServer.bind(address, 0);
  addTearDown(() => service.close(force: true));
  service.listen((request) async {
    await request.drain<void>();
    final path = request.uri.path;
    final answer = path.endsWith('/_ping')
        ? 'OK'
        : path.endsWith('/containers/json')
        ? [
            for (final name in names)
              {
                'Id': name,
                'Names': ['/$name'],
                'Labels': <String, String>{},
                'Ports': <Object>[],
              },
          ]
        : null;
    request.response
      ..statusCode = answer == null ? 500 : 200
      ..headers.set('Api-Version', '1.44')
      ..headers.contentType = answer == 'OK' ? ContentType.text : ContentType.json
      ..write(answer == 'OK' ? answer : jsonEncode(answer ?? {'message': 'this Docker starts nothing'}));
    await request.response.close();
  });
  final it = await _World.start(
    '${quietFleet.replaceFirst('docker: {', 'docker: {max_slots: 1, ')}$taskExamples',
    environment: {'DOCKER_HOST': 'unix://${address.address}'},
  );
  return (it, names);
}

String Function(String) _replace(String old, String now) => (before) {
  expect(before, contains(old));
  return before.replaceFirst(old, now);
};

String Function(String) _append(String lines) =>
    (before) => '$before$lines';

/// The CLI for a daemon in [folder] that does not run. Its home is there too, and it finds no service manager but one
/// that writes down what it is asked.
CliRunner _cli(Directory folder) {
  File script(String path, String text) {
    final file = File('${folder.path}/$path')..createSync(recursive: true);
    file.writeAsStringSync('#!/bin/sh\n$text\n');
    Process.runSync('chmod', ['+x', file.path]);
    return file;
  }

  script('bin/systemctl', 'echo "\$@" >> "${folder.path}/asked"');
  final cli = script(
    'bin/kinhin',
    'exec env HOME="${folder.path}" XDG_CONFIG_HOME="${folder.path}/.config" KINHIN_SUPPORT_DIR="${folder.path}/kinhin" '
        'KINHIN_TOKEN_STORE=env KINHIN_INSTANCE_PREFIX=try- PATH="${folder.path}/bin:/usr/bin:/bin" '
        '"${Platform.environment['KINHIN_RS']}" "\$@"',
  );
  return CliRunner(ProcessCli(cli.path));
}

/// Why this daemon's engine did not take a file, which does not matter for how the file was changed.
final _engineLacks = startsWith(
  'reload failed: the Rust engine only runs jobs in Docker, in Apple containers and Tart VMs on a Mac, in Hyper-V VMs on Windows or, for ',
);

/// Whether this machine has a Docker with [image].
bool _hasImage(String image) {
  try {
    return Process.runSync('docker', ['image', 'inspect', image]).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

/// The address of a forge without any work, or with [jobs] that wait, so that a fleet starts.
Future<String> _idleForge({int port = 0, List<Object> jobs = const []}) async {
  final forge = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  addTearDown(() => forge.close(force: true));
  forge.listen((request) async {
    await request.drain<void>();
    request.response.headers.contentType = ContentType.json;
    request.response.write(
      jsonEncode({
        if (request.uri.path.endsWith('/version')) 'version': '1.24.0',
        'token': 't',
        'runners': <Object>[],
        'jobs': request.uri.queryParameters['status'] == 'queued' ? jobs : const <Object>[],
        'workflow_runs': <Object>[],
        'total_count': jobs.length,
      }),
    );
    await request.response.close();
  });
  return 'http://127.0.0.1:${forge.port}';
}

void main() {
  test('settings of every page', () async {
    final it = await _World.start(_start);
    await it.edit(const [
      SetValues({'autostart': true}),
    ], _replace('autostart: false # by hand', 'autostart: true # by hand'));
    await it.edit(const [
      SetValues({'telemetry.enabled': true}),
    ], _append('telemetry:\n  enabled: true\n'));
    await it.config.edit(const [
      SetValues({'telemetry.prometheus_listen': '127.0.0.1:19464'}),
    ]);
    expect('${it.config.value!.config!.telemetry!.prometheusListen!.value}', '127.0.0.1:19464');
    expect(
      await it.refusal(
        () => it.config.edit(const [
          SetValues({'telemetry.prometheus_listen': 'nowhere'}),
        ]),
      ),
      contains('telemetry.prometheus_listen must be a port or host:port'),
    );
    await it.config.edit(const [
      SetValues({'telemetry.prometheus_listen': null, 'telemetry.enabled': false}),
    ]);
    await it.edit(const [
      UpdateEntry(ConfigList.accounts, 'gitea', {'isolation': 'shared'}),
    ], _replace('    allow_insecure_http: true\n', '    allow_insecure_http: true\n    isolation: shared\n'));
    await it.edit(const [
      UpdateEntry(ConfigList.accounts, 'gitea', {'isolation': null}),
    ], _replace('    isolation: shared\n', ''));
    final before = it.text;
    await it.config.edit(const [
      SetValues({
        'runners_per_vm': 2,
        'labels': ['self-hosted', 'big one'],
        'docker.platform': 'linux/amd64',
        'docker.base_image': 'debian:12',
      }),
    ]);
    final settings = it.settings;
    expect(settings.labels, ['self-hosted', 'big one']);
    expect(
      (settings.runnersPerVm, settings.docker!.architecture, settings.docker!.baseImage),
      (2, 'amd64', 'debian:12'),
    );
    await it.config.edit(const [
      SetValues({'runners_per_vm': null, 'labels': null, 'docker.platform': null, 'docker.base_image': null}),
    ]);
    expect(it.text, before, reason: 'what was added is gone, and nothing else');
  });

  test('isolation: every setting, and what strict refuses', () async {
    final start = _start.replaceFirst('http://127.0.0.1:9', await _idleForge());
    final it = await _World.start(start);
    IsolationOverview overview() => IsolationOverview(it.config.value!.config!, hasTart: false);
    for (final mode in IsolationMode.values) {
      await it.edit([
        SetValues({'isolation': mode.name}),
      ], _append('isolation: ${mode.name}\n'));
      expect(overview().fleetMode, mode);
      await it.edit(const [
        SetValues({'isolation': null}),
      ], _replace('isolation: ${mode.name}\n', ''));
      await it.config.edit([
        UpdateEntry(ConfigList.accounts, 'gitea', {'isolation': mode.name}),
      ]);
      expect(overview().accounts.single.mode, mode);
      expect(overview().refusedServers, mode == IsolationMode.strict ? {'gitea': '127.0.0.1'} : isEmpty);
      await it.config.edit(const [
        UpdateEntry(ConfigList.accounts, 'gitea', {'isolation': null}),
      ]);
      expect(it.text, start);
    }
    final typo = await it.refusal(
      () => it.config.edit(const [
        SetValues({'isolation': 'open'}),
      ]),
    );
    expect(typo, contains('isolation'));

    // The host only with the consent in the file.
    expect(
      await it.refusal(
        () => it.config.edit(const [
          AddEntry(ConfigList.routes, 'acme/ios', {'runtime': 'host'}),
        ]),
      ),
      contains('consent'),
    );
    await it.config.edit([addRouteEdit('acme/ios', RuntimeId.host)]);
    ConfigRuntimesRoute route() => it.config.value!.config!.runtimes!.routes!.single;
    Future<void> level(IsolationMode? mode) => it.config.edit([
      UpdateEntry(ConfigList.routes, 'acme/ios', {'isolation': mode?.name}),
    ]);
    expect((route().consent?.value, route().isolation), (true, null));
    expect(overview().hostIsolation.isolation, HostRouteIsolation.unisolatedForNow);
    await level(IsolationMode.none);
    expect(route().isolation, 'none');
    expect(overview().hostIsolation.isolation, HostRouteIsolation.asChosen);
    // It never promises there what it cannot do.
    for (final mode in const [IsolationMode.shared, IsolationMode.strict]) {
      expect(await it.refusal(() => level(mode)), contains('host jobs run unisolated, so isolation can only be none'));
    }
    // A fleet that asks for strict starts no host runner.
    await it.config.edit(const [
      UpdateEntry(ConfigList.routes, 'acme/ios', {'isolation': null}),
      SetValues({'isolation': 'strict'}),
    ]);
    expect(overview().hostIsolation, (isolation: HostRouteIsolation.refused, route: 'acme/ios'));
    await it.config.edit(const [
      RemoveEntry(ConfigList.routes, 'acme/ios'),
      SetValues({'isolation': null}),
    ]);

    // It looks at the config as well as at the machine.
    expect((await it.client.isolation.sandbox()).refusedAccounts, ['gitea'], reason: 'strict is what counts');
    await it.config.edit(const [
      UpdateEntry(ConfigList.accounts, 'gitea', {'isolation': 'shared'}),
    ]);
    expect((await it.client.isolation.sandbox()).refusedAccounts, isEmpty);
    await it.config.edit(const [
      UpdateEntry(ConfigList.accounts, 'gitea', {'isolation': null}),
    ]);

    // Once the fleet runs, the daemon says itself what the file already told.
    await it.fleet.start();
    await it.fleet.look();
    expect(accountsRefusedByFleet(it.fleet.value), {'gitea'});
    expect(fleetError(it.fleet.value), startsWith('isolation: strict refuses accounts.gitea; '));
    expect(isIsolationError(it.fleet.value), isTrue);
    await it.config.edit([levelEdit('gitea', IsolationMode.shared)]);
    expect(it.config.reloadProblem, isNull);
    await it.fleet.look();
    expect(accountsRefusedByFleet(it.fleet.value), isEmpty);
    expect(overview().refusedServers, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('the sandbox of this machine, and what doctor says about it', () async {
    final it = await _World.start('''
${_start}tasks:
  - {name: tidy, run: "true", isolation: shared, runtime: sandboxed}
  - {name: report, run: "true", isolation: none}
''');
    final sandbox = await it.client.isolation.sandbox();
    // This daemon cannot change it, so the app shows no switch.
    expect(sandbox.canAllowOwnUser, isFalse);
    final engine = sandbox.engine!;
    if (Platform.isLinux) {
      expect({for (final check in engine) check.name}, containsAll(['node', 'ripgrep', 'srt', 'bubblewrap', 'socat']));
      expect(sandbox.users, isNull);
    }
    final isReady = engine.every((check) => check.ok);
    // No command helps against a daemon that runs as root.
    final lacksProgram = engine.any((check) => !check.ok && check.name != 'user');
    expect(sandbox.engineInstallCommand, lacksProgram ? isNotNull : anything);
    expect(sandbox.profiles!.map((profile) => profile.name), containsAll(['generic', 'node']));

    final reply = (await it.client.diagnostics.doctor()).reply;
    expect(reply.notChecked, isNot(anyOf(contains('sandbox'), contains('security'), contains('hostRuntime'))));
    expect((reply.sandbox!.ok, reply.sandbox!.required), (isReady, true));
    expect(
      {for (final check in reply.sandbox!.checks) check.name: check.ok},
      {for (final check in engine) check.name: check.ok},
    );
    final install = reply.install!;
    expect(install.source, 'unmanaged');
    expect(install.warnings, isEmpty);
    expect(File(install.path).existsSync(), isTrue);
    final sharing = DoctorReport(reply).sharing!;
    expect(sharing.cacheWritable, isFalse);
    expect(sharing.guests, isEmpty);
    expect(reply.hostRuntime, isNull, reason: 'no route needs it');
    expect(reply.blockedTasks.map((task) => task.name), isReady ? isEmpty : ['tidy']);
    expect(reply.security!.ok, isFalse);
    expect(reply.security!.refusedAccounts, ['gitea']);
    expect(reply.security!.warnings.join(), contains('isolation: strict refuses this: 127.0.0.1'));
    expect(reply.notChecked, isNot(contains('storage')));
    expect(reply.storage?.paths, isNull, reason: 'no folder is somewhere else');
    // What the app shows when the user types that server is the same reason.
    const question = ForgeProbeRequest(
      forge: ForgeId.gitea,
      name: 'gitea',
      instance: 'http://127.0.0.1:9',
      token: 'hush-1',
    );
    final refusal = (await it.client.accounts.probeForge(question)).strictRefusal!;
    expect(reply.security!.warnings, contains(endsWith(refusal)));
    expect(refusal, isNot(contains('hush-1')));
  });

  test('capacity, the split and Shortcuts', () async {
    final it = await _World.start(_start);
    final capacity = CapacityController(it.config, it.host);
    addTearDown(capacity.dispose);
    for (final field in CapacityField.values) {
      // An image and a container section are not in this file, so the changes to them wait for nothing.
      capacity.set(field, field.usual + 1, image: field.name.startsWith('namedImage') ? 'xcode' : null);
    }
    capacity
      ..set(CapacityField.maxRunners, 20)
      ..setSwitch(CapacitySwitch.autoResume, on: true)
      ..setSwitch(CapacitySwitch.ephemeral, on: false);
    expect((capacity.pendingCount, capacity.canApply), (15, true));
    await capacity.apply();
    expect((capacity.failure, capacity.applied, capacity.pendingCount), (null, true, 0));
    expect(it.config.reloadProblem, _engineLacks);
    expect(
      it.text,
      allOf(contains('max_slots: 9 # enough'), contains('# the main one'), contains('auto_resume: true')),
    );

    final split = SplitController(it.config, it.host);
    addTearDown(split.dispose);
    const pools = [RuntimeId.docker, RuntimeId.host];
    await it.config.edit([
      budgetEdit(Budget(const {'host': 0.25}, defaultRuntime: RuntimeId.docker, pools: pools)),
    ]);
    split.type(RuntimeId.host, '40');
    while (it.config.pending != null) {
      await it.config.nextChange();
    }
    expect(split.failure, isNull);
    expect(it.settings.budget, {'docker': 0.6, 'host': 0.4});

    final health = HealthController(it.client.diagnostics);
    addTearDown(health.dispose);
    final setup = SetupController(it.client.accounts, it.host, it.fleet, AppPreferences(MemoryPreferencesStore()));
    addTearDown(setup.dispose);
    final intents = FleetIntents(fleet: it.fleet, setup: setup, config: it.config, health: health);
    expect(await intents.setAutoResume(on: false), isTrue);
    expect(await intents.setAutoResume(on: false), isFalse);
    expect(it.text, contains('auto_resume: false'));
  });

  test('long work: what it refuses, and an image from its start to its end', () async {
    final it = await _World.start(_start);
    final jobs = it.client.jobs;
    expect(await jobs.current(), isNull);
    JobRequest image(String name) => JobRequest(JobKind.buildImage, arguments: {'runtime': 'docker', 'image': name});
    await expectLater(jobs.start(image('other')), throwsA(isA<DaemonRefused>()));
    if (!Platform.isMacOS) {
      const service = JobRequest(JobKind.startContainerService, arguments: {'runtime': 'appleContainer'});
      await expectLater(jobs.start(service), throwsA(isA<DaemonRefused>()));
    }
    await expectLater(jobs.status('99', fromLine: 0), throwsA(isA<DaemonRefused>()));

    // Without Docker it fails by itself, and with Docker it is stopped.
    final id = await jobs.start(image('kinhin-ci-linux'));
    final running = await jobs.current();
    if (running != null) {
      expect((running.id, running.request.kind), (id, JobKind.buildImage));
      expect(running.request.arguments, {'runtime': 'docker', 'image': 'kinhin-ci-linux'});
    }
    await jobs.cancel(id);
    final lines = <String>[];
    var status = await jobs.status(id, fromLine: 0);
    lines.addAll(status.lines);
    for (var tries = 0; status.state == JobState.running && tries < 200; tries++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      status = await jobs.status(id, fromLine: status.nextLine);
      lines.addAll(status.lines);
    }
    expect(status.state, isIn([JobState.cancelled, JobState.failed]));
    expect((await jobs.status(id, fromLine: 0)).lines, lines, reason: 'none came twice, and none was lost');
    expect(await jobs.current(), isNull);
  });

  test('one command in the sandbox, what the sandbox lacks, and an image that cannot be pinned', () async {
    final it = await _World.start(_start);
    final jobs = it.client.jobs;
    Future<(JobStatus, List<String>)> run(JobRequest request) async {
      final id = await jobs.start(request);
      final lines = <String>[];
      var status = await jobs.status(id, fromLine: 0);
      for (var tries = 0; status.state == JobState.running && tries < 200; tries++) {
        lines.addAll(status.lines);
        await Future<void>.delayed(const Duration(milliseconds: 200));
        status = await jobs.status(id, fromLine: status.nextLine);
      }
      return (status, lines..addAll(status.lines));
    }

    JobRequest command(String text) => JobRequest(
      JobKind.runCommand,
      arguments: {
        'arguments': ['/bin/sh', '-c', text],
        'timeoutSeconds': 60,
      },
    );
    final (ended, output) = await run(command('echo one; echo two >&2; ls -A | wc -l'));
    final sandbox = await it.client.isolation.sandbox();
    final engine = sandbox.engine ?? const [];
    if (engine.isNotEmpty && engine.every((check) => check.ok)) {
      expect((ended.state, ended.error), (JobState.succeeded, null));
      expect(output, containsAll(['one', 'two']));
      final (failed, _) = await run(command('exit 3'));
      expect((failed.state, failed.error), (JobState.failed, 'the command ended with exit code 3'));
    } else {
      expect(ended.state, JobState.failed, reason: 'it never runs without the sandbox');
      expect(output, isNot(contains('one')));
      expect(ended.error, isNotEmpty);
      if (Platform.isLinux) {
        final (install, _) = await run(const JobRequest(JobKind.installSandbox));
        expect(install.state, JobState.failed);
        expect(install.command, sandbox.engineInstallCommand);
      }
    }
    // No registry is there.
    await expectLater(it.client.runtimes.pinImage('localhost:1/a/b:latest'), throwsA(isA<DaemonRefused>()));
  });

  test('the toolchains of the repositories, and the test of a workflow', () async {
    final it = await _World.start('''
${_start}projects:
  - {pattern: acme/web, repo_file: true}
''');
    final overview = await it.client.toolchains.overview();
    expect(overview.repos.map((repo) => repo.pattern), ['acme/web', null]);
    expect(overview.repos.first.source, ToolchainsSource.repoFile);
    expect(overview.projectImages, Platform.isMacOS ? anything : isFalse);
    expect(overview.catalog.map((entry) => entry.id), containsAll(['node', 'go', 'flutter']));
    // Nothing answers at the address of the account.
    final [web] = await it.client.toolchains.inspectRepos();
    expect(web.repository, 'acme/web');
    expect(web.problem, isNotNull);

    final project = Directory('${it.folder.path}/web/.github/workflows')..createSync(recursive: true);
    Directory('${it.folder.path}/web/.git').createSync();
    final path = '${project.path}/ci.yml';
    File(path).writeAsStringSync('''
name: CI
on: push
jobs:
  build: {runs-on: ubuntu-latest, steps: [{run: echo one}]}
  ios: {runs-on: macos-latest, steps: [{run: xcodebuild}]}
''');
    final pipelines = it.client.pipelines;
    await expectLater(pipelines.workflow('${it.folder.path}/none.yml'), throwsA(isA<DaemonRefused>()));
    final file = await pipelines.workflow(path);
    expect(file.name, 'CI');
    expect(file.jobs.map((job) => (job.id, job.unsupported == null)), [('build', true), ('ios', false)]);
    final jobs = it.client.jobs;
    final id = await jobs.start(JobRequest(JobKind.testWorkflow, arguments: {'path': path}));
    var status = await jobs.status(id, fromLine: 0);
    for (var tries = 0; status.state == JobState.running && tries < 300; tries++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      status = await jobs.status(id, fromLine: 0);
    }
    expect(status.workflow!.path, path);
    if (status.error?.contains('ocker') ?? false) {
      expect((status.state, status.workflow!.outcome), (JobState.failed, null), reason: 'there is no Docker');
    } else {
      expect(status.workflow!.outcome, WorkflowTestOutcome.partial, reason: '${status.error} ${status.lines}');
      expect(status.state, JobState.succeeded);
      expect(status.lines.join(), contains('one'));
    }
  });

  test('videos: a new one, the music it gets, and a build', () async {
    final it = await _World.start(_start);
    final pipelines = it.client.pipelines;
    await expectLater(pipelines.videos('${it.folder.path}/none'), throwsA(isA<DaemonRefused>()));
    final web = Directory('${it.folder.path}/web')..createSync();
    Directory('${web.path}/.git').createSync();
    expect((await pipelines.videos(web.path)).videos, isEmpty);
    final made = await pipelines.createVideo(web.path, 'launch');
    expect(made.videos, ['launch']);
    expect(made.repository, web.path);
    expect(made.outputPath, startsWith(web.path));
    await expectLater(pipelines.createVideo(web.path, 'launch'), throwsA(isA<DaemonRefused>()));

    // Without the internet it still knows the music of its own image.
    final found = await pipelines.searchMusic('light');
    final track = found.tracks.firstWhere((track) => track.builtIn);
    expect(track.license, isNotEmpty);
    final added = await pipelines.addMusic(web.path, 'launch', track);
    expect(added.lines, isNull, reason: 'it could write that itself');
    expect((await pipelines.videos(web.path)).music.single.track, track.id);
    await expectLater(pipelines.addMusic(web.path, 'none', track), throwsA(isA<DaemonRefused>()));

    final jobs = it.client.jobs;
    const kind = JobKind.makeVideo;
    await expectLater(
      jobs.start(JobRequest(kind, arguments: {'repository': web.path, 'video': 'none', 'fast': true})),
      throwsA(isA<DaemonRefused>()),
    );
    final request = JobRequest(kind, arguments: {'repository': web.path, 'video': 'launch', 'fast': true});
    final String id;
    try {
      id = await jobs.start(request);
    } on DaemonRefused catch (refusal) {
      expect(refusal.message, contains('videos build in a container'));
      return markTestSkipped('no container runtime runs here');
    }
    if (await jobs.current() case final current?) expect((current.id, current.request.kind), (id, kind));
    await jobs.cancel(id);
    var status = await jobs.status(id, fromLine: 0);
    for (var tries = 0; status.state == JobState.running && tries < 300; tries++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      status = await jobs.status(id, fromLine: 0);
    }
    expect(status.state, isNot(JobState.running));
  });

  test('a folder that the config puts somewhere else has a row in the health check', () async {
    final it = await _World.start('${_start}toolchain_cache_path: /mnt/none/cache\n');
    final report = await it.client.diagnostics.doctor();
    final row = AppLocale.en
        .buildSync()
        .healthChecks(report, onMac: Platform.isMacOS)
        .where((row) => row.title.startsWith('Storage'));
    expect(row.single.title, 'Storage · toolchain_cache_path');
    expect(row.single.details.single, contains('/mnt/none/cache'));
    expect(row.single.ok, report.reply.storage!.ok);
  });

  test('a failing check that has no section of its own is in the health check', () async {
    final it = await _World.start('$_start  provision_script: /mnt/none/setup.sh\n');
    final report = await it.client.diagnostics.doctor();
    final problem = report.otherProblems.singleWhere((check) => check.action == 'repair_provision_script');
    expect(problem.detail, contains('/mnt/none/setup.sh'));
    final rows = AppLocale.en.buildSync().healthChecks(report, onMac: Platform.isMacOS);
    expect(rows.where((row) => row.title == problem.title).single.ok, isFalse);
  });

  test('containers of Docker that kinhin did not make, and a volume', () async {
    if (Process.runSync('docker', ['info']).exitCode != 0) return markTestSkipped('Docker does not run here');
    final it = await _World.start(_start);
    final diagnostics = it.client.diagnostics;
    expect((await diagnostics.containers(null)).installed, contains(RuntimeId.docker));
    // Not `kinhin-…`, which a daemon would take for its own.
    const name = 'app-test-container';
    void docker(List<String> arguments) =>
        expect(Process.runSync('docker', arguments).exitCode, 0, reason: '$arguments');
    docker(['volume', 'create', name]);
    addTearDown(() => Process.runSync('docker', ['volume', 'rm', '-f', name]));
    docker(['run', '--init', '-d', '--name', name, 'debian:12-slim', 'sleep', '600']);
    addTearDown(() => Process.runSync('docker', ['rm', '-f', name]));
    Future<ContainersListReplyContainer?> found() async =>
        (await diagnostics.containers(RuntimeId.docker)).containers.where((one) => one.name == name).firstOrNull;
    final one = (await found())!;
    expect((one.managed, one.state, one.image), (false, 'running', 'debian:12-slim'));
    expect(one.usage, isNotNull);
    await diagnostics.changeContainer(RuntimeId.docker, one.id, ContainerAction.stop);
    expect((await found())!.state, 'exited');
    await diagnostics.changeContainer(RuntimeId.docker, one.id, ContainerAction.start);
    await diagnostics.changeContainer(RuntimeId.docker, one.id, ContainerAction.restart);
    expect((await found())!.state, 'running');
    await diagnostics.changeContainer(RuntimeId.docker, one.id, ContainerAction.delete);
    expect(await found(), isNull);
    await expectLater(
      diagnostics.changeContainer(RuntimeId.docker, one.id, ContainerAction.start),
      throwsA(isA<DaemonRefused>()),
    );
    expect((await diagnostics.containers(RuntimeId.docker)).volumes, contains(name));
    await diagnostics.deleteVolume(RuntimeId.docker, name);
    expect((await diagnostics.containers(RuntimeId.docker)).volumes, isNot(contains(name)));
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('saved benchmarks, a repair of the tokens, and a test message that does not arrive', () async {
    final it = await _World.start(
      '${_start}alerts:\n  enabled: false\n  webhooks:\n    - {name: ops, url: "http://127.0.0.1:9/hush", format: slack}\n',
    );
    final diagnostics = it.client.diagnostics;
    expect(await diagnostics.benchmarkHistory(), isEmpty);
    await expectLater(diagnostics.benchmarkReport('../config'), throwsA(isA<DaemonRefused>()));
    final repair = await diagnostics.repairCredentials();
    expect(repair.environmentMode, isTrue, reason: 'these daemons have their tokens there');
    for (final name in ['ops', 'none']) {
      final refusal = await it.refusal(() => it.client.settings.testAlert(name));
      expect(refusal, contains(name == 'ops' ? 'cannot be reached' : "no alert webhook named 'none'"));
      expect(refusal, isNot(contains('hush')));
    }
  });

  test('the choices of the wizard', () async {
    final it = await _World.start('accounts: [] # none yet\n');
    if (Platform.isLinux) {
      // Here a file without Docker does not load. The wizard needs its settings all the same.
      expect(it.config.value!.problem, contains('runs jobs in Docker'));
      expect(it.config.value!.config, isNotNull);
    }
    await it.config.edit(const [
      SetValues({'docker.enabled': true}),
    ]);
    expect(it.text, startsWith('accounts: [] # none yet\ndocker:\n  image: "kinhin-ci-linux"\n'));
    it.text = _start;
    await it.config.refresh();
    SetupPlan plan() => SetupPlan(
      host: it.host.value!,
      config: it.config.value!.config!,
      status: const SetupStatusReply(
        homebrew: false,
        tools: [
          SetupToolStatus(
            runtime: RuntimeId.docker,
            state: SetupToolState.installed,
            options: [],
            image: RunnerImage(name: 'kinhin', state: RunnerImageState.missing),
          ),
        ],
      ),
      connected: true,
      buildingImage: false,
    );
    await it.config.edit([plan().switchEdit(LinuxChoice.docker, on: true)]);
    expect((it.settings.docker!.enabled, it.config.reloadProblem), (true, null));
    expect(it.text, contains('# the main one'));
    await it.config.edit([
      plan().switchEdit(LinuxChoice.tart, on: true),
      plan().shareEdit(RuntimeId.docker, 100),
      const SetValues({'autostart': true}),
    ]);
    expect(it.config.value!.config!.baseImage, SetupPlan.linuxVmImage);
    expect(it.settings.budget, {'docker': 1.0});
    await it.config.edit([plan().switchEdit(LinuxChoice.tart, on: false)]);
    expect(it.config.value!.config!.baseImage, isNull);
  });

  test('the first file, and tokens in the store of the daemon', () async {
    final it = await _World.start(null, environment: const {'KINHIN_TOKEN_STORE': '', 'KINHIN_TOKEN_GITEA': ''});
    expect((it.config.value!.isMissing, it.host.value!.setupProblem), (true, SetupProblem.configMissing));
    final accounts = it.client.accounts;
    final everyForge = {for (final forge in ForgeId.known) forge.raw: CredentialState.missing};
    Future<Map<String, CredentialState>> tokens() async => {
      for (final token in await accounts.credentialStatus()) '${token.name ?? token.webhook}': token.state,
    };
    expect(await tokens(), everyForge);
    expect((await accounts.setupStatus()).tools.map((tool) => tool.runtime), [RuntimeId.docker]);
    expect((await it.client.runtimes.runtimesStatus()).tools.keys, [RuntimeId.docker]);

    // A forge that does not answer is an answer, without the token. Asking keeps nothing.
    final answer = await accounts.probeForge(
      const ForgeProbeRequest(forge: ForgeId.gitea, name: 'gitea', instance: 'http://127.0.0.1:9', token: 'hush-1'),
    );
    expect(answer.problem, allOf(startsWith('Gitea did not answer'), isNot(contains('hush-1'))));
    expect(await tokens(), everyForge);

    // There is no fleet yet to use the token. It is stored all the same.
    expect(await accounts.setCredential(ForgeId.gitea, 'gitea', 'hush-1'), isNot(contains('hush-1')));
    expect(await tokens(), {...everyForge, 'gitea': CredentialState.present});

    // The first file, with the fleet held back until the user starts it.
    await editInSetup(
      it.config,
      (config) => [
        const SetValues({'docker.enabled': true}),
        ...saveAccountEdits(
          config,
          forge: ForgeId.gitea,
          name: 'gitea',
          scope: 'acme/web',
          server: 'http://127.0.0.1:9',
        ),
      ],
    );
    expect(it.text, allOf(contains('autostart: false'), contains('scope: "acme/web"')));
    expect(it.config.value!.problem, isNull);
    expect((await it.host.look()).setupComplete, isTrue);
    expect((await it.fleet.look()).running, isFalse);

    // The token of a webhook. One of an account in the file is asked about too.
    await it.config.edit(const [
      AddEntry(ConfigList.webhooks, 'ops', {'url': _secret, 'headers_keychain': 'ops'}),
    ]);
    await it.client.settings.storeAlertToken('ops', 'hush-2');
    expect((await tokens())['ops'], CredentialState.present);

    await accounts.deleteCredential(ForgeId.gitea, 'gitea');
    expect((await tokens())['gitea'], CredentialState.missing);
    // One that is not there is no error.
    await accounts.deleteCredential(ForgeId.gitea, 'gitea');
  });

  test('accounts', () async {
    final it = await _World.start(_start);
    List<ConfigEdit> save(ForgeId forge, String name, String scope, String server) =>
        saveAccountEdits(it.config.value!.config!, forge: forge, name: name, scope: scope, server: server);
    const work = '  - name: "work"\n    forge: github\n    scope: "acme"\n';
    await it.edit(save(ForgeId.github, 'work', 'acme', ''), _replace('http: true\n', 'http: true\n$work'));
    await it.edit(
      save(ForgeId.gitea, 'gitea', 'acme/api', 'https://git.example.com'),
      (before) => before
          .replaceFirst('"acme/web" # one', '"acme/api" # one')
          .replaceFirst('http://127.0.0.1:9', 'https://git.example.com')
          .replaceFirst('    allow_insecure_http: true\n', ''),
    );
    await it.edit(removeAccountEdits(it.config.value!.config!, 'work'), _replace(work, ''));
  });

  test('images and routes', () async {
    final it = await _World.start(_start);
    await it.edit([
      addImageEdit('xcode', 'ghcr.io/cirruslabs/macos-tahoe-xcode:latest'),
    ], _append('images:\n  - name: "xcode"\n    base_image: "ghcr.io/cirruslabs/macos-tahoe-xcode:latest"\n'));
    expect(it.config.reloadProblem, _engineLacks);
    await it.config.edit(const [
      UpdateEntry(ConfigList.images, 'xcode', {
        'labels': ['xcode'],
        'warm_pool': 1,
        'min_idle': 1,
        'base_image': null,
      }),
    ]);
    final image = it.settings.images.single;
    expect((image.labels.single, image.warmPool, image.minIdle, image.baseImage), ('xcode', 1, 1, null));
    await it.config.edit(const [RemoveEntry(ConfigList.images, 'xcode')]);
    expect((it.text, it.config.reloadProblem), (_start, null));

    await it.edit(
      [addRouteEdit('acme/web', RuntimeId.docker), addRouteEdit('acme/web@Release Build', RuntimeId.host)],
      _append('''
runtimes:
  routes:
    - pattern: "acme/web"
      runtime: docker
    - pattern: "acme/web@Release Build"
      runtime: host
      consent: true
'''),
    );
    await it.config.edit(const [
      RemoveEntry(ConfigList.routes, 'acme/web@Release Build'),
      RemoveEntry(ConfigList.routes, 'acme/web'),
    ]);
    expect(it.settings.routes, isEmpty);
  });

  test('the switches of the runtimes, and Apple container with its pools', () async {
    final it = await _World.start(_start);
    await it.config.edit(switchEdits(RuntimeId.tart, it.settings, on: false));
    expect(it.settings.tartEnabled, isFalse);
    expect(
      await it.refusal(() => it.config.edit(switchEdits(RuntimeId.docker, it.settings, on: false))),
      contains('every pool is disabled'),
    );
    if (Platform.isMacOS) return;
    expect(
      await it.refusal(() => it.config.edit(switchEdits(RuntimeId.appleContainer, it.settings, on: true))),
      contains('is Mac only'),
    );
    // The daemon refuses such a file here, but not a list of edits that ends without the section. So this shows that it
    // takes each of them, and not what it writes.
    final before = it.text;
    final draft = ContainerPoolDraft()
      ..name = 'big'
      ..labels = 'big'
      ..cpus = '4'
      ..memory = '8'
      ..max = '2'
      ..minIdle = '0'
      ..docker = true
      ..image = 'own'
      ..baseImage = 'debian:12'
      ..flags = '--ulimit\nnofile=1024'
      ..isDefault = true;
    final pool = RuntimeSettings(
      Config.fromJson(const {
        'container': {
          'pools': {
            'big': {
              'cpus': 4,
              'docker': true,
              'labels': ['big'],
            },
          },
        },
      }),
    ).container!.pools.single;
    await it.config.edit([
      ...switchEdits(RuntimeId.appleContainer, it.settings, on: true),
      const SetValues({
        'container.base_image': 'debian:12',
        'container.min_idle': 1,
        'container.labels': ['linux'],
      }),
      ...draft.editsFor(),
      ...(ContainerPoolDraft()..name = 'small').editsFor(),
      defaultPoolEdit('small', on: true),
      defaultPoolEdit('small', on: false),
      const UpdateEntry(ConfigList.containerPools, 'small', {'enabled': null}),
      ...(ContainerPoolDraft.of(pool)
            ..name = 'huge'
            ..labels = ''
            ..cpus = ''
            ..docker = null)
          .editsFor(original: pool),
      const RemoveEntry(ConfigList.containerPools, 'small'),
      const RemoveEntry(ConfigList.containerPools, 'huge'),
      const SetValues({'container': null}),
    ]);
    expect(it.text, before);
  });

  test('alerts, whose addresses the app never sees or sends', () async {
    final it = await _World.start(_start);
    AlertSettings alerts() => AlertSettings(it.config.value!.config!);
    final (edits, :account) = alerts().save(
      WebhookDraft()
        ..name = 'ops'
        ..url = _secret
        ..token = 't'
        ..minSeverity = ConfigAlertsMinSeverity.critical
        ..allEvents = false,
    );
    expect(account, 'ops');
    await it.config.edit([...edits, AlertSettings.enable(on: true)]);
    expect(it.text, contains('url: "$_secret"'));
    final hook = alerts().webhooks.single;
    expect((hook.endpoint, hook.account, hook.minSeverity.raw), ('https://hooks.example.com', 'ops', 'critical'));
    expect('${jsonEncode(it.config.value!.config)}${it.config.value!.text}', isNot(contains('hush')));

    final draft = WebhookDraft(hook)
      ..name = 'loud'
      ..format = ConfigAlertsWebhookFormat.slack
      ..minSeverity = null
      ..allEvents = true;
    await it.config.edit(alerts().save(draft).$1);
    final changed = alerts().webhooks.single;
    expect((changed.name, changed.format.raw, changed.events, changed.ownMinSeverity), ('loud', 'slack', null, null));
    expect(it.text, contains('url: "$_secret"'));
    expect(
      await it.refusal(() => it.config.edit(alerts().save(WebhookDraft()..name = 'bad').$1)),
      contains('alerts.webhooks[1].url is required'),
    );
    expect(
      await it.refusal(() => it.config.edit([AlertSettings.remove('loud')])),
      contains('alerts.enabled needs at least one entry'),
    );
    await it.config.edit([AlertSettings.enable(on: false)]);
    await it.config.edit([AlertSettings.remove('loud')]);
    expect((alerts().enabled, alerts().webhooks.length), (false, 0));
  });

  test('the single webhook of an older file', () async {
    final it = await _World.start("${_start}alerts:\n  webhook:\n    url: '$_secret'\n");
    final alerts = AlertSettings(it.config.value!.config!);
    await it.config.edit(alerts.save(WebhookDraft(alerts.webhooks.single)..name = 'first').$1);
    final now = AlertSettings(it.config.value!.config!);
    expect((now.webhooks.single.name, it.config.value!.config!.alerts!.webhook), ('first', null));
    expect(it.text, contains(_secret));
  });

  test('a text goes back with its masks', () async {
    final it = await _World.start('$_start$_alerts');
    final config = it.config;
    final shown = config.value!;
    expect((shown.masked, shown.editable, shown.text.contains('hush')), (true, true, false));
    expect(await config.validate(shown.text), isNull);
    await config.replace(shown.revision, shown.text.replaceFirst('max_slots: 3', 'max_slots: 5'));
    expect(it.text, '$_start$_alerts'.replaceFirst('max_slots: 3', 'max_slots: 5'));
    Future<String> refusal(String old, String now) =>
        it.refusal(() => config.replace(config.value!.revision, config.value!.text.replaceFirst(old, now)));
    expect(await refusal('name: ops', 'name: other'), contains('there is no hidden value to put back here'));
    expect(await refusal('max_slots: 5', 'max_slots: many'), contains('docker.max_slots must be Int'));
    expect(
      await it.refusal(
        () => config.edit(const [
          UpdateEntry(ConfigList.webhooks, 'ops', {'url': 'https://hooks.example.com/[REDACTED]'}),
        ]),
      ),
      contains('stands for a secret that was cut out'),
    );
  });

  test('all or nothing, a change by hand, and a broken file', () async {
    final it = await _World.start('$_start$_alerts');
    final config = it.config;
    expect(
      await it.refusal(
        () => config.edit(const [
          SetValues({'max_runners': 9}),
          RemoveEntry(ConfigList.images, 'none'),
        ]),
      ),
      "no image named 'none' in config.yaml",
    );

    it.text = '${it.text}max_runners: 7\n';
    final mine = config.value!;
    await expectLater(
      config.edit(const [
        SetValues({'max_runners': 9}),
      ]),
      throwsA(isA<ConfigChanged>()),
    );
    await expectLater(config.replace(mine.revision, '${mine.text}max_runners: 9\n'), throwsA(isA<ConfigChanged>()));
    expect(config.value!.config!.maxRunners, 7);
    expect(it.text, endsWith('max_runners: 7\n'));

    it.text = it.text.replaceFirst('max_runners: 7', 'max_runners: many');
    await config.refresh();
    final broken = config.value!;
    expect((broken.problem, broken.editable, broken.config), ('config: max_runners must be Int', true, null));
    await config.replace(broken.revision, broken.text.replaceFirst('many', '4'));
    expect(it.text, '$_start${_alerts}max_runners: 4\n');

    // Without YAML nobody can say where a secret belongs. The whole text can still be typed.
    it.text = '$_start$_alerts  : [\n';
    await config.refresh();
    final noYaml = config.value!;
    expect(noYaml.problem, contains('not valid YAML'));
    expect(noYaml.editable, isTrue);
    expect(
      await it.refusal(() => config.replace(noYaml.revision, noYaml.text.replaceFirst('  : [\n', ''))),
      contains('cannot be put back into this file'),
    );
    await config.replace(noYaml.revision, _start);
    expect((it.text, config.notInUse), (_start, null));
  });

  test('a file that the fleet does not take is saved, and the next good one ends that', () async {
    final it = await _World.start(_start);
    await it.fleet.refresh();
    await it.config.edit(const [
      SetValues({'warm_pool': 1}),
    ]);
    expect(it.text, endsWith('warm_pool: 1\n'));
    expect(it.config.reloadProblem, _engineLacks);
    await it.config.edit(const [
      SetValues({'warm_pool': 0, 'poll_interval': 45}),
    ]);
    expect(it.config.reloadProblem, isNull);
    await it.fleet.refresh();
    expect(it.fleet.value!.pollInterval, 45);
  });

  test('why there is no fleet', () async {
    for (final (config, environment, reason, complete) in [
      (null, const <String, String>{}, SetupProblem.configMissing, false),
      ('accounts: []\ndocker: {image: ci}\n', const <String, String>{}, SetupProblem.noAccounts, false),
      (_start.replaceFirst('3 #', 'many #'), const <String, String>{}, SetupProblem.configInvalid, true),
      ('${_start}warm_pool: 1\n', const <String, String>{}, SetupProblem.unsupported, true),
      (_start, const {'KINHIN_TOKEN_GITEA': ''}, SetupProblem.noToken, true),
    ]) {
      final it = await _World.start(config, environment: environment);
      final host = it.host.value!;
      expect((host.setupProblem, host.setupComplete), (reason, complete));
      expect((await it.client.diagnostics.doctor()).reply.setupProblem, reason);
      await it.fleet.refresh();
      final status = it.fleet.value!;
      expect((hasNoFleet(status), configAlert(status)), (true, null), reason: '$reason');
      expect(fleetError(status), isNotEmpty, reason: '$reason');
    }
    final fine = await _World.start(_start);
    expect((fine.host.value!.setupProblem, fine.host.value!.setupComplete), (null, true));
  });

  test('a running fleet says once that it does not use its file, until it does', () async {
    final it = await _World.start(_start);
    final t = AppLocale.en.buildSync();

    /// What it says about the file, which is all that it says.
    Future<String?> look() async {
      await it.fleet.refresh();
      await it.config.refresh();
      final status = it.fleet.value!;
      expect(hasNoFleet(status), isFalse);
      expect(fleetError(status), isNull);
      return t.configWarning(status, reason: it.config.notInUse);
    }

    expect(await look(), isNull);
    it.text = '${_start}max_runners: many\n';
    expect(await look(), contains('max_runners must be Int'));
    it.text = '${_start}warm_pool: 1\n';
    expect(await look(), allOf(startsWith('config.yaml is not in use: '), contains('warm_pool')));
    final validation = await it.client.config.validate(it.text);
    expect(validation.valid, isTrue);
    expect(validation.unsupported, ['warm_pool']);
    it.text = _start;
    expect(await look(), isNull);
    await it.config.edit(const [
      SetValues({'warm_pool': 1}),
    ]);
    expect(await look(), contains('warm_pool'));
    await it.config.edit(const [
      SetValues({'warm_pool': null}),
    ]);
    expect(await look(), isNull);
  });

  group('what the daemon says about itself', () {
    test(
      'a start that the forge blocks is tried again by itself, until the forge is back or the user stops it',
      () async {
        // A port that nobody has, and that a forge can have later.
        final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final port = socket.port;
        await socket.close();
        final it = await _World.start(
          'isolation: shared\n$_start'
              .replaceFirst('127.0.0.1:9', '127.0.0.1:$port')
              .replaceFirst('autostart: false', 'autostart: true'),
        );
        Future<FleetStatus> until(String what, bool Function(FleetStatus status) holds) async {
          for (var tries = 0; tries < 60; tries++) {
            await it.fleet.refresh();
            if (it.fleet.value case final status? when holds(status)) return status;
            await Future<void>.delayed(const Duration(seconds: 1));
          }
          fail('$what: ${it.fleet.value?.toJson()}');
        }

        final blocked = await until('it is blocked', (status) => startRetry(status) != null);
        expect(blocked.running, isFalse);
        expect(startRetry(blocked)!.isAfter(DateTime.now().subtract(const Duration(seconds: 5))), isTrue);
        expect(fleetError(blocked), contains('Gitea did not answer'));
        final refused = await it.refusal(it.client.start);
        expect(
          refused,
          allOf(startsWith('the fleet did not start: '), contains('Gitea did not answer'), isNot(contains('`'))),
        );

        await it.client.stop();
        await it.fleet.refresh();
        expect(startRetry(it.fleet.value), isNull, reason: 'the user stopped it');
        await it.refusal(it.client.start);
        await until('it tries again', (status) => startRetry(status) != null);
        await _idleForge(port: port);
        final running = await until('the forge is back', (status) => status.running);
        expect((startRetry(running), fleetError(running)), (null, null));
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );

    test('a config.yaml that was changed by hand waits for the user, and the changes of the app do not', () async {
      final it = await _World.start('$_start$taskExamples');
      Future<bool> isNew() async {
        await it.fleet.refresh();
        return it.fleet.hasNewConfig;
      }

      expect(await isNew(), isFalse);
      it.text = it.text.replaceFirst('max_slots: 3', 'max_slots: 2');
      expect(await isNew(), isTrue);
      await Future<void>.delayed(const Duration(seconds: 3));
      expect(await isNew(), isTrue, reason: 'it does not take it by itself');
      await it.config.reload();
      expect(await isNew(), isFalse);

      it.text = '${it.text}warm_pool: 1\n';
      await expectLater(it.config.reload(), throwsA(isA<DaemonRefused>()));
      it.text = it.text.replaceFirst('warm_pool: 1\n', '');

      await it.config.refresh();
      await it.config.edit(const [
        SetValues({'poll_interval': 45}),
      ]);
      expect(await isNew(), isFalse);
      final tasks = TasksController(it.client.tasks);
      addTearDown(tasks.dispose);
      await tasks.refresh();
      await tasks.setEnabled('works', enabled: false);
      expect(await isNew(), isFalse);
    });

    test('a probe tells an address without a forge from a token that the forge refuses', () async {
      final it = await _World.start(_start);
      final forge = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => forge.close(force: true));
      forge.listen((request) async {
        await request.drain<void>();
        request.response
          ..statusCode = 401
          ..headers.contentType = ContentType.json
          ..write('{"message":"invalid username, password or token"}');
        await request.response.close();
      });
      Future<ForgeProbeReply> probe(String server) => it.client.accounts.probeForge(
        ForgeProbeRequest(forge: ForgeId.gitea, name: 'gitea', instance: server, scope: 'acme/web', token: 'hunter2'),
      );

      final t = AppLocale.en.buildSync();
      final away = await probe('http://127.0.0.1:9');
      expect([away.code, t.probeText(away.code, 'Gitea')], [ForgeProbeCode.unreachable, contains("can't be reached")]);
      final refused = await probe('http://127.0.0.1:${forge.port}');
      expect(
        [refused.code, t.probeText(refused.code, 'Gitea')],
        [ForgeProbeCode.tokenRefused, contains('refuses this token')],
      );
      for (final answer in [away, refused]) {
        expect('${answer.toJson()}', isNot(contains('hunter2')));
      }
    });

    test('a task in a container waits while the machine is full', () async {
      if (!File('/usr/bin/docker').existsSync() && !File('/usr/local/bin/docker').existsSync()) {
        return markTestSkipped('no docker program');
      }
      final (it, instances) = await _withFullDocker();
      final tasks = TasksController(it.client.tasks);
      addTearDown(tasks.dispose);
      await tasks.run('boxed');
      Future<TaskListReplyTask> look() async {
        await tasks.look();
        return tasks.value!.tasks.firstWhere((task) => task.task.name == 'boxed');
      }

      for (var tries = 0; (await look()).waitingRuns == 0 && tries < 50; tries++) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      final waiting = await look();
      expect((waiting.running, waiting.waitingRuns, waiting.workingRuns), (1, 1, 0));
      final run = (await it.client.tasks.detail('boxed')).runs.first;
      expect([run.isRunning, run.isWaiting, run.waitingFor], [true, true, isNotEmpty]);
      expect((await it.client.tasks.log(run.id)).lines, isEmpty);

      instances.clear();
      for (var tries = 0; (await look()).running > 0 && tries < 100; tries++) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      final ended = (await it.client.tasks.detail('boxed')).runs.first;
      expect(
        (ended.isWaiting, ended.status),
        (false, TaskRunRecordStatus.failed),
        reason: 'this Docker starts nothing',
      );
    });

    test('two queued jobs of the same name are two, and Run next is for one of them', () async {
      final forge = await _idleForge(
        jobs: [
          for (final id in [41, 42])
            {
              'id': id,
              'run_id': id,
              'name': 'lint',
              'status': 'queued',
              'labels': ['self-hosted'],
              'url': 'http://127.0.0.1/api/v1/repos/acme/web/actions/jobs/$id',
              'created_at': '2026-12-25T00:00:0${id - 40}Z',
            },
        ],
      );
      final it = await _World.start(
        _start
            .replaceFirst('http://127.0.0.1:9', forge)
            .replaceFirst('autostart: false', 'autostart: true')
            .replaceFirst('# ours', '# ours\npoll_interval: 5'),
      );
      List<QueuedJob> queue() => FleetOverview(it.fleet.value!, now: DateTime.now()).queue;
      for (var tries = 0; tries < 40; tries++) {
        await it.fleet.refresh();
        if (queue().length == 2) break;
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      expect(queue().map((job) => job.name), ['lint', 'lint'], reason: '${it.fleet.value!.toJson()}');
      expect({for (final job in queue()) job.id}, hasLength(2));
      final second = queue().last;
      await it.client.pinQueuedJob(second.id!);
      await it.fleet.refresh();
      expect(queue().map((job) => (job.id == second.id, job.pinned)), [(true, true), (false, false)]);
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('no text has the marks of a command', () async {
      final it = await _World.start('${_start}warm_pool: 1\n');
      await it.fleet.refresh();
      final said = [
        it.fleet.value!.lastError!,
        await it.refusal(it.client.start),
        for (final check in (await it.client.diagnostics.doctor()).reply.checks) check.detail,
      ];
      expect(said, everyElement(isNot(contains('`'))));
    });
  });

  test('a CLI without a key to check a release with says so, and installs nothing', () async {
    final folder = Directory.systemTemp.createTempSync('kh');
    addTearDown(() => folder.deleteSync(recursive: true));
    final updates = CliUpdateClient(_cli(folder));
    final noKey = throwsA(isA<DaemonRefused>().having((no) => no.message, 'message', contains('has no update key')));
    await expectLater(updates.check(), noKey);
    await expectLater(updates.install(onProgress: (_) => fail('it did something')), noKey);
  });

  test('the estimates, and the load of the machine', () async {
    final off = await _World.start(_start);
    expect((await off.client.pipelines.eta()).state, EtaState.off);
    final it = await _World.start('${_start}eta: {enabled: true, min_samples: 2}\n');
    final eta = await it.client.pipelines.eta();
    expect((eta.state, eta.minSamples, eta.queued.length, eta.running.length), (EtaState.empty, 2, 0, 0));
    expect((await it.client.status(includeUsage: true)).host!.memoryTotalGb, greaterThan(0));
    // The app has no button for these two yet.
    for (final method in [RpcMethod.etaClear, RpcMethod.etaRebuild]) {
      await it.channel.call(method, payload: const <String, Object?>{});
    }
    expect((await it.client.pipelines.eta()).state, EtaState.empty);
  });

  test('without a daemon the CLI checks the machine, and resets it', () async {
    final folder = Directory.systemTemp.createTempSync('kc');
    addTearDown(() => folder.deleteSync(recursive: true));
    final cli = _cli(folder);
    final missing = await runDoctor(cli);
    expect((missing.reply.ready, missing.reply.setupProblem), (false, SetupProblem.configMissing));

    final support = Directory('${folder.path}/kinhin')..createSync();
    final config = File('${support.path}/config.yaml')..writeAsStringSync(_start);
    expect((await runDoctor(cli)).reply.setupProblem, SetupProblem.noToken);
    for (final scope in [ResetScope.config, ResetScope.daemon, ResetScope.all]) {
      final plan = await planReset(cli, scope);
      expect(plan.removes, isNotEmpty, reason: scope.name);
      expect(plan.problems, isEmpty, reason: scope.name);
      expect(plan.removes.join(), isNot(contains('Proceed')));
    }
    await expectLater(planReset(cli, ResetScope.sandbox), throwsA(isA<DaemonRefused>()));
    expect(config.readAsStringSync(), _start, reason: 'a plan changes nothing');
    // On a Mac the service has one name for all of kinhin, so nothing is removed there.
    if (!Platform.isLinux) return;
    final jobs = LocalJobsClient(RpcKinhinClient(SocketChannel('${support.path}/daemon.sock')).jobs, cli);
    for (final scope in [ResetScope.config, ResetScope.daemon, ResetScope.all]) {
      config
        ..createSync(recursive: true)
        ..writeAsStringSync(_start);
      final id = await jobs.start(JobRequest(JobKind.reset, arguments: {'scope': scope.name}));
      JobStatus status;
      do {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        status = await jobs.status(id, fromLine: 0);
      } while (status.state == JobState.running);
      expect((status.state, status.error), (JobState.succeeded, null), reason: scope.name);
      expect(config.existsSync(), scope == ResetScope.daemon, reason: scope.name);
    }
  });

  test('healing answers', () async {
    final it = await _World.start(_start);
    final healing = HealingController(it.client.diagnostics);
    addTearDown(healing.dispose);
    await healing.look();
    expect((healing.value!.enabled, healing.value!.events.length), (true, 0));
    await expectLater(healing.dismiss('none'), throwsA(isA<DaemonRefused>()));
    await expectLater(healing.approve('none'), throwsA(isA<DaemonRefused>()));
  });

  test('a fix that waits is dismissed or approved', () async {
    final server = await _idleForge();
    final config = _start.replaceFirst('http://127.0.0.1:9', server);
    final it = await _World.start(
      // The agent for jobs on the machine itself is missing, and nothing is repaired without asking.
      '''
${config}healing:
  auto: none
runtimes:
  routes:
    - {pattern: "acme/*", runtime: host, consent: true}
''',
      // So that the approved download fails at once.
      environment: {
        for (final name in const ['HTTPS_PROXY', 'https_proxy']) name: 'http://127.0.0.1:9',
      },
    );
    await it.client.start();
    final healing = HealingController(it.client.diagnostics);
    addTearDown(healing.dispose);
    HealingEvent? event;
    Future<void> waitFor(HealingEventOutcome outcome) async {
      for (var tries = 0; event?.outcome != outcome && tries < 100; tries++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await healing.refresh();
        event = healing.value?.events.firstOrNull;
      }
      expect((healing.failure, event?.outcome), (null, outcome));
    }

    await waitFor(HealingEventOutcome.pending);
    expect(event!.signal.kind.raw, 'setup_check');
    await healing.approve(event!.id);
    await waitFor(HealingEventOutcome.failed);
    await expectLater(healing.dismiss(event!.id), throwsA(isA<DaemonRefused>()));
  });

  test('tasks: on the machine itself, in Docker, and one that it refuses', () async {
    final docker = _hasImage('debian:12-slim');
    final it = await _World.start(
      '$quietFleet$taskExamples  - {name: due, run: "date", isolation: none, schedule: {every: 1m}}\n',
    );
    final tasks = TasksController(it.client.tasks);
    addTearDown(tasks.dispose);
    Future<TaskListReplyTask> look(String name) async {
      await tasks.look();
      return tasks.value!.tasks.firstWhere((task) => task.task.name == name);
    }

    Future<TaskRunRecord> ended(String name, {int seconds = 30}) async {
      for (var tries = 0; tries < seconds * 5; tries++) {
        if (await look(name) case TaskListReplyTask(running: 0, :final lastRun?)) return lastRun;
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      fail('$name did not end');
    }

    await tasks.refresh();
    expect(tasks.failure, isNull);
    expect((tasks.canSave, tasks.canAnalyze, tasks.canCheck), (true, true, true));
    expect(
      {for (final task in tasks.value!.tasks) task.task.name: task.place},
      {
        for (final name in ['works', 'fails', 'counts', 'due']) name: TaskListReplyTaskPlace.unisolated,
        'boxed': TaskListReplyTaskPlace.docker,
        if (Platform.isLinux) 'walled': TaskListReplyTaskPlace.unavailable else 'walled': anything,
      },
    );

    await tasks.run('works');
    expect((await ended('works')).status, TaskRunRecordStatus.succeeded);
    await tasks.run('fails');
    final failed = await ended('fails');
    expect((failed.status, failed.reason!.code), (TaskRunRecordStatus.failed, 3));
    expect((await it.client.tasks.log(failed.id)).lines, ['oh no']);

    // An open task shows its log while that grows.
    final open = tasks.open('counts');
    addTearDown(open.dispose);
    await tasks.run('counts');
    await open.showNewest();
    Future<int> lines() async {
      await open.look();
      return open.value!.log.lines.length;
    }

    while (await lines() < 2) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    final before = await lines();
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    expect(await lines(), greaterThan(before));
    await expectLater(
      tasks.run('counts'),
      throwsA(isA<DaemonRefused>().having((no) => no.message, 'message', contains('already running'))),
    );
    final id = open.value!.detail.runs.first.id;
    await tasks.cancel(id);
    expect((await ended('counts')).status, TaskRunRecordStatus.cancelled);
    await expectLater(tasks.cancel(id), throwsA(isA<DaemonRefused>()));
    await expectLater(tasks.run('none'), throwsA(isA<DaemonRefused>()));

    // What the daemon cannot keep apart it does not run, whoever asks.
    if (Platform.isLinux) {
      // Refused with the reason that the list shows, and nothing of it is recorded.
      final why = tasks.value!.tasks.firstWhere((task) => task.task.name == 'walled').placeProblem;
      expect(why, contains('no Tart VMs'));
      await expectLater(
        tasks.run('walled'),
        throwsA(isA<DaemonRefused>().having((refused) => refused.message, 'message', contains(why!))),
      );
      expect((await it.client.tasks.detail('walled')).runs, isEmpty);
    }

    if (docker) {
      await tasks.run('boxed');
      final boxed = await ended('boxed', seconds: 90);
      expect(boxed.status, TaskRunRecordStatus.succeeded, reason: '${boxed.reason?.message}');
      expect((await it.client.tasks.log(boxed.id)).lines, contains('/.dockerenv'));
    } else {
      markTestSkipped('no Docker with debian:12-slim, so the task in a container was not run');
    }

    // Switched off it has no next run, and the file stays as it is.
    final text = it.text;
    await tasks.setEnabled('works', enabled: false);
    expect(
      await look('works'),
      isA<TaskListReplyTask>().having((task) => (task.enabled, task.nextRun), 'off', (false, null)),
    );
    await tasks.setEnabled('works', enabled: true);
    expect((await look('works')).nextRun, isNotNull);
    expect(it.text, text);

    // The schedule starts one by itself.
    for (var tries = 0; (await look('due')).lastRun == null && tries < 90; tries++) {
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    final due = await ended('due');
    expect((due.trigger, due.status), (TaskRunRecordTrigger.schedule, TaskRunRecordStatus.succeeded));
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('tasks: a config that does not load says why, and never that there are none', () async {
    for (final (wrong, reason) in const [
      ('{name: a}', 'tasks[0].run is required'),
      ('{name: a, run: b, isolation: none, inspect_tls: true}', 'inspect_tls'),
      ('{name: a, run: b, isolation: open}', 'isolation'),
    ]) {
      final it = await _World.start('${quietFleet}tasks:\n  - $wrong\n');
      await expectLater(
        it.client.tasks.list(),
        throwsA(isA<DaemonRefused>().having((no) => no.message, 'message', contains(reason))),
        reason: wrong,
      );
      expect(it.config.value!.problem, contains(reason));
    }
  });

  test('telemetry that nobody receives', () async {
    final it = await _World.start(
      '${quietFleet}telemetry:\n  enabled: true\n  endpoint: "http://127.0.0.1:9"\n  export_interval_seconds: 1\n'
      '  prometheus_listen: "127.0.0.1:19466"\n',
    );
    TelemetryOverview? overview;
    for (var tries = 0; overview?.problem == null && tries < 50; tries++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      overview = TelemetryOverview(await it.client.settings.telemetry(), configured: true, now: DateTime.now());
    }
    expect(overview!.state, TelemetryState.on);
    expect(overview.destinations['metrics'], 'http://127.0.0.1:9/v1/metrics');
    expect(overview.prometheusUrl, 'http://127.0.0.1:19466/metrics');
    expect((overview.problem!.isRecent, overview.problem!.count > 0), (true, true));
    await it.config.edit(const [
      SetValues({'telemetry.enabled': false}),
    ]);
    await Future<void>.delayed(TelemetryController.settlingTime);
    final off = TelemetryOverview(await it.client.settings.telemetry(), configured: false, now: DateTime.now());
    expect(off.state, TelemetryState.off);
  });

  test('strict has no place for Bitbucket on Linux, with a code of its own, and shared helps', () async {
    final it = await _World.start('''
autostart: false
accounts:
  - {name: work, forge: bitbucket, scope: "acme/web"}
docker: {image: ci}
isolation: strict
''');
    final refusal = (await it.client.isolation.sandbox()).refusalOf('work')!;
    expect(refusal.code, IsolationRefusalCode.outsideRunner);
    expect(refusal.reason, contains('et isolation: shared to use it'));
    final overview = IsolationOverview(it.config.value!.config!, hasTart: false);
    expect(overview.canLoosen('work', refusal.code), isTrue);
    await it.config.edit([levelEdit('work', IsolationMode.shared)]);
    final after = await it.client.isolation.sandbox();
    expect(after.refusedAccounts, isEmpty);
    expect(after.refusalOf('work'), isNull);
  }, skip: Platform.isLinux ? null : 'a Mac has places for it');

  test('GitLab has jobs on the machine itself, but not while it is strict, and Bitbucket has them too', () async {
    String file(String forge, {String isolation = 'strict'}) =>
        '''
autostart: false
accounts:
  - {name: gitea, forge: $forge, scope: "acme/web", isolation: $isolation}
docker: {image: ci}
''';
    for (final (forge, isolation, refusal) in [
      ('gitlab', 'shared', null),
      ('gitlab', 'strict', '(forge: gitlab, with a route to runtime: host, without isolation: shared or none)'),
      ('bitbucket', 'shared', null),
    ]) {
      final it = await _World.start(file(forge, isolation: isolation));
      await it.config.edit([addRouteEdit('acme/web', RuntimeId.host)]);
      final said = refusal == null ? isNull : contains("account 'gitea' $refusal");
      expect(it.config.reloadProblem, said, reason: '$forge, $isolation');
      if (refusal == null) {
        expect((await it.client.diagnostics.doctor()).reply.hostRuntime!.routes, ['acme/web']);
        continue;
      }
      // A daemon that starts with this file has no fleet, and says why where the app shows it.
      final fresh = await _World.start(it.text);
      final daemon = (await fresh.client.diagnostics.doctor()).reply.checks.firstWhere((check) => check.id == 'daemon');
      expect(daemon.ok, isFalse);
      expect(daemon.detail, contains(refusal));
      await fresh.fleet.refresh();
      expect(fleetError(fresh.fleet.value), contains(refusal));
    }
  }, timeout: const Timeout(Duration(minutes: 1)));

  test('the machine itself runs jobs only by a route with consent, which is read back', () async {
    final it = await _World.start(_start);
    final host = it.host.value!;
    expect(host.runtimes, contains(RuntimeId.host));
    expect(it.settings.routes, isEmpty, reason: 'off until a route turns it on');
    expect(routeProblem('acme/ios', runtime: RuntimeId.host, consent: false, existing: const []), RouteProblem.consent);
    await it.config.edit([addRouteEdit('acme/ios', RuntimeId.host)]);
    expect(it.text, contains('    - pattern: "acme/ios"\n      runtime: host\n      consent: true\n'));
    await it.config.refresh();
    expect(it.settings.routes.single.runtime, RuntimeId.host);
    expect(it.config.value!.config!.runtimes!.routes!.single.consent!.value, isTrue);
    expect(it.config.reloadProblem, isNull);
    expect(IsolationOverview(it.config.value!.config!, hasTart: false).hostRoutes, ['acme/ios']);
    // It is never where the other jobs go, not even when the file is asked for it.
    expect(
      await it.refusal(
        () => it.config.edit(const [
          SetValues({'runtimes.default': 'host'}),
        ]),
      ),
      contains("runtimes.default cannot be 'host'"),
    );
  });

  group('tasks from the form', () {
    // Not the one for tests, which forgets what it is given.
    const store = {'KINHIN_TOKEN_STORE': '', 'KINHIN_TOKEN_GITEA': ''};
    const written = r"""
# mine
tasks:
  # the backup
  - name: get # nightly
    run: echo https://me:hunter2secret@example.com/x "$PLAIN" # hush
    isolation: none # why not
    schedule: {cron: "0 2 * * *"} # at night
    env:
      PLACE: 'https://me:hunter3secret@example.com/y' # hush too
      PLAIN: a # not this
  - {name: dock, run: make, runtime: docker, isolation: shared, profile: node, network: [github.com], notify: false} # box
  - name: boxed
    run: make
    isolation: shared # the sandbox
    allow_read: [/opt/assets] # these
    artifacts: [dist]
""";

    late _World it;
    late TasksController tasks;
    late AppLog log;
    Future<void> start(String more, {Map<String, String> environment = store}) async {
      it = await _World.start('$quietFleet$more', environment: environment);
      log = AppLog();
      tasks = TasksController(it.client.tasks, log: log);
      addTearDown(tasks.dispose);
      await tasks.look();
    }

    TaskListReplyTask task(String name) => tasks.value!.tasks.firstWhere((it) => it.task.name == name);
    TaskFormController form({String? of, TaskTemplate? template}) {
      final form = tasks.form(
        host: it.host.value!,
        task: of == null ? null : task(of).task,
        revision: of == null ? null : tasks.value!.revision,
        template: template,
      );
      addTearDown(() => form.isDisposed ? null : form.dispose());
      return form;
    }

    /// What the daemon says about [form], once the user rests.
    Future<TaskPreviewReply> preview(TaskFormController form) async {
      final before = form.preview;
      for (var tries = 0; tries < 50 && (form.preview == null || identical(form.preview, before)); tries++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      return form.preview!;
    }

    Future<void> save(TaskFormController form) async {
      expect(await form.save(), isTrue, reason: '${form.saveFailure} ${form.problems}');
      await tasks.look();
    }

    /// The daemon's reason for not saving [form], after which file and form are as they were.
    Future<String> refusal(TaskFormController form) async {
      final (text, name) = (it.text, form.draft.name);
      expect(await form.save(), isFalse);
      expect((it.text, form.draft.name, form.isFree), (text, name, true));
      return switch (form.saveFailure) {
        DaemonRefused(:final message) => message,
        final other => '$other',
      };
    }

    Future<TaskRunRecord> run(String name) async {
      await tasks.run(name);
      for (var tries = 0; tries < 150; tries++) {
        await tasks.look();
        if (task(name) case TaskListReplyTask(running: 0, :final lastRun?)) return lastRun;
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      fail('$name did not end');
    }

    test('a new one, with a variable and a secret, that then runs', () async {
      await start('');
      final before = it.text;
      final some = form();
      expect((await preview(some)).nextRuns, hasLength(3), reason: 'also before it has a name');
      expect(some.refusal, isNull);
      some.change(
        (draft) => draft
          ..name = 'report'
          ..command = r'echo "$GREETING"; wc -c < "$KINHIN_SECRETS_DIR/TOKEN"'
          ..schedule = SchedulePreset.weekly
          ..mode = TaskMode.none
          ..envRows.single.name = 'GREETING'
          ..envRows.single.value = 'hello: # you'
          ..secretRows.single.name = 'TOKEN'
          ..secretRows.single.value = 'hunter9 secret',
      );
      expect((await preview(some)).storedSecrets, isEmpty);
      expect(await some.save(), isFalse);
      expect(some.problems, {DraftProblem.noConsent}, reason: 'the user has to say so');
      expect(it.text, before);
      some.change((draft) => draft.consent = true);
      await save(some);
      expect(some.draft.secretRows.single.value, isEmpty);

      expect(it.text, startsWith(before));
      expect(it.text, isNot(contains('hunter9')));
      expect(it.text, allOf(contains('isolation: none'), contains('TOKEN: "report-TOKEN"'), contains('0 9 * * 1')));
      final saved = task('report');
      expect((saved.place, saved.task.masked), (TaskListReplyTaskPlace.unisolated, false));
      expect(saved.task.env, {'GREETING': 'hello: # you'});
      expect((await it.client.tasks.detail('report')).storedSecrets, ['report-TOKEN']);
      final ran = await run('report');
      expect(task('report').nextRun, isNotNull);
      expect((await it.client.tasks.log(ran.id)).lines, ['hello: # you', '${'hunter9 secret'.length}']);
      final logs = Directory('${it.folder.path}/logs').listSync().whereType<File>().map((it) => it.readAsStringSync());
      expect(logs.join(), isNot(contains('hunter9')));
      log.warn('tasks', 'hunter9 secret');
      expect(log.entries.single.message, isNot(contains('hunter9')));
    });

    test('one from the gallery, and again under another name', () async {
      await start('');
      for (final name in const ['endpoint-uptime', 'endpoint-uptime-2']) {
        final some = form(template: TaskTemplate.endpointUptime);
        expect(some.draft.name, name);
        final told = await preview(some);
        expect((told.problem, told.placeProblem, told.nextRuns.length), (null, null, 3));
        await save(some);
        final saved = task(name).task;
        expect(
          (saved.runsIn, saved.network.single, saved.schedule!.cron),
          (ConfigTaskRuntime.sandboxed, 'example.com', '*/15 * * * *'),
        );
      }
      // Each of them can be saved here as it is.
      for (final template in TaskTemplate.of(it.host.value!)) {
        expect((await preview(form(template: template))).problem, isNull, reason: template.name);
      }
    });

    test('a change writes only what changed, and never what was hidden', () async {
      await start(written);
      expect(task('get').task.masked, isTrue);
      final before = it.text;
      // Nothing changes, nothing is written.
      for (final name in const ['get', 'dock', 'boxed']) {
        final same = form(of: name)..change((draft) => draft.consent = true);
        expect((await preview(same)).problem, isNull, reason: name);
        await save(same);
        expect(it.text, before, reason: name);
      }

      final some = form(of: 'get');
      expect(some.draft.command, contains('[REDACTED]'));
      expect(await some.save(), isFalse);
      expect(some.problems, {DraftProblem.noConsent}, reason: 'nobody confirmed it in the app');
      some.change(
        (draft) => draft
          ..consent = true
          ..name = 'fetch'
          ..retries = 2
          ..envRows.last.value = 'b',
      );
      await tasks.setEnabled('get', enabled: false);
      await save(some);
      expect(
        it.text,
        before
            .replaceFirst('name: get #', 'name: "fetch" #')
            .replaceFirst('PLAIN: a #', 'PLAIN: "b" #')
            .replaceFirst('PLAIN: "b" # not this\n', 'PLAIN: "b" # not this\n    retries: 2\n'),
      );
      expect(task('fetch').enabled, isFalse, reason: 'it was off under its old name');
      await tasks.setEnabled('fetch', enabled: true);
      final ran = await run('fetch');
      expect(ran.status, TaskRunRecordStatus.succeeded);
      expect((await it.client.tasks.log(ran.id)).lines.single, endsWith('example.com/x b'));

      // A mask in another place stands for nothing.
      for (final change in <void Function(TaskDraft)>[
        (draft) => draft.command += ' -v',
        (draft) => draft.envRows.first.name = 'OTHER',
      ]) {
        final moved = form(of: 'fetch')
          ..change((draft) => draft.consent = true)
          ..change(change);
        expect(await refusal(moved), contains('cannot be a new value'));
      }
      expect(it.text, allOf(contains('hunter2secret'), contains('hunter3secret'), isNot(contains('REDACTED'))));
    });

    test('what the daemon refuses stays in the form, with the reason', () async {
      await start(written);
      Future<String> without(void Function(TaskDraft) change) async {
        final some = form();
        some
          ..change(
            (draft) => draft
              ..name = 'new'
              ..command = 'make'
              ..secretRows.single.name = 'T'
              ..secretRows.single.value = 'hunter9 secret',
          )
          ..change(change);
        final told = await preview(some);
        final reason = await refusal(some);
        expect(told.problem, reason);
        expect(reason, isNot(contains('hunter9')));
        expect(some.draft.secretRows.single.value, 'hunter9 secret', reason: 'to try again');
        return reason;
      }

      expect(await without((draft) => draft.name = 'a b'), contains("task.name must be letters, digits, '.'"));
      expect(await without((draft) => draft.name = 'dock'), "a task named 'dock' already exists");
      expect(
        await without(
          (draft) => draft
            ..schedule = SchedulePreset.cron
            ..cron = '0 2',
        ),
        contains("'0 2' needs 5 fields"),
      );
      expect(await without((draft) => draft.timeZone = 'Mars/Base'), contains('is not an IANA time zone'));
      expect(await without((draft) => draft.envRows.single.name = '1A'), contains('environment variable names'));
      expect(await without((draft) => draft.secretRows.single.item = 'a b'), contains('Keychain account name'));

      // It can be saved for another machine, but does not run on this one.
      if (Platform.isLinux) {
        final elsewhere = await it.client.tasks.preview(
          TaskPreviewRequest(
            task: taskWith(name: 'vm', run: 'make', runtime: ConfigTaskRuntime.tart),
          ),
        );
        expect(elsewhere.problem, isNull);
        expect(elsewhere.placeProblem, startsWith('this Linux host has no Tart VMs'));
      }
    });

    test('a file that someone else changes in the meantime', () async {
      await start(written);
      final some = form(of: 'dock')..change((draft) => draft.retries = 1);
      it.text = it.text.replaceFirst('notify: false', 'notify: false, artifacts: [out], timeout: 5m');
      expect(await refusal(some), 'ConfigChanged');
      await save(some);
      final saved = task('dock').task;
      expect((saved.retries, saved.notify, saved.artifacts.single), (1, false, 'out'));
      expect(it.text, endsWith("retries: 1} # box\n${written.split('# box\n').last}"));

      final gone = form(of: 'boxed')..change((draft) => draft.retries = 1);
      it.text = it.text.replaceFirst('name: boxed', 'name: other');
      expect(await refusal(gone), startsWith("no task named 'boxed'"));
    });

    test('a daemon that goes away loses nothing', () async {
      await start('');
      final some = form()
        ..change(
          (draft) => draft
            ..name = 'new'
            ..command = 'make'
            ..secretRows.single.name = 'T'
            ..secretRows.single.value = 'hunter9 secret',
        );
      await preview(some);
      it._daemon.kill(ProcessSignal.sigkill);
      await it._daemon.exitCode;
      expect(await refusal(some), 'DaemonNotRunning');
      expect(some.draft.secretRows.single.value, 'hunter9 secret');
      some.dispose();
      expect(some.draft.secretRows.single.value, isEmpty);
    });

    /// A form of a harmless task on the machine itself, with the consent that this needs.
    TaskFormController plain(String command) => form()
      ..change(
        (draft) => draft
          ..name = 'try'
          ..command = command
          ..mode = TaskMode.none
          ..consent = true,
      );

    Future<void> until(bool Function() done, {int seconds = 30}) async {
      for (var tries = 0; !done() && tries < seconds * 10; tries++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(done(), isTrue);
    }

    /// Everything that the daemon wrote down.
    String everythingWritten() => it.folder
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.statSync().type == FileSystemEntityType.file)
        .map((file) => utf8.decode(file.readAsBytesSync(), allowMalformed: true))
        .join('\n');

    test('a change of another task is no conflict, and one without a zone gets none', () async {
      await start(written);
      final some = form(of: 'get')
        ..change(
          (draft) => draft
            ..consent = true
            ..retries = 1,
        );
      it.text = it.text.replaceFirst('notify: false', 'notify: true');
      await save(some);
      expect(it.text, allOf(contains('notify: true'), contains('schedule: {cron: "0 2 * * *"} # at night')));
      expect((task('get').task.retries, task('get').task.schedule!.timeZone), (1, null));
    });

    test('a source fills the form in', () async {
      await start('');
      final sources = Directory('${it.folder.path}/src')..createSync();
      void write(String path, String text) => File('${sources.path}/$path')
        ..createSync(recursive: true)
        ..writeAsStringSync(text);
      write('web/package.json', '{"name": "web", "scripts": {"test": "node --test"}}');
      write('nightly.sh', '#!/bin/sh\nset -e\necho hello | gzip -c > /dev/null\n');
      write('py/pyproject.toml', '[project]\nname = "py"\nrequires-python = ">=3.11"\n');
      Directory('${sources.path}/empty').createSync();

      Future<TaskFormController> read(String path) async {
        final some = form();
        await some.analyze('${sources.path}/$path');
        return some;
      }

      for (final (path, command, language) in const [
        ('web', 'npm test', 'JavaScript'),
        ('nightly.sh', 'gzip -c', 'Shell'),
        ('py', 'py', 'Python'),
      ]) {
        final some = await read(path);
        expect(some.analysisFailure, isNull, reason: path);
        expect(some.draft.command, contains(command));
        expect(some.analysis!.languages, contains(language), reason: path);
        expect((some.draft.consent, some.draft.name.isEmpty), (false, false));
      }
      final empty = await read('empty');
      expect(empty.analysis!.warnings.first, startsWith('No build or test command was found'));
      final gone = await read('gone');
      expect('${gone.analysisFailure}', contains('there is no file or folder there'));
      expect((gone.analysis, gone.draft.command), (null, ''));

      // What it proposes can be saved.
      final web = await read('web');
      web.change((draft) => draft.consent = true);
      expect((await preview(web)).problem, isNull);
      await save(web);
      expect(task('web').task.run, web.draft.command);
    });

    test('a check on the machine itself: it works, lacks a tool, fails, or is stopped', () async {
      await start('');
      final before = it.text;
      final unsure = plain('true')..change((draft) => draft.consent = false);
      await unsure.check();
      expect(unsure.checker.report, isNull);
      expect(unsure.problems, {DraftProblem.noConsent});

      Future<TaskCheckResult> check(TaskFormController some) async {
        await some.check();
        expect(some.checker.failure, isNull);
        return some.checker.report!;
      }

      final works = await check(plain('echo fine'));
      expect((works.passed, works.exitCode, works.tools.single.command), (true, 0, 'echo'));
      final lacks = await check(plain('no-such-tool --version'));
      expect((lacks.passed, lacks.exitCode), (false, 127));
      expect(lacks.tools.single.state, TaskCheckResultToolState.missing);
      final fails = await check(plain('echo oh no; exit 3'));
      expect((fails.passed, fails.exitCode, fails.logTail.last), (false, 3, 'oh no'));

      // Two at once, of which one is stopped.
      final long = plain('sleep 60');
      final other = plain('sleep 1; echo two');
      final done = [long.check(), other.check()];
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect((long.checker.isRunning, other.checker.isRunning), (true, true));
      await long.checker.stop();
      await Future.wait(done);
      expect((long.checker.report!.runStatus, other.checker.report!.passed), (TaskRunRecordStatus.cancelled, true));

      // Stopped before the daemon has said its id, and by closing the form.
      final early = plain('sleep 60');
      final ended = early.check();
      await early.checker.stop();
      await ended;
      expect(early.checker.report!.runStatus, TaskRunRecordStatus.cancelled);
      final marker = File('${it.folder.path}/closed');
      final closed = plain('sleep 2; echo late > "${marker.path}"');
      unawaited(closed.check());
      await Future<void>.delayed(const Duration(milliseconds: 500));
      closed.dispose();
      await Future<void>.delayed(const Duration(seconds: 3));
      expect(marker.existsSync(), isFalse, reason: 'the run is stopped with the form');

      expect(it.text, before, reason: 'a check saves nothing');
      await tasks.look();
      expect(tasks.value!.tasks, isEmpty);
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('a check gets the typed secrets, and nobody keeps them', () async {
      await start('');
      final some = plain(r'cat "$KINHIN_SECRETS_DIR/TOKEN"; exit 4')
        ..change((draft) => draft.secretRows.single.name = 'TOKEN');
      await some.check();
      expect(some.checker.report!.runReason!.message, startsWith('secrets not stored: TOKEN (try-TOKEN)'));
      some.change((draft) => draft.secretRows.single.value = 'hunter9 secret');
      await some.check();
      final report = some.checker.report!;
      expect(report.exitCode, 4);
      expect(report.logTail.join('\n'), allOf(contains('[REDACTED]'), isNot(contains('hunter9'))));
      expect((await preview(some..change((draft) => draft.retries = 1))).storedSecrets, isEmpty);
      expect(everythingWritten(), isNot(contains('hunter9')));
      some.dispose();
      expect(some.draft.secretRows.single.value, isEmpty);
    });

    test('a daemon that dies during a check is said, and the next one knows nothing of it', () async {
      await start('');
      final some = plain('sleep 60');
      final ended = some.check();
      await until(() => some.checker.isRunning);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      it._daemon.kill(ProcessSignal.sigkill);
      await it._daemon.exitCode;
      await until(() => some.checker.silence != null);
      expect(some.checker.silence, isA<DaemonNotRunning>());
      expect(some.checker.isRunning, isTrue, reason: 'a daemon that comes back may know more');
      await some.checker.stop();
      await ended;
      expect(some.checker.report, isNull);
      expect(some.checker.failure, isA<DaemonNotRunning>());
      expect(some.isFree, isTrue);
    });

    test('a daemon whose tokens are in its environment stores no secret', () async {
      await start('', environment: const {});
      final some = plain('true')
        ..change(
          (draft) => draft
            ..secretRows.single.name = 'TOKEN'
            ..secretRows.single.value = 'hunter9 secret',
        );
      expect(await refusal(some), allOf(contains('KINHIN_TOKEN_STORE'), isNot(contains('hunter9'))));
      expect(some.draft.secretRows.single.value, 'hunter9 secret');
    });

    test('a config that does not load takes no task', () async {
      await start('');
      final some = plain('true');
      it.text = '${it.text}max_runners: many\n';
      expect(await refusal(some), contains('max_runners'));
    });
  });
}
