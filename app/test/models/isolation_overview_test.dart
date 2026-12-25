import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_isolation_client.dart';
import 'package:kinhin_app/models/isolation_overview.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

IsolationOverview _overview(Map<String, Object?> config, {bool hasTart = true}) =>
    IsolationOverview(Config.fromJson(config), hasTart: hasTart);

Map<String, Object?> _account({
  String? forge = 'github',
  String scope = 'acme',
  Map<String, Object?> more = const {},
}) => {'name': 'acct', 'forge': ?forge, 'scope': scope, ...more};

void main() {
  test('an empty file means strict, one runner per VM and nothing on the host', () {
    final overview = _overview(const {});
    expect(overview.fleetMode, isNull);
    for (final list in [overview.overrides, overview.accounts, overview.unisolatedTasks, overview.hostRoutes]) {
      expect(list, isEmpty);
    }
    expect((overview.runnersPerVm, overview.sharing), (1, RunnerSharing.off));
    expect(overview.hostIsolation.isolation, HostRouteIsolation.asChosen);
  });

  test('a mode this version does not know counts as strict', () {
    expect(IsolationMode.of('sealed'), IsolationMode.strict);
    expect(IsolationMode.of('none'), IsolationMode.none);
    expect(IsolationMode.of(null), isNull);
  });

  test('lists what has a mode of its own, and the tasks without isolation', () {
    final overview = _overview({
      'isolation': 'shared',
      'projects': [
        {'pattern': 'acme/web', 'isolation': 'strict'},
        {'pattern': 'acme/api'},
      ],
      'runtimes': {
        'routes': [
          {'pattern': 'acme/ios', 'runtime': 'tart', 'isolation': 'none'},
        ],
      },
      'accounts': [
        _account(more: {'isolation': 'none'}),
      ],
      'tasks': [
        {'name': 'deploy', 'run': 'true', 'isolation': 'none'},
        {'name': 'backup', 'run': 'true', 'isolation': 'strict'},
      ],
    });
    expect(overview.fleetMode, IsolationMode.shared);
    expect(overview.overrides, [
      (isRoute: false, pattern: 'acme/web', mode: IsolationMode.strict),
      (isRoute: true, pattern: 'acme/ios', mode: IsolationMode.none),
    ]);
    expect(overview.accounts.single, (
      index: 0,
      name: 'acct',
      forge: ConfigAccountForge.github,
      mode: IsolationMode.none,
    ));
    expect(overview.unisolatedTasks, ['deploy']);
  });

  group('more than one runner per VM', () {
    RunnerSharing sharing(Map<String, Object?> account, [Map<String, Object?> more = const {}, bool hasTart = true]) =>
        _overview({
          'runners_per_vm': 2,
          'accounts': [account],
          ...more,
        }, hasTart: hasTart).sharing;

    test('is shared by strict macOS VMs', () {
      expect(sharing(_account()), RunnerSharing.strictShared);
      expect(sharing(_account(forge: 'forgejo')), RunnerSharing.strictShared);
      expect(_overview(const {'runners_per_vm': 2}).sharing, RunnerSharing.strictShared);
    });

    test('is held by an account that cannot share a strict VM', () {
      final overview = _overview({
        'runners_per_vm': 2,
        'accounts': [
          _account(),
          _account(forge: 'gitlab'),
          _account(
            more: {
              'scale_set': {'name': 'big'},
            },
          ),
        ],
      });
      expect(overview.sharing, RunnerSharing.heldByAccounts);
      expect([for (final account in overview.accountsHoldingRunners) account.index], [1, 2]);
    });

    test('is held where strict has no macOS VM to share', () {
      const linux = {'base_image': 'ghcr.io/cirruslabs/ubuntu:latest'};
      expect(sharing(_account(), linux), RunnerSharing.heldWithoutMacVm);
      expect(
        sharing(_account(), const {
          ...linux,
          'images': [
            {'name': 'xcode', 'base_image': 'macos-tahoe-xcode'},
          ],
        }),
        RunnerSharing.strictShared,
      );
      expect(sharing(_account(), const {}, false), RunnerSharing.heldWithoutMacVm);
      expect(
        sharing(_account(), const {
          'runtimes': {
            'tart': {'enabled': false},
          },
        }),
        RunnerSharing.heldWithoutMacVm,
      );
    });

    test('is plain sharing when no runner is strict', () {
      expect(sharing(_account(), const {'isolation': 'shared'}), RunnerSharing.shared);
      expect(sharing(_account(more: {'isolation': 'none'})), RunnerSharing.shared);
    });

    test('goes by the strictest job that an account can bring', () {
      const strictProject = {
        'isolation': 'shared',
        'projects': [
          {'pattern': 'acme/web', 'isolation': 'strict'},
        ],
      };
      expect(sharing(_account(), strictProject), RunnerSharing.strictShared);
      // One repository brings only its own jobs, and those of its branches.
      expect(sharing(_account(scope: 'acme/api'), strictProject), RunnerSharing.shared);
      expect(sharing(_account(scope: 'Acme/Web'), strictProject), RunnerSharing.strictShared);
      expect(sharing(_account(forge: 'gitlab', scope: 'acme/api'), strictProject), RunnerSharing.heldByAccounts);
      expect(
        sharing(_account(scope: 'acme/api'), const {
          'isolation': 'shared',
          'projects': [
            {'pattern': 'acme/*', 'isolation': 'strict'},
          ],
        }),
        RunnerSharing.strictShared,
      );
      Map<String, Object?> route(String pattern, String isolation) => {
        'isolation': 'shared',
        'runtimes': {
          'routes': [
            {'pattern': pattern, 'runtime': 'tart', 'isolation': isolation},
          ],
        },
      };
      expect(sharing(_account(scope: 'acme/api'), route('acme/api', 'strict')), RunnerSharing.strictShared);
      expect(sharing(_account(scope: 'acme/api'), route('acme/api@release', 'strict')), RunnerSharing.strictShared);
      expect(sharing(_account(scope: 'acme/api'), route('acme/web@release', 'strict')), RunnerSharing.shared);
    });
  });

  test('sandboxing the runners of a guest has no effect while every runner is strict', () {
    bool idle(Object? on, String isolation) =>
        _overview({'runner_sandbox': on, 'isolation': isolation}).runnerSandboxIdle;
    expect((idle(true, 'strict'), idle(true, 'shared'), idle(false, 'strict')), (true, false, false));
    expect(_overview(const {'runner_sandbox': 'yes'}).runnerSandbox, isTrue);
  });

  group('routes on the host', () {
    ({HostRouteIsolation isolation, String? route}) host({String? fleet, String? route, String? project}) => _overview({
      'isolation': ?fleet,
      'runtimes': {
        'routes': [
          {'pattern': 'acme/scripts', 'runtime': 'host', 'consent': true, 'isolation': ?route},
        ],
      },
      if (project != null)
        'projects': [
          {'pattern': 'acme/scripts', 'isolation': project},
        ],
    }).hostIsolation;

    test('run unisolated for now when nothing is written about them', () {
      const unset = (isolation: HostRouteIsolation.unisolatedForNow, route: null);
      expect([host(), host(fleet: 'shared'), host(project: 'shared')], everyElement(unset));
    });

    test('run unisolated by choice with none', () {
      const chosen = (isolation: HostRouteIsolation.asChosen, route: null);
      expect([host(route: 'none'), host(fleet: 'none'), host(fleet: 'strict', route: 'none')], everyElement(chosen));
    });

    test('do not start when they are asked to be strict', () {
      const refused = (isolation: HostRouteIsolation.refused, route: 'acme/scripts');
      expect([host(fleet: 'strict'), host(project: 'strict')], everyElement(refused));
    });
  });

  group('sandbox users', () {
    const missingTool = 'srt is not installed where the sandbox users can reach it';

    test('that are not there get the install command, and what else is missing', () {
      final users = sandboxUsers(installed: false, ok: false, fix: 'install', toolProblems: [missingTool]);
      expect([users.state, users.allProblems.single], [SandboxUsersState.notInstalled, missingTool]);
    });

    test('are ready only without problems, and do not repeat the tools', () {
      final ready = sandboxUsers();
      expect(ready.state, SandboxUsersState.ready);
      expect(ready.allProblems, isEmpty);
      final broken = sandboxUsers(
        installed: true,
        ok: false,
        problems: ['cannot reach srt'],
        toolProblems: [missingTool],
      );
      expect((broken.state, broken.allProblems.single), (SandboxUsersState.needsAttention, 'cannot reach srt'));
    });

    test('of a manifest that is not trusted need attention, without a command', () {
      final users = sandboxUsers(installed: false, ok: false, problems: ['not trusted']);
      expect(users.state, SandboxUsersState.needsAttention);
    });
  });

  group('an account that strict cannot serve', () {
    Map<String, String> refused(Map<String, Object?> account, [Map<String, Object?> more = const {}]) => _overview({
      'accounts': [_account(forge: 'gitea', scope: 'acme/web', more: account)],
      ...more,
    }).refusedServers;
    Map<String, Object?> hostRoute(String pattern) => {
      'runtimes': {
        'routes': [
          {'pattern': pattern, 'runtime': 'host', 'isolation': 'none', 'consent': true},
        ],
      },
    };
    const private = {'instance': 'http://192.168.1.2:3000'};

    test('has its server on a private network', () {
      expect(refused(private), {'acct': '192.168.1.2'});
      expect(refused(const {'instance': 'https://git.example.com'}), isEmpty);
      expect(refused(const {}), isEmpty);
    });

    test('is served once its own level or the fleet is looser', () {
      expect(refused(const {...private, 'isolation': 'shared'}), isEmpty);
      expect(refused(private, const {'isolation': 'none'}), isEmpty);
      expect(refused(const {...private, 'isolation': 'strict'}, const {'isolation': 'none'}), hasLength(1));
    });

    test('is served by a route of its own to the host', () {
      expect(refused(private, hostRoute('Acme/Web@ci.yml')), isEmpty);
      expect(refused(const {...private, 'scope': 'acme'}, hostRoute('acme/ios')), isEmpty);
      expect(refused(const {...private, 'scope': 'acme'}, hostRoute('acme2/ios')), hasLength(1));
    });

    test('is also the one that the daemon names', () {
      final overview = _overview({
        'accounts': [_account()],
      });
      expect(overview.refusedAccounts(const {}), isEmpty);
      expect(overview.refusedAccounts(const {'acct', 'gone'}).single.name, 'acct');
      final loosened = _overview({
        'accounts': [
          {..._account(), 'isolation': 'shared'},
        ],
      });
      expect(loosened.refusedAccounts(const {'acct'}), isEmpty, reason: 'the daemon says it a moment longer');
      expect([overview.needsStrict('acct'), overview.needsStrict('gone')], [isTrue, isTrue]);
    });
  });

  group('shared for a refused account', () {
    test('helps against all that the daemon refuses now, and nobody knows about a newer reason', () {
      final overview = _overview({
        'accounts': [_account()],
      });
      for (final code in [null, ...IsolationRefusalCode.known]) {
        expect(overview.canLoosen('acct', code), isTrue, reason: code?.raw);
      }
      expect(IsolationRefusalCode.known.map((code) => code.raw), [
        'privateServer', 'sharedVirtualMachine', 'noOneJobLimit', 'outsideRunner', 'widenedContainer', //
      ], reason: 'for a new code, see in crates/kinhin-fleet/src/refusals.rs whether shared helps');
      expect(overview.canLoosen('acct', const IsolationRefusalCode('eclipse')), isFalse);
    });

    test('does not help where a project or a route asks for strict', () {
      for (final more in const [
        {
          'projects': [
            {'pattern': 'acme/web', 'isolation': 'strict'},
          ],
        },
        {
          'runtimes': {
            'routes': [
              {'pattern': 'acme/web@ci.yml', 'runtime': 'docker', 'isolation': 'strict'},
            ],
          },
        },
      ]) {
        final overview = _overview({
          'accounts': [_account()],
          ...more,
        });
        expect(overview.isHeldStrict('acct'), isTrue, reason: '$more');
        expect(overview.canLoosen('acct', IsolationRefusalCode.widenedContainer), isFalse, reason: '$more');
        expect(overview.isHeldStrict('gone'), isFalse);
      }
    });
  });

  group('the alert of the fleet', () {
    FleetStatus status(String message, {String source = 'isolation'}) => FleetStatus(
      running: true,
      paused: false,
      capacityCap: 1,
      jobCapacity: 1,
      alerts: [FleetStatusAlert(source: source, message: message)],
      lastError: message,
      queueDepth: 0,
      desired: 0,
      records: const [],
      updatedAt: ReferenceDate.fromDateTime(DateTime(2026)),
    );
    const rest = '; jobs that need strict wait there (kinhin doctor says why; isolation: shared lets them run)';

    test('names the accounts that get no runner at all', () {
      const text = 'isolation: strict refuses accounts.gitea, docker, accounts.old on tart, accounts.b$rest';
      expect(accountsRefusedByFleet(status(text)), {'gitea', 'b'});
      expect(accountsRefusedByFleet(status('something new')), isEmpty);
      expect(accountsRefusedByFleet(status(text, source: 'vm:1')), isEmpty);
      expect(accountsRefusedByFleet(null), isEmpty);
    });

    test('has the words of both daemons', () {
      for (final file in const [
        '../Sources/KinhinKit/Fleet/FleetReconcile+StrictRefusal.swift',
        '../crates/kinhin-fleet/src/refusals.rs',
      ]) {
        final source = File(file).readAsStringSync();
        expect(
          source,
          contains(RegExp(r'"isolation: strict refuses (\{\}|\\\(.*\)); jobs that need strict wait there')),
        );
      }
    });
  });

  test('gVisor is on when the file has it', () {
    expect(_overview(const {}).gvisor, isFalse);
    expect(
      _overview(const {
        'docker': {'runtime_sandbox': 'gvisor'},
      }).gvisor,
      isTrue,
    );
  });
}
