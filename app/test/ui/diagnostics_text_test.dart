import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/demo_diagnostics.dart';
import 'package:kinhin_app/client/fake/fake_isolation_client.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/schema/doctor_report.dart';
import 'package:kinhin_app/ui/pages/diagnostics/diagnostics_text.dart';
import 'package:kinhin_app/ui/pages/diagnostics/health_text.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

import '../support/recorded_daemon.dart';

const _docker = DoctorReplyDockerAvailability(installed: true, supported: true);

DoctorReply _reply({
  DoctorReplyDocker? docker,
  DoctorReplyDockerAvailability availability = _docker,
  List<String> notChecked = const [],
  DoctorReplySecurity? security,
  DoctorReplyHostRuntime? hostRuntime,
  DoctorReplySandboxUser? sandboxUser,
  DoctorReplyToolchainCache? toolchainCache,
  List<DoctorReplyCheck> checks = const [],
  DoctorReplyTart? tart,
  DoctorReplyTartBaseImage? baseImage,
  DoctorReplyContainer? container,
  DoctorReplyImagePrune? prune,
  Map<String, int>? images,
  List<DoctorReplyStoragePath>? storage,
  DoctorReplyInstall? install,
}) => DoctorReply(
  auth: const DoctorReplyAuth(accounts: [], allGood: true, forges: []),
  blockedTasks: const [],
  checks: checks,
  docker: docker,
  dockerAvailability: availability,
  host: const DoctorReplyHost(arm64: false, freeDiskGb: 100, logicalCores: 8, memoryGb: 16),
  notChecked: notChecked,
  ready: true,
  security: security,
  hostRuntime: hostRuntime,
  sandboxUser: sandboxUser,
  toolchainCache: toolchainCache,
  tart: tart,
  tartBaseImage: baseImage,
  container: container,
  imagePrune: prune,
  imageTotalGb: images,
  install: install,
  storage: storage == null ? null : DoctorReplyStorage(ok: storage.every((folder) => folder.ok), paths: storage),
);

DoctorReplySecurity _security({
  bool ok = true,
  bool runnerSandbox = false,
  List<String> refused = const [],
  List<String> warnings = const [],
  bool? softnet,
  bool softnetRequired = false,
  bool softnetInstalled = true,
  bool? cacheWritable,
  List<String>? guests,
}) => DoctorReplySecurity(
  insecureHttpAccounts: const [],
  isolation: DoctorReplySecurityIsolation(
    overrides: const {},
    runnerSandbox: runnerSandbox,
    sharedGuestsWithoutRunnerUsers: guests,
    unisolated: const [],
    untrustedDefault: 'strict',
  ),
  ok: ok,
  refusedAccounts: refused,
  sharedCacheWritable: cacheWritable,
  softnetEnabled: softnet,
  softnetRequired: softnet == null ? null : softnetRequired,
  softnetInstalled: softnet == null ? null : softnetInstalled,
  warnings: warnings,
);

CredentialRepairReply _repair({
  bool environmentMode = false,
  int total = 0,
  int restored = 0,
  List<String> blocked = const [],
  List<String> gone = const [],
  bool verified = false,
}) => CredentialRepairReply(
  environmentMode: environmentMode,
  total: total,
  restored: restored,
  blocked: blocked,
  gone: gone,
  verified: verified,
);

/// What the daemon on Linux found, recorded as [name].
DoctorReport _recorded(String name) => DoctorReport(DoctorReply.fromJson(RecordedDaemon(name).payload('doctor')));

const _cache = DoctorReplyToolchainCache(root: '/cache', sharedWithRunners: false, totalBytes: 0);

/// The first row called [title], as `ok|title: details|warning`.
String _row(List<CheckView> rows, String title) {
  final row = rows.firstWhere((row) => row.title == title);
  return [
    switch (row.ok) {
      true => 'ok',
      false => 'bad',
      null => 'unknown',
    },
    row.details.join(' / '),
    ?row.warning,
    if (row.command case final command?) '\$ $command',
  ].join(' | ');
}

void main() {
  final t = AppLocale.en.buildSync();

  List<CheckView> health(DoctorReport report, {bool onMac = true, String? imageNotice}) =>
      t.healthChecks(report, onMac: onMac, imageNotice: imageNotice);

  test('formats ages, sizes, times and loads', () {
    final now = DateTime(2026);
    expect(t.ago(now.subtract(const Duration(minutes: 2)), now), '2m ago');
    expect(t.ago(now.add(const Duration(minutes: 2)), now), '0s ago');
    expect([fileSize(1.24e9), fileSize(245e6), fileSize(1200)], ['1.2 GB', '245 MB', '2 KB']);
    expect([measuredTime(820), measuredTime(6200), measuredTime(96000)], ['820 ms', '6.2 s', '1.6 min']);
    expect(t.load(null), '');
    expect(t.load(const ResourceUsage(cpuPercent: 80, memoryUsedMb: 2048)), 'CPU 80% · RAM 2 GB');
    expect(t.load(const ResourceUsage(memoryUsedMb: 2048, memoryLimitMb: 4096)), 'RAM 2/4 GB');
  });

  test('describes the machine', () {
    final report = DoctorReport(_reply(toolchainCache: _cache));
    expect(_row(health(report), 'Host'), 'ok | 8 cores · 16 GB RAM · 100 GB free · Intel');
    expect(_row(health(report, onMac: false), 'Host'), 'ok | 8 cores · 16 GB RAM · 100 GB free');
    expect(_row(health(demoReport), 'Host'), endsWith('Apple silicon'));
  });

  test('says why the daemon has no fleet, and nothing when it has one', () {
    for (final (name, row) in [
      ('no_config', startsWith('bad | config not found at ')),
      ('unsupported', allOf(startsWith('bad | the Rust engine'), contains('warm_pool'))),
    ]) {
      final report = DoctorReport(DoctorReply.fromJson(RecordedDaemon(name).payload('doctor')));
      expect(_row(health(report), 'Daemon can run the fleet'), row, reason: name);
    }
    final fine = DoctorReport(DoctorReply.fromJson(RecordedDaemon('ready').payload('doctor')));
    expect(health(fine).map((row) => row.title), isNot(contains('Daemon can run the fleet')));
  });

  test('a check that does not apply has no row', () {
    final report = DoctorReport(_reply(toolchainCache: _cache));
    expect([for (final row in health(report)) row.title], ['Host', 'Docker (Linux)', 'Toolchain cache']);
    expect(health(report, imageNotice: ''), hasLength(3));
    expect(_row(health(report, imageNotice: 'building acme/web'), 'Project images'), 'ok | building acme/web');
  });

  test('a broken tool says how to repair it', () {
    final report = DoctorReport(
      _reply(
        checks: const [DoctorReplyCheck(id: 'clt', title: 'clt', ok: false, detail: 'not installed')],
        toolchainCache: const DoctorReplyToolchainCache(root: '/cache', sharedWithRunners: true, totalBytes: 0),
        tart: const DoctorReplyTart(
          ok: false,
          state: 'killedOnLaunch',
          reason: 'unsigned',
          repairCommands: ['reinstall it'],
        ),
        baseImage: const DoctorReplyTartBaseImage(
          ok: false,
          pinned: false,
          state: 'unknown',
          reference: 'base',
          warning: 'gone',
          fix: 'pull it',
        ),
      ),
    );
    final rows = health(report);
    expect(_row(rows, 'Command Line Tools'), 'bad | not installed');
    expect(_row(rows, 'Tart (macOS VMs)'), r'bad | unsigned | $ reinstall it');
    expect(_row(rows, 'Base image (macOS VMs)'), 'bad | base — pull it | gone');
    expect(_row(rows, 'Toolchain cache'), 'bad | 0 KB cached — shared with runners but empty (run image prepare)');
  });

  test('a check is not said twice when the reply has a section for it', () {
    DoctorReplyCheck check(String id, String detail) => DoctorReplyCheck(id: id, title: id, ok: false, detail: detail);
    final checks = [
      check('tart', 'only needed for macOS jobs'),
      check('softnet', 'not found'),
      check('image', 'not local yet'),
      check('base-image', 'fine'),
      check('container-cli', 'it runs'),
      check('container-kernel', 'not installed'),
      check('container-image', 'not local yet'),
      check('room-docker', 'too big'),
      check('storage-tart_home', 'not mounted'),
    ];
    final report = DoctorReport(
      _reply(
        checks: checks,
        security: _security(softnet: true),
        tart: const DoctorReplyTart(ok: false, state: 'missing', repairCommands: []),
        baseImage: const DoctorReplyTartBaseImage(ok: true, pinned: true, state: 'local', reference: 'my-vm'),
        container: const DoctorReplyContainer(ok: true, state: 'ready', image: 'a', imageFound: true),
        notChecked: ['softnet'],
      ),
    );
    final rows = health(report);
    expect(rows.map((row) => row.title), [
      'Host',
      'storage-tart_home',
      'Tart (macOS VMs)',
      'image',
      'Apple container (Linux)',
      'container-kernel',
      'Docker (Linux)', //
      'room-docker', 'Isolation & transport',
    ]);
    expect(_row(rows, 'Tart (macOS VMs)'), 'bad | only needed for macOS jobs');
    final silent = _reply(
      tart: const DoctorReplyTart(ok: false, state: 'missing', repairCommands: []),
    );
    expect(_row(health(DoctorReport(silent)), 'Tart (macOS VMs)'), 'bad | missing');
  });

  test('a failing check that nothing else is about is shown in its own words', () {
    DoctorReplyCheck check(String id, {bool ok = false}) =>
        DoctorReplyCheck(id: id, title: id, ok: ok, detail: 'run `it`', action: 'an_action_of_tomorrow');
    List<String> titles(DoctorReply reply) => [for (final problem in DoctorReport(reply).otherProblems) problem.title];
    const scripts = ['docker-provision-script', 'container-provision-script-own', 'image-provision-script-web'];
    const unknown = ['daemon-task', 'arch', ...scripts, 'something-new'];
    final rows = health(DoctorReport(_reply(checks: [for (final id in unknown) check(id)])));
    for (final id in unknown) {
      expect(rows.where((row) => row.title == id), hasLength(1), reason: id);
      expect(_row(rows, id), 'bad | run it');
    }
    expect(titles(_reply(checks: [for (final id in unknown) check(id, ok: true)])), isEmpty);

    // These have a row of their own, or a page.
    final known = [
      'clt',
      'daemon',
      'docker-cli',
      'docker-image',
      'tart',
      'tart-rollback',
      'softnet',
      'image',
      'image-a',
    ].followedBy(['room-a', 'container-cli', 'account-token-a', 'config']);
    expect(titles(_reply(checks: [for (final id in known) check(id)])), isEmpty);
    // And these have one only with a section, or a reason.
    final some = [
      for (final id in ['config', 'base-image', 'host-agent', 'storage-tart_home']) check(id),
    ];
    expect(titles(_reply(checks: some)), ['config', 'base-image', 'host-agent', 'storage-tart_home']);
    final sections = _reply(
      checks: [...some, check('daemon')],
      baseImage: const DoctorReplyTartBaseImage(ok: true, pinned: true, state: 'local', reference: 'my-vm'),
      hostRuntime: const DoctorReplyHostRuntime(ok: false, routes: ['a'], state: 'missing', warning: ''),
      storage: const [],
    );
    expect(titles(sections), isEmpty);
  });

  test('says whether Apple container is ready, and what makes its image', () {
    String container({required bool ok, bool found = false, String? fix, String state = 'ready'}) => _row(
      health(
        DoctorReport(
          _reply(
            container: DoctorReplyContainer(ok: ok, state: state, image: 'k', imageFound: found, fix: fix),
          ),
        ),
      ),
      'Apple container (Linux)',
    );
    expect(container(ok: true, found: true), 'ok | ready — image k');
    expect(container(ok: true, fix: 'kinhin image prepare'), r'bad | image k not built yet | $ kinhin image prepare');
    expect(container(ok: false, state: 'broken', fix: 'it sleeps'), 'bad | it sleeps');
    expect(container(ok: false, state: 'broken'), 'bad | broken');
  });

  test('says what the images take, and which nobody uses', () {
    List<CheckView> rows(int? reclaim) => health(
      DoctorReport(
        _reply(
          images: {'docker': 7, 'tart': 0},
          prune: DoctorReplyImagePrune(command: 'kinhin image prune', count: 2, reclaimGb: reclaim),
        ),
      ),
    );
    expect(_row(rows(3), 'Image disk usage'), 'ok | docker 7 GB · tart <1 GB');
    expect(_row(rows(3), 'Unused images'), r'ok | 2, up to 3 GB | $ kinhin image prune');
    expect(_row(rows(0), 'Unused images'), startsWith('ok | 2, up to <1 GB'));
    expect(_row(rows(null), 'Unused images'), r'ok | 2 | $ kinhin image prune');
  });

  test('says whether Docker is ready, or could be', () {
    String docker({
      DoctorReplyDocker? runtime,
      DoctorReplyDockerAvailability availability = _docker,
      bool onMac = true,
    }) => _row(
      health(
        DoctorReport(_reply(docker: runtime, availability: availability)),
        onMac: onMac,
      ),
      'Docker (Linux)',
    );
    expect(
      docker(
        runtime: const DoctorReplyDocker(
          ok: true,
          image: 'k',
          imageFound: true,
          platform: 'linux/amd64',
          state: 'ready',
        ),
      ),
      'ok | ready — image k',
    );
    expect(
      docker(
        runtime: const DoctorReplyDocker(
          ok: false,
          image: 'k',
          imageFound: false,
          fix: 'start Docker',
          platform: 'linux/amd64',
          state: 'broken',
        ),
      ),
      'bad | start Docker / image k not built yet (kinhin image prepare --docker)',
    );
    const old = DoctorReplyDockerAvailability(installed: false, supported: false, reason: 'macOS 13');
    expect(docker(availability: old), 'bad | not supported on this Mac — macOS 13');
    expect(docker(availability: old, onMac: false), 'bad | not supported on this machine — macOS 13');
    expect(
      docker(availability: const DoctorReplyDockerAvailability(installed: true, supported: true)),
      'ok | installed — not enabled for Linux jobs (turn it on in Runtimes)',
    );
    expect(docker(availability: demoReply.dockerAvailability), startsWith('ok | not installed — optional'));
  });

  test('tells how the VMs are kept apart, on both panes', () {
    (String, String) softnet({bool enabled = false, bool required = false, bool installed = true}) {
      final report = DoctorReport(
        _reply(
          toolchainCache: _cache,
          security: _security(
            ok: false,
            warnings: ['one', 'two'],
            softnet: enabled,
            softnetRequired: required,
            softnetInstalled: installed,
          ),
        ),
      );
      return (_row(health(report), 'Isolation & transport'), _row(t.isolationChecks(report, onMac: true), 'Softnet'));
    }

    expect(softnet(enabled: true), (
      'bad | Softnet on — runner VMs are isolated from each other and the LAN | one\ntwo',
      'ok | on — runner VMs cannot reach each other or your LAN',
    ));
    expect(softnet(required: true), (
      'bad | Softnet on for strict VMs only — other runner VMs share one network | one\ntwo',
      'bad | on for strict VMs only — other runner VMs share one network',
    ));
    expect(softnet(), (
      'bad | Softnet off — runner VMs share one network | one\ntwo',
      'bad | off — runner VMs can reach each other and your LAN',
    ));
    expect(softnet(required: true, installed: false), (
      'bad | Softnet is required but not installed — kinhin setup repair tart. Runner VMs will not boot. | one\ntwo',
      r'bad | required but not installed — VMs will not start | $ kinhin setup repair tart',
    ));
  });

  test('the isolation pane names who shares a guest and who has no walls', () {
    final rows = t.isolationChecks(demoReport, onMac: true);
    expect(_row(rows, 'Sandbox engine'), 'ok | srt: 0.0.83 · Node.js: 22.14 · ripgrep: 14.1');
    expect(_row(rows, 'Shared guests'), "bad | runners can read each other's credentials: bitbucket");
    expect(_row(rows, 'Unisolated routes and tasks'), 'bad | legacy-script, route acme/legacy');
    expect(_row(rows, 'Shared toolchain cache'), 'ok | no job writes the shared cache directly');
    expect(_row(rows, 'Runner sandbox'), 'ok | off');
    final open = t.isolationChecks(
      onMac: true,
      DoctorReport(_reply(security: _security(runnerSandbox: true, cacheWritable: true, guests: const []))),
    );
    expect(_row(open, 'Sandbox engine'), 'ok | not checked — nothing in the config uses the sandbox');
    expect(_row(open, 'Shared guests'), 'ok | none');
    expect(_row(open, 'Unisolated routes and tasks'), 'ok | none');
    expect(_row(open, 'Shared toolchain cache'), 'bad | writable by jobs with isolation: none');
    expect(_row(open, 'Runner sandbox'), 'ok | on — each runner of a non-strict Linux guest is sandboxed');
  });

  test('what an older daemon does not say about sharing is not shown as fine', () {
    for (final security in [_security(), _security(cacheWritable: false), _security(guests: const [])]) {
      final rows = t.isolationChecks(DoctorReport(_reply(security: security)), onMac: true);
      expect(_row(rows, 'Shared guests'), 'unknown | not checked by this daemon');
      expect(_row(rows, 'Shared toolchain cache'), 'unknown | not checked by this daemon');
      expect(_row(rows, 'Unisolated routes and tasks'), 'ok | none');
    }
  });

  test('says how kinhin is installed, with what is wrong with that as advice', () {
    DoctorReport report(List<String> warnings) => DoctorReport(
      _reply(
        install: DoctorReplyInstall(path: '/usr/bin/kinhin', source: 'deb', version: '1.2.3', warnings: warnings),
      ),
    );
    expect(_row(health(report(const [])), 'Installation'), 'ok | 1.2.3 · deb / /usr/bin/kinhin');
    expect(
      _row(health(report(const ["the daemon's binary is gone", 'more than one kinhin'])), 'Installation'),
      "ok | 1.2.3 · deb / /usr/bin/kinhin | the daemon's binary is gone\nmore than one kinhin",
    );
    expect(health(DoctorReport(_reply())).map((row) => row.title), isNot(contains('Installation')));
  });

  test('what the daemon does not check is not shown as fine', () {
    final report = DoctorReport(
      _reply(notChecked: ['security', 'sandbox', 'toolchainCache', 'container', 'tart', 'teleport']),
    );
    expect([for (final row in health(report)) row.title], ['Host', 'Docker (Linux)', 'Not checked']);
    expect(
      _row(health(report), 'Not checked'),
      'unknown | This daemon does not check: Isolation & transport, Sandbox engine, Toolchain cache, '
      'Apple container (Linux), Tart (macOS VMs), teleport',
    );
    expect(
      _row(health(report, onMac: false), 'Not checked'),
      'unknown | This daemon does not check: Isolation & transport, Sandbox engine, Toolchain cache, teleport',
    );
    // The last row is about a suite that nobody runs by itself.
    final isolation = t.isolationChecks(report, onMac: true).reversed.skip(1).toList();
    expect({for (final row in isolation) (row.ok, row.details.single)}, {(null, 'not checked by this daemon')});
    expect(isolation, hasLength(6));
    expect(t.isolationChecks(report, onMac: false).map((row) => row.title), isNot(contains('Softnet')));
    final every = _reply(
      notChecked: [
        'alerts', 'clt', 'hostRuntime', 'imagePrune', 'imageTotalGB', 'install', 'sandboxUser', 'storage', //
        'tartBaseImage',
      ],
    );
    expect(
      _row(health(DoctorReport(every)), 'Not checked'),
      endsWith(
        ': Alerts, Command Line Tools, Jobs on the machine itself, Unused images, Image disk usage, Installation, '
        'Sandbox users, Storage, Base image (macOS VMs)',
      ),
    );
  });

  test('shows what the Rust daemon found about Apple container, and does not call that unchecked', () {
    const checks = [
      DoctorReplyCheck(id: 'config', title: 'Config', ok: true, detail: 'read'),
      DoctorReplyCheck(id: 'container-cli', title: 'Apple container', ok: true, detail: 'installed and running'),
      DoctorReplyCheck(id: 'container-kernel', title: 'Container Linux kernel', ok: false, detail: 'not installed'),
      DoctorReplyCheck(
        id: 'container-image',
        title: 'Container image prepared',
        ok: false,
        detail: "image 'a' not local",
      ),
    ];
    final rows = health(DoctorReport(_reply(checks: checks, notChecked: ['container', 'tart'])));
    expect(_row(rows, 'Apple container'), 'ok | installed and running');
    expect(_row(rows, 'Container Linux kernel'), 'bad | not installed');
    expect(_row(rows, 'Container image prepared'), "bad | image 'a' not local");
    expect(_row(rows, 'Not checked'), 'unknown | This daemon does not check: Tart (macOS VMs)');
    expect(rows.map((row) => row.title), isNot(contains('Config')));
  });

  test('says how the sandbox users are', () {
    String? users({bool required = true, required IsolationUsers status}) => _row(
      t.isolationChecks(
        DoctorReport(
          _reply(
            sandboxUser: DoctorReplySandboxUser(required: required, status: status),
          ),
        ),
        onMac: true,
      ),
      'Sandbox users',
    );
    const two = [
      IsolationUser(name: '_kinhinsb1', uid: 450, busy: false),
      IsolationUser(name: '_kinhinsb2', uid: 451, busy: true),
    ];
    expect(users(status: sandboxUsers(users: two)), 'ok | 2 installed');
    expect(
      users(
        status: sandboxUsers(users: two, problems: ['one is old']),
      ),
      'ok | 2 installed | one is old',
    );
    expect(
      users(
        status: sandboxUsers(ok: false, problems: ['no sudoers rule'], fix: 'sudo kinhin sandbox setup'),
      ),
      'bad | installed, with problems / no sudoers rule | \$ sudo kinhin sandbox setup',
    );
    final missing = sandboxUsers(installed: false, ok: false, toolProblems: ['no srt'], fix: 'sudo kinhin');
    expect(users(status: missing), 'bad | not installed — a task needs them / no srt | \$ sudo kinhin');
    expect(users(required: false, status: missing), 'unknown | Not installed / no srt | \$ sudo kinhin');

    List<CheckView> skipped({required bool onMac}) =>
        t.isolationChecks(DoctorReport(_reply(notChecked: ['sandboxUser'])), onMac: onMac);
    expect(_row(skipped(onMac: true), 'Sandbox users'), 'unknown | not checked by this daemon');
    expect(skipped(onMac: false).map((row) => row.title), isNot(contains('Sandbox users')));
    final silent = t.isolationChecks(DoctorReport(_reply()), onMac: true);
    expect(silent.map((row) => row.title), isNot(contains('Sandbox users')), reason: 'nothing needs them');
  });

  group('on Linux', () {
    test('says why jobs on the machine itself do not run yet, and what they can read', () {
      final rows = health(_recorded('host_route'), onMac: false);
      expect(
        _row(rows, 'Jobs on the machine itself'),
        allOf(
          startsWith('bad | acme/api | host routes run repo code directly on'),
          endsWith(r' | $ kinhin setup repair host-agent'),
          contains("it can read all files of that user, also kinhin's tokens, and use Docker if that user can"),
        ),
      );
      expect(_row(rows, 'Isolation & transport'), 'ok | Nothing found that weakens it');
      expect(_row(rows, 'Not checked'), isNot(contains('Jobs on the machine itself')));
    });

    test('jobs on the machine itself can also be fine, or refused for a reason', () {
      String host({required bool ok, required String state, String? fix}) => _row(
        health(
          DoctorReport(
            _reply(
              hostRuntime: DoctorReplyHostRuntime(ok: ok, routes: ['a/b', 'a/c'], state: state, warning: 'w', fix: fix),
            ),
          ),
        ),
        'Jobs on the machine itself',
      );
      expect(host(ok: true, state: 'ready'), 'ok | a/b, a/c | w');
      expect(host(ok: false, state: 'broken', fix: 'strict refuses it'), 'bad | a/b, a/c / strict refuses it | w');
    });

    test('names the accounts that get no runner and the tasks that cannot run', () {
      final rows = health(_recorded('strict'), onMac: false);
      expect(
        _row(rows, 'Isolation & transport'),
        startsWith('bad | No runner starts for: gitea | accounts.gitea: isolation: strict refuses this: 192.168.1.5'),
      );
      expect(_row(rows, "Tasks that can't run"), startsWith('bad | tidy: the sandbox is not available'));
      expect(health(_recorded('ready'), onMac: false).map((row) => row.title), isNot(contains("Tasks that can't run")));
      expect(_row(health(_recorded('live'), onMac: false), 'Isolation & transport'), startsWith('ok |  | account '));
    });

    test('the isolation pane never calls the sandbox proven, or a gap in the answer fine', () {
      final rows = t.isolationChecks(_recorded('host_route'), onMac: false, unisolatedTasks: ['report']);
      expect(rows.map((row) => row.title), isNot(contains('Softnet')));
      expect(
        _row(rows, 'Sandbox engine'),
        allOf(startsWith('bad | node: 22.24.0'), contains('srt: not installed'), contains(' | sudo apt-get install')),
      );
      expect(_row(rows, 'Unisolated routes and tasks'), 'bad | route acme/api, report');
      for (final title in ['Shared guests', 'Shared toolchain cache']) {
        expect(_row(rows, title), 'unknown | not checked by this daemon');
      }
      expect(_row(rows, 'Runner sandbox'), 'ok | off');
      expect(
        _row(rows, 'Hostile-job test suite'),
        'bad | held on Linux in a cloud container, not tried on a physical machine yet (docs/isolation.md)',
      );
    });
  });

  test('says where a folder is and what is wrong with it', () {
    String storage(DoctorReplyStoragePath folder) =>
        _row(health(DoctorReport(_reply(storage: [folder]))), 'Storage · k');
    expect(storage(const DoctorReplyStoragePath(key: 'k', path: '/a', ok: true)), 'ok | /a ✓');
    expect(
      storage(const DoctorReplyStoragePath(key: 'k', path: '/a', ok: true, mountPoint: '/V')),
      'ok | /a · on /V ✓',
    );
    expect(storage(const DoctorReplyStoragePath(key: 'k', path: '/a', ok: false)), 'bad | /a — not usable');
    expect(storage(const DoctorReplyStoragePath(key: 'k', path: '/a', ok: false, problem: 'gone')), 'bad | /a — gone');
    expect(
      storage(const DoctorReplyStoragePath(key: 'k', path: '/a', ok: false, problem: 'gone', fix: 'mount it')),
      'bad | /a — gone / Fix: mount it',
    );
  });

  test('describes the Docker Hub cache', () {
    String cache(RegistryCacheCheck check) =>
        _row(health(DoctorReport(_reply(toolchainCache: _cache), registryCache: check)), 'Docker Hub cache');
    expect(
      cache(const RegistryCacheCheck(running: false, folder: '/c')),
      'ok | not running — it starts with the first Docker runner / nothing cached in /c',
    );
    expect(
      cache(const RegistryCacheCheck(running: false, folder: '/c', problem: 'port taken', wantedTtl: '0h')),
      'ok | not running — port taken / nothing cached in /c / TTL off — nothing expires',
    );
    expect(
      cache(
        const RegistryCacheCheck(
          running: true,
          folder: '/c',
          bytes: 2000000,
          ttl: '168h',
          wantedTtl: '24h',
          brokenEntries: 0,
        ),
      ),
      "ok | running ✓ / 2 MB cached in /c / TTL 168h / config.yaml says 24h; it applies at the cache's next start"
      ' / entries intact ✓',
    );
    expect(
      cache(
        const RegistryCacheCheck(
          running: true,
          address: 'a:1',
          folder: '/c',
          brokenEntries: 2,
          brokenExamples: ['x', 'y'],
        ),
      ),
      allOf(startsWith('bad | running at a:1 ✓'), contains('broken entries: 2.'), endsWith('e.g. x, y')),
    );
  });

  test('says what came of the Keychain repair', () {
    expect(t.repairOutcome(_repair(environmentMode: true)), startsWith('Environment mode'));
    expect(t.repairOutcome(_repair()), 'No Keychain items found.');
    expect(
      t.repairOutcome(_repair(total: 3, restored: 3, verified: true, gone: ['old'])),
      'Restored access to 3 of 3 item(s). Verified in a new process. No longer in the Keychain: old.',
    );
    expect(
      t.repairOutcome(_repair(total: 3, restored: 2, verified: true, blocked: ['github'])),
      startsWith('Restored 2 of 3; still blocked: github.'),
    );
    expect(
      t.repairOutcome(_repair(total: 3, restored: 3)),
      'Prompt read 3 of 3 item(s). Could not verify in a new process.',
    );
    expect(
      t.repairOutcome(_repair(total: 3, restored: 2, blocked: ['github'])),
      startsWith('Prompt read 2 of 3 item(s); prompt failed for: github.'),
    );
  });
}
