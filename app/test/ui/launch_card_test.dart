import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/desktop/fake_system_services.dart';
import 'package:kinhin_app/desktop/fake_tray.dart';
import 'package:kinhin_app/desktop/login_item.dart';
import 'package:kinhin_app/desktop/system_services.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/background_job.dart';
import 'package:kinhin_app/schema/settings.dart';
import 'package:kinhin_app/state/app_preferences.dart';
import 'package:kinhin_app/state/preferences_store.dart';
import 'package:kinhin_app/state/settings_controller.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/app_dialog.dart';
import 'package:kinhin_app/ui/components/app_row.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/components/choices.dart';
import 'package:kinhin_app/ui/components/fields.dart';
import 'package:kinhin_app/ui/pages/settings/launch_card.dart';
import 'package:kinhin_app/ui/shell/app_shell.dart';
import 'package:kinhin_app/ui/theme/colors.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../support/app_driver.dart';

const _atLogin = 'Launch kinhin at login';
const _startFleet = 'Start the fleet at login';
const _noMenuBar = 'This desktop shows no menu bar items. On GNOME, the AppIndicator extension adds them.';

/// A list of login items that answers a change only when the test says so.
final class _SlowLoginItem implements LoginItem {
  final List<(bool, Completer<void>)> changes = [];
  bool on = false;

  @override
  bool get isSupported => true;

  @override
  Future<LoginItemState> state() async => LoginItemState.from(on);

  @override
  Future<void> turn({required bool on}) async {
    final answer = Completer<void>();
    changes.add((on, answer));
    await answer.future;
    this.on = on;
  }
}

Finder _inCard(Finder finder) => find.descendant(of: find.byType(LaunchCard), matching: finder);

Finder _segment(String name) => _inCard(find.widgetWithText(TextButton, name));

Finder _switchOf(String row) => find.descendant(of: find.widgetWithText(AppRow, row), matching: find.byType(Switch));

void main() {
  late FakeKinhinClient client;
  late FakeTray tray;
  late FakeLoginItem login;
  late MemoryPreferencesStore store;
  setUp(() {
    client = FakeKinhinClient(DemoFleet.running);
    tray = FakeTray();
    login = FakeLoginItem();
    store = MemoryPreferencesStore();
  });

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(1000, 900),
    bool hasTray = true,
    LoginItem? loginItem,
  }) async {
    await openApp(
      tester,
      client,
      size: size,
      preferences: store,
      services: SystemServices(window: FakeAppWindow(), tray: hasTray ? tray : null, loginItem: loginItem ?? login),
    );
    await goTo(tester, Section.settings);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  bool isOn(WidgetTester tester, String row) => tester.widget<Switch>(_switchOf(row)).value;
  bool canChange(WidgetTester tester, String row) => tester.widget<Switch>(_switchOf(row)).onChanged != null;
  bool isGrey(WidgetTester tester, String text) =>
      tester.widget<Text>(_inCard(find.text(text))).style!.color == KinhinColors.light.textMuted;

  Future<void> comeBack(WidgetTester tester) async {
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  }

  group('what shows at launch', () {
    testWidgets('is chosen, says what it means, and is kept', (tester) async {
      await open(tester);
      expect(_inCard(find.text('Opens a fleet window and keeps the ○ in the menu bar.')), findsOneWidget);
      for (final (name, mode, effect) in const [
        ('Window only', LaunchMode.windowOnly, 'A normal app — no menu bar item; closing the window quits kinhin.'),
        ('Menu bar only', LaunchMode.menuBarOnly, 'The classic tray app — open the window any time from the menu.'),
        ('Window + menu bar', LaunchMode.windowAndMenuBar, 'Opens a fleet window and keeps the ○ in the menu bar.'),
      ]) {
        await tap(tester, _segment(name));
        expect(store.values['launchMode'], mode.name);
        expect(_inCard(find.text(effect)), findsOneWidget);
        expect(find.text(_noMenuBar), findsNothing);
      }
    });

    testWidgets('takes the item out of the menu bar at once, and puts it back', (tester) async {
      await open(tester);
      expect(tray.isThere, isTrue);
      await tap(tester, _segment('Window only'));
      expect(tray.isThere, isFalse);
      final menus = tray.menus.length;
      await tester.pump(const Duration(seconds: 40));
      client.failure = const DaemonNotRunning();
      await tester.pump(const Duration(seconds: 40));
      expect((tray.isThere, tray.menus.length), (false, menus), reason: 'the fleet does not bring it back');
      await tap(tester, _segment('Menu bar only'));
      expect(tray.isThere, isTrue);
      expect(tray.texts, contains('Quit'));
    });

    testWidgets('an app that is only a window has no item from the start', (tester) async {
      store.values = {'launchMode': 'windowOnly'};
      await open(tester);
      expect(tray.menus, isEmpty);
    });

    testWidgets('follows the room in the card', (tester) async {
      await open(tester);
      final label = _inCard(find.text('Show at launch'));
      expect(tester.getTopLeft(_segment('Window only')).dx, greaterThan(tester.getTopRight(label).dx));
      await resize(tester, const Size(650, 900));
      expect(tester.getTopLeft(_segment('Window only')).dy, greaterThan(tester.getBottomLeft(label).dy));
      await resize(tester, const Size(350, 900));
      expect(_inCard(find.byType(AppSegments<LaunchMode>)), findsNothing);
      await tap(tester, _inCard(find.byType(AppSelect<LaunchMode>)));
      await tap(tester, find.widgetWithText(MenuItemButton, 'Menu bar only'));
      expect(store.values['launchMode'], 'menuBarOnly');
      expect(_inCard(find.text('The classic tray app — open the window any time from the menu.')), findsOneWidget);
    });

    testWidgets('is never only an item that nobody can see', (tester) async {
      store.values = {'launchMode': 'menuBarOnly'};
      tray.reachable = false;
      await open(tester);
      expect(_segment('Menu bar only'), findsNothing);
      expect(
        tester.widget<AppSegments<LaunchMode>>(_inCard(find.byType(AppSegments<LaunchMode>))).value,
        LaunchMode.windowAndMenuBar,
      );
      expect(_inCard(find.text(_noMenuBar)), findsOneWidget);
      expect(find.textContaining('keeps the ○'), findsNothing, reason: 'it would not be true');
      expect(store.values['launchMode'], 'menuBarOnly', reason: 'nobody changed it');
      tray.reachable = true;
      await comeBack(tester);
      expect(_segment('Menu bar only'), findsOneWidget);
      expect(find.text(_noMenuBar), findsNothing);
    });

    testWidgets('has two choices without a tray', (tester) async {
      await open(tester, hasTray: false);
      expect(_segment('Menu bar only'), findsNothing);
      await tap(tester, _segment('Window only'));
      expect(_inCard(find.text(_noMenuBar)), findsOneWidget);
      expect(find.textContaining('A normal app'), findsOneWidget);
      await resize(tester, const Size(350, 900));
      await tap(tester, _inCard(find.byType(AppSelect<LaunchMode>)));
      expect(find.byType(MenuItemButton), findsNWidgets(2));
    });
  });

  group('at login', () {
    testWidgets('the system opens the app, or not', (tester) async {
      login.on = true;
      await open(tester);
      expect(isOn(tester, _atLogin), isTrue);
      await tap(tester, _switchOf(_atLogin));
      expect((login.on, isOn(tester, _atLogin)), (false, false));
      await tap(tester, _switchOf(_atLogin));
      expect((login.on, isOn(tester, _atLogin)), (true, true));
      expect(find.byType(AppDialog), findsNothing);
      expect(store.values, isNot(contains('launchAtLogin')));
    });

    testWidgets('a change in the system’s settings shows when the user comes back', (tester) async {
      await open(tester);
      login.on = true;
      await comeBack(tester);
      expect(isOn(tester, _atLogin), isTrue);
    });

    testWidgets('a missing approval is said, and the switch stays on', (tester) async {
      login.failure = const LoginItemNeedsApproval();
      await open(tester);
      await tap(tester, _switchOf(_atLogin));
      expect(find.widgetWithText(AppDialog, 'Launch at login'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppDialog),
          matching: find.text(
            'kinhin needs your approval to open at login. Approve it in System Settings → General → Login Items.',
          ),
        ),
        findsOneWidget,
      );
      await tap(tester, find.widgetWithText(AppButton, 'OK'));
      expect(isOn(tester, _atLogin), isTrue);
      final hint = _inCard(find.textContaining('kinhin needs your approval'));
      expect(hint, findsOneWidget, reason: 'the row still says why it does not open');
      login.failure = null;
      await comeBack(tester);
      expect(hint, findsNothing);
    });

    for (final wasOn in const [false, true]) {
      testWidgets('a refusal says why, and the switch goes back to ${wasOn ? 'on' : 'off'}', (tester) async {
        login
          ..on = wasOn
          ..failure = const LoginItemRefused('Operation not permitted');
        await open(tester);
        await tap(tester, _switchOf(_atLogin));
        final what = wasOn ? 'removed from' : 'added to';
        expect(find.text('kinhin could not be $what your login items: Operation not permitted'), findsOneWidget);
        await tap(tester, find.widgetWithText(AppButton, 'OK'));
        expect(isOn(tester, _atLogin), wasOn);
      });
    }

    testWidgets('one change waits for the one before it', (tester) async {
      final slow = _SlowLoginItem();
      await open(tester, loginItem: slow);
      await tap(tester, _switchOf(_atLogin));
      expect(isOn(tester, _atLogin), isTrue, reason: 'what was asked for');
      await comeBack(tester);
      expect(isOn(tester, _atLogin), isTrue, reason: 'the list is read when the change ends');
      await resize(tester, const Size(350, 900));
      await tap(tester, _switchOf(_atLogin));
      expect(slow.changes, hasLength(1));
      slow.changes.first.$2.complete();
      await tester.pumpAndSettle();
      expect(slow.changes.last.$1, isFalse);
      slow.changes.last.$2.complete();
      await tester.pumpAndSettle();
      expect((slow.on, isOn(tester, _atLogin)), (false, false));
    });

    testWidgets('an app that ends during a change does not mind', (tester) async {
      final slow = _SlowLoginItem();
      await open(tester, loginItem: slow);
      await tap(tester, _switchOf(_atLogin));
      await tester.pumpWidget(const SizedBox());
      slow.changes.single.$2.complete();
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('only the installed app can be opened', (tester) async {
      login = FakeLoginItem(on: true, isSupported: false);
      await open(tester);
      expect((isOn(tester, _atLogin), canChange(tester, _atLogin)), (false, false));
      expect(find.text('Applies to the installed kinhin.app.'), findsOneWidget);
      expect((isGrey(tester, _atLogin), isGrey(tester, _startFleet)), (true, false));
      expect(canChange(tester, _startFleet), isTrue);
    });
  });

  testWidgets('only the start of the fleet needs the daemon', (tester) async {
    client.failure = const DaemonNotRunning();
    await open(tester);
    expect((isOn(tester, _startFleet), canChange(tester, _startFleet)), (true, false));
    expect((isGrey(tester, _startFleet), isGrey(tester, _atLogin)), (true, false));
    expect(find.ancestor(of: find.byType(LaunchCard), matching: find.byType(Opacity)), findsNothing);
    await tap(tester, _segment('Window only'));
    expect(store.values['launchMode'], 'windowOnly');
    await tap(tester, _switchOf(_atLogin));
    expect(login.on, isTrue);
  });

  testWidgets('a file with an error turns only the last switch off', (tester) async {
    client.config.problem = 'line 3: bad indentation';
    await open(tester);
    expect((canChange(tester, _startFleet), canChange(tester, _atLogin)), (false, true));
    expect(isGrey(tester, _startFleet), isTrue);
  });

  group('a reset', () {
    Future<void> reset(WidgetTester tester, ResetScope scope) async {
      final settings = tester.element(find.byType(AppShell)).read<SettingsController>();
      unawaited(settings.reset(scope));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    }

    testWidgets('of the settings takes the app off the list, and brings the menu bar back', (tester) async {
      login.on = true;
      store.values = {'launchMode': 'windowOnly'};
      await open(tester);
      await reset(tester, ResetScope.config);
      expect((login.on, tray.isThere), (false, true));
      expect(store.values, {'settingUp': true});
      expect(find.byType(AppDialog), findsNothing);
    });

    testWidgets('is done also when the system keeps the app on the list, and says so', (tester) async {
      login
        ..on = true
        ..failure = const LoginItemRefused('Operation not permitted');
      store.values = {'launchMode': 'windowOnly'};
      await open(tester);
      await reset(tester, ResetScope.all);
      expect(login.on, isTrue);
      expect(store.values, {'settingUp': true});
      expect(find.text('kinhin could not be removed from your login items: Operation not permitted'), findsOneWidget);
    });

    testWidgets('of the daemon, or one that fails, leaves it', (tester) async {
      login.on = true;
      await open(tester);
      client.jobs.errors[JobKind.reset] = 'the Keychain is locked';
      await reset(tester, ResetScope.config);
      expect(login.on, isTrue);
      client.jobs.errors.clear();
      await reset(tester, ResetScope.daemon);
      expect(login.on, isTrue);
    });

    testWidgets('asks nothing of a system without such a list', (tester) async {
      login = FakeLoginItem(on: true, isSupported: false);
      await open(tester);
      await reset(tester, ResetScope.config);
      expect(login.on, isTrue);
      expect(find.byType(AppDialog), findsNothing);
    });
  });

  for (final reachable in const [true, false]) {
    testLayout(
      'Launch at login, ${reachable ? 'refused' : 'without a menu bar'},',
      () => client,
      services: () => SystemServices(
        window: FakeAppWindow(),
        tray: tray..reachable = reachable,
        loginItem: login..failure = reachable ? const LoginItemRefused('Operation not permitted') : null,
      ),
      open: (tester) async {
        await goTo(tester, Section.settings);
        if (!reachable) return;
        await tester.ensureVisible(_inCard(find.byType(Switch)).first);
        await tester.pumpAndSettle();
        await tap(tester, _inCard(find.byType(Switch)).first);
        expect(find.byType(AppDialog), findsOneWidget);
      },
    );
  }
}
