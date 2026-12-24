import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/models/runtimes/base_images.dart';
import 'package:kinhin_app/models/runtimes/budget.dart';
import 'package:kinhin_app/models/runtimes/capacity.dart';
import 'package:kinhin_app/models/runtimes/capacity_draft.dart';
import 'package:kinhin_app/models/runtimes/runtime_edits.dart';
import 'package:kinhin_app/models/runtimes/runtime_settings.dart';
import 'package:kinhin_app/models/runtimes/strict_sharing.dart';
import 'package:kinhin_app/schema/config_file.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

const _mac = [RuntimeId.tart, RuntimeId.appleContainer, RuntimeId.docker, RuntimeId.host];
const _linuxImage = 'ghcr.io/cirruslabs/ubuntu:latest';

RuntimeSettings _read(Map<String, Object?> settings) => RuntimeSettings(Config.fromJson(settings));

/// The edits as plain values, to be compared.
List<Object?> _plain(List<ConfigEdit> edits) => [
  for (final edit in edits)
    switch (edit) {
      SetValue(:final path, :final value) => [path.join('.'), value],
      RemoveValue(:final path) => ['-${path.join('.')}'],
    },
];

void main() {
  group('settings', () {
    test('an empty file has the defaults of the daemon', () {
      final settings = _read({});
      expect((settings.maxRunners, settings.runnersPerVm, settings.warmPool, settings.imageMinIdle), (2, 1, 0, 0));
      expect((settings.vm.cpus, settings.vm.memoryGb, settings.reserve.cpus, settings.reserve.memoryGb), (4, 8, 2, 4));
      expect(settings.image, 'tahoe-base');
      expect(settings.labels, ['self-hosted', 'macos', 'arm64']);
      expect(
        [for (final runtime in _mac) settings.stateOf(runtime)],
        [PoolState.on, PoolState.unconfigured, PoolState.unconfigured, PoolState.on],
      );
      expect(defaultRuntimeOf(settings, _mac), RuntimeId.tart);
      expect(defaultRuntimeOf(settings, const [RuntimeId.docker]), RuntimeId.docker);
    });

    test('a pool takes over what its section says', () {
      final container = _read({
        'container': {
          'image': 'base',
          'cpus': 3,
          'memory_gb': 6,
          'min_idle': 1,
          'labels': ['linux'],
          'docker': {'cache': true},
          'platform': 'linux/amd64',
          'pools': {
            'a': <String, Object?>{},
            'b': {
              'image': 'own',
              'cpus': 1,
              'memory_gb': 2,
              'min_idle': 0,
              'max': 3,
              'labels': ['b', 'c'],
              'docker': 'off',
              'platform': 'linux/arm64',
            },
          },
        },
      }).container!;
      final [a, b] = container.pools;
      expect((a.image, a.shape.cpus, a.shape.memoryGb, a.minIdle, a.max), ('base', 3, 6, 1, null));
      expect((a.labels.single, a.docker, a.writtenDocker, a.platform), ('linux', true, null, 'linux/amd64'));
      expect((b.image, b.shape.cpus, b.shape.memoryGb, b.minIdle, b.max), ('own', 1, 2, 0, 3));
      expect(b.labels, ['b', 'c']);
      expect((b.docker, b.writtenDocker, b.marker), (false, false, 'kinhin-container-b'));
    });

    test('the default pool is the marked one, else the one with the fewest labels', () {
      String? name(Map<String, Object?> pools, {bool enabled = true}) => _read({
        'container': {'enabled': enabled, 'pools': pools},
      }).container!.defaultPool?.name;
      const two = {
        'labels': ['x', 'y'],
      };
      const one = {
        'labels': ['x'],
      };
      expect(name({'a': two, 'c': one, 'b': one}), 'b');
      expect(
        name({
          'c': one,
          'a': {...two, 'default': true},
        }),
        'a',
      );
      expect(
        name({
          'a': {...two, 'default': true},
          'c': {...one, 'default': true},
        }),
        'c',
      );
      expect(
        name({
          'a': {...two, 'default': true, 'enabled': false},
          'c': one,
        }),
        'c',
      );
      expect(name({'a': one}, enabled: false), isNull);
    });

    test('Apple container is off when all its pools are', () {
      final settings = _read({
        'container': {
          'pools': {
            'a': {'enabled': false},
          },
        },
        'docker': {'enabled': 'no'},
        'runtimes': {
          'tart': {'enabled': false},
        },
      });
      expect(
        [for (final runtime in _mac.take(3)) settings.stateOf(runtime)],
        [PoolState.off, PoolState.off, PoolState.off],
      );
    });

    test('edits show what a file would be', () {
      final config = configWith(
        Config.fromJson({
          'images': [
            {'name': 'x'},
          ],
        }),
        const [
          SetValue(['vm', 'cpu'], 6),
          SetValue(['images', 0, 'min_idle'], 2),
        ],
      );
      expect((config.vm!.cpu, config.images!.single.minIdle), (6, 2));
    });
  });

  group('capacity', () {
    HostInfo host(int cpus, int memoryGb) => HostInfo(
      system: HostSystem.macos,
      name: '',
      chip: '',
      cpus: cpus,
      memoryGb: memoryGb,
      runtimes: _mac,
      setupComplete: true,
      daemonVersion: '',
    );
    Map<RuntimeId, int> caps(Map<String, Object?> file, HostInfo host) {
      final settings = _read(file);
      return instanceCaps(
        settings,
        host,
        Budget(settings.budget, defaultRuntime: defaultRuntimeOf(settings, _mac), pools: splitPools(settings, _mac)),
      );
    }

    test('each runtime gets whole instances of its share, the default gets the rest', () {
      expect(
        caps({
          'container': {'cpus': 2, 'memory_gb': 4},
          'docker': {'max_slots': 3, 'cpus': 1, 'memory_gb': 1},
          'runtimes': {
            'budget': {'tart': 0.5, 'appleContainer': 0.3, 'docker': 0.2},
          },
        }, host(22, 68)),
        {RuntimeId.tart: 2, RuntimeId.appleContainer: 3, RuntimeId.docker: 3},
      );
    });

    test('a small machine has none, and never less than none', () {
      expect(
        caps({
          'docker': <String, Object?>{},
          'runtimes': {
            'budget': {'docker': 0.5, 'host': 0.1},
          },
        }, host(1, 2)),
        {RuntimeId.tart: 0, RuntimeId.docker: 0, RuntimeId.host: 0},
      );
    });

    test('named pools count as the smallest of them that takes jobs', () {
      expect(
        caps({
          'container': {
            'pools': {
              'big': {'cpus': 8, 'memory_gb': 16},
              'small': {'cpus': 2, 'memory_gb': 2},
              'off': {'cpus': 1, 'memory_gb': 1, 'enabled': false},
            },
          },
          'runtimes': {'default': 'appleContainer'},
        }, host(10, 36))[RuntimeId.appleContainer],
        4,
      );
    });

    test('a route is starved when its runtime has room for nothing', () {
      final settings = _read({
        'container': <String, Object?>{},
        'runtimes': {
          'routes': [
            {'pattern': 'a/a', 'runtime': 'appleContainer'},
            {'pattern': 'a/b', 'runtime': 'appleContainer'},
            {'pattern': 'a/c', 'runtime': 'host'},
            {'pattern': 'a/d', 'runtime': 'docker'},
            {'pattern': 'a/e'},
          ],
        },
      });
      expect(starvedRoutes(settings, const {RuntimeId.tart: 1}), {RuntimeId.appleContainer: 2});
    });
  });

  group('strict sharing', () {
    StrictSharing? sharing(Map<String, Object?> settings) => strictSharing(_read({'runners_per_vm': 2, ...settings}));
    Map<String, Object?> account(String forge, {String scope = 'acme', Map<String, Object?> more = const {}}) => {
      'name': forge,
      'forge': forge,
      'scope': scope,
      ...more,
    };

    test('says nothing for one job per VM, or without a strict runner', () {
      expect(sharing({'runners_per_vm': 1}), isNull);
      expect(sharing({'isolation': 'shared'}), isNull);
      expect(
        sharing({
          'isolation': 'shared',
          'accounts': [account('github')],
        }),
        isNull,
      );
    });

    test('macOS VMs are shared, when there are some', () {
      expect(sharing({}), isA<SharesMacOsVms>());
      expect(sharing({'base_image': _linuxImage}), isA<NoMacOsVm>());
      expect(
        sharing({
          'base_image': _linuxImage,
          'images': [
            {'name': 'mac'},
          ],
        }),
        isA<SharesMacOsVms>(),
      );
      expect(
        sharing({
          'runtimes': {
            'tart': {'enabled': false},
          },
        }),
        isA<NoMacOsVm>(),
      );
    });

    test('some forges hold the fleet at one job', () {
      final held = sharing({
        'accounts': [
          account('github'),
          account('gitea'),
          account('forgejo'),
          account('gitlab'),
          account(
            'github',
            more: {
              'scale_set': {'name': 'x'},
            },
          ),
          <String, Object?>{},
        ],
      });
      expect((held! as HeldByAccounts).accounts, [('gitlab', 'gitlab'), ('github', 'github'), ('', '')]);
    });

    test('a rule for any repository tightens an account that serves many', () {
      const strict = [
        {'pattern': 'x/y', 'isolation': 'strict'},
      ];
      Map<String, Object?> file(String forge, String scope) => {
        'isolation': 'shared',
        'accounts': [account(forge, scope: scope)],
      };
      expect(sharing({...file('github', 'acme'), 'projects': strict}), isA<SharesMacOsVms>());
      expect(
        sharing({
          ...file('github', 'acme'),
          'runtimes': {'routes': strict},
        }),
        isA<SharesMacOsVms>(),
      );
      expect(sharing({...file('gitlab', 'a/b'), 'projects': strict}), isA<HeldByAccounts>());
      expect(sharing({...file('github', 'a/b'), 'projects': strict}), isNull);
    });

    test('an account of one repository follows the rules for it', () {
      Map<String, Object?> file(List<Object?> projects, List<Object?> routes) => {
        'isolation': 'shared',
        'accounts': [account('github', scope: 'Acme/Web')],
        'projects': projects,
        'runtimes': {'routes': routes},
      };
      const shared = {'pattern': 'acme/web', 'isolation': 'shared'};
      const strict = {'pattern': 'acme/web', 'isolation': 'strict'};
      expect(sharing(file([strict], [])), isA<SharesMacOsVms>());
      expect(sharing(file([strict], [shared])), isNull);
      expect(
        sharing(
          file([], [
            {'pattern': 'acme/web@Nightly', 'isolation': 'strict'},
          ]),
        ),
        isA<SharesMacOsVms>(),
      );
      expect(
        sharing(
          file([], [
            {'pattern': 'acme/web'},
          ]),
        ),
        isNull,
      );
    });
  });

  group('waiting changes', () {
    CapacityValues values(Map<String, Object?> settings) => CapacityValues(Config.fromJson(settings));

    test('only what differs from the file waits', () {
      final draft = CapacityDraft()
        ..set(CapacityField.maxRunners, 4)
        ..set(CapacityField.vmCpus, 99)
        ..setSwitch(CapacitySwitch.autoResume, on: true)
        ..setSwitch(CapacitySwitch.ephemeral, on: true);
      expect(_plain(draft.editsFor(values({}))), [
        ['max_runners', 4],
        ['vm.cpu', 16],
        ['auto_resume', true],
      ]);
      expect(_plain(draft.editsFor(values({'max_runners': 4, 'auto_resume': 'yes'}))), [
        ['vm.cpu', 16],
      ]);
      draft.clear();
      expect(draft.editsFor(values({})), isEmpty);
    });

    test('a change goes with its image or its section', () {
      final draft = CapacityDraft()
        ..set(CapacityField.namedImageMinIdle, 1, image: 'b')
        ..set(CapacityField.dockerMinIdle, 1);
      expect(
        _plain(
          draft.editsFor(
            values({
              'docker': {'min_idle': 0},
              'images': [
                {'name': 'a'},
                {'name': 'b'},
              ],
            }),
          ),
        ),
        [
          ['images.1.min_idle', 1],
          ['docker.min_idle', 1],
        ],
      );
      expect(draft.editsFor(values({})), isEmpty);
      expect(values({}).number(CapacityField.dockerMaxSlots), 8);
    });
  });

  group('edits', () {
    test('the host shares the machine only when the file says so', () {
      expect(splitPools(_read({}), _mac), [RuntimeId.tart]);
      expect(
        splitPools(
          _read({
            'runtimes': {
              'budget': {'host': 0.1},
            },
          }),
          _mac,
        ),
        [RuntimeId.tart, RuntimeId.host],
      );
      expect(routableRuntimes(_read({}), _mac), [RuntimeId.tart, RuntimeId.host]);
    });

    test('a runtime in use stays on', () {
      final settings = _read({
        'container': <String, Object?>{},
        'docker': <String, Object?>{},
        'runtimes': {
          'routes': [
            {'pattern': 'a/b', 'runtime': 'docker'},
          ],
        },
      });
      expect([for (final runtime in _mac.take(3)) canSwitchOff(runtime, settings, _mac)], [false, true, false]);
    });

    test('a switch writes the section, and a new one is complete', () {
      expect(_plain(switchEdits(RuntimeId.tart, _read({}), on: false)), [
        ['runtimes.tart.enabled', false],
      ]);
      expect(_plain(switchEdits(RuntimeId.appleContainer, _read({}), on: true)), [
        [
          'container',
          {'image': 'kinhin-ci-linux', 'cpus': 4, 'memory_gb': 8},
        ],
      ]);
      expect(_plain(switchEdits(RuntimeId.docker, _read({}), on: true)), [
        [
          'docker',
          {'image': 'kinhin-ci-linux', 'cpus': 2, 'memory_gb': 4, 'max_slots': 8},
        ],
      ]);
      expect(_plain(switchEdits(RuntimeId.docker, _read({'docker': <String, Object?>{}}), on: false)), [
        ['docker.enabled', false],
      ]);
    });

    test('switching on wakes the pools when all of them are off', () {
      RuntimeSettings pools(Map<String, Object?> pools) => _read({
        'container': {'pools': pools},
      });
      const off = {'enabled': false};
      expect(_plain(switchEdits(RuntimeId.appleContainer, pools({'a': off, 'b': off}), on: true)), [
        ['container.enabled', true],
        ['-container.pools.a.enabled'],
        ['-container.pools.b.enabled'],
      ]);
      expect(_plain(switchEdits(RuntimeId.appleContainer, pools({'a': off, 'b': <String, Object?>{}}), on: true)), [
        ['container.enabled', true],
      ]);
    });

    test('a new default runtime writes the split only when there is one', () {
      List<Object?> edits(Map<String, double> budget) {
        final settings = _read({
          'docker': <String, Object?>{},
          'runtimes': {'budget': budget},
        });
        final now = Budget(budget, defaultRuntime: RuntimeId.tart, pools: splitPools(settings, _mac));
        return _plain(defaultRuntimeEdits(RuntimeId.docker, settings, now));
      }

      expect(edits({}), [
        ['runtimes.default', 'docker'],
      ]);
      expect(edits({'docker': 0.3}), [
        ['runtimes.default', 'docker'],
        [
          'runtimes.budget',
          {'tart': 0.7, 'docker': 0.3},
        ],
      ]);
    });

    test('the first route or image comes with its list', () {
      const some = [JobRoute('a/b', RuntimeId.tart)];
      expect(_plain([addRouteEdit(' c/d ', RuntimeId.host, existing: const [])]), [
        [
          'runtimes.routes',
          [
            {'pattern': 'c/d', 'runtime': 'host', 'consent': true},
          ],
        ],
      ]);
      expect(_plain([addRouteEdit('c/d', RuntimeId.docker, existing: some)]), [
        [
          'runtimes.routes.1',
          {'pattern': 'c/d', 'runtime': 'docker'},
        ],
      ]);
      final images = _read({
        'images': [
          {'name': 'a'},
        ],
      }).images;
      expect(_plain([addImageEdit(' b ', null, existing: images)]), [
        [
          'images.1',
          {'name': 'b'},
        ],
      ]);
    });

    test('an empty value removes its key', () {
      expect(
        _plain([
          writeOrRemove(const ['a'], null),
          writeOrRemove(const ['b'], const <String>[]),
        ]),
        [
          ['-a'],
          ['-b'],
        ],
      );
      expect(parseLabels(' a, b  c,,'), ['a', 'b', 'c']);
    });

    test('what a new route must have', () {
      const some = [JobRoute('a/b', RuntimeId.tart)];
      RouteProblem? problem(String pattern, {RuntimeId runtime = RuntimeId.tart, bool consent = false}) =>
          routeProblem(pattern, runtime: runtime, consent: consent, existing: some);
      expect(problem('  '), RouteProblem.empty);
      expect(problem(' a/b '), RouteProblem.exists);
      expect(problem('a/c', runtime: RuntimeId.host), RouteProblem.consent);
      expect(problem('a/c', runtime: RuntimeId.host, consent: true), isNull);
      expect(problem('a/c'), isNull);
    });
  });

  test('what a base image must be', () {
    expect(ImageCatalog.tart.problemWith(''), BaseImageProblem.empty);
    expect(ImageCatalog.tart.problemWith('-x'), BaseImageProblem.leadingDash);
    expect(ImageCatalog.linuxContainer.problemWith('a b'), BaseImageProblem.containsSpace);
    expect(ImageCatalog.tart.problemWith('a@sha256:12'), BaseImageProblem.badDigest);
    expect(ImageCatalog.tart.problemWith('a@sha256:${'ab' * 32}'), isNull);
    expect(ImageCatalog.linuxContainer.problemWith('debian:12'), isNull);
    expect(ImageCatalog.linuxContainer.stored('ubuntu:24.04'), isNull);
    expect(ImageCatalog.tartLinux.stored(_linuxImage), _linuxImage);
  });
}
