import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/ui/pages/toolchains/toolchains_text.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

import '../support/toolchains.dart';

void main() {
  final t = AppLocale.en.buildSync();

  test('an image says only what is known about it', () {
    final now = DateTime(2026, 1, 10, 12);
    String line({
      Duration? unused,
      int? sizeGb,
      ToolchainsImageState state = ToolchainsImageState.ready,
      String? problem,
    }) => t.imageLine(
      ToolchainsImage(
        name: 'a',
        contents: '',
        state: state,
        sizeGb: sizeGb,
        problem: problem,
        lastUsed: unused == null ? null : ReferenceDate.fromDateTime(now.subtract(unused)),
      ),
      now,
    );
    expect([line(), line(sizeGb: 62)], ['a', 'a · 62 GB']);
    expect(
      [
        line(state: ToolchainsImageState.building),
        line(state: ToolchainsImageState.missing),
        line(state: ToolchainsImageState.failed, problem: 'no space'),
        line(state: ToolchainsImageState.failed),
        line(state: ToolchainsImageState.unclear, problem: 'tart is silent'),
        line(state: ToolchainsImageState.unclear),
        line(state: const ToolchainsImageState('of a later version')),
      ],
      [
        'a · being built',
        'a · made before the first job that needs it',
        'a · could not be built: no space',
        'a · could not be built: ',
        'a · not known: tart is silent',
        'a · not known: ',
        'a',
      ],
    );
    expect(
      [
        line(unused: const Duration(seconds: 5)),
        line(unused: const Duration(minutes: 1)),
        line(unused: const Duration(hours: 23)),
        line(unused: const Duration(days: 3)),
      ],
      [
        'a · last used just now',
        'a · last used 1 minute ago',
        'a · last used 23 hours ago',
        'a · last used 3 days ago',
      ],
    );
  });

  test('the row of a repository says where its toolchains come from and what that means', () {
    ToolchainsProject repo(ToolchainsSource source, {String? pattern = 'acme/web', List<String> specs = const []}) =>
        ToolchainsProject(
          pattern: pattern,
          source: source,
          specs: specs,
          brew: const [],
          stacks: const [],
          images: const [],
          shareCache: false,
        );
    final rows = [
      repo(ToolchainsSource.repoFile),
      repo(ToolchainsSource.repoFile, specs: const ['go']),
      repo(ToolchainsSource.project, specs: const ['go']),
      repo(ToolchainsSource.none),
      repo(ToolchainsSource.none, pattern: null),
    ];
    expect({for (final row in rows) t.toolchainDetail(row)}, hasLength(rows.length));
    expect(
      {for (final row in rows) t.toolchainSource(row)},
      {'.kinhin/config.yml honored', 'Project toolchains', 'No toolchains', 'No toolchains baked'},
    );
    // Commands keep no ticks, which are only for the translators.
    expect([for (final row in rows) t.toolchainDetail(row)], everyElement(isNot(contains('`'))));
    expect(t.toolchainNames(rows.first), '');
    expect(t.toolchainNames(rows[1]), 'Tools go');
    expect(t.imageLines(rows.first, DateTime(2026)), isEmpty);
  });

  test('a runtime or group from a newer daemon keeps its name', () {
    expect(t.baseImageName(const RuntimeId('qemu')), 'qemu');
    expect(t.catalogGroup('robots'), 'robots');
  });

  test('an entry says where it installs and what it needs', () {
    List<String> lines({bool macos = true, bool linux = true, List<String> requires = const []}) => t.catalogLines(
      ToolchainsCatalogEntry(
        id: 'a',
        category: 'x',
        summary: 's',
        spec: 'a',
        takesVersion: true,
        macos: macos,
        linux: linux,
        requires: requires,
      ),
    );
    expect(lines(), ['s', 'macOS · Linux']);
    expect(lines(linux: false), ['s', 'macOS only']);
    expect(lines(macos: false, requires: const ['node@22']), [
      's',
      'Linux only',
      'needs node@22 in specs (never installed implicitly)',
    ]);
  });

  test('a repository that needs nothing, or could not be read, says so', () {
    final nothing = inspection('a/b', 'a/b');
    expect(
      (nothing.coverage, t.inspectionSummary(nothing)),
      (RepoCoverage.noRecommendations, 'No toolchain files found · base image only'),
    );
    final unread = inspection('a/b', 'a/b', problem: 'no access');
    expect((unread.coverage, t.inspectionSummary(unread)), (RepoCoverage.notInspected, 'no access'));
  });

  test('the guide speaks of a Mac only on a Mac', () {
    String notes({required bool onMac}) => [for (final it in t.guideExamples(onMac: onMac)) it.note].join(' ');
    expect(notes(onMac: true), contains('this Mac'));
    expect(notes(onMac: false), allOf(contains('this machine'), isNot(contains('Mac'))));
  });
}
