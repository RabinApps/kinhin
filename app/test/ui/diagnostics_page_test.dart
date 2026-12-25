import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/desktop/fake_desktop.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/background_job.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/app_row.dart';
import 'package:kinhin_app/ui/components/app_sheet.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/components/choices.dart';
import 'package:kinhin_app/ui/components/fields.dart';
import 'package:kinhin_app/ui/pages/diagnostics/log_find.dart';
import 'package:kinhin_app/ui/theme/colors.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_driver.dart';

Finder _button(String label) => find.widgetWithText(AppButton, label);

/// The button in the row that says [text].
Finder _buttonIn(String text, String label) => find.descendant(
  of: find.ancestor(of: find.text(text), matching: find.byType(RowBox)),
  matching: _button(label),
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Opens [pane] of the page.
Future<void> _show(WidgetTester tester, DiagnosticsPane pane) async {
  await goTo(tester, Section.diagnostics);
  shellOf(tester).showDiagnostics(pane);
  await tester.pumpAndSettle();
}

/// Expects a dialog that says [title] and [reason], and closes it.
Future<void> _expectFailure(WidgetTester tester, String title, String reason) async {
  expect(find.text(title), findsOneWidget);
  expect(find.textContaining(reason), findsAtLeast(1));
  await _tap(tester, _button('OK'));
}

const _busy = DaemonRefused('busy');

void main() {
  late FakeKinhinClient client;
  late FakeDesktop desktop;
  setUp(() {
    client = FakeKinhinClient(DemoFleet.running);
    desktop = FakeDesktop();
  });

  Future<void> open(WidgetTester tester, DiagnosticsPane pane, {Size size = const Size(1000, 1200)}) async {
    await openApp(tester, client, size: size, desktop: desktop);
    await _show(tester, pane);
  }

  testWidgets('the control goes from pane to pane, as segments and as a menu', (tester) async {
    await open(tester, DiagnosticsPane.health);
    await _tap(tester, find.widgetWithText(TextButton, 'Isolation'));
    expect(find.text('Isolation posture'), findsOneWidget);
    await resize(tester, const Size(350, 900));
    await _tap(tester, find.byType(AppSelect<DiagnosticsPane>));
    await _tap(tester, find.widgetWithText(MenuItemButton, 'Tools'));
    expect(find.text('Test a workflow'), findsOneWidget);
  });

  group('health', () {
    testWidgets('checks when it opens, and again on request', (tester) async {
      await open(tester, DiagnosticsPane.health);
      expect(find.textContaining('probes run when you open Diagnostics'), findsOneWidget);
      expect(find.text('10 cores · 32 GB RAM · 210 GB free · Apple silicon'), findsOneWidget);
      expect(find.textContaining("⚠ tag 'latest' is mutable"), findsOneWidget);
      // Amber words never have a green dot.
      final dot = find.descendant(
        of: find.ancestor(of: find.text('Base image (macOS VMs)'), matching: find.byType(RowBox)),
        matching: find.byType(StatusDot),
      );
      expect(tester.widget<StatusDot>(dot).color, tester.element(dot).colors.warn);
      client.connection.failOnce = _busy;
      await tester.tap(_button('Re-check'));
      await tester.pump(Duration.zero);
      await tester.pumpAndSettle();
      expect(find.textContaining('busy'), findsOneWidget);
      await _tap(tester, _button('Re-check'));
      expect(find.textContaining('busy'), findsNothing);
    });

    testWidgets('elsewhere than on a Mac there is no Keychain', (tester) async {
      client.host.system = HostSystem.linux;
      await open(tester, DiagnosticsPane.health);
      expect(find.text('Healing'), findsOneWidget);
      expect(find.text('Keychain access'), findsNothing);
    });

    testWidgets('approves and dismisses fixes', (tester) async {
      await open(tester, DiagnosticsPane.health);
      expect(find.textContaining("Advisor's reasoning: The images"), findsOneWidget);
      const fix = 'Free 3.2 GB by removing 2 unused images.';
      const problem = 'Docker Desktop is not running — start it.';
      client.connection.failOnce = _busy;
      await _tap(tester, _buttonIn(fix, 'Approve'));
      await _expectFailure(tester, "Couldn't approve fix h-3", 'busy');
      await _tap(tester, _buttonIn(fix, 'Approve'));
      expect(find.text('Waiting for your approval'), findsNothing);
      client.connection.failOnce = _busy;
      await _tap(tester, _buttonIn(problem, 'Dismiss'));
      await _expectFailure(tester, "Couldn't dismiss h-2", 'busy');
      await _tap(tester, _buttonIn(problem, 'Dismiss'));
      expect(find.text('Dismissed'), findsOneWidget);
      expect(find.text('Fixed'), findsNWidgets(2));
    });

    testWidgets('names every outcome', (tester) async {
      final event = client.diagnostics.healingEvents.last;
      client.diagnostics.healingEvents = [
        for (final outcome in [...HealingEventOutcome.known, const HealingEventOutcome('postponed')])
          HealingEvent.fromJson({
            ...event.toJson(),
            'signal': event.signal.toJson(),
            'id': outcome.raw,
            'outcome': outcome.raw,
          }),
      ];
      await open(tester, DiagnosticsPane.health, size: const Size(1000, 3000));
      for (final word in [
        'Needs approval', 'Running', 'Fixed', 'Fix failed', 'Dismissed', 'Went away', 'Expired', 'postponed', //
      ]) {
        expect(find.widgetWithText(AppBadge, word), findsOneWidget, reason: word);
      }
      expect(find.text('Fixing now'), findsOneWidget);
    });

    testWidgets('says how healing is set up', (tester) async {
      client.diagnostics
        ..healingEvents = []
        ..healingAutomatic = false
        ..healingAdvisor = null;
      await open(tester, DiagnosticsPane.health);
      expect(find.text('Approval only: every fix waits for you. Rules only — no advisor available.'), findsOneWidget);
      expect(find.text('Nothing to fix so far.'), findsOneWidget);
      client.diagnostics.healingEnabled = false;
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(find.textContaining('healing.enabled is false'), findsOneWidget);
      expect(find.text('Nothing to fix so far.'), findsNothing);
    });

    testWidgets('gives the Keychain access back', (tester) async {
      await open(tester, DiagnosticsPane.health);
      client.connection.failOnce = _busy;
      await _tap(tester, _button('Restore Keychain access'));
      await _expectFailure(tester, "Couldn't restore Keychain access", 'busy');
      await _tap(tester, _button('Restore Keychain access'));
      expect(find.text('Restored access to 3 of 3 item(s). Verified in a new process.'), findsOneWidget);
    });

    testWidgets('a daemon that does not answer says so once', (tester) async {
      client.failure = const DaemonNotRunning();
      await open(tester, DiagnosticsPane.health);
      expect(find.text('Healing'), findsNothing);
      expect(_button('Re-check'), findsOneWidget);
    });

    testWidgets('a daemon without the checks still heals', (tester) async {
      await open(tester, DiagnosticsPane.health);
      client.connection.failOnce = const DaemonTooOld();
      await _tap(tester, _button('Re-check'));
      expect(find.textContaining('pdate'), findsAtLeast(1));
      expect(find.text('Healing'), findsOneWidget);
    });
  });

  group('logs', () {
    testWidgets('searches and filters', (tester) async {
      await open(tester, DiagnosticsPane.logs);
      expect(find.text('4 lines'), findsOneWidget);
      await _tap(tester, find.widgetWithText(TextButton, 'Warnings+'));
      expect(find.text('fleet: runner vm-a1 started'), findsNothing);
      expect(find.text('forge: forge poll slow (2.4s)'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'image');
      await tester.pumpAndSettle();
      expect(find.text('forge: forge poll slow (2.4s)'), findsNothing);
      expect(find.text('Matching lines: 1 of 4'), findsOneWidget);
      expect(find.text('4 lines'), findsNothing);
      await tester.enterText(find.byType(TextField), 'nothing like it');
      await tester.pumpAndSettle();
      expect(find.text('No lines match.'), findsOneWidget);
      expect(tester.widget<AppButton>(_button('Copy')).onPressed, isNull);
      // The filter stays when the window gets narrow.
      await resize(tester, const Size(350, 900));
      expect(find.text('Warnings+'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      expect(find.text('image: image not found: kinhin-linux'), findsOneWidget);
    });

    group('the find bar', () {
      final bar = find.byType(LogFindBar);
      final field = find.descendant(of: bar, matching: find.byType(EditableText));

      Future<void> keys(WidgetTester tester, List<LogicalKeyboardKey> held, LogicalKeyboardKey key) async {
        for (final it in held) {
          await tester.sendKeyDownEvent(it);
        }
        await tester.sendKeyEvent(key);
        for (final it in held) {
          await tester.sendKeyUpEvent(it);
        }
        await tester.pumpAndSettle();
      }

      const control = LogicalKeyboardKey.controlLeft;
      const shift = LogicalKeyboardKey.shiftLeft;

      Future<void> look(WidgetTester tester, String text) async {
        await tester.enterText(field, text);
        await tester.pumpAndSettle();
      }

      setUp(() {
        client.host.system = HostSystem.linux;
        for (var i = 0; i < 400; i++) {
          // Some take several lines, so that the list cannot know where a line is.
          client.diagnostics.addLog(i % 100 == 7 ? 'needle in line $i' : 'line $i ${'and more ' * (i % 60)}');
        }
      });

      testWidgets('goes through the matches, and round', (tester) async {
        await open(tester, DiagnosticsPane.logs);
        expect(bar, findsNothing);
        await keys(tester, const [control], LogicalKeyboardKey.keyF);
        expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
        await look(tester, 'NEEDLE');
        expect(find.text('4 of 4'), findsOneWidget);
        Finder line(int number) => find.textContaining('needle in line $number', findRichText: true).hitTestable();
        expect(line(307), findsOneWidget);
        await keys(tester, const [], LogicalKeyboardKey.numpadEnter);
        expect(find.text('1 of 4'), findsOneWidget);
        expect(line(7), findsOneWidget);
        await keys(tester, const [shift], LogicalKeyboardKey.enter);
        expect(line(307), findsOneWidget);
        await _tap(tester, find.byTooltip('Previous match'));
        expect(find.text('3 of 4'), findsOneWidget);
        expect(line(207), findsOneWidget);
        await _tap(tester, find.byTooltip('Next match'));
        await keys(tester, const [control], LogicalKeyboardKey.keyG);
        await keys(tester, const [control], LogicalKeyboardKey.keyG);
        expect(find.text('2 of 4'), findsOneWidget);
        expect(line(107), findsOneWidget);
        await keys(tester, const [control, shift], LogicalKeyboardKey.keyG);
        expect(find.text('1 of 4'), findsOneWidget);
      });

      testWidgets('keeps its place while new lines come, and lets the log follow again', (tester) async {
        await open(tester, DiagnosticsPane.logs);
        await keys(tester, const [control], LogicalKeyboardKey.keyF);
        await look(tester, 'needle');
        client.diagnostics.addLog('one more needle');
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(find.text('4 of 5'), findsOneWidget);
        expect(find.text('fleet: one more needle').hitTestable(), findsNothing);
        await keys(tester, const [], LogicalKeyboardKey.escape);
        expect(bar, findsNothing);
        client.diagnostics.addLog('the newest');
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(find.text('fleet: the newest').hitTestable(), findsOneWidget);
      });

      testWidgets('asked for again it starts a new text, and says when there is no match', (tester) async {
        await open(tester, DiagnosticsPane.logs);
        await keys(tester, const [control], LogicalKeyboardKey.keyF);
        expect(bar, findsNothing, reason: 'a Mac uses Command');
        await keys(tester, const [LogicalKeyboardKey.metaLeft], LogicalKeyboardKey.keyF);
        await look(tester, 'nothing like it');
        expect(find.text('No matches'), findsOneWidget);
        expect(
          tester
              .widget<IconButton>(find.byWidgetPredicate((it) => it is IconButton && it.tooltip == 'Next match'))
              .onPressed,
          isNull,
        );
        await keys(tester, const [], LogicalKeyboardKey.enter);
        expect(find.text('No matches'), findsOneWidget);
        await _tap(tester, find.byType(AppCheckbox));
        await keys(tester, const [LogicalKeyboardKey.metaLeft], LogicalKeyboardKey.keyF);
        final editable = tester.widget<EditableText>(field);
        expect(editable.focusNode.hasFocus, isTrue);
        expect(editable.controller.selection.textInside(editable.controller.text), 'nothing like it');
        await _tap(tester, find.byTooltip('Close the find bar'));
        expect(bar, findsNothing);
      }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

      testWidgets('a dialog over the page keeps the keys', (tester) async {
        await open(tester, DiagnosticsPane.logs);
        desktop.canOpen = false;
        await _tap(tester, _button('Open logs folder'));
        await keys(tester, const [control], LogicalKeyboardKey.keyF);
        expect(bar, findsNothing);
      });
    });

    testWidgets('fills the height of the window', (tester) async {
      await open(tester, DiagnosticsPane.logs, size: const Size(1000, 1000));
      final lines = find.descendant(of: find.byType(SelectionArea), matching: find.byType(ListView));
      final low = tester.getSize(lines).height;
      await resize(tester, const Size(1000, 1400));
      expect(tester.getSize(lines).height, low + 400);
    });

    testWidgets('follows the newest line until told not to', (tester) async {
      for (var i = 0; i < 200; i++) {
        client.diagnostics.addLog('line $i');
      }
      await open(tester, DiagnosticsPane.logs);
      expect(find.text('fleet: line 199'), findsOneWidget);
      client.diagnostics.addLog('one more');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('fleet: one more'), findsOneWidget);
      await _tap(tester, find.byType(AppCheckbox));
      client.diagnostics
        ..addLog('two')
        ..addLog('three')
        ..addLog('and another');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('fleet: and another').hitTestable(), findsNothing);
      await _tap(tester, find.byType(AppCheckbox));
      expect(find.text('fleet: and another').hitTestable(), findsOneWidget);
    });

    testWidgets('copies the lines on screen', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
        return null;
      });
      await open(tester, DiagnosticsPane.logs);
      await _tap(tester, find.widgetWithText(TextButton, 'Errors'));
      await _tap(tester, _button('Copy'));
      expect(copied, endsWith('[error] [image] image not found: kinhin-linux'));
      expect(copied!.split('\n'), hasLength(1));
    });

    testWidgets('opens the folder, or says why not', (tester) async {
      await open(tester, DiagnosticsPane.logs);
      await _tap(tester, _button('Open logs folder'));
      expect(desktop.opened.single, endsWith('/Kinhin/logs'));
      desktop.canOpen = false;
      await _tap(tester, _button('Open logs folder'));
      await _expectFailure(tester, "Couldn't open the logs folder", 'No app opened /Users/me');
      client.connection.failOnce = _busy;
      await _tap(tester, _button('Open logs folder'));
      await _expectFailure(tester, "Couldn't open the logs folder", 'busy');
    });

    testWidgets('an empty log says so', (tester) async {
      client.diagnostics.log = [];
      await open(tester, DiagnosticsPane.logs);
      expect(find.text('No log lines yet.'), findsOneWidget);
    });
  });

  group('benchmarks', () {
    /// Lets the page look at the run [times] times.
    Future<void> look(WidgetTester tester, int times) async {
      for (var i = 0; i < times; i++) {
        await tester.pump(const Duration(seconds: 2));
        await tester.pump();
      }
    }

    testWidgets('asks, measures and shows the results', (tester) async {
      await open(tester, DiagnosticsPane.benchmarks, size: const Size(1000, 3000));
      expect(find.textContaining('Last run 2h 0m ago on Apple M2 Max'), findsOneWidget);
      await _tap(tester, _button('Run…'));
      expect(find.textContaining('It is paused while the benchmark runs'), findsOneWidget);
      await _tap(tester, _button('Cancel'));
      expect(client.diagnostics.benchmarksStarted, isEmpty);
      await _tap(tester, _button('Run…'));
      await _tap(tester, _button('Run'));
      expect(find.text('Running'), findsOneWidget);
      expect(_button('Run…'), findsNothing);
      await look(tester, 1);
      expect(find.textContaining('boot › '), findsOneWidget);
      await look(tester, 7);
      expect(find.text('Benchmark finished.'), findsOneWidget);
      expect(find.text('macOS (Tart) · boot to ready'), findsOneWidget);
      expect(find.text('41 s'), findsOneWidget);
      expect(find.text('Host: Skipped — nothing to boot'), findsOneWidget);
      expect(find.text('Casual — macOS (Tart)'), findsOneWidget);
      expect(find.text('780 ms – 860 ms · 1.3 GB/s'), findsOneWidget);
      expect(find.text('Failed — the base image has no Xcode'), findsOneWidget);
    });

    testWidgets('a thorough run of the toolchains warns, on an idle fleet too', (tester) async {
      client = FakeKinhinClient(DemoFleet.stopped);
      await open(tester, DiagnosticsPane.benchmarks);
      await _tap(tester, find.widgetWithText(AppCheckbox, 'Toolchains'));
      await _tap(tester, find.widgetWithText(TextButton, 'Thorough'));
      expect(find.textContaining('takes 15 to 30 minutes or more'), findsOneWidget);
      await _tap(tester, _button('Run…'));
      expect(find.textContaining('takes 15 to 30 minutes or more'), findsNWidgets(2));
      expect(find.textContaining('removes them when it ends'), findsOneWidget);
      client.connection.failOnce = _busy;
      await _tap(tester, _button('Run'));
      await _expectFailure(tester, "Couldn't start the benchmark", 'busy');
    });

    testWidgets('can be cancelled, and says why it failed', (tester) async {
      await open(tester, DiagnosticsPane.benchmarks);
      await _tap(tester, _button('Run…'));
      await _tap(tester, _button('Run'));
      client.connection.failOnce = _busy;
      await _tap(tester, _button('Cancel'));
      await _expectFailure(tester, "Couldn't stop the benchmark", 'busy');
      await _tap(tester, _button('Cancel'));
      expect(find.text('Benchmark cancelled.'), findsOneWidget);
      client.diagnostics.benchmarkError = 'no runtime works';
      await _tap(tester, _button('Run…'));
      await _tap(tester, _button('Run'));
      await look(tester, 2);
      expect(find.text('Failed — no runtime works'), findsOneWidget);
    });

    testWidgets('shows a report of the past', (tester) async {
      await open(tester, DiagnosticsPane.benchmarks, size: const Size(1000, 3000));
      expect(find.text('Casual — macOS (Tart)'), findsOneWidget);
      final old = find.ancestor(of: find.text('3d 0h ago'), matching: find.byType(AppRow));
      client.connection.failOnce = _busy;
      await _tap(tester, old);
      await _expectFailure(tester, "Couldn't read that report", 'busy');
      await _tap(tester, old);
      expect(find.text('Casual — macOS (Tart)'), findsNothing);
      expect(find.text('Boot comparison'), findsOneWidget);
    });

    testWidgets('sorts the tools', (tester) async {
      await open(tester, DiagnosticsPane.benchmarks, size: const Size(1000, 3000));
      List<String> tools() {
        final names = ['flutter', 'go@1.23', 'node@22'];
        return names..sort((a, b) => tester.getTopLeft(find.text(a)).dy.compareTo(tester.getTopLeft(find.text(b)).dy));
      }

      expect(tools(), ['flutter', 'go@1.23', 'node@22']);
      await _tap(tester, find.text('Tool ↑'));
      expect(tools(), ['node@22', 'go@1.23', 'flutter']);
      await _tap(tester, find.text('Workload'));
      expect(tools(), ['node@22', 'go@1.23', 'flutter']);
      final semantics = tester.ensureSemantics();
      tester.semantics.tap(find.semantics.byLabel('Sort by Install'));
      await tester.pumpAndSettle();
      expect(find.text('Install ↑'), findsOneWidget);
      expect(find.text('flutter: no build for this processor'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a suite and boots that this version does not know keep their names', (tester) async {
      BenchmarkSuiteResult suite(String name, {int? samples}) => BenchmarkSuiteResult(
        name: name,
        runtime: 'docker',
        platform: 'linux/arm64',
        status: name == 'gpu' ? BenchmarkOutcome.skipped : BenchmarkOutcome.failed,
        notes: const [],
        steps: [if (name == 'boot') const BenchmarkStep(name: 'start', durationMs: 5)],
      );
      final demo = client.diagnostics.reports.first.toJson();
      client.diagnostics.reports = [
        BenchmarkReport(
          runId: 'bench-1',
          startedAt: client.diagnostics.reports.first.startedAt,
          finishedAt: client.diagnostics.reports.first.finishedAt,
          intensity: demo['intensity']! as String,
          kinhinVersion: '1',
          host: client.diagnostics.reports.first.host,
          setup: client.diagnostics.reports.first.setup,
          suites: [suite('boot'), suite('gpu'), suite('large'), suite('video')],
        ),
      ];
      await open(tester, DiagnosticsPane.benchmarks, size: const Size(1000, 3000));
      for (final title in ['gpu', 'Large', 'Video']) {
        expect(find.text('$title — Docker · linux/arm64'), findsOneWidget);
      }
      expect(find.text('Median per phase'), findsOneWidget);
    });

    testWidgets('names the machine when it is not a Mac', (tester) async {
      client.host.system = HostSystem.linux;
      await open(tester, DiagnosticsPane.benchmarks);
      expect(find.textContaining('install on this machine'), findsOneWidget);
    });
  });

  group('containers', () {
    testWidgets('stops, starts and restarts', (tester) async {
      await open(tester, DiagnosticsPane.containers);
      await _tap(tester, _buttonIn('postgres-dev', 'Stop'));
      expect(find.text('postgres:16 · stopped'), findsOneWidget);
      await _tap(tester, _buttonIn('postgres-dev', 'Start'));
      expect(find.text('postgres:16 · running'), findsOneWidget);
      client.connection.failOnce = _busy;
      await _tap(tester, _buttonIn('postgres-dev', 'Restart'));
      await _expectFailure(tester, "Couldn't do that with “postgres-dev”", 'busy');
    });

    testWidgets('one of the fleet can only be deleted, which the fleet does', (tester) async {
      await open(tester, DiagnosticsPane.containers);
      expect(find.text('kinhin-linux · pool big · running'), findsOneWidget);
      expect(find.text('CPU 80% · RAM 2/4 GB'), findsOneWidget);
      expect(find.text('kinhin made it, so it can only be deleted.'), findsOneWidget);
      expect(_buttonIn('ctr-a1', 'Stop'), findsNothing);
      expect(_buttonIn('ctr-a1', 'Start'), findsNothing);
      await _tap(tester, _buttonIn('ctr-a1', 'Delete…'));
      await _tap(tester, _button('Cancel'));
      expect(find.text('ctr-a1'), findsOneWidget);
      await _tap(tester, _buttonIn('ctr-a1', 'Delete…'));
      await _tap(tester, _button('Delete'));
      expect(find.text('Deleted container “ctr-a1”.'), findsOneWidget);
      expect(find.text('ctr-a1'), findsNothing);
      expect((await client.status(includeUsage: false)).records.map((record) => record.id), isNot(contains('ctr-a1')));
    });

    testWidgets('one that kinhin left behind goes like any other', (tester) async {
      await client.deleteVm('ctr-a1');
      client.diagnostics.containersOf[RuntimeId.appleContainer] = [
        const ContainersListReplyContainer(id: 'c9', managed: true, name: 'task-9', image: 'debian', state: 'stopped'),
      ];
      await open(tester, DiagnosticsPane.containers);
      expect(_buttonIn('task-9', 'Start'), findsNothing);
      await _tap(tester, _buttonIn('task-9', 'Delete…'));
      expect(find.textContaining('“task-9” will be permanently removed. This'), findsOneWidget);
      await _tap(tester, _button('Delete'));
      expect(find.text('No containers.'), findsOneWidget);
    });

    testWidgets('deletes after a question that fits the container', (tester) async {
      await open(tester, DiagnosticsPane.containers);
      await _tap(tester, _buttonIn('postgres-dev', 'Delete…'));
      expect(find.textContaining('It is running and will be stopped first. This can’t'), findsOneWidget);
      await _tap(tester, _button('Cancel'));
      expect(find.text('postgres-dev'), findsOneWidget);
      client.connection.failOnce = _busy;
      await _tap(tester, _buttonIn('postgres-dev', 'Delete…'));
      await _tap(tester, _button('Delete'));
      await _expectFailure(tester, "Couldn't do that with “postgres-dev”", 'busy');
      await _tap(tester, _buttonIn('postgres-dev', 'Delete…'));
      await _tap(tester, _button('Delete'));
      expect(find.text('Deleted container “postgres-dev”.'), findsOneWidget);
    });

    testWidgets('has the volumes of Docker', (tester) async {
      await open(tester, DiagnosticsPane.containers);
      expect(find.text('No volumes.'), findsOneWidget);
      await _tap(tester, find.widgetWithText(TextButton, 'Docker'));
      expect(find.text('redis:7 · Exited (0) 2 days ago'), findsOneWidget);
      await _tap(tester, _buttonIn('redis-test', 'Delete…'));
      expect(find.text('“redis-test” will be permanently removed. This can’t be undone.'), findsOneWidget);
      await _tap(tester, _button('Cancel'));
      await _tap(tester, _buttonIn('pgdata', 'Delete…'));
      await _tap(tester, _button('Cancel'));
      expect(find.text('pgdata'), findsOneWidget);
      await _tap(tester, _buttonIn('pgdata', 'Delete…'));
      client.connection.failOnce = _busy;
      await _tap(tester, _button('Delete'));
      await _expectFailure(tester, "Couldn't do that with “pgdata”", 'busy');
      await _tap(tester, _buttonIn('pgdata', 'Delete…'));
      await _tap(tester, _button('Delete'));
      expect(find.text('Deleted volume “pgdata”.'), findsOneWidget);
      expect(find.text('No volumes.'), findsOneWidget);
    });

    testWidgets('says how to install a tool that is missing', (tester) async {
      client.diagnostics.containerTools = [];
      await open(tester, DiagnosticsPane.containers);
      expect(find.textContaining("Docker isn't installed on this Mac."), findsOneWidget);
      expect(find.text('Volumes'), findsNothing);
      client.diagnostics.containerTools = [RuntimeId.docker];
      await _tap(tester, _button('Refresh'));
      expect(find.text('redis-test'), findsOneWidget);
    });

    testWidgets('offers only the tools that are installed', (tester) async {
      client.diagnostics.containerTools = [RuntimeId.appleContainer, RuntimeId.docker];
      await open(tester, DiagnosticsPane.containers);
      await _tap(tester, find.widgetWithText(TextButton, 'Docker'));
      expect(find.text('redis-test'), findsOneWidget);
      // Docker is removed while the page shows it.
      client.diagnostics.containerTools = [RuntimeId.appleContainer];
      await _tap(tester, _button('Refresh'));
      expect(find.widgetWithText(TextButton, 'Docker'), findsNothing);
      expect(find.text('postgres-dev'), findsOneWidget);
    });

    testWidgets('elsewhere than on a Mac there is only Docker', (tester) async {
      client.host.system = HostSystem.linux;
      client.diagnostics.containerTools = [];
      await open(tester, DiagnosticsPane.containers);
      expect(find.text("Docker isn't installed on this machine."), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Apple container'), findsNothing);
    });
  });

  testWidgets('a daemon that lists no containers shows no empty card', (tester) async {
    client.connection.failure = const DaemonTooOld();
    await open(tester, DiagnosticsPane.containers);
    expect(find.textContaining('needs a newer daemon'), findsOneWidget);
    expect(_button('Refresh'), findsNothing);
    client.connection.failure = null;
    await tester.pump(const Duration(seconds: 15));
    await tester.pumpAndSettle();
    expect(_button('Refresh'), findsOneWidget);
  });

  testWidgets('a daemon without the tools offers none of them, and says so', (tester) async {
    client.jobs.unavailable.addAll([JobKind.testWorkflow, JobKind.makeVideo]);
    await open(tester, DiagnosticsPane.tools);
    expect(find.text('Test a workflow'), findsOneWidget);
    expect(find.text("This daemon can't do this yet."), findsNWidgets(2));
    expect(_button('Choose Workflow File…'), findsNothing);
    expect(_button('Make a Video…'), findsNothing);
    expect(find.textContaining('download the video image'), findsNothing);
  });

  testWidgets('the tools open their sheets', (tester) async {
    desktop.choice = '/web/build.yml';
    await open(tester, DiagnosticsPane.tools);
    await _tap(tester, _button('Choose Workflow File…'));
    expect(find.byType(AppSheet), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await _tap(tester, _button('Make a Video…'));
    expect(find.byType(AppSheet), findsOneWidget);
  });

  group('layout', () {
    for (final pane in DiagnosticsPane.values) {
      testLayout(
        'diagnostics ${pane.name}',
        () => FakeKinhinClient(DemoFleet.running),
        open: (tester) => _show(tester, pane),
      );
    }

    testLayout('diagnostics tools that the daemon does not have', () {
      final old = FakeKinhinClient(DemoFleet.running);
      old.jobs.unavailable.addAll(JobKind.values);
      return old;
    }, open: (tester) => _show(tester, DiagnosticsPane.tools));

    testLayout(
      'a search in the logs',
      () => FakeKinhinClient(DemoFleet.running),
      open: (tester) async {
        await _show(tester, DiagnosticsPane.logs);
        await tester.enterText(find.byType(TextField), 'image');
        await tester.pumpAndSettle();
        expect(find.textContaining('4'), findsAtLeast(1));
      },
    );

    testLayout(
      'the find bar of the logs',
      () => FakeKinhinClient(DemoFleet.running),
      open: (tester) async {
        await _show(tester, DiagnosticsPane.logs);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
        await tester.enterText(find.descendant(of: find.byType(LogFindBar), matching: find.byType(EditableText)), 'a');
        await tester.pumpAndSettle();
      },
    );
  });
}
