import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/models/runtimes/idle_floors.dart';
import 'package:kinhin_app/models/runtimes/runtime_settings.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

const _linux = 'ghcr.io/cirruslabs/ubuntu:latest';

void main() {
  List<(IdleFloor, String?, IdleLimit, int, int)> issues(Map<String, Object?> settings) => [
    for (final issue in idleIssues(RuntimeSettings(Config.fromJson({'max_runners': 6, ...settings}))))
      (issue.floor, issue.name, issue.limit, issue.wanted, issue.allowed),
  ];

  test('a file within every limit has no issues', () {
    expect(
      issues({
        'image_min_idle': 1,
        'images': [
          {'name': 'linux', 'base_image': _linux, 'min_idle': 1},
        ],
        'container': {'min_idle': 1},
        'docker': {'max_slots': 2, 'min_idle': 2},
      }),
      isEmpty,
    );
    expect(issues({}), isEmpty);
  });

  test('idle and warm VMs of an image together must fit the fleet', () {
    expect(issues({'max_runners': 2, 'warm_pool': 1, 'image_min_idle': 2}).first, (
      IdleFloor.defaultImage,
      null,
      IdleLimit.fleet,
      3,
      2,
    ));
    expect(
      issues({
        'max_runners': 3,
        'images': [
          {'name': 'xcode', 'base_image': _linux, 'warm_pool': 2, 'min_idle': 2},
        ],
      }),
      [(IdleFloor.namedImage, 'xcode', IdleLimit.fleet, 4, 3)],
    );
  });

  test('a container pool must fit the fleet and its own most', () {
    expect(
      issues({
        'max_runners': 2,
        'container': {'min_idle': 3},
      }).first,
      (IdleFloor.container, null, IdleLimit.fleet, 3, 2),
    );
    expect(
      issues({
        'max_runners': 2,
        'container': {
          'pools': {
            'big': {'min_idle': 3, 'max': 1},
          },
        },
      }).take(2),
      [(IdleFloor.pool, 'big', IdleLimit.fleet, 3, 2), (IdleFloor.pool, 'big', IdleLimit.poolMax, 3, 1)],
    );
  });

  test('Docker must fit the fleet and its slots', () {
    expect(
      issues({
        'max_runners': 2,
        'docker': {'min_idle': 3},
      }).first,
      (IdleFloor.docker, null, IdleLimit.fleet, 3, 2),
    );
    expect(
      issues({
        'docker': {'max_slots': 1, 'min_idle': 2},
      }),
      [(IdleFloor.docker, null, IdleLimit.dockerSlots, 2, 1)],
    );
  });

  test('all of them together must fit the fleet', () {
    expect(
      issues({
        'max_runners': 4,
        'image_min_idle': 1,
        'container': {'min_idle': 2},
        'docker': {'min_idle': 2},
      }),
      [(IdleFloor.total, null, IdleLimit.fleet, 5, 4)],
    );
  });

  test("with named pools the section's number is only their default", () {
    expect(
      issues({
        'max_runners': 3,
        'container': {
          'min_idle': 3,
          'pools': {
            'a': {'min_idle': 1},
            'b': {'min_idle': 1},
          },
        },
      }),
      isEmpty,
    );
  });

  test('macOS VMs are two at most, Linux ones are not', () {
    final three = [
      for (final name in ['a', 'b', 'c']) {'name': name, 'min_idle': 1},
    ];
    expect(issues({'images': three}), [(IdleFloor.macOs, null, IdleLimit.macOsVms, 3, 2)]);
    expect(issues({'base_image': _linux, 'image_min_idle': 3}), isEmpty);
    expect(
      issues({
        'images': [
          for (final image in three) {...image, 'base_image': '$_linux@sha256:ab'},
        ],
      }),
      isEmpty,
    );
  });

  test('what is switched off counts for nothing but its own most', () {
    expect(
      issues({
        'max_runners': 1,
        'image_min_idle': 5,
        'images': [
          {'name': 'a', 'min_idle': 5},
        ],
        'runtimes': {
          'tart': {'enabled': false},
        },
        'container': {
          'pools': {
            'big': {'min_idle': 3, 'max': 2, 'enabled': 'no'},
          },
        },
        'docker': {'enabled': false, 'min_idle': 5},
      }),
      [(IdleFloor.pool, 'big', IdleLimit.poolMax, 3, 2)],
    );
  });

  test('each floor belongs to a runtime', () {
    expect(IdleFloor.values.map(runtimeOfFloor), [
      RuntimeId.tart, RuntimeId.tart, RuntimeId.appleContainer, RuntimeId.appleContainer, //
      RuntimeId.docker, null, RuntimeId.tart,
    ]);
  });
}
