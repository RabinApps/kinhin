import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/models/task_template.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_app/schema/tasks.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/state/task_form_controller.dart';
import 'package:kinhin_app/ui/components/app_card.dart';
import 'package:kinhin_app/ui/components/app_sheet.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/components/fields.dart';
import 'package:kinhin_app/ui/pages/tasks/task_gallery.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_driver.dart';

Finder _button(String label) => find.widgetWithText(AppButton, label);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String label, String text) async {
  final field = find.descendant(of: find.widgetWithText(AppTextField, label), matching: find.byType(EditableText));
  await tester.ensureVisible(field.first);
  await tester.enterText(field.first, text);
  await tester.pump(TaskFormController.pause);
  await tester.pumpAndSettle();
}

String _typed(WidgetTester tester, String label) =>
    tester.widget<AppTextField>(find.widgetWithText(AppTextField, label).first).value;

void main() {
  late FakeKinhinClient client;
  setUp(() => client = FakeKinhinClient(DemoFleet.running));

  Future<void> openGallery(WidgetTester tester, {Size size = const Size(1000, 3200)}) async {
    await openApp(tester, client, size: size);
    await goTo(tester, Section.tasks);
    await _tap(tester, _button('Gallery…'));
  }

  Future<void> customize(WidgetTester tester, String name) =>
      _tap(tester, find.descendant(of: find.widgetWithText(AppCard, name), matching: _button('Customize…')));

  testWidgets('shows every template with its schedule, and goes back', (tester) async {
    await openGallery(tester);
    expect(_button('Customize…'), findsNWidgets(TaskTemplate.values.length));
    for (final text in const [
      'Nightly dependency audit',
      'Every day at 03:00',
      'Stale branches',
      'Mondays at 08:00',
      'Outdated dependencies', //
      'Tuesdays at 07:00', 'Endpoint uptime', 'Every 15 min', 'Certificate expiry', 'Every day at 09:00', 'API report',
      'Every day at 06:00', 'Repository mirror', 'Sundays at 04:00', 'AI review', 'Run by hand',
      'Fetch a report from an API with a token kept in the Keychain.',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    await _tap(tester, find.text('‹ Tasks'));
    expect(find.byType(TaskGallery), findsNothing);
    expect(_button('Gallery…'), findsOneWidget);
  });

  testWidgets('a small window has the way back in its header', (tester) async {
    await openGallery(tester, size: const Size(350, 500));
    expect(find.text('Task gallery'), findsOneWidget);
    await _tap(tester, find.byTooltip('Back'));
    expect(find.byType(TaskGallery), findsNothing);
    expect(find.byTooltip('Back'), findsNothing);
  });

  testWidgets('other systems offer what works there', (tester) async {
    client.host.system = HostSystem.linux;
    await openGallery(tester);
    expect(find.text('AI review'), findsNothing);
    expect(find.text('Fetch a report from an API with a token that the daemon keeps.'), findsOneWidget);
    await customize(tester, 'API report');
    expect(find.text('Secret name of the token'), findsOneWidget);
  });

  testWidgets('Windows has no sandbox, so it has no gallery', (tester) async {
    client.host.system = HostSystem.windows;
    await openApp(tester, client);
    await goTo(tester, Section.tasks);
    expect(_button('New Task…'), findsOneWidget);
    expect(_button('Gallery…'), findsNothing);
  });

  testWidgets('nothing can be customized while the daemon does not answer', (tester) async {
    await openGallery(tester);
    client.connection.failure = const DaemonNotRunning();
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(tester.widgetList<AppButton>(_button('Customize…')).every((it) => it.onPressed == null), isTrue);
  });

  testWidgets('a template fills in the form, and adds its task with what it keeps', (tester) async {
    await openGallery(tester);
    await customize(tester, 'Nightly dependency audit');
    expect(find.text('From the gallery · Nightly dependency audit'), findsOneWidget);
    expect(_typed(tester, 'Name'), 'nightly-dependency-audit');
    await _type(tester, 'Name', 'audit');
    await _type(tester, 'Repository (HTTPS)', 'https://git.example.org/a/b.git');
    await _tap(tester, find.text('Critical'));
    expect(_typed(tester, 'Name'), 'audit');
    expect(_typed(tester, 'Command or script'), contains('git clone --depth 1 https://git.example.org/a/b.git repo'));
    expect(_typed(tester, 'Network hosts (optional)'), 'git.example.org, registry.npmjs.org');
    await _tap(tester, _button('Add Task'));
    expect(find.byType(AppSheet), findsNothing);
    expect(find.byType(TaskGallery), findsNothing, reason: 'the list shows the new task');
    final saved = client.tasks.saved.singleWhere((task) => task.name == 'audit');
    expect(saved.run, contains('--audit-level=critical'));
    expect(saved.artifacts, ['audit.json']);
    expect((saved.schedule! as CronSchedule).expression, '0 3 * * *');
    expect(saved.timeout, const Duration(minutes: 15));
  });

  testWidgets('a wrong value says what is needed and adds nothing', (tester) async {
    await openGallery(tester);
    await customize(tester, 'Repository mirror');
    final before = client.tasks.saved.length;
    await _type(tester, 'Repository (HTTPS)', 'git@example.org:a.git');
    expect(find.textContaining('Enter an https:// repository URL'), findsOneWidget);
    await _tap(tester, _button('Add Task'));
    expect(find.byType(AppSheet), findsOneWidget);
    expect(client.tasks.saved, hasLength(before));
  });

  testWidgets('each field says what it needs', (tester) async {
    await openGallery(tester);
    for (final (template, field, wrong, words) in const [
      ('Stale branches', 'Stale after (days)', '0', '1 to 3650'),
      ('Endpoint uptime', 'URL (HTTPS)', 'x', 'Enter an https:// URL'),
      ('Endpoint uptime', 'Expected status', '1', 'Enter an HTTP status code'),
      ('Certificate expiry', 'Host', 'a b', 'Enter a host name'),
      ('Certificate expiry', 'Warn within (days)', '999', '1 to 365'),
      ('API report', 'Report URL (HTTPS)', 'x', 'Enter an https:// URL'),
      ('API report', 'Keychain item for the token', 'a b', 'Use letters, digits'),
      ('AI review', 'Program repository (HTTPS)', 'x', 'Enter an https:// repository URL'),
      ('AI review', 'Program branch or tag', '-x', 'does not start with a dash'),
      ('AI review', 'Ollama address (loopback)', '10.0.0.1:1', 'Enter 127.0.0.1 or localhost'),
      ('AI review', 'Decision model', 'a b', 'Use letters, digits'),
      ('AI review', 'Review model', 'a b', 'Use letters, digits'),
    ]) {
      await customize(tester, template);
      expect(find.textContaining(words), findsNothing, reason: field);
      await _type(tester, field, wrong);
      expect(find.textContaining(words), findsOneWidget, reason: field);
      await _tap(tester, _button('Cancel'));
    }
  });

  testWidgets('the same template twice gets a number', (tester) async {
    await openGallery(tester);
    for (final name in const ['ai-review', 'ai-review-2', 'ai-review-3']) {
      await customize(tester, 'AI review');
      expect(_typed(tester, 'Name'), name);
      await _tap(tester, _button('Add Task'));
      expect(client.tasks.saved.last.name, name);
      await _tap(tester, _button('Gallery…'));
    }
  });

  FakeKinhinClient demo() => FakeKinhinClient(DemoFleet.running);
  Future<void> gallery(WidgetTester tester) async {
    await goTo(tester, Section.tasks);
    shellOf(tester).showGallery();
    await tester.pumpAndSettle();
  }

  testLayout('Task gallery', demo, open: gallery);
  testLayout(
    'New Task from the gallery',
    demo,
    open: (tester) async {
      await gallery(tester);
      await _tap(tester, find.descendant(of: find.byType(TaskGallery), matching: find.byType(AppButton)).first);
    },
  );
}
