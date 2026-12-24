import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/desktop/app_menu.dart';
import 'package:kinhin_app/desktop/fake_system_services.dart';
import 'package:kinhin_app/desktop/system_services.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/app_sheet.dart';

import '../support/app_driver.dart';

void main() {
  late FakeAppWindow window;
  late FakeAppMenu menu;
  late FakeKinhinClient client;

  Future<void> open(WidgetTester tester, {DemoFleet demo = DemoFleet.running, AppLocale locale = AppLocale.en}) async {
    window = FakeAppWindow();
    menu = FakeAppMenu();
    client = FakeKinhinClient(demo);
    await openApp(
      tester,
      client,
      locale: locale,
      services: SystemServices(window: window, menu: menu),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('has the menus of the design', (tester) async {
    await open(tester);
    expect([for (final section in menu.sections) section.title], ['kinhin', 'Edit', 'Window', 'Help']);
    expect(menu.texts(0), [
      'About kinhin',
      null,
      'Settings…',
      'Setup…',
      null,
      'Hide kinhin',
      'Hide Others',
      'Show All',
      null,
      'Quit kinhin',
    ]);
    expect(menu.texts(1), ['Undo', 'Redo', null, 'Cut', 'Copy', 'Paste', 'Select All']);
    expect(menu.texts(2), ['Minimize', 'Close']);
    expect(menu.texts(3), ['Support kinhin…']);
    expect([menu.row('Settings…').shortcut, menu.row('Quit kinhin').shortcut], [',', 'q']);
    final others = menu.row('Hide Others');
    expect((others.command, others.shortcut, others.withOption), (SystemCommand.hideOthers, 'h', true));
    expect((menu.row('Redo').shortcut, menu.row('Redo').withShift), ('z', true));
  });

  testWidgets('its rows open the window at what they name, and quit', (tester) async {
    await open(tester);
    menu.row('Settings…').onChosen!();
    await tester.pumpAndSettle();
    expect((shellOf(tester).section, window.opened), (Section.settings, 1));
    menu.row('Setup…').onChosen!();
    await tester.pumpAndSettle();
    expect((shellOf(tester).section, window.opened), (Section.accounts, 2));
    menu.row('Support kinhin…').onChosen!();
    await tester.pumpAndSettle();
    expect((find.byType(AppSheet).evaluate().length, window.opened), (1, 3));
    menu.row('Quit kinhin').onChosen!();
    expect(window.hasQuit, isTrue);
  });

  testWidgets('leads to the wizard until setup is done', (tester) async {
    await open(tester, demo: DemoFleet.setup);
    final section = shellOf(tester).section;
    for (final (index, text) in ['Settings…', 'Setup…'].indexed) {
      menu.row(text).onChosen!();
      await tester.pumpAndSettle();
      expect((shellOf(tester).section, window.opened), (section, index + 1));
    }
    client.host.setupComplete = true;
    await tester.pump(const Duration(minutes: 1));
    menu.row('Settings…').onChosen!();
    expect(shellOf(tester).section, Section.settings);
  });

  testWidgets('speaks the language of the app, and follows a change', (tester) async {
    await open(tester, locale: AppLocale.de);
    expect(menu.texts(0), containsAll(['Über kinhin', 'Einstellungen…', 'kinhin beenden']));
    expect(menu.sections[1].title, 'Bearbeiten');
    await tester.runAsync(() => LocaleSettings.setLocale(AppLocale.fr));
    await tester.pumpAndSettle();
    expect(menu.sections[1].title, 'Édition');
  });
}
