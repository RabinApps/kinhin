import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/rpc_kinhin_client.dart';
import 'package:kinhin_app/desktop/fake_desktop.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/app_banner.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/components/fields.dart';
import 'package:kinhin_app/ui/pages/setup/setup_wizard.dart';
import 'package:kinhin_app/ui/shell/navigation.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_driver.dart';
import '../support/recorded_daemon.dart';

const _tooOld = 'This page needs a newer daemon. Update the daemon to use it.';

Finder _banner(String text) => find.descendant(of: find.byType(AppBanner), matching: find.textContaining(text));

/// The whole app on the daemons that there are, which have some methods and not others.
void main() {
  /// Visits every page and pane.
  Future<void> visitAll(WidgetTester tester) async {
    for (final section in Section.values) {
      await goTo(tester, section);
      expect(tester.takeException(), isNull, reason: section.name);
    }
    await goTo(tester, Section.diagnostics);
    for (final pane in DiagnosticsPane.values) {
      shellOf(tester).showDiagnostics(pane);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: pane.name);
    }
  }

  for (final name in recordings) {
    testWidgets('$name: every page opens, at the smallest size too', (tester) async {
      await openApp(tester, RpcKinhinClient(RecordedDaemon(name)), size: const Size(1000, 1200));
      await tester.pumpAndSettle();
      expect(find.byType(SetupWizard), findsNothing, reason: 'this daemon has no methods for it');
      await visitAll(tester);
      await resize(tester, const Size(350, 500));
      await visitAll(tester);
    });
  }

  testWidgets('a daemon without the new methods keeps what it has', (tester) async {
    final swift = RecordedDaemon('ready');
    for (final method in ['host_info', 'config_get', 'config_validate', 'doctor']) {
      swift.answers.remove(method);
    }
    await openApp(tester, RpcKinhinClient(swift));
    await tester.pumpAndSettle();
    expect(find.byType(Navigation), findsOneWidget);
    expect(find.byType(AppBanner), findsNothing, reason: 'the fleet needs none of them');
    await visitAll(tester);
    await goTo(tester, Section.runtimes);
    expect(_banner(_tooOld), findsOneWidget);
  });

  testWidgets('a system and a runtime that the app does not know do not break a page', (tester) async {
    final daemon = RecordedDaemon('ready');
    daemon.payload('host_info')
      ..['system'] = 'freebsd'
      ..['runtimes'] = ['jails'];
    await openApp(tester, RpcKinhinClient(daemon));
    await visitAll(tester);
  });

  testWidgets('settings that the daemon does not give are not shown as if they were off', (tester) async {
    await openApp(tester, RpcKinhinClient(RecordedDaemon('ready')), size: const Size(1000, 2400));
    await goTo(tester, Section.settings);
    expect(_banner(_tooOld), findsOneWidget);
    expect(find.widgetWithText(AppButton, 'Open config file'), findsOneWidget);
    expect(find.text('Send alerts'), findsNothing);
    await goTo(tester, Section.runtimes);
    expect(_banner(_tooOld), findsOneWidget);
  });

  testWidgets('a config that does not load says why once, and opens in the own editor', (tester) async {
    final desktop = FakeDesktop();
    final daemon = RecordedDaemon('broken_config');
    await openApp(tester, RpcKinhinClient(daemon), desktop: desktop);
    await tester.pumpAndSettle();
    expect(_banner('docker.max_slots must be Int'), findsOneWidget);
    expect(find.textContaining('still using the previous config'), findsNothing);
    await goTo(tester, Section.runtimes);
    await tester.tap(find.widgetWithText(AppButton, 'Edit YAML…'));
    await tester.pumpAndSettle();
    expect(find.byType(AppTextField), findsNothing);
    expect(desktop.opened, ['/home/me/.local/share/kinhin/config.yaml']);
    expect(daemon.calls.map((call) => call.$1), isNot(contains('config_replace')));
  });

  testWidgets('the health page names what was not checked', (tester) async {
    await openApp(tester, RpcKinhinClient(RecordedDaemon('ready')), size: const Size(1000, 1400));
    await goTo(tester, Section.diagnostics);
    shellOf(tester).showDiagnostics(DiagnosticsPane.health);
    await tester.pumpAndSettle();
    expect(find.text('Not checked'), findsOneWidget);
    expect(find.textContaining('Toolchain cache, '), findsNothing);
    expect(find.textContaining('This daemon does not check: Alerts'), findsOneWidget);
    expect(find.text('Toolchain cache'), findsNothing);
    shellOf(tester).showDiagnostics(DiagnosticsPane.isolation);
    await tester.pumpAndSettle();
    expect(find.text('not checked by this daemon'), findsNWidgets(5));
  });
}
