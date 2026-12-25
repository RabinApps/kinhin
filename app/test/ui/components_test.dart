import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_connection.dart';
import 'package:kinhin_app/client/fake/fake_host_client.dart';
import 'package:kinhin_app/client/fake/fake_jobs_client.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/desktop/desktop.dart';
import 'package:kinhin_app/desktop/fake_desktop.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/background_job.dart';
import 'package:kinhin_app/state/app_preferences.dart';
import 'package:kinhin_app/state/daemon_controller.dart';
import 'package:kinhin_app/state/fleet_controller.dart';
import 'package:kinhin_app/state/host_controller.dart';
import 'package:kinhin_app/state/jobs_controller.dart';
import 'package:kinhin_app/state/preferences_store.dart';
import 'package:kinhin_app/state/settings_controller.dart';
import 'package:kinhin_app/ui/components/app_card.dart';
import 'package:kinhin_app/ui/components/app_dialog.dart';
import 'package:kinhin_app/ui/components/app_row.dart';
import 'package:kinhin_app/ui/components/app_sheet.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/components/choices.dart';
import 'package:kinhin_app/ui/components/code_box.dart';
import 'package:kinhin_app/ui/components/copy_button.dart';
import 'package:kinhin_app/ui/components/fields.dart';
import 'package:kinhin_app/ui/components/focus_marks.dart';
import 'package:kinhin_app/ui/components/job_panel.dart';
import 'package:kinhin_app/ui/components/line_icon.dart';
import 'package:kinhin_app/ui/components/link_text.dart';
import 'package:kinhin_app/ui/components/live.dart';
import 'package:kinhin_app/ui/components/page_layout.dart';
import 'package:kinhin_app/ui/theme/colors.dart';
import 'package:kinhin_app/ui/theme/width_class.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../support/app_driver.dart';

void main() {
  /// Shows a control and keeps the value it reports.
  Future<List<T>> control<T>(WidgetTester tester, T start, Widget Function(T value, ValueChanged<T> set) build) async {
    final values = [start];
    await showWidget(
      tester,
      StatefulBuilder(builder: (context, setState) => build(values.last, (next) => setState(() => values.add(next)))),
    );
    return values;
  }

  testWidgets('a text field reports each change and follows a change from outside', (tester) async {
    final values = await control(
      tester,
      'a',
      (value, set) => Column(
        children: [
          AppTextField(label: 'Name', value: value, onChanged: set, help: 'Short', mono: true),
          AppButton('Reset', icon: LineIcon.refresh, onPressed: () => set('')),
        ],
      ),
    );
    await tester.enterText(find.byType(TextField), 'ab');
    await tester.pump();
    expect(values.last, 'ab');
    expect(find.text('Short'), findsOneWidget);
    await tester.tap(find.text('Reset'));
    await tester.pump();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '');
  });

  testWidgets('a secret is hidden until the user looks, and an error takes the place of the help', (tester) async {
    await showWidget(
      tester,
      AppTextField(
        label: '',
        semanticLabel: 'Token',
        value: 'x',
        onChanged: (_) {},
        secret: true,
        help: 'h',
        error: 'e',
      ),
    );
    bool hidden() => tester.widget<TextField>(find.byType(TextField)).obscureText;
    expect(hidden(), isTrue);
    await tester.tap(find.byTooltip('Show value'));
    await tester.pump();
    expect(hidden(), isFalse);
    expect(find.byTooltip('Hide value'), findsOneWidget);
    expect((find.text('e').evaluate().length, find.text('h').evaluate().length), (1, 0));
  });

  testWidgets('a select opens its list, by hand and for a screen reader', (tester) async {
    final values = await control<String?>(
      tester,
      null,
      (value, set) => AppSelect(
        label: 'Forge',
        value: value,
        hint: 'Pick',
        options: const {'a': 'Alpha', 'b': 'Beta'},
        onChanged: set,
      ),
    );
    expect(find.text('Pick'), findsOneWidget);
    await tester.tap(find.text('Pick'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pick'));
    await tester.pumpAndSettle();
    expect(find.text('Beta'), findsNothing);
    await tester.tap(find.text('Pick'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Beta'));
    await tester.pumpAndSettle();
    expect(values.last, 'b');
    expect(find.bySemanticsLabel('Forge'), findsOneWidget);
    await showWidget(
      tester,
      const AppSelect<String>(label: 'Forge', value: 'z', options: {}, onChanged: null, error: 'gone'),
    );
    expect((find.text('z').evaluate().length, find.text('gone').evaluate().length), (1, 1));
  });

  // Flutter packs the controls of a desktop app tighter, unless the theme says otherwise.
  testWidgets('a field is as high as a select beside it', (tester) async {
    await showWidget(
      tester,
      Column(
        children: [
          for (final mono in [false, true])
            for (final secret in [false, true])
              AppTextField(
                label: '',
                semanticLabel: 'Name',
                value: '',
                hint: 'x',
                mono: mono,
                secret: secret,
                onChanged: (_) {},
              ),
          const AppSelect<String>(label: '', semanticLabel: 'Forge', value: 'a', options: {}, onChanged: null),
        ],
      ),
    );
    expect(tester.getSize(find.byType(AppSelect<String>)).height, 36);
    for (final field in find.byType(TextField).evaluate()) {
      expect(field.size!.height, moreOrLessEquals(36, epsilon: 0.5));
    }
  }, variant: const TargetPlatformVariant({TargetPlatform.linux, TargetPlatform.windows, TargetPlatform.macOS}));

  testWidgets('the list of a wide select is as wide as the select', (tester) async {
    await showWidget(
      tester,
      Padding(
        padding: const EdgeInsets.all(20),
        child: AppSelect(label: 'Image', value: 'a', options: const {'a': 'Alpha', 'b': 'Beta'}, onChanged: (_) {}),
      ),
    );
    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();
    // What is outside this box is cut off.
    final box = find.ancestor(of: find.text('Beta'), matching: find.byType(UnconstrainedBox)).first;
    expect(tester.getSize(find.byType(MenuItemButton).last).width, 660);
    expect(tester.getSize(box).width, greaterThanOrEqualTo(660));
  });

  testWidgets('an icon does not make a button higher', (tester) async {
    await showWidget(
      tester,
      Column(
        children: [
          AppButton('Add', icon: LineIcon.plus, onPressed: () {}),
          AppButton('Add', small: true, icon: LineIcon.plus, onPressed: () {}),
        ],
      ),
    );
    expect([for (final button in find.byType(TextButton).evaluate()) button.size!.height], [32, 28]);
  });

  testWidgets('a row lights up under the pointer, and not the gap above it', (tester) async {
    var clicks = 0;
    await showWidget(tester, AppRow(title: 'nightly', onTap: () => clicks++));
    final row = tester.getRect(find.byType(AppRow));
    final light = tester.getRect(find.byType(InkWell));
    expect((light.top, light.bottom), (row.top + 8, row.bottom));
    // It is on the box of the row, which would hide it otherwise.
    expect(
      tester.widget<Material>(find.ancestor(of: find.byType(InkWell), matching: find.byType(Material)).first).color,
      isNotNull,
    );
    await tester.tap(find.text('nightly'));
    expect(clicks, 1);
  });

  testWidgets('a stepper stays between its ends', (tester) async {
    final values = await control(
      tester,
      1,
      (value, set) => AppStepper(label: 'CPUs', value: value, min: 1, max: 3, step: 2, onChanged: set),
    );
    await tester.tap(find.byTooltip('CPUs: less'));
    await tester.pump();
    expect(values, [1]);
    await tester.tap(find.byTooltip('CPUs: more'));
    await tester.pump();
    await tester.tap(find.byTooltip('CPUs: more'));
    await tester.pump();
    expect(values, [1, 3]);
    await tester.tap(find.byTooltip('CPUs: less'));
    expect(values.last, 1);
  });

  testWidgets('fields share a line while there is room', (tester) async {
    const grid = FieldGrid(children: [Text('a'), Text('b'), Text('c')]);
    Set<double> lines() => {
      for (final name in const ['a', 'b', 'c']) tester.getTopLeft(find.text(name)).dy,
    };
    await showWidget(tester, grid);
    expect(lines(), hasLength(1));
    await showWidget(tester, grid, size: const Size(450, 600));
    expect(lines(), hasLength(2));
    await showWidget(tester, grid, size: const Size(350, 600));
    expect(lines(), hasLength(3));
  });

  testWidgets('a dot and a checkbox are on the middle of the first line, at every text size', (tester) async {
    for (final scale in const [1.0, 2.0]) {
      await showWidget(
        tester,
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Builder(
            builder: (context) {
              final text = Theme.of(context).textTheme;
              Widget row(TextStyle style, String word, {bool hasBadge = false}) => Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FirstLineMark(style: style, hasBadge: hasBadge, child: const StatusDot(Colors.red)),
                  if (hasBadge) AppBadge(word) else Expanded(child: Text('$word\nmore\nand more', style: style)),
                ],
              );
              return Column(
                children: [
                  row(text.labelLarge!, 'label'),
                  row(text.titleMedium!, 'title'),
                  row(text.labelLarge!, 'badge', hasBadge: true),
                  AppCheckbox('Tick this', detail: 'More', value: true, onChanged: (_) {}),
                ],
              );
            },
          ),
        ),
      );
      double middle(Finder finder) => tester.getCenter(finder).dy;
      double firstLine(String word, double size) =>
          tester.getTopLeft(find.textContaining(word)).dy + size * 1.35 * scale / 2;
      final dots = find.byType(StatusDot);
      expect(middle(dots.at(0)), moreOrLessEquals(firstLine('label', 13), epsilon: 1), reason: '$scale');
      expect(middle(dots.at(1)), moreOrLessEquals(firstLine('title', 15), epsilon: 1), reason: '$scale');
      expect(middle(dots.at(2)), moreOrLessEquals(middle(find.byType(AppBadge)), epsilon: 1), reason: '$scale');
      expect(tester.getSize(dots.first), const Size.square(8));
      expect(
        middle(find.byType(Checkbox)),
        moreOrLessEquals(middle(find.text('Tick this')), epsilon: 1.5),
        reason: '$scale',
      );
    }
  });

  testWidgets('switches, checkboxes, segments and boxes report the new choice', (tester) async {
    final flags = await control(
      tester,
      false,
      (value, set) => Column(
        children: [
          AppSwitch(label: 'Autostart', value: value, onChanged: set),
          AppCheckbox('Keep', detail: 'More', value: value, onChanged: set),
          ChoiceBox(selected: value, onTap: () => set(!value), child: const Text('Box')),
          const AppCheckbox('Off', value: false, onChanged: null),
          const AppSwitch(label: 'Off', value: true, onChanged: null),
          const ChoiceBox(selected: true, single: true, onTap: null, child: Text('Shown')),
        ],
      ),
    );
    await tester.tap(find.bySemanticsLabel('Autostart'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Box'));
    await tester.pumpAndSettle();
    expect(flags, [false, true, false, true, false]);

    final level = await control(
      tester,
      1,
      (value, set) => AppSegments(value: value, options: const {1: 'All', 2: 'Info'}, onChanged: set),
    );
    await tester.tap(find.text('Info'));
    await tester.pump();
    expect(level.last, 2);
    await showWidget(tester, const AppSegments(value: 1, options: {1: 'All'}, onChanged: null));
    expect(tester.widget<TextButton>(find.byType(TextButton)).onPressed, isNull);
  });

  testWidgets('larger text needs a wider row to keep the buttons beside it', (tester) async {
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    double drop() => tester.getTopLeft(find.byType(AppButton)).dy - tester.getTopLeft(find.text('postgres')).dy;
    await showWidget(
      tester,
      AppRow(
        title: 'postgres',
        buttons: [AppButton('Stop', onPressed: () {})],
      ),
    );
    expect(drop(), lessThan(10));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await tester.pump();
    expect(drop(), greaterThan(20));
  });

  testWidgets('a question is about danger unless it says otherwise', (tester) async {
    await showWidget(tester, const SizedBox(height: 1));
    final context = tester.element(find.byType(Scaffold));
    ButtonKind kindOf(String label) => tester.widget<AppButton>(find.widgetWithText(AppButton, label)).kind;
    final danger = confirmDanger(context, title: 'Delete it?', message: 'For ever.', confirm: 'Delete');
    await tester.pumpAndSettle();
    expect(kindOf('Delete'), ButtonKind.danger);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await danger, isFalse);
    if (!context.mounted) return;
    final long = confirmDanger(
      context,
      title: 'Run it?',
      message: 'It takes long.',
      confirm: 'Run',
      kind: ButtonKind.primary,
    );
    await tester.pumpAndSettle();
    expect(kindOf('Run'), ButtonKind.primary);
    await tester.tap(find.text('Run'));
    await tester.pumpAndSettle();
    expect(await long, isTrue);
  });

  testWidgets('a row puts its answer beside the name, or under it', (tester) async {
    var taps = 0;
    final row = AppRow(
      title: 'tart',
      value: 'installed',
      lines: const ['', 'Homebrew'],
      buttons: [AppButton('Open', onPressed: () {})],
      onTap: () => taps++,
    );
    double gap() => tester.getTopLeft(find.text('installed')).dy - tester.getTopLeft(find.text('tart')).dy;
    await showWidget(tester, row);
    expect(gap(), 0);
    await tester.tap(find.text('tart'));
    expect(taps, 1);
    await showWidget(tester, row, size: const Size(350, 600));
    expect(gap(), greaterThan(30));
  });

  testWidgets('a long answer of a row ends where a short one does', (tester) async {
    final answer = 'registry ' * 20;
    TextAlign? align() => tester.widget<Text>(find.text(answer)).textAlign;
    await showWidget(tester, AppRow(title: 'Network', value: answer));
    expect(align(), TextAlign.end);
    await showWidget(
      tester,
      AppRow(title: 'Network', value: answer),
      size: const Size(350, 600),
    );
    expect(align(), isNull, reason: 'under the name it starts where the name does');
  });

  group('sheet', () {
    Future<void> openSheet(WidgetTester tester, Size size) async {
      await showWidget(
        tester,
        Builder(
          builder: (context) => AppButton(
            'Open',
            onPressed: () => showSheet<void>(
              context,
              (context) => AppSheet(
                title: 'New Task',
                subtitle: 'Runs on its own.',
                actions: [AppButton('Cancel', onPressed: () => Navigator.pop(context))],
                children: const [TextField()],
              ),
            ),
          ),
        ),
        size: size,
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    testWidgets('changes its shape with the window and keeps what was typed', (tester) async {
      await openSheet(tester, const Size(1000, 700));
      await tester.enterText(find.byType(TextField), 'nightly');
      final sheet = find.ancestor(of: find.text('New Task'), matching: find.byType(Material)).first;
      expect(tester.getSize(sheet).width, 600);
      expect(find.byTooltip('Back'), findsNothing);
      await resize(tester, const Size(350, 500));
      expect(tester.getSize(sheet), const Size(350, 500));
      expect(find.text('nightly'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('New Task'), findsNothing);
    });

    testWidgets('closes with Escape, not with a click beside it', (tester) async {
      await openSheet(tester, const Size(1000, 700));
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text('New Task'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('New Task'), findsNothing);
    });
  });

  testWidgets('a job shows its output, can be stopped, and then goes away', (tester) async {
    final client = FakeJobsClient(FakeConnection())..output[JobKind.reset] = ['one', 'two', 'three'];
    final jobs = JobsController(client);
    addTearDown(jobs.dispose);
    await showWidget(tester, ChangeNotifierProvider.value(value: jobs, child: const JobPanel(#here)));
    expect(find.byType(CodeBox), findsNothing);
    await jobs.start(#here, const JobRequest(JobKind.reset));
    await tester.pump();
    expect(find.text('one'), findsOneWidget);
    expect(find.text('Working…'), findsOneWidget);
    client.connection.failure = const DaemonNotRunning();
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('No news from it'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't stop it"), findsOneWidget);
    await tester.tap(find.text('OK'));
    client.connection.failure = null;
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Cancelled.'), findsOneWidget);
    await tester.tap(find.text('Dismiss'));
    await tester.pump();
    expect(find.text('Cancelled.'), findsNothing);
  });

  testWidgets('a job says how it ended', (tester) async {
    final client = FakeJobsClient(FakeConnection())..errors[JobKind.reset] = 'no space';
    final jobs = JobsController(client);
    addTearDown(jobs.dispose);
    await showWidget(
      tester,
      ChangeNotifierProvider.value(
        value: jobs,
        child: const Column(children: [JobPanel(#good), JobPanel(#bad)]),
      ),
    );
    await jobs.start(#good, const JobRequest(JobKind.buildImage));
    await jobs.start(#bad, const JobRequest(JobKind.reset));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Done.'), findsWidgets);
    expect(find.text('It failed: no space'), findsOneWidget);
  });

  testWidgets('a page watches while it is shown, and says what is wrong with the connection', (tester) async {
    final client = FakeHostClient(FakeConnection());
    final host = HostController(client);
    addTearDown(host.dispose);
    await showWidget(
      tester,
      MultiProvider(
        providers: [
          // The banners offer to start or restart the daemon.
          Provider(create: (_) => FakeKinhinClient(DemoFleet.running)),
          ChangeNotifierProvider(create: (context) => FleetController(context.read<FakeKinhinClient>())),
          ChangeNotifierProvider(
            create: (context) {
              final client = context.read<FakeKinhinClient>();
              final preferences = AppPreferences(MemoryPreferencesStore());
              return SettingsController(client.settings, JobsController(client.jobs), preferences, const []);
            },
          ),
          ChangeNotifierProvider(create: (context) => DaemonController(context.read(), context.read())),
        ],
        child: WhileShown(
          controllers: [host],
          child: ListenableBuilder(
            listenable: host,
            builder: (context, _) =>
                Column(children: connectionBanners(context, [host], widthClass: WidthClass.regular)),
          ),
        ),
      ),
    );
    expect(find.text('Connecting…'), findsOneWidget);
    await tester.pump();
    expect(find.text('Connecting…'), findsNothing);
    client.connection.failure = const DaemonNotRunning();
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();
    expect(find.textContaining("the daemon isn't running"), findsOneWidget);
    client.connection.failure = const DaemonTooOld();
    void become(AppLifecycleState state) => tester.binding.handleAppLifecycleStateChanged(state);
    become(AppLifecycleState.inactive);
    become(AppLifecycleState.hidden);
    await tester.pump(const Duration(minutes: 2));
    expect(find.textContaining("the daemon isn't running"), findsOneWidget);
    become(AppLifecycleState.inactive);
    become(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Update the daemon'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a card has its badges under the title', (tester) async {
    await showWidget(
      tester,
      const AppCard(
        widthClass: WidthClass.narrow,
        title: 'Docker',
        subtitle: 'Linux jobs',
        badges: [AppBadge('ready'), AppBadge('default')],
      ),
    );
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('ready'), greaterThan(tester.getBottomLeft(find.text('Docker')).dy));
    expect(top('Linux jobs'), greaterThan(tester.getBottomLeft(find.text('default')).dy));
  });

  test('two pages share a poll, and the second starts before the first stops', () async {
    final host = HostController(FakeHostClient(FakeConnection()));
    addTearDown(host.dispose);
    host
      ..startPolling()
      ..startPolling()
      ..stopPolling();
    await pumpEventQueue();
    expect(host.isPolling, isTrue);
    host.stopPolling();
    expect(host.isPolling, isFalse);
  });

  testWidgets('a page can fill the height, and keep a bar in view', (tester) async {
    await showWidget(
      tester,
      const SizedBox(
        height: 600,
        child: PageLayout(
          widthClass: WidthClass.regular,
          title: 'Logs',
          subtitle: 'What the daemon wrote',
          body: Placeholder(),
          footer: SizedBox(height: 40, child: Text('Apply')),
        ),
      ),
    );
    expect(find.text('What the daemon wrote'), findsOneWidget);
    expect(tester.getBottomLeft(find.text('Apply')).dy, lessThanOrEqualTo(576));
    expect(tester.getSize(find.byType(Placeholder)).height, greaterThan(400));
  });

  testWidgets('a copy button copies and says so for a moment', (tester) async {
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await showWidget(
      tester,
      const Row(
        children: [
          CopyButton('go@1.27', name: 'go'),
          CopyButton('x', label: 'Take'),
        ],
      ),
    );
    expect(find.text('Take'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Copy go'));
    await tester.pump();
    expect(copied, 'go@1.27');
    expect(find.text('Copied'), findsOneWidget);
    await tester.tap(find.text('Copied'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.text('Copied'), findsNothing);
    // Closing the page in between is no error.
    await tester.tap(find.text('Take'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a link opens in the browser, or shows its address', (tester) async {
    final desktop = FakeDesktop();
    await showWidget(
      tester,
      Provider<Desktop>.value(value: desktop, child: const LinkText('Docs', 'https://example.com/docs')),
    );
    await tester.tap(find.text('Docs'));
    await tester.pumpAndSettle();
    expect(desktop.opened, ['https://example.com/docs']);
    expect(find.byType(Dialog), findsNothing);
    desktop.canOpen = false;
    await tester.tap(find.text('Docs'));
    await tester.pumpAndSettle();
    expect(find.text('https://example.com/docs'), findsOneWidget);
  });

  testWidgets('a question is red only when the answer destroys something', (tester) async {
    for (final kind in const [ButtonKind.danger, ButtonKind.primary]) {
      late BuildContext page;
      await showWidget(
        tester,
        Builder(
          builder: (context) {
            page = context;
            return const SizedBox();
          },
        ),
      );
      final answer = kind == ButtonKind.danger
          ? confirmDanger(page, title: 'Go?', message: '', confirm: 'Go')
          : confirmDanger(page, title: 'Go?', message: '', confirm: 'Go', kind: kind);
      await tester.pumpAndSettle();
      expect(tester.widget<AppButton>(find.widgetWithText(AppButton, 'Go')).kind, kind);
      await tester.tap(find.text('Go'));
      await tester.pumpAndSettle();
      expect(await answer, isTrue);
    }
  });

  testWidgets('a narrow page says what it is for, though the header has its title', (tester) async {
    await showWidget(
      tester,
      const SizedBox(
        height: 500,
        child: PageLayout(widthClass: WidthClass.narrow, title: 'Logs', subtitle: 'What the daemon wrote'),
      ),
      size: const Size(350, 500),
    );
    expect(find.text('Logs'), findsNothing);
    expect(find.text('What the daemon wrote'), findsOneWidget);
  });

  testWidgets('a dialog can hold controls and needs no message', (tester) async {
    await showWidget(
      tester,
      Builder(
        builder: (context) => AppButton(
          'Open',
          onPressed: () => showAppDialog<void>(
            context,
            (context) => AppDialog(
              title: 'Pick one',
              buttons: [AppButton('Done', onPressed: () => Navigator.pop(context))],
              children: const [Text('A choice')],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('A choice'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('A choice'), findsNothing);
  });

  testWidgets('a button keeps the place of the keyboard while it is disabled', (tester) async {
    late StateSetter update;
    var busy = false;
    final pressed = <String>[];
    await showWidget(
      tester,
      StatefulBuilder(
        builder: (context, setState) {
          update = setState;
          return Column(
            children: [
              AppButton('Cancel', onPressed: () => pressed.add('cancel')),
              AppButton('Save', onPressed: busy ? null : () => pressed.add('save')),
            ],
          );
        },
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(pressed, ['save']);
    update(() => busy = true);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(pressed, ['save']);
    update(() => busy = false);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(pressed, ['save', 'save']);
  });

  testWidgets('a button that has the keyboard has a ring', (tester) async {
    await showWidget(
      tester,
      Column(
        children: [for (final kind in ButtonKind.values) AppButton(kind.name, kind: kind, onPressed: () {})],
      ),
    );
    const colors = KinhinColors.light;
    for (final kind in ButtonKind.values) {
      BorderSide side() =>
          (tester
                      .widget<Material>(
                        find.descendant(of: find.widgetWithText(AppButton, kind.name), matching: find.byType(Material)),
                      )
                      .shape!
                  as OutlinedBorder)
              .side;
      expect(side().width, lessThan(2));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(side(), BorderSide(color: kind == ButtonKind.primary ? colors.text : colors.accentText, width: 2));
    }
  });

  testWidgets('a segment that has the keyboard has a ring, and a box that has it is lit', (tester) async {
    await showWidget(
      tester,
      Column(
        children: [
          AppSegments(value: 1, options: const {1: 'One', 2: 'Two'}, onChanged: (_) {}),
          ChoiceBox(selected: false, onTap: () {}, child: const Text('Box')),
        ],
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final segment = tester.widget<Material>(
      find.descendant(of: find.widgetWithText(TextButton, 'One'), matching: find.byType(Material)),
    );
    expect((segment.shape! as OutlinedBorder).side, BorderSide(color: KinhinColors.light.accentText, width: 2));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final box = tester.element(find.text('Box')).findAncestorWidgetOfExactType<Material>()!;
    expect(box.color, KinhinColors.light.surface, reason: 'the light is drawn on the box, not behind it');
  });

  testWidgets('the light of a control is drawn on its card, not behind it', (tester) async {
    await showWidget(
      tester,
      AppCard(
        title: 'Card',
        widthClass: WidthClass.regular,
        children: [
          AppCheckbox('Tick', value: false, onChanged: (_) {}),
          AppSelect(label: 'Select', value: 1, options: const {1: 'One'}, onChanged: (_) {}),
        ],
      ),
    );
    for (final name in const ['Tick', 'One']) {
      final under = tester.element(find.text(name)).findAncestorWidgetOfExactType<Material>()!;
      expect(under.color, KinhinColors.light.surface, reason: name);
    }
    expect(find.ancestor(of: find.text('One'), matching: find.byType(Ink)), findsOneWidget);
  });

  testWidgets('Enter leaves the keyboard in the field', (tester) async {
    final entered = <String>[];
    await showWidget(
      tester,
      Column(
        children: [
          AppTextField(label: 'First', value: 'a', onChanged: (_) {}, onSubmitted: entered.add),
          AppTextField(label: 'Second', value: 'b', onChanged: (_) {}),
        ],
      ),
    );
    await tester.tap(find.byType(TextField).first);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(entered, ['a']);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField).last).focusNode!.hasFocus, isTrue);
  });

  testWidgets('the mark of the keyboard shows only while the keyboard is used', (tester) async {
    await showWidget(tester, FocusMarks(child: AppButton('Save', onPressed: () {})));
    FocusHighlightMode mode() => FocusManager.instance.highlightMode;
    await tester.tap(find.text('Save'));
    expect(mode(), FocusHighlightMode.touch);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    expect(mode(), FocusHighlightMode.touch, reason: 'typing is not walking');
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    expect(mode(), FocusHighlightMode.traditional);
    await tester.tap(find.text('Save'));
    expect(mode(), FocusHighlightMode.touch);
    await tester.pumpWidget(const SizedBox());
    expect(FocusManager.instance.highlightStrategy, FocusHighlightStrategy.automatic);
  });

  testWidgets('controls in a grid get more room with larger text', (tester) async {
    Future<double> width(double textScale) async {
      await showWidget(
        tester,
        size: const Size(400, 600),
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: const FieldGrid(minWidth: 120, children: [Text('a'), Text('b'), Text('c')]),
        ),
      );
      return tester.getSize(find.ancestor(of: find.text('a'), matching: find.byType(SizedBox)).first).width;
    }

    expect(await width(1), lessThan(130));
    expect(await width(2), greaterThan(390));
  });

  testWidgets('a wide badge goes under the name of a row, where large text leaves no room', (tester) async {
    Future<double> widthOfName(double textScale) async {
      await showWidget(
        tester,
        size: const Size(300, 600),
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: const AppRow(title: 'Fleet-wide isolation:', trailing: AppBadge('nicht gesetzt')),
        ),
      );
      return tester.getSize(find.text('Fleet-wide isolation:')).width / textScale;
    }

    final width = await widthOfName(1);
    expect(tester.getTopLeft(find.text('nicht gesetzt')).dx, greaterThan(150));
    expect(await widthOfName(2), greaterThan(width * 0.6));
    expect(
      tester.getTopLeft(find.text('nicht gesetzt')).dy,
      greaterThan(tester.getTopLeft(find.byType(Text).first).dy),
    );
  });

  testWidgets('a path and an English reason keep their direction beside Arabic', (tester) async {
    await showWidget(
      tester,
      const Directionality(
        textDirection: TextDirection.rtl,
        child: Column(
          children: [
            AppRow(title: 'docker', lines: ['/usr/bin/docker', 'مثبت /usr/bin 8 GB warning+'], value: 'installed.'),
            CodeBox('projects:'),
          ],
        ),
      ),
    );
    final path = tester.widget<Text>(find.text('/usr/bin/docker'));
    expect((path.textDirection, path.textAlign), (TextDirection.ltr, TextAlign.right));
    expect(tester.widget<Text>(find.text('installed.')).textAlign, TextAlign.left);
    // Within an Arabic sentence only the part itself does.
    final sentence = tester.widget<Text>(find.text('مثبت \u2066/usr/bin\u2069 \u20668 GB\u2069 \u2066warning+\u2069'));
    expect(sentence.textDirection, isNull);
    expect(tester.getTopLeft(find.text('projects:')).dx, lessThan(50), reason: 'code starts at the left');
  });

  testWidgets('a row needs more room to keep its buttons beside larger text', (tester) async {
    Future<bool> isBeside(double textScale) async {
      await showWidget(
        tester,
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: AppRow(
            title: 'slack-ops',
            buttons: [AppButton('Test', onPressed: () {})],
          ),
        ),
      );
      return tester.getTopLeft(find.text('Test')).dx > tester.getTopRight(find.text('slack-ops')).dx;
    }

    expect(await isBeside(1), isTrue);
    expect(await isBeside(2), isFalse);
  });
}
