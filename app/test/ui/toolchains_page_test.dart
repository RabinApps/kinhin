import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/desktop/fake_desktop.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/background_job.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/app_card.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/pages/toolchains/base_images_card.dart';
import 'package:kinhin_app/ui/pages/toolchains/catalog_card.dart';
import 'package:kinhin_app/ui/pages/toolchains/guide_card.dart';
import 'package:kinhin_app/ui/pages/toolchains/inspection.dart';
import 'package:kinhin_app/ui/pages/toolchains/repos_card.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_driver.dart';
import '../support/toolchains.dart';

// High enough for the whole page, so that nothing needs scrolling.
const _window = Size(1000, 4000);

Finder _button(String label) => find.widgetWithText(AppButton, label);
Finder _inCard(Type card, Finder finder) => find.descendant(of: find.byType(card), matching: finder);
Finder _rebuild(String image) => find.descendant(
  of: find.ancestor(of: find.text(image), matching: find.byType(RowBox)),
  matching: _button('Rebuild base image…'),
);

Future<FakeKinhinClient> _open(
  WidgetTester tester, {
  Size size = _window,
  FakeDesktop? desktop,
  void Function(FakeKinhinClient client)? prepare,
}) async {
  final client = FakeKinhinClient(DemoFleet.running);
  prepare?.call(client);
  await openApp(tester, client, size: size, desktop: desktop);
  await goTo(tester, Section.toolchains);
  return client;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Opens the sheet of the repository [name].
Future<void> _openRepo(WidgetTester tester, String name) async {
  await _tap(tester, _inCard(InspectionCard, _button('Inspect repos')));
  await _tap(tester, _inCard(InspectionCard, find.text(name)));
}

/// The texts that were copied from now on.
List<String> _copied(WidgetTester tester) {
  final copied = <String>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
    return null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
  return copied;
}

void main() {
  testWidgets('shows each repository with its toolchains and images', (tester) async {
    await _open(tester);
    for (final text in const [
      'What every runner image has installed.',
      '2 repos use derived images',
      '.kinhin/config.yml honored',
      'Tools node@22 pnpm · Homebrew jq',
      'Base image: kinhin-macos-15 · Derived image: kinhin-web-abc123 · 9 GB · last used 2 hours ago',
      'Tools go@1.23 · Stacks backend',
      'Other repos',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.byType(RepoFileImagesCard), findsNothing);
  });

  testWidgets('shows the images that belong to no entry, when there are any', (tester) async {
    await _open(
      tester,
      prepare: (client) => client.toolchains.repoFileImages = const [
        ToolchainsImage(name: 'kinhin-x-1', sizeGb: 3, contents: 'go@1.21', state: ToolchainsImageState.ready),
      ],
    );
    expect(_inCard(RepoFileImagesCard, find.text('kinhin-x-1 · 3 GB')), findsOneWidget);
    expect(_inCard(RepoFileImagesCard, find.text('go@1.21')), findsOneWidget);
  });

  testWidgets('says that no image is made where no job runs in a Tart VM', (tester) async {
    const words = 'No job here runs in a Tart VM, so no image is made for single repos. Their jobs use the base image.';
    await _open(
      tester,
      prepare: (client) => client.toolchains
        ..makesImages = false
        ..repos = const [],
    );
    expect(_inCard(ReposCard, find.text(words)), findsOneWidget);
    await _openRepo(tester, 'acme/web');
    expect(find.descendant(of: find.byType(RepoSheet), matching: find.text(words)), findsOneWidget);
  });

  testWidgets('the guide copies its examples, and stays closed when the window changes', (tester) async {
    final copied = _copied(tester);
    await _open(tester);
    for (var i = 0; i < 3; i++) {
      await tester.tap(_inCard(GuideCard, _button('Copy')).first);
      await tester.pump();
      expect(_button('Copied'), findsNWidgets(i + 1));
    }
    expect(copied, [
      'toolchains:\n  specs: [go@1.22.5, node@20]',
      'projects:\n  - pattern: "acme/api"\n    repo_file: true',
      'projects:\n  - pattern: "acme/api"\n    toolchains:\n      specs: [go@1.22.5, node@20]',
    ]);
    await tester.pump(const Duration(seconds: 2));
    expect(_button('Copied'), findsNothing);
    await _tap(tester, _button('Collapse'));
    expect(find.byType(ExampleView), findsNothing);
    await resize(tester, const Size(1800, 2000));
    expect(find.byType(ExampleView), findsNothing);
    await _tap(tester, _button('Expand'));
    expect(find.byType(ExampleView), findsNWidgets(3));
  });

  testWidgets('the guide speaks of this machine where the daemon is not on a Mac', (tester) async {
    await _open(tester, prepare: (client) => client.host.system = HostSystem.linux);
    expect(find.text('Off by default: a repo file chooses what is installed on this machine.'), findsOneWidget);
  });

  testWidgets('the guide opens the docs, or shows their address', (tester) async {
    final desktop = FakeDesktop();
    await _open(tester, desktop: desktop);
    await _tap(tester, find.text('Read the docs: per-project toolchains'));
    expect(desktop.opened.single, endsWith('docs/toolchains.md#per-project-toolchains'));
    expect(find.byType(Dialog), findsNothing);
    desktop.canOpen = false;
    await _tap(tester, find.text('Read the docs: per-project toolchains'));
    expect(find.text(desktop.opened.last), findsOneWidget);
  });

  group('rebuilding a base image', () {
    testWidgets('starts only after the user confirms, one at a time', (tester) async {
      final client = await _open(
        tester,
        prepare: (client) => client.jobs.output[JobKind.buildImage] = ['Pulling', 'Installing', 'Saving'],
      );
      await _tap(tester, _rebuild('Linux image (Docker)'));
      expect(find.text('Rebuild the Linux image (Docker)?'), findsOneWidget);
      await _tap(tester, _button('Cancel'));
      expect(client.jobs.requests, isEmpty);

      await _tap(tester, _rebuild('Linux image (Docker)'));
      await tester.tap(_button('Rebuild Image'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(client.jobs.requests.single.kind, JobKind.buildImage);
      expect(client.jobs.requests.single.arguments, {'runtime': 'docker'});
      expect(find.text('Rebuilding the Linux image (Docker)… this can take a while.'), findsOneWidget);
      expect(
        [for (final button in tester.widgetList<AppButton>(_button('Rebuild base image…'))) button.onPressed],
        [null, null, null],
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Rebuilt the Linux image (Docker) ✓'), findsOneWidget);
      expect(tester.widget<AppButton>(_rebuild('macOS image (tart)')).onPressed, isNotNull);
    });

    testWidgets('can be cancelled', (tester) async {
      await _open(tester, prepare: (client) => client.jobs.output[JobKind.buildImage] = List.filled(50, 'Pulling'));
      await _tap(tester, _rebuild('macOS image (tart)'));
      await tester.tap(_button('Rebuild Image'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(_inCard(BaseImagesCard, _button('Cancel')));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text('Cancelled — the previous image is untouched'), findsOneWidget);
    });

    testWidgets('says why it failed', (tester) async {
      await _open(tester, prepare: (client) => client.jobs.errors[JobKind.buildImage] = 'no space left');
      await _tap(tester, _rebuild('macOS image (tart)'));
      await tester.tap(_button('Rebuild Image'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('It failed: no space left'), findsOneWidget);
      expect(find.textContaining('Rebuilding the'), findsNothing);
    });

    testWidgets('says when it could not start', (tester) async {
      final client = await _open(tester);
      await _tap(tester, _rebuild('macOS image (tart)'));
      client.connection.failOnce = const DaemonRefused('another build runs');
      await _tap(tester, _button('Rebuild Image'));
      expect(find.text("Couldn't start the rebuild"), findsOneWidget);
      expect(find.text('another build runs'), findsOneWidget);
    });

    testWidgets('is not offered where no runtime is set up', (tester) async {
      await _open(tester, prepare: (client) => client.toolchains.baseImages = const []);
      expect(find.text('No runtime is set up yet. Set one up in Runtimes.'), findsOneWidget);
    });
  });

  testWidgets('the catalog shows one group at a time, and copies an entry', (tester) async {
    final copied = _copied(tester);
    await _open(tester);
    expect(_inCard(CatalogCard, find.text('22.23.3')), findsOneWidget);
    await _tap(tester, find.bySemanticsLabel('Copy node'));
    expect(copied, ['node@22.23.3']);
    await _tap(tester, find.text('Stacks'));
    expect(find.text('node'), findsNothing);
    expect(find.text('Bundled recipes: several tools installed together.'), findsOneWidget);
    expect(find.text('macOS only'), findsOneWidget);
    // The choice survives another layout, where a menu takes the place of the tabs.
    await resize(tester, const Size(700, 4000));
    expect(find.text('react-native'), findsOneWidget);
    await _tap(tester, _inCard(CatalogCard, find.text('Stacks')));
    await _tap(tester, find.text('Examples').last);
    expect(_inCard(CatalogCard, find.byType(ExampleView)), findsNWidgets(5));
    expect(find.text('How images bake'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  group('inspecting the repositories', () {
    testWidgets('counts and filters what was found', (tester) async {
      final client = await _open(
        tester,
        prepare: (client) => client.toolchains.inspections = [
          ...client.toolchains.inspections,
          inspection('acme/docs', 'acme/*'),
          inspection('other/x', 'other/x', problem: 'no access'),
        ],
      );
      expect(find.text('Not inspected yet.'), findsOneWidget);
      await _tap(tester, _inCard(InspectionCard, _button('Inspect repos')));
      for (final text in const [
        '4 repos',
        '2 owners',
        '1 with .kinhin/config.yml',
        '2 with recommendations',
        '1 covered',
        '1 missing',
        '1 not inspected',
        'Recommends go@1.23, node@20 · missing node@20',
        'No recommendations',
        'Not inspected',
        'no access',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      final filter = _inCard(InspectionCard, find.byType(TextField));
      await tester.enterText(filter, 'DOCS');
      await tester.pump();
      expect(_inCard(InspectionCard, find.text('acme/docs')), findsOneWidget);
      expect(_inCard(InspectionCard, find.text('acme/web')), findsNothing);
      await resize(tester, const Size(1800, 2000));
      expect(_inCard(InspectionCard, find.text('acme/web')), findsNothing);
      await tester.enterText(filter, 'zzz');
      await tester.pump();
      expect(find.text('No repo matches the filter.'), findsOneWidget);

      client.toolchains.inspections = const [];
      await _tap(tester, _button('Inspect again'));
      expect(find.text('No repos selected by config.yaml.'), findsOneWidget);
    });

    testWidgets('says that it is reading, and keeps the last result when it fails', (tester) async {
      final reading = Completer<void>();
      final client = await _open(tester, prepare: (client) => client.toolchains.inspectionEnds = reading.future);
      await _tap(tester, _inCard(InspectionCard, _button('Inspect repos')));
      expect(find.text('Reading the repos config.yaml selects…'), findsOneWidget);
      expect(_inCard(InspectionCard, find.byType(AppButton)), findsNothing);
      reading.complete();
      await tester.pumpAndSettle();
      client.connection.failOnce = const DaemonRefused('no token');
      await _tap(tester, _button('Inspect again'));
      expect(find.text("Couldn't inspect the repos"), findsOneWidget);
      expect(find.text('no token'), findsOneWidget);
      await _tap(tester, _button('OK'));
      expect(_inCard(InspectionCard, find.text('acme/web')), findsOneWidget);
    });

    testWidgets('opens a repository that declares everything', (tester) async {
      final copied = _copied(tester);
      await _open(tester);
      await _openRepo(tester, 'acme/web');
      final sheet = find.byType(RepoSheet);
      Finder inSheet(String text) => find.descendant(of: sheet, matching: find.text(text));
      expect(inSheet('github · projects: acme/web'), findsOneWidget);
      expect(inSheet('a pnpm lock file'), findsOneWidget);
      expect(inSheet("The toolchains the repo's .kinhin/config.yml gives it."), findsOneWidget);
      expect(inSheet('kinhin-web-abc123 · 9 GB · last used 2 hours ago'), findsOneWidget);
      await _tap(tester, find.descendant(of: sheet, matching: _button('Copy')));
      expect(copied, ['toolchains:\n  specs: [node@22, pnpm]']);
      await _tap(tester, _button('Close'));
      expect(sheet, findsNothing);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('opens a repository that misses something', (tester) async {
      await _open(tester);
      await _openRepo(tester, 'acme/api');
      expect(find.text('Missing: node@20. Add them to the projects: entry for this repo.'), findsOneWidget);
      expect(find.text('The toolchains config.yaml gives this repo.'), findsOneWidget);
    });

    testWidgets('says what is wrong in the file of a repository, and what kinhin does not know', (tester) async {
      await _open(
        tester,
        prepare: (client) => client.toolchains.inspections = [
          inspection(
            'acme/docs',
            'acme/docs',
            repoFileProblem: 'specs: not a list',
            unmatched: ['cobol 7', '<b>x</b>'],
            advice: 'Xcode 26 is asked for',
          ),
        ],
      );
      await _openRepo(tester, 'acme/docs');
      for (final text in const [
        'specs: not a list',
        'kinhin does not know: cobol 7, <b>x</b>',
        'Xcode 26 is asked for',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
    });

    testWidgets('opens a repository that needs nothing, or could not be read', (tester) async {
      await _open(
        tester,
        prepare: (client) => client.toolchains.inspections = [
          inspection('acme/docs', 'acme/docs'),
          inspection('other/x', 'other/x', problem: 'no access'),
        ],
      );
      await _openRepo(tester, 'acme/docs');
      for (final text in const [
        '— · projects: acme/docs',
        'No dependency files found in this repo.',
        "Nothing to recommend: the repo's files name no toolchain kinhin can install.",
        'None declared.',
        'No derived image yet. The first job for this repo builds one.',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      await _tap(tester, _button('Close'));
      await _tap(tester, find.text('other/x'));
      expect(find.descendant(of: find.byType(RepoSheet), matching: find.text('no access')), findsOneWidget);
      expect(find.text('Dependencies'), findsNothing);
    });
  });

  testWidgets('a config.yaml that does not load leaves only the guide and the catalog', (tester) async {
    await _open(tester, prepare: (client) => client.config.problem = 'accounts: not a list');
    expect(
      find.text('config.yaml has a problem — accounts: not a list. Fix it in Runtimes → Edit YAML.'),
      findsOneWidget,
    );
    expect(find.text('config.yaml could not be read; see the message above.'), findsOneWidget);
    expect(_button('Rebuild base image…'), findsNothing);
    expect(find.byType(InspectionCard), findsNothing);
    expect(find.byType(CatalogCard), findsOneWidget);
  });

  testWidgets('explains itself before the first answer', (tester) async {
    await _open(tester, prepare: (client) => client.failure = const DaemonTooOld());
    expect(find.byType(GuideCard), findsOneWidget);
    expect(find.byType(CatalogCard), findsNothing);
    expect(find.textContaining('Update the daemon'), findsOneWidget);
  });

  testWidgets('keeps the last picture, greyed and without actions, while the daemon does not answer', (tester) async {
    final client = await _open(tester);
    client.failure = const DaemonNotRunning();
    await tester.pump(const Duration(seconds: 16));
    await tester.pump();
    final grey = find.ancestor(of: find.byType(ReposCard), matching: find.byType(Opacity));
    expect(tester.widget<Opacity>(grey.first).opacity, 0.5);
    for (final label in const ['Rebuild base image…', 'Inspect repos']) {
      expect(tester.widgetList<AppButton>(_button(label)).map((button) => button.onPressed), everyElement(isNull));
    }
  });

  testWidgets('the cards go into one, two, then three columns', (tester) async {
    await _open(tester);
    int columns() =>
        {for (final card in find.byType(AppCard).evaluate()) tester.getTopLeft(find.byWidget(card.widget)).dx}.length;
    expect(columns(), 1);
    await resize(tester, const Size(1240, 2000));
    expect(columns(), 2);
    await resize(tester, const Size(1728, 2000));
    expect(columns(), 3);
  });

  FakeKinhinClient client() => FakeKinhinClient(DemoFleet.running);
  testLayout('Toolchains', client, open: (tester) => goTo(tester, Section.toolchains));
  testLayout(
    'the rebuild confirmation',
    client,
    open: (tester) async {
      await goTo(tester, Section.toolchains);
      await _tap(tester, find.descendant(of: find.byType(BaseImagesCard), matching: find.byType(AppButton)).at(1));
      expect(find.byType(Dialog), findsOneWidget);
    },
  );
  testLayout(
    'the sheet of a repository',
    client,
    open: (tester) async {
      await goTo(tester, Section.toolchains);
      await _tap(tester, _inCard(InspectionCard, find.byType(AppButton)));
      await _tap(tester, _inCard(InspectionCard, find.text('acme/api')));
      expect(find.byType(RepoSheet), findsOneWidget);
    },
  );
}
