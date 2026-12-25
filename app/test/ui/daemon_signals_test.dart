import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/kinhin_client.dart';
import 'package:kinhin_app/client/rpc_kinhin_client.dart';
import 'package:kinhin_app/desktop/fake_system_services.dart';
import 'package:kinhin_app/desktop/fake_tray.dart';
import 'package:kinhin_app/desktop/system_services.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/background_job.dart';
import 'package:kinhin_app/schema/doctor_report.dart';
import 'package:kinhin_app/state/config_controller.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/app_banner.dart';
import 'package:kinhin_app/ui/components/app_card.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/components/code_box.dart';
import 'package:kinhin_app/ui/pages/accounts/accounts_words.dart';
import 'package:kinhin_app/ui/pages/accounts/forge_card.dart';
import 'package:kinhin_app/ui/pages/accounts/forge_picker.dart';
import 'package:kinhin_app/ui/pages/runtimes/tart_card.dart';
import 'package:kinhin_app/ui/pages/tasks/task_text.dart';
import 'package:kinhin_app/ui/shell/app_shell.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../support/app_driver.dart';
import '../support/form_driver.dart';
import '../support/recorded_daemon.dart';

// What only the Rust daemon says about itself: that it tries again, that config.yaml is new, that a run waits, which
// part of a connection to repair, and what it cannot do with Tart.

const _down = "account:gitea: can't reach https://git.example.com: connection refused";

/// The time of day at which [_blocked] tries again.
final _retryAt = DateTime(2026, 5, 4, 14, 5);

/// A fleet that could not start, because its forge is down.
FakeKinhinClient _blocked() => FakeKinhinClient(DemoFleet.stopped)
  ..lastError = _down
  ..startRetryAt = ReferenceDate.fromDateTime(_retryAt);

/// A fleet whose config.yaml somebody changed in an editor.
FakeKinhinClient _edited() => FakeKinhinClient(DemoFleet.running)..config.isChanged = true;

/// The tasks, one of which waits for a slot after it was started.
FakeKinhinClient _waiting() => FakeKinhinClient(DemoFleet.running)..tasks.noSlot = _slot;

const _slot = '1 of 1 instances are at work';

/// A Mac whose daemon cannot make images.
FakeKinhinClient _withoutImages([DemoFleet demo = DemoFleet.running]) =>
    FakeKinhinClient(demo)..jobs.unavailable.addAll(JobKind.values);

/// A fleet with the given problems: where each is from, and what it says.
FakeKinhinClient _waitingFor(List<(String, String)> problems, {String? lastError}) =>
    FakeKinhinClient(DemoFleet.running)
      ..lastError = lastError
      ..alerts = [for (final (source, message) in problems) FleetStatusAlert(source: source, message: message)];

/// A Mac with Tart, as the Rust daemon reports it.
FakeKinhinClient _tartDoctor() => FakeKinhinClient(DemoFleet.running)
  ..diagnostics.report = const DoctorReport(
    DoctorReply(
      auth: DoctorReplyAuth(accounts: [], allGood: true, forges: []),
      blockedTasks: [],
      ready: false,
      checks: [
        DoctorReplyCheck(id: 'tart', title: 'Tart installed', ok: true, detail: '2.30.0'),
        DoctorReplyCheck(id: 'tart-rollback', title: 'Tart can roll back', ok: true, detail: 'yes'),
        DoctorReplyCheck(id: 'softnet', title: 'Softnet installed', ok: false, detail: 'run `softnet` once'),
        DoctorReplyCheck(
          id: 'image',
          title: 'Runner image prepared',
          ok: false,
          detail: 'there is no image `kinhin-base`',
        ),
        DoctorReplyCheck(
          id: 'image-xcode',
          title: 'Runner image prepared',
          ok: false,
          detail: 'there is no image `xcode`',
        ),
      ],
      dockerAvailability: DoctorReplyDockerAvailability(installed: false, supported: true),
      host: DoctorReplyHost(arm64: true, freeDiskGb: 100, logicalCores: 8, memoryGb: 16),
      notChecked: ['tart', 'baseImage', 'softnet', 'toolchainCache'],
    ),
  );

void main() {
  Finder banner(String text) => find.widgetWithText(AppBanner, text);

  group('a start that is tried again', () {
    testWidgets('says when beside the reason, and that nothing needs to be done', (tester) async {
      await openApp(tester, _blocked());
      expect(
        find.textContaining("$_down\nkinhin tries to start again by itself at 2:05 PM. You don't need to do anything."),
        findsOneWidget,
      );
      expect(find.text(AppLocale.en.buildSync().fleet.notes.stopped), findsNothing, reason: 'it does not stay so');
    });

    testWidgets('is refused with the reason when the user asks for it, and can be ended', (tester) async {
      final client = _blocked()..startProblem = 'the fleet did not start: $_down';
      await openApp(tester, client);
      await press(tester, buttonNamed('Start'));
      expect(find.text('the fleet did not start: $_down'), findsOneWidget);
      await press(tester, buttonNamed('OK'));
      await press(tester, buttonNamed('Stop trying'));
      expect(buttonNamed('Stop trying'), findsNothing);
      expect(find.textContaining('by itself'), findsNothing);
      expect(find.text(_down), findsOneWidget, reason: 'the reason is still true');
    });

    testWidgets('has its line also without a reason, and none when the fleet runs', (tester) async {
      await openApp(tester, _blocked()..lastError = null);
      expect(find.textContaining('by itself at 2:05 PM'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await openApp(tester, FakeKinhinClient(DemoFleet.running)..startRetryAt = ReferenceDate.fromDateTime(_retryAt));
      expect(find.textContaining('by itself at'), findsNothing);
    });

    testWidgets('is in the menu of the tray', (tester) async {
      final tray = FakeTray();
      await openApp(
        tester,
        _blocked(),
        services: SystemServices(window: FakeAppWindow(), tray: tray),
      );
      await tester.pumpAndSettle();
      tray.turnMenu(isOpen: true);
      await tester.pumpAndSettle();
      expect(tray.texts, contains('⏳ tries again by itself at 14:05'));
      tray.turnMenu(isOpen: false);
      await tester.pumpAndSettle();
    });

    testLayout('Fleet that tries again', _blocked);
  });

  group('a config.yaml that was changed outside the app', () {
    const pages = [Section.fleet, Section.accounts, Section.runtimes, Section.isolation, Section.settings];
    const words =
        'config.yaml was changed outside the app and is not in use yet. The fleet still uses the previous settings.';

    testWidgets('is said on Fleet and each page with settings, and used only when the user says so', (tester) async {
      final client = _edited();
      await openApp(tester, client, size: const Size(1000, 1400));
      for (final page in pages) {
        await goTo(tester, page);
        expect(banner(words), findsOneWidget, reason: page.name);
      }
      expect(client.config.isChanged, isTrue, reason: 'nobody pressed the button');
      await press(tester, buttonNamed('Use the new settings'));
      expect(find.textContaining('Its jobs and instances go on'), findsOneWidget);
      await press(tester, buttonNamed('Cancel'));
      expect(client.config.isChanged, isTrue, reason: 'the user said no');
      await press(tester, buttonNamed('Use the new settings'));
      await press(tester, buttonNamed('Use now'));
      expect(client.config.isChanged, isFalse);
      for (final page in pages) {
        await goTo(tester, page);
        expect(banner(words), findsNothing, reason: page.name);
      }
    });

    testWidgets('is used without a question while the fleet is stopped', (tester) async {
      final client = FakeKinhinClient(DemoFleet.stopped)..config.isChanged = true;
      await openApp(tester, client);
      await press(tester, buttonNamed('Use the new settings'));
      expect(client.config.isChanged, isFalse);
    });

    testWidgets('that the fleet does not take says why, and stays', (tester) async {
      await openApp(tester, _edited()..config.reloadProblem = 'no token');
      await press(tester, buttonNamed('Use the new settings'));
      await press(tester, buttonNamed('Use now'));
      expect(find.text("Couldn't use the new settings"), findsOneWidget);
      expect(find.textContaining('reload failed: no token'), findsOneWidget);
      await press(tester, buttonNamed('OK'));
      expect(banner(words), findsOneWidget);
    });

    testWidgets('is no news while the app itself saves, and none when the daemon is away', (tester) async {
      final client = _edited();
      await openApp(tester, client);
      final saved = Completer<void>();
      final config = tester.element(find.byType(AppShell)).read<ConfigController>();
      // ignore: invalid_use_of_protected_member, the fake never takes its time
      final save = config.act(#edit, () => saved.future);
      await tester.pump();
      expect(banner(words), findsNothing);
      saved.complete();
      await save;
      await tester.pumpAndSettle();
      expect(banner(words), findsOneWidget);
      client.failure = const DaemonNotRunning();
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(banner(words), findsNothing);
    });

    testWidgets('is in the menu of the tray', (tester) async {
      final tray = FakeTray();
      await openApp(
        tester,
        _edited(),
        services: SystemServices(window: FakeAppWindow(), tray: tray),
      );
      await tester.pumpAndSettle();
      tray.turnMenu(isOpen: true);
      await tester.pumpAndSettle();
      expect(tray.texts, contains('⚠ $words'));
      tray.turnMenu(isOpen: false);
      await tester.pumpAndSettle();
    });

    testLayout('Fleet with a changed config', _edited);
    testLayout('Settings with a changed config', _edited, open: (tester) => goTo(tester, Section.settings));
  });

  group('a run that waits for a slot', () {
    Future<void> start(WidgetTester tester) async {
      await goTo(tester, Section.tasks);
      shellOf(tester).showTask('db-vacuum');
      await tester.pumpAndSettle();
      await press(tester, find.widgetWithIcon(AppButton, Icons.play_arrow).first);
    }

    testWidgets('is waiting on its page, in its log and in the history, and never running', (tester) async {
      await openApp(tester, _waiting(), size: const Size(1000, 1700));
      await goTo(tester, Section.tasks);
      shellOf(tester).showTask('db-vacuum');
      await tester.pumpAndSettle();
      await press(tester, buttonNamed('Run now'));
      expect(find.textContaining('Waiting for a free slot · since'), findsOneWidget);
      expect(find.textContaining('Running · started'), findsNothing);
      expect(find.text('● live'), findsNothing);
      expect(find.text('No output yet.'), findsOneWidget);
      expect(find.text('The run starts by itself as soon as a slot is free: $_slot'), findsOneWidget);
      expect(find.widgetWithText(RunStateBadge, 'waiting'), findsNWidgets(2), reason: 'the log and the history');
      expect(buttonNamed('Cancel run'), findsOneWidget);
    });

    for (final width in const [1000.0, 400.0]) {
      testWidgets('is counted apart in the list, $width wide', (tester) async {
        final client = _waiting();
        await client.tasks.run('db-vacuum');
        client.tasks.noSlot = null;
        client.tasks.isStuck = true;
        await client.tasks.run('sync-assets');
        await openApp(tester, client, size: Size(width, 1700));
        await goTo(tester, Section.tasks);
        expect(find.text('1 task'), findsOneWidget);
        expect(find.textContaining('1 waiting · '), findsOneWidget);
        expect(find.textContaining('waiting'), findsAtLeast(2));
      });
    }

    testWidgets('has its own row in the menu of the tray', (tester) async {
      final client = _waiting();
      await client.tasks.run('db-vacuum');
      final tray = FakeTray();
      await openApp(
        tester,
        client,
        services: SystemServices(window: FakeAppWindow(), tray: tray),
      );
      await tester.pumpAndSettle();
      tray.turnMenu(isOpen: true);
      await tester.pumpAndSettle();
      expect(tray.texts, contains(startsWith('  Waiting: db-vacuum · ')));
      expect(tray.texts, isNot(contains(startsWith('  Running: '))));
      tray.turnMenu(isOpen: false);
      await tester.pumpAndSettle();
    });

    testWidgets('of an older daemon is a run like the others', (tester) async {
      final client = FakeKinhinClient(DemoFleet.running)..tasks.isStuck = true;
      await openApp(tester, client, size: const Size(1000, 1700));
      await goTo(tester, Section.tasks);
      shellOf(tester).showTask('db-vacuum');
      await tester.pumpAndSettle();
      await press(tester, buttonNamed('Run now'));
      expect(find.textContaining('Running · started'), findsOneWidget);
      expect(find.text('● live'), findsOneWidget);
    });

    testLayout(
      'A task that waits',
      _waiting,
      open: (tester) async {
        await goTo(tester, Section.tasks);
        shellOf(tester).showTask('db-vacuum');
        await tester.pumpAndSettle();
        final run = find.widgetWithIcon(AppButton, Icons.play_arrow);
        if (run.evaluate().isNotEmpty) return start(tester);
        final t = LocaleSettings.currentLocale.buildSync();
        await press(tester, buttonNamed(t.tasks.runNow));
        expect(find.textContaining(_slot), findsOneWidget);
      },
    );
  });

  group('a forge that gives nothing for a token', () {
    Finder inGitLab(Finder what) => find.descendant(of: find.widgetWithText(ForgeCard, 'GitLab').first, matching: what);

    Future<void> connect(WidgetTester tester, FakeKinhinClient client) async {
      await openApp(tester, client);
      await goTo(tester, Section.accounts);
      await typeInto(tester, 'GitLab access token', 'bad');
      await press(tester, inGitLab(buttonNamed('Replace')));
    }

    testWidgets('was not reached: the address is to blame, and the panel for a new token stays shut', (tester) async {
      await connect(tester, FakeKinhinClient(DemoFleet.running)..accounts.code = ForgeProbeCode.unreachable);
      expect(
        find.textContaining("GitLab can't be reached at this address, so the token was not checked."),
        findsOneWidget,
      );
      expect(find.textContaining('401 unauthorized'), findsOneWidget, reason: 'its own words are there too');
      expect(find.textContaining('It needs —'), findsNothing);
    });

    testWidgets('refused it: the token is to blame', (tester) async {
      await connect(tester, FakeKinhinClient(DemoFleet.running)..accounts.code = ForgeProbeCode.tokenRefused);
      expect(find.textContaining('GitLab answers, but refuses this token.'), findsOneWidget);
    });

    testWidgets('is said by an older daemon only in the words of the forge', (tester) async {
      await connect(tester, FakeKinhinClient(DemoFleet.running));
      expect(find.textContaining("That token didn't work — 401 unauthorized\nIt needs — "), findsOneWidget);
    });

    testWidgets('is said in the wizard too, in the language of the user', (tester) async {
      final client = FakeKinhinClient(DemoFleet.setup)..accounts.code = ForgeProbeCode.unreachable;
      await openApp(tester, client, size: const Size(1000, 900), locale: AppLocale.de);
      await tester.pumpAndSettle();
      await press(tester, find.widgetWithText(ForgeChip, 'GitHub'));
      final t = AppLocale.de.buildSync();
      await tester.enterText(
        find.descendant(
          of: find.widgetWithText(ForgeCard, 'GitHub'),
          matching: find.byWidgetPredicate((it) => it is TextField && it.obscureText),
        ),
        'bad',
      );
      await tester.pumpAndSettle();
      await press(tester, buttonNamed(t.accounts.card.connect));
      expect(find.textContaining('GitHub ist unter dieser Adresse nicht erreichbar'), findsOneWidget);
    });

    testWidgets('lacks a permission: the scope is said with what to repair', (tester) async {
      final client = FakeKinhinClient(DemoFleet.running)
        ..accounts.code = ForgeProbeCode.missingPermission
        ..accounts.scopeProblem = 'needs admin:org';
      await openApp(tester, client);
      await goTo(tester, Section.accounts);
      await typeInto(tester, 'GitHub repository or organization to serve', 'other');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.textContaining('GitHub knows this token, but it lacks a permission.'), findsOneWidget);
      expect(find.textContaining('needs admin:org'), findsOneWidget);
    });

    test('each code has a sentence in each language, and an unknown one has none', () async {
      for (final locale in AppLocale.values) {
        final t = await locale.build();
        final sentences = {for (final code in ForgeProbeCode.known) code: t.probeText(code, 'Gitea')};
        expect(
          sentences.values.nonNulls.toSet(),
          hasLength(sentences.values.nonNulls.length),
          reason: locale.languageCode,
        );
        expect(sentences[ForgeProbeCode.unreachable], isNot(sentences[ForgeProbeCode.tokenRefused]));
        expect(t.probeText(const ForgeProbeCode('later'), 'Gitea'), isNull);
        expect(t.probeText(null, 'Gitea'), isNull);
      }
    });

    testLayout(
      'Accounts with a forge that is not there',
      () => FakeKinhinClient(DemoFleet.running)..accounts.code = ForgeProbeCode.unreachable,
      open: (tester) async {
        await goTo(tester, Section.accounts);
        final card = find.widgetWithText(ForgeCard, 'GitLab').first;
        final token = find.descendant(of: card, matching: find.byType(TextField)).first;
        await tester.ensureVisible(token);
        await tester.enterText(token, 'bad');
        await tester.pumpAndSettle();
        await press(tester, find.descendant(of: card, matching: find.byType(AppButton)).first);
      },
    );
  });

  group('Tart under a daemon that makes no images', () {
    const words = "This version of kinhin can't make Tart images.";
    final list = find.widgetWithText(CodeBox, 'tart list');

    testWidgets('is said on Runtimes instead of an offer', (tester) async {
      await openApp(tester, _withoutImages(), size: const Size(1000, 2400));
      await goTo(tester, Section.runtimes);
      expect(find.textContaining(words), findsOneWidget);
      expect(list, findsOneWidget);
      expect(find.textContaining('Rebuild image'), findsNothing);
      expect(find.textContaining('Prepare image'), findsNothing);
    });

    testWidgets('is not offered for a further image, nor after the install of Tart', (tester) async {
      final client = _withoutImages()..jobs.unavailable.remove(JobKind.installTool);
      await openApp(tester, client, size: const Size(1000, 2400));
      await goTo(tester, Section.runtimes);
      expect(find.text('xcode'), findsAtLeast(1));
      expect(find.textContaining('Build image'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      client.runtimes.installed.clear();
      await openApp(tester, client, size: const Size(1000, 2400));
      await goTo(tester, Section.runtimes);
      await press(
        tester,
        find.descendant(of: find.widgetWithText(AppCard, 'macOS (Tart)'), matching: buttonNamed('Install…')),
      );
      expect(find.text('Install tart?'), findsOneWidget);
      expect(find.text('Download the base image afterwards'), findsNothing);
    });

    testWidgets('is said in the wizard, which goes on with an image that is there', (tester) async {
      final client = _withoutImages(DemoFleet.setup)..accounts.tools[RuntimeId.tart] = SetupToolState.installed;
      await openApp(tester, client, size: const Size(1000, 900));
      await tester.pumpAndSettle();
      await press(tester, buttonNamed('Skip for now'));
      expect(find.textContaining(words), findsOneWidget);
      expect(list, findsOneWidget);
      expect(buttonNamed('Prepare image'), findsNothing);
    });

    testWidgets('has its checks in the words of the daemon', (tester) async {
      await openApp(tester, _tartDoctor(), size: const Size(1000, 2400));
      await goTo(tester, Section.diagnostics);
      for (final text in [
        'Tart installed',
        'Tart can roll back',
        'Softnet installed',
        'run softnet once',
        'there is no image kinhin-base',
        'there is no image xcode',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.text('Runner image prepared'), findsNWidgets(2));
      expect(find.textContaining('Not checked'), findsOneWidget);
      expect(find.textContaining(RegExp('Tart .*, ')), findsNothing, reason: 'its rows are there');
    });

    testLayout('Diagnostics with Tart', _tartDoctor, open: (tester) => goTo(tester, Section.diagnostics));
    testLayout('Runtimes without images', _withoutImages, open: (tester) => goTo(tester, Section.runtimes));
  });

  group('what jobs wait for', () {
    const tart = 'Tart VMs of xcode are held: their jobs wait';
    const pool = 'container pool big is skipped: its jobs wait';

    testWidgets('is said on Fleet, with the way to Runtimes', (tester) async {
      await openApp(tester, _waitingFor([('tart-image:xcode', tart), ('container-image:big', pool)]));
      expect(banner('$tart\n$pool'), findsOneWidget);
      await press(tester, find.descendant(of: banner('$tart\n$pool'), matching: buttonNamed('Runtimes')));
      expect(find.byType(TartSettings), findsOneWidget);
    });

    testWidgets('is said once, when it is the last error too', (tester) async {
      await openApp(
        tester,
        _waitingFor([
          ('tart-image', tart),
          ('no-room:docker', 'no room'),
          ('unservable-jobs', 'no runner'),
          ('forge', 'something else'),
        ], lastError: tart),
      );
      expect(banner('no room\nno runner'), findsOneWidget);
      expect(find.textContaining(tart), findsOneWidget);
      expect(find.textContaining('something else'), findsNothing);
    });

    testLayout('Fleet without images', () => _waitingFor([('tart-image:xcode', tart), ('container-image:big', pool)]));
  });

  group('two queued jobs of the same name', () {
    KinhinClient client(RecordedDaemon daemon) {
      final job = daemon.payload('status')['queuedJobs']! as List<Object?>;
      final first = Map<String, Object?>.of(job.single! as Map<String, Object?>);
      daemon.payload('status').addAll({
        'queueDepth': 2,
        'queuedJobs': [
          {...first, 'id': 'live/live/web/lint[self-hosted]#41', 'position': 1},
          {...first, 'id': 'live/live/web/lint[self-hosted]#42', 'position': 2},
        ],
      });
      (daemon.payload('eta_status')['queueClear']! as Map<String, Object?>)['jobEstimates'] = [
        {'id': 'live/live/web/lint[self-hosted]#41', 'estimatedFinishSeconds': 40.0},
        {'id': 'live/live/web/lint[self-hosted]#42', 'estimatedFinishSeconds': 600.0},
      ];
      daemon.answers['pin_queued_job'] = <String, Object?>{};
      return RpcKinhinClient(daemon);
    }

    testWidgets('each have their own estimate, and Run next is for the one that was pressed', (tester) async {
      final daemon = RecordedDaemon('live');
      await openApp(tester, client(daemon), size: const Size(1000, 2200));
      await tester.pumpAndSettle();
      expect(find.text('lint'), findsNWidgets(2));
      expect(find.textContaining(RegExp('≈ 40s.* left')), findsOneWidget);
      expect(find.textContaining(RegExp('≈ 10m.* left')), findsOneWidget);
      await press(tester, buttonNamed('Run next').last);
      expect(daemon.calls.where((call) => call.$1 == 'pin_queued_job').map((call) => (call.$2! as Map)['id']), [
        'live/live/web/lint[self-hosted]#42',
      ]);
    });
  });
}
