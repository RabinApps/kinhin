import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/models/runtimes/container_pool_draft.dart';
import 'package:kinhin_app/models/runtimes/runtime_settings.dart';
import 'package:kinhin_app/schema/config_file.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

import '../../support/plain_edits.dart';

ContainerSettings _section(Map<String, Object?> section) =>
    RuntimeSettings(Config.fromJson({'container': section})).container!;

/// The one entry that [edits] change.
List<Object?> _only(List<ConfigEdit> edits) => plainEdits(edits).single! as List<Object?>;

void main() {
  final section = _section({
    'image': 'base',
    'min_idle': 1,
    'pools': {
      'big': {
        'cpus': 8,
        'memory_gb': 16,
        'max': 2,
        'min_idle': 1,
        'labels': ['gpu', 'big'],
        'docker': {'cache': true},
        'image': 'kinhin-big',
        'base_image': 'debian:12',
        'flags': ['--foo', '--bar'],
        'default': true,
        'platform': 'linux/amd64',
      },
      'small': <String, Object?>{},
    },
  });
  final [big, small] = section.pools;

  test('the form shows only what the file says about the pool', () {
    final draft = ContainerPoolDraft.of(big);
    expect(
      (draft.name, draft.labels, draft.cpus, draft.memory, draft.max, draft.minIdle),
      (
        'big', 'gpu, big', '8', '16', '2', '1', //
      ),
    );
    expect(
      (draft.docker, draft.image, draft.baseImage, draft.flags, draft.isDefault),
      (
        true, 'kinhin-big', 'debian:12', '--foo\n--bar', true, //
      ),
    );
    final blank = ContainerPoolDraft.of(small);
    expect(
      (blank.labels, blank.cpus, blank.max, blank.docker, blank.image, blank.isDefault),
      (
        '', '', '', null, '', false, //
      ),
    );
  });

  test('what is wrong is said in order', () {
    PoolProblem? problem(void Function(ContainerPoolDraft draft) change) {
      final draft = ContainerPoolDraft()..name = 'new';
      change(draft);
      return draft.problemIn(section);
    }

    expect(problem((draft) => draft.name = ' '), PoolProblem.noName);
    for (final name in ['Big', '-a', 'a-', 'a b', 'a' * 33]) {
      expect(problem((draft) => draft.name = name), PoolProblem.badName, reason: name);
    }
    expect(problem((draft) => draft.name = 'big'), PoolProblem.takenName);
    expect(problem((draft) => draft.cpus = '0'), PoolProblem.badCpus);
    expect(problem((draft) => draft.memory = 'x'), PoolProblem.badMemory);
    expect(problem((draft) => draft.max = '0'), PoolProblem.badMax);
    expect(problem((draft) => draft.minIdle = '-1'), PoolProblem.badIdle);
    expect(
      problem(
        (draft) => draft
          ..max = '1'
          ..minIdle = '2',
      ),
      PoolProblem.idleOverMax,
    );
    expect(problem((draft) => draft.max = '1'), isNull, reason: 'the section keeps one idle');
    expect(ContainerPoolDraft.of(big).problemIn(section, original: big), isNull);
  });

  test('a new pool is one entry', () {
    final draft = ContainerPoolDraft()
      ..name = ' tiny '
      ..labels = 'a, b c'
      ..cpus = '1'
      ..docker = false
      ..isDefault = true;
    expect(_only(draft.editsFor()), [
      'add',
      'containerPools',
      'tiny',
      {
        'cpus': 1,
        'labels': ['a', 'b', 'c'],
        'docker': false,
        'default': true,
      },
    ]);
  });

  test('a changed pool changes only its keys', () {
    expect(ContainerPoolDraft.of(big).editsFor(original: big), isEmpty);
    final draft = ContainerPoolDraft.of(big)
      ..cpus = '4'
      ..max = ''
      ..flags = '--foo'
      ..docker = null
      ..isDefault = false;
    expect(_only(draft.editsFor(original: big)), [
      'update',
      'containerPools',
      'big',
      {
        'cpus': 4,
        'max': null,
        'flags': ['--foo'],
        'docker': null,
        'default': null,
      },
    ]);
  });

  test('a new name alone changes nothing else, so what the form does not show stays', () {
    expect(_only((ContainerPoolDraft.of(big)..name = 'huge').editsFor(original: big)), [
      'update',
      'containerPools',
      'big',
      <String, Object?>{},
      'huge',
    ]);
  });

  test('the default mark is set or taken away', () {
    expect(plainEdits([defaultPoolEdit('small', on: true), defaultPoolEdit('big', on: false)]), [
      [
        'update',
        'containerPools',
        'small',
        {'default': true},
      ],
      [
        'update',
        'containerPools',
        'big',
        {'default': null},
      ],
    ]);
  });
}
