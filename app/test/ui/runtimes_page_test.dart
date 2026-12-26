import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/demo_config.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/desktop/fake_desktop.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/models/runtimes/runtime_settings.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/background_job.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/app_card.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/components/choices.dart';
import 'package:kinhin_app/ui/components/fields.dart';
import 'package:kinhin_app/ui/pages/runtimes/add_route_sheet.dart';
import 'package:kinhin_app/ui/pages/runtimes/commit_field.dart';
import 'package:kinhin_app/ui/pages/runtimes/setting_box.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_driver.dart';

Finder _button(String label) => find.widgetWithText(AppButton, label);

/// [finder] in the card with [title].
Finder _inCard(String title, Finder finder) => find.descendant(
  of: find.ancestor(of: find.text(title), matching: find.byType(AppCard)),
  matching: finder,
);

/// [finder] in the box with [title].
Finder _inBox(String title, Finder finder) => find.descendant(
  of: find.ancestor(of: find.text(title), matching: find.byType(SettingBox)),
  matching: finder,
);

Finder _field(String label) => find.byWidgetPredicate(
  (widget) => widget is AppTextField && (widget.label == label || widget.semanticLabel == label),
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.tap(finder.first);
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, Finder field, String text, {bool enter = true}) async {
  await tester.ensureVisible(field);
  await tester.enterText(find.descendant(of: field, matching: find.byType(TextField)), text);
  await tester.pump();
  if (enter) await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

/// Chooses [option] in the select that shows [current].
Future<void> _choose(WidgetTester tester, Finder current, String option) async {
  await _tap(tester, current);
  await tester.ensureVisible(find.text(option).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

Future<void> _finishJob(WidgetTester tester) async {
  for (var second = 0; second < 4; second++) {
    await tester.pump(const Duration(seconds: 1));
  }
  await tester.pumpAndSettle();
}

void main() {
  late FakeKinhinClient client;
  late FakeDesktop desktop;

  setUp(() {
    client = FakeKinhinClient(DemoFleet.running);
    desktop = FakeDesktop();
  });

  Future<void> open(WidgetTester tester, {Size size = const Size(1000, 900)}) async {
    await openApp(tester, client, size: size, desktop: desktop);
    await goTo(tester, Section.runtimes);
  }

  Future<Config> config() async => (await client.config.read()).config!;

  void change(void Function(Map<String, Object?> settings) edit) {
    final settings = demoConfig();
    edit(settings);
    client.config.settings = settings;
  }

  testWidgets('shows the fleet, the split, each runtime and the routes', (tester) async {
    await open(tester);
    for (final text in const [
      'Fleet capacity',
      'Keep free for your Mac',
      'Split between runtimes',
      'macOS (Tart)',
      'Host (this Mac)',
      'unisolated',
      'More images',
      'Pools',
      'image: kinhin-big:latest',
      "Docker Desktop isn't running.",
      'Routes',
      'acme/web@Release Build',
      'No unapplied changes',
    ]) {
      expect(find.text(text), findsAtLeast(1), reason: text);
    }
    expect(find.textContaining('8 vCPU · 16 GB · at most 2 at once · min idle 1 · Docker '), findsOneWidget);
  });

  testWidgets('a machine without macOS has no cards for Mac runtimes', (tester) async {
    client.host.system = HostSystem.linux;
    change((settings) => settings['runtimes'] = <String, Object?>{});
    await open(tester, size: const Size(1800, 1000));
    expect(find.text('Host (this machine)'), findsOneWidget);
    expect(find.text('Keep free for this machine'), findsOneWidget);
    expect(find.text('Host (this Mac)'), findsNothing);
    expect(find.byType(AppSwitch), findsOneWidget);
    expect(find.textContaining('your Mac'), findsNothing);
    expect(
      find.text("Only one runtime is enabled, so there's nothing to split. Enable another to share capacity."),
      findsOneWidget,
    );
    expect(find.text('Unmatched jobs → Docker'), findsOneWidget);
    await _tap(tester, _button('Add Route…'));
    await _choose(
      tester,
      find.descendant(of: find.byType(AppSelect<RuntimeId>), matching: find.text('Docker')),
      'Host',
    );
    expect(
      find.text(
        "Host only: run this repo's code directly on this machine, unisolated. Such a job can read kinhin's tokens, "
        'and use Docker if your user can.',
      ),
      findsOneWidget,
    );
    await _type(tester, _field('Repository or workflow pattern'), 'a/b');
    expect(find.textContaining('directly on this machine with your privileges'), findsOneWidget);
  });

  group('host mode on Linux', () {
    setUp(() {
      client.host.system = HostSystem.linux;
      change((settings) => settings['runtimes'] = <String, Object?>{});
    });

    final consent = find.widgetWithText(
      AppCheckbox,
      "Host only: run this repo's code directly on this machine, unisolated. "
      "Such a job can read kinhin's tokens, and use Docker if your user can.",
    );

    Future<void> chooseHost(WidgetTester tester) => _choose(
      tester,
      find.descendant(of: find.byType(AppSelect<RuntimeId>), matching: find.text('Docker')).last,
      'Host',
    );

    testWidgets('is off until a route with consent is added, and the consent is never ticked', (tester) async {
      await open(tester);
      expect(_inCard('Host (this machine)', find.text('unisolated')), findsOneWidget);
      expect(_inCard('Host (this machine)', find.byType(AppSwitch)), findsNothing);
      expect(_inCard('Host (this machine)', find.textContaining("can read kinhin's tokens")), findsOneWidget);
      await _tap(tester, _button('Add Route…'));
      expect(consent, findsNothing, reason: 'Docker comes first');
      await _type(tester, _field('Repository or workflow pattern'), 'acme/ios', enter: false);
      await chooseHost(tester);
      expect(tester.widget<AppCheckbox>(consent).value, isFalse);
      expect(tester.widget<AppButton>(_button('Add')).onPressed, isNull);
      await _tap(tester, consent);
      await _tap(tester, _button('Add'));
      final route = (await config()).runtimes!.routes!.single;
      expect((route.pattern, route.runtime?.raw, route.consent), ('acme/ios', 'host', true));
      expect(_inCard('Routes', find.text('Host · unisolated')), findsOneWidget);
      // The next route starts without it.
      await _tap(tester, _button('Add Route…'));
      await chooseHost(tester);
      expect(tester.widget<AppCheckbox>(consent).value, isFalse);
    });

    testWidgets('is not offered by a daemon that does not have it', (tester) async {
      client.host.hasHostMode = false;
      await open(tester);
      expect(find.text('Host (this machine)'), findsNothing);
      await _tap(tester, _button('Add Route…'));
      await _tap(tester, find.descendant(of: find.byType(AppSelect<RuntimeId>), matching: find.text('Docker')).last);
      expect(find.text('Host'), findsNothing);
    });

    testWidgets('is not what is left when no runtime is on', (tester) async {
      client.host.hasHostMode = false;
      change((settings) => (settings['docker']! as Map)['enabled'] = false);
      await open(tester);
      await _tap(tester, _button('Add Route…'));
      await _type(tester, _field('Repository or workflow pattern'), 'acme/ios');
      expect(consent, findsNothing);
      expect(find.text('No runtime is set up yet. Set one up in Runtimes.'), findsOneWidget);
      expect(tester.widget<AppButton>(_button('Add')).onPressed, isNull);
    });

    testWidgets('never takes the jobs without a route', (tester) async {
      change(
        (settings) => settings['runtimes'] = {
          'budget': {'docker': 0.5, 'host': 0.5},
        },
      );
      await open(tester);
      expect(_inCard('Routes', find.byType(AppSelect<RuntimeId>)), findsNothing);
      expect(find.text('Unmatched jobs → Docker'), findsOneWidget);
    });
  });

  group('capacity', () {
    testWidgets('changes wait through a resize, a poll and another page, until Apply', (tester) async {
      await open(tester);
      await _tap(tester, find.byTooltip('Most VMs at once: more'));
      await _tap(tester, find.text('Resume on its own once the queue is empty'));
      const pending = '2 unapplied changes — Apply restarts the fleet if needed.';
      expect(find.text(pending), findsOneWidget);
      expect(find.text('Instance counts update once you Apply'), findsOneWidget);
      await resize(tester, const Size(400, 700));
      expect(find.text(pending), findsOneWidget);
      await tester.pump(const Duration(seconds: 20));
      await goTo(tester, Section.fleet);
      await goTo(tester, Section.runtimes);
      expect(find.text(pending), findsOneWidget);
      expect((await config()).maxRunners, 6);
      await _tap(tester, _button('Apply'));
      expect(find.text('Applied ✓'), findsOneWidget);
      expect(((await config()).maxRunners, (await config()).autoResume), (7, false));
      await _tap(tester, find.byTooltip('Most VMs at once: more'));
      await _tap(tester, _button('Revert'));
      expect(find.text('No unapplied changes'), findsOneWidget);
    });

    testWidgets('Return applies, but not from behind a sheet or the open navigation', (tester) async {
      await open(tester);
      await _tap(tester, find.byTooltip('Most VMs at once: more'));
      await _tap(tester, _button('Add Route…'));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await resize(tester, const Size(400, 700));
      await _tap(tester, find.byTooltip('Open navigation'));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect((await config()).maxRunners, 6);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect((await config()).maxRunners, 7);
    });

    testWidgets('says why Apply was refused, or cannot be', (tester) async {
      await open(tester);
      client.config.check = (_) => 'max_runners is too high';
      await _tap(tester, find.byTooltip('Most VMs at once: more'));
      await _tap(tester, _button('Apply'));
      expect(find.text('Not applied — max_runners is too high'), findsOneWidget);
      await _tap(tester, _button('Revert'));
      await _tap(tester, _inCard('Docker', find.byTooltip('Keep idle: more')));
      await _tap(tester, _inCard('Docker', find.byTooltip('Keep idle: more')));
      expect(find.text('Exceeds most at once (3)'), findsOneWidget);
      expect(find.text('Not applied — Docker: Exceeds most at once (3)'), findsOneWidget);
      expect(tester.widget<AppButton>(_button('Apply')).onPressed, isNull);
    });

    testWidgets('several jobs per VM explain what strict isolation does', (tester) async {
      await open(tester);
      await _tap(tester, find.byTooltip('Jobs per VM: more'));
      expect(find.textContaining('Held at 1:'), findsOneWidget);
    });

    testWidgets('a floor above the pool shows at the pool', (tester) async {
      change((settings) => ((settings['container']! as Map)['pools'] as Map)['big'] = {'min_idle': 5});
      await open(tester);
      await _tap(tester, find.byTooltip('Most VMs at once: less'));
      await _tap(tester, find.byTooltip('Most VMs at once: less'));
      expect(find.text('Exceeds most VMs at once (4)'), findsOneWidget);
      expect(find.text('Not applied — big: Exceeds most VMs at once (4)'), findsOneWidget);
    });
  });

  group('split', () {
    Finder slider(int index) => find.byType(Slider).at(index);
    double share(WidgetTester tester, int index) => tester.widget<Slider>(slider(index)).value;

    testWidgets('sliders, locks and typed numbers move the shares', (tester) async {
      await open(tester, size: const Size(1200, 900));
      await tester.ensureVisible(slider(2));
      await tester.pumpAndSettle();
      await tester.drag(slider(2), const Offset(30, 0));
      await tester.pumpAndSettle();
      expect(share(tester, 2), greaterThan(0.2));
      expect((await config()).runtimes!.budget!['docker'], share(tester, 2));
      await _type(tester, _field('Docker budget percent'), '40');
      expect((await config()).runtimes!.budget!['docker'], 0.4);
      await _tap(tester, _button('Lock').at(2));
      expect(tester.widget<Slider>(slider(2)).onChanged, isNull);
      await _type(tester, _field('macOS (Tart) budget percent'), '90');
      expect(find.text('Capped at 60% — Docker is locked.'), findsOneWidget);
      await _tap(tester, _button('Unlock'));
      expect(find.textContaining('Capped at'), findsNothing);
    });

    testWidgets('names every lock that holds a share back', (tester) async {
      change((settings) {
        final runtimes = settings['runtimes']! as Map;
        runtimes['budget'] = {'tart': 0.3, 'appleContainer': 0.3, 'docker': 0.2, 'host': 0.2};
      });
      await open(tester);
      await _tap(tester, _button('Lock'));
      await _tap(tester, _button('Lock'));
      await _type(tester, _field('Docker budget percent'), '80');
      expect(find.text('Capped at 40% — macOS (Tart), Linux (Apple container) are locked.'), findsOneWidget);
    });

    testWidgets('a screen reader can lock a share', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester);
      tester.semantics.tap(find.semantics.byLabel('Lock Docker share'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Unlock Docker share'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a refusal puts the shares back and says why', (tester) async {
      await open(tester);
      client.config.check = (_) => 'no';
      await _type(tester, _field('Docker budget percent'), '40');
      expect(find.text('Not applied — no'), findsOneWidget);
      expect(share(tester, 2), 0.2);
    });

    testWidgets('a route to a runtime without room says so', (tester) async {
      await open(tester);
      await _type(tester, _field('Linux (Apple container) budget percent'), '0');
      expect(find.textContaining('has a cap of 0 at this split — 1 route'), findsOneWidget);
    });
  });

  group('routes', () {
    testWidgets('say what is a workflow and what has nothing around it', (tester) async {
      await open(tester);
      expect(_inCard('Routes', find.text('(workflow)')), findsOneWidget);
      expect(_inCard('Routes', find.text('Host · unisolated')), findsOneWidget);
      await resize(tester, const Size(350, 3000));
      expect(_inCard('Routes', find.text('(workflow)')), findsOneWidget);
      expect(_inCard('Routes', find.text('Host')), findsOneWidget);
      expect(_inCard('Routes', find.text('unisolated')), findsOneWidget);
    });

    testWidgets('are added and removed', (tester) async {
      await open(tester);
      await _tap(tester, _button('Add Route…'));
      await _type(tester, _field('Repository or workflow pattern'), 'acme/api');
      expect(find.text("A route for 'acme/api' already exists."), findsOneWidget);
      await _type(tester, _field('Repository or workflow pattern'), 'acme/new', enter: false);
      await _choose(
        tester,
        find.descendant(of: find.byType(AppSelect<RuntimeId>), matching: find.text('macOS (Tart)')).last,
        'Host',
      );
      expect(find.textContaining('directly on your Mac with your privileges'), findsOneWidget);
      await _tap(tester, find.text("Host only: run this repo's code directly on my Mac, unisolated"));
      await _tap(tester, _button('Add'));
      final added = (await config()).runtimes!.routes!.last;
      expect((added.pattern, added.runtime?.raw, added.consent), ('acme/new', 'host', true));
      expect(find.text('Add Route'), findsNothing);
      for (var left = 4; left > 0; left--) {
        await _tap(tester, _inCard('Routes', _button('Remove')));
      }
      expect(find.text('No routes — every job uses the default pool.'), findsOneWidget);
    });

    testWidgets('one that was just added is not called a second one while the sheet goes', (tester) async {
      await open(tester);
      await _tap(tester, _button('Add Route…'));
      await _type(tester, _field('Repository or workflow pattern'), 'acme/new', enter: false);
      await tester.tap(_button('Add'));
      for (var frame = 0; frame < 20; frame++) {
        await tester.pump(const Duration(milliseconds: 10));
        expect(find.textContaining('already exists'), findsNothing);
      }
      await tester.pumpAndSettle();
      expect((await config()).runtimes!.routes!.last.pattern, 'acme/new');
    });

    testWidgets('Enter adds, and a refusal keeps the sheet', (tester) async {
      await open(tester);
      await _tap(tester, _button('Add Route…'));
      client.config.check = (_) => 'bad pattern';
      await _type(tester, _field('Repository or workflow pattern'), 'acme/new');
      expect(find.text("Couldn't update the routing config"), findsOneWidget);
      expect(find.text('bad pattern'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Add Route'), findsOneWidget);
      await _tap(tester, _button('Cancel'));
      expect(find.text('Add Route'), findsNothing);
    });

    testWidgets('the default runtime and the labels are saved at once', (tester) async {
      await open(tester);
      await _choose(tester, _inCard('Routes', find.byType(AppSelect<RuntimeId>)), 'Docker');
      expect((await config()).runtimes!.default_!.raw, 'docker');
      await _type(tester, _field('Fleet base labels (every runner)'), 'a, b');
      await _type(tester, _field('Container extra labels'), '', enter: false);
      await _tap(tester, _field('Fleet base labels (every runner)'));
      expect((await config()).labels!.map((label) => label?.value), ['a', 'b']);
      expect((await config()).container!.labels, isNull);
    });
  });

  group('runtimes', () {
    Finder switchOf(String runtime) =>
        find.byWidgetPredicate((widget) => widget is AppSwitch && widget.label == 'Enable $runtime pool');

    testWidgets('switch off and on, unless something needs them', (tester) async {
      await open(tester);
      expect(tester.widget<AppSwitch>(switchOf('macOS (Tart)')).onChanged, isNull);
      await _tap(tester, switchOf('Docker'));
      expect((await config()).docker!.enabled, isFalse);
      expect(find.text('Architecture'), findsNothing);
      await _tap(tester, switchOf('Docker'));
      expect((await config()).docker!.enabled, isTrue);
    });

    testWidgets('a missing tool holds its switch back', (tester) async {
      change(
        (settings) => settings
          ..remove('docker')
          ..remove('container')
          ..['runtimes'] = {'default': 'tart'},
      );
      client.runtimes
        ..installed.remove(RuntimeId.docker)
        ..installed.remove(RuntimeId.appleContainer);
      await open(tester);
      expect(find.byTooltip("Docker isn't installed — optional."), findsOneWidget);
      expect(find.byTooltip('Install Apple container to turn this on.'), findsOneWidget);
    });

    testWidgets('Docker is opened, or the app says that it cannot', (tester) async {
      await open(tester);
      desktop.canOpen = false;
      await _tap(tester, _button('Open Docker'));
      expect(find.text("Couldn't open Docker"), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      desktop.canOpen = true;
      client.runtimes.dockerRunning = true;
      await _tap(tester, _button('Open Docker'));
      expect(desktop.opened, ['/Applications/Docker.app', '/Applications/Docker.app']);
      expect(_button('Open Docker'), findsNothing);
    });

    testWidgets('the container service is started', (tester) async {
      client.runtimes.containerServiceRunning = false;
      await open(tester);
      expect(find.text("installed, but its service isn't running"), findsOneWidget);
      client.connection.failOnce = const DaemonRefused('no kernel');
      await _tap(tester, _button('Start service'));
      expect(find.text("Couldn't start the container service"), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await _tap(tester, _button('Start service'));
      expect(find.text('installed ✓ · service running'), findsOneWidget);
    });

    testWidgets('Docker has an architecture', (tester) async {
      await open(tester);
      await _choose(tester, find.text('arm64 (native)'), 'amd64 (emulated)');
      expect((await config()).docker!.platform, 'linux/amd64');
      expect(find.textContaining('runs under emulation'), findsOneWidget);
      await _choose(tester, find.text('amd64 (emulated)'), 'arm64 (native)');
      expect((await config()).docker!.platform, isNull);
    });

    testWidgets('Docker on a machine with an Intel processor emulates arm64', (tester) async {
      desktop.architecture = 'amd64';
      client.host.system = HostSystem.linux;
      await open(tester);
      await _choose(tester, find.text('amd64 (native)'), 'arm64 (emulated)');
      expect((await config()).docker!.platform, 'linux/arm64');
      expect(find.textContaining('linux/arm64 runs under emulation (QEMU) on this machine.'), findsOneWidget);
      expect(find.textContaining('Prefer linux/amd64 unless a job needs arm64.'), findsOneWidget);
      expect(find.textContaining('Rosetta'), findsNothing);
      await _choose(tester, find.text('arm64 (emulated)'), 'amd64 (native)');
      expect((await config()).docker!.platform, isNull);
    });

    testWidgets('Docker on a Windows PC has Windows containers', (tester) async {
      desktop.architecture = 'amd64';
      client.host.system = HostSystem.windows;
      await open(tester);
      await _choose(tester, find.text('amd64 (native)'), 'Windows (amd64)');
      final windows = (await config()).docker!;
      expect((windows.platform, windows.image?.value, windows.baseImage), ('windows/amd64', 'kinhin-ci-windows', null));
      expect(find.textContaining('isolation: strict refuses them'), findsOneWidget);
      expect(find.textContaining('runs under emulation'), findsNothing);

      await _choose(tester, find.textContaining('Windows Server Core 2022'), 'Windows Server Core 2025');
      expect((await config()).docker!.baseImage?.value, 'mcr.microsoft.com/windows/servercore:ltsc2025');

      await _choose(tester, find.text('Windows (amd64)'), 'amd64 (native)');
      final linux = (await config()).docker!;
      expect((linux.platform, linux.image?.value, linux.baseImage), (null, 'kinhin-ci-linux', null));
    });

    testWidgets('an image for Windows containers is rebuilt by its name', (tester) async {
      desktop.architecture = 'amd64';
      client.host.system = HostSystem.windows;
      client.runtimes.builtImages[RuntimeId.docker] = {'kinhin-ci-windows'};
      change((settings) => settings['docker'] = {'platform': 'windows/amd64', 'image': 'kinhin-ci-windows'});
      await open(tester);
      await _tap(tester, _inCard('Docker', _button('Rebuild image…')));
      expect(find.text('Rebuild image “kinhin-ci-windows”?'), findsOneWidget);
    });

    testWidgets("Microsoft's own image is pulled, not built", (tester) async {
      desktop.architecture = 'amd64';
      client.host.system = HostSystem.windows;
      change(
        (settings) =>
            settings['docker'] = {'platform': 'windows/amd64', 'image': 'mcr.microsoft.com/windows/server:ltsc2022'},
      );
      await open(tester);
      expect(find.text('docker pull mcr.microsoft.com/windows/server:ltsc2022'), findsOneWidget);
      expect(_inCard('Docker', _button('Rebuild image…')), findsNothing);
      expect(find.text('Rebuild the Docker image after changing architecture.'), findsNothing);
    });

    testWidgets('Docker on a Windows PC with an arm64 processor has none', (tester) async {
      client.host.system = HostSystem.windows;
      await open(tester);
      await _tap(tester, find.text('arm64 (native)'));
      expect(find.text('Windows (amd64)'), findsNothing);
    });
  });

  group('installing', () {
    setUp(() => client.runtimes.installed.clear());

    testWidgets('Tart, with its image', (tester) async {
      client.runtimes.missingTartPath = '/x/tart';
      await open(tester);
      expect(find.text('tart missing'), findsOneWidget);
      expect(find.text('not installed — tart_path: /x/tart does not exist'), findsOneWidget);
      expect(find.text('needs tart first'), findsOneWidget);
      await _tap(tester, _inCard('macOS (Tart)', _button('Install…')));
      expect(find.text('Install tart?'), findsOneWidget);
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
        return null;
      });
      await _tap(tester, _button('Copy Command'));
      expect(copied, 'brew install cirruslabs/cli/tart');
      expect(_button('Copied'), findsOneWidget);
      await _tap(tester, find.text('Download the base image afterwards'));
      client.connection.failOnce = const DaemonRefused('busy');
      await _tap(tester, _button('Install'));
      expect(find.text("Couldn't start the install"), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await _tap(tester, _button('Install'));
      expect(find.text('Install tart?'), findsNothing);
      expect(client.jobs.requests.single.kind, JobKind.installTool);
      await _finishJob(tester);
      expect(client.jobs.requests.last.kind, JobKind.buildImage, reason: 'it follows');
      await _finishJob(tester);
      expect(_inCard('macOS (Tart)', _button('Install…')), findsNothing);
    });

    testWidgets('Docker, in one of several ways', (tester) async {
      await open(tester);
      await _tap(tester, _inCard('Docker', _button('Install…')));
      await _tap(tester, find.text('OrbStack'));
      expect(find.text('A faster, lighter Docker for Mac. Open OrbStack once after installing.'), findsOneWidget);
      await _tap(tester, find.text('Docker Engine'));
      expect(_button('Install'), findsNothing);
      await _tap(tester, _button('Open guide'));
      expect(desktop.opened, ['https://docs.docker.com/engine/install/']);
      await _tap(tester, _button('Cancel'));
      expect(client.jobs.requests, isEmpty);
    });

    testWidgets('by hand, where the app cannot', (tester) async {
      client.jobs.unavailable.addAll(JobKind.values);
      await open(tester);
      await _tap(tester, _inCard('Docker', _button('Install…')));
      expect(find.textContaining("kinhin can't install Docker from the app"), findsOneWidget);
      expect(_button('Install'), findsNothing);
      await _tap(tester, _button('Open guide'));
      expect(desktop.opened, ['https://www.docker.com/products/docker-desktop/']);
      await _tap(tester, _button('Cancel'));
      expect(find.textContaining('kinhin image prepare'), findsNothing, reason: 'first the tool');

      client.runtimes.installed.add(RuntimeId.docker);
      await tester.pump(const Duration(seconds: 16));
      await tester.pumpAndSettle();
      expect(_inCard('Docker', _button('Rebuild image…')), findsNothing);
      expect(find.text('kinhin image prepare --docker'), findsOneWidget);
    });

    testWidgets('without Homebrew leads to Homebrew or to the tool itself', (tester) async {
      client.runtimes.homebrew = false;
      await open(tester);
      final install = _inCard('macOS (Tart)', _button('Install…'));
      await _tap(tester, install);
      expect(find.text("Homebrew isn't installed"), findsOneWidget);
      await _tap(tester, _button('Get Homebrew'));
      await _tap(tester, install);
      await _tap(tester, _button('Download tart'));
      await _tap(tester, install);
      await _tap(tester, _button('Cancel'));
      expect(desktop.opened, ['https://brew.sh', 'https://tart.run/']);
      await _tap(tester, _inCard('Docker', _button('Install…')));
      expect(find.text('This one needs your password, so run it yourself in a terminal.'), findsOneWidget);
      // The others are on offer too, and say what they need first.
      await _tap(tester, find.text('OrbStack'));
      expect(find.textContaining('kinhin installs Docker with Homebrew'), findsOneWidget);
      expect(_button('Install'), findsNothing);
      await _tap(tester, _button('Get Homebrew'));
      expect(desktop.opened.last, 'https://brew.sh');
    });

    testWidgets('that went on while the app was closed is on the page again, and can be cancelled', (tester) async {
      client.jobs.output[JobKind.installTool] = List.filled(50, 'Pouring…');
      await client.jobs.start(const JobRequest(JobKind.installTool, arguments: {'runtime': 'tart'}));
      await open(tester);
      expect(_inCard('macOS (Tart)', find.textContaining('Pouring…')), findsOneWidget);
      expect(tester.widget<AppButton>(_inCard('Docker', _button('Install…'))).onPressed, isNull);
      await _tap(tester, _inCard('macOS (Tart)', _button('Cancel')));
      await _finishJob(tester);
      expect(tester.widget<AppButton>(_inCard('Docker', _button('Install…'))).onPressed, isNotNull);
    });

    testWidgets('that fails shows the command that the daemon names before the one of the offer', (tester) async {
      client.jobs
        ..errors[JobKind.installTool] = 'no network'
        ..commands[JobKind.installTool] = 'brew install tart softnet';
      await open(tester);
      await _tap(tester, _inCard('macOS (Tart)', _button('Install…')));
      await _tap(tester, _button('Install'));
      await _finishJob(tester);
      expect(find.textContaining('You can also run this in Terminal: brew install tart softnet'), findsOneWidget);
    });

    testWidgets('that fails names the command to run by hand', (tester) async {
      client.jobs.errors[JobKind.installTool] = 'brew exited with code 1';
      await open(tester);
      await _tap(tester, _inCard('macOS (Tart)', _button('Install…')));
      await _tap(tester, _button('Install'));
      await _finishJob(tester);
      expect(
        find.text(
          'It failed: brew exited with code 1\n'
          'You can also run this in Terminal: brew install cirruslabs/cli/tart',
        ),
        findsOneWidget,
      );
    });

    testWidgets('is not offered where the tool cannot run', (tester) async {
      client.runtimes.blocked[RuntimeId.appleContainer] = 'needs macOS 26';
      await open(tester);
      expect(find.text('not supported — needs macOS 26'), findsOneWidget);
    });
  });

  group('images', () {
    testWidgets('a build that replaces an image asks first', (tester) async {
      await open(tester);
      final rebuild = _inCard('Docker', _button('Rebuild image…'));
      await _tap(tester, rebuild);
      expect(find.text('Rebuild the Linux image?'), findsOneWidget);
      await _tap(tester, _button('Cancel'));
      expect(client.jobs.requests, isEmpty);
      client.connection.failOnce = const DaemonRefused('no room');
      await _tap(tester, rebuild);
      await _tap(tester, _button('Rebuild Linux image'));
      expect(find.text("Couldn't build the image"), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      client.jobs.output[JobKind.buildImage] = ['one', 'two', 'three', 'four'];
      await _tap(tester, rebuild);
      await _tap(tester, _button('Rebuild Linux image'));
      expect(tester.widget<AppButton>(rebuild).onPressed, isNull);
      await _finishJob(tester);
      expect(tester.widget<AppButton>(rebuild).onPressed, isNotNull);
    });

    testWidgets('the first build of an image asks nothing', (tester) async {
      await open(tester);
      final build = _inCard('Linux (Apple container)', _button('Build image…'));
      await _tap(tester, build);
      await _finishJob(tester);
      expect(client.runtimes.builtImages[RuntimeId.appleContainer], contains('kinhin-linux'));
    });

    testWidgets('a Linux image can be built on another base', (tester) async {
      await open(tester);
      final base = _inCard('Docker', find.byType(AppSelect<String>));
      await _choose(tester, base, 'Debian 12');
      expect((await config()).docker!.baseImage, 'debian:12');
      await _choose(tester, base, 'Ubuntu 24.04 (default)');
      expect((await config()).docker!.baseImage, isNull);
    });

    testWidgets('a macOS image that is not there says what it costs', (tester) async {
      client.runtimes.builtImages[RuntimeId.tart]!.clear();
      await open(tester);
      expect(find.textContaining('stores about 60 GB'), findsOneWidget);
      expect(_button('Prepare image'), findsOneWidget);
    });

    testWidgets('a base image is chosen, typed and pinned', (tester) async {
      change((settings) => settings.remove('base_image'));
      await open(tester);
      final box = find.descendant(
        of: _inCard('macOS (Tart)', find.byType(SettingBox)).first,
        matching: find.byType(AppSelect<String>),
      );
      await _choose(tester, box, 'macOS 15 Sequoia (base)');
      expect((await config()).baseImage, 'ghcr.io/cirruslabs/macos-sequoia-base:latest');
      expect(find.text('Base image saved. Rebuild the image for it to take effect.'), findsOneWidget);
      await _choose(tester, box, 'Other…');
      final custom = _field('Custom base image');
      expect(tester.widget<AppButton>(_button('Pin…')).onPressed, isNull);
      await _type(tester, custom, ' ');
      expect(find.text('Base image must not be empty.'), findsOneWidget);
      await _type(tester, custom, '-x');
      expect(find.text("Base image must not start with '-'."), findsOneWidget);
      await _type(tester, custom, 'a b');
      expect(find.text('Base image must not contain spaces.'), findsOneWidget);
      await _type(tester, custom, 'a@sha256:1');
      expect(find.textContaining('must end with a sha256 digest'), findsOneWidget);
      await _type(tester, custom, 'example.com/mine:1');
      expect((await config()).baseImage, 'example.com/mine:1');
      await _tap(tester, _button('Pin…'));
      expect(find.text("the registry does not know 'example.com/mine:1'"), findsOneWidget);
      await _type(tester, custom, 'ghcr.io/me/mine:1');
      await _tap(tester, _button('Pin…'));
      expect((await config()).baseImage, startsWith('ghcr.io/me/mine@sha256:'));
      expect(find.textContaining('Pinned ghcr.io/me/mine:1'), findsOneWidget);
    });

    testWidgets('further images are added, changed and removed', (tester) async {
      await open(tester);
      final add = _button('Add image');
      await _type(tester, _field('New image name'), 'xcode');
      expect(find.text("An image named 'xcode' already exists."), findsOneWidget);
      await _type(tester, _field('New image name'), 'old', enter: false);
      await _choose(tester, find.text('macOS 26 Tahoe (Xcode)').last, 'macOS 14 Sonoma (Xcode)');
      await _tap(tester, add);
      final added = (await config()).images!.last;
      expect((added.name, added.baseImage), ('old', 'ghcr.io/cirruslabs/macos-sonoma-xcode:latest'));
      await _type(tester, _inBox('old', _field('Run jobs with labels')), 'sonoma, old');
      await _choose(tester, _inBox('old', find.byType(AppSelect<String>)), 'macOS 14 Sonoma (base)');
      expect(find.text("Base image saved. Rebuild 'old' for it to take effect."), findsOneWidget);
      expect((await config()).images!.last.labels!.map((label) => label?.value), ['sonoma', 'old']);
      await _tap(tester, _inBox('old', find.byTooltip('VMs kept ready: more')));
      expect(find.textContaining('1 unapplied change '), findsOneWidget);
      await _tap(tester, _inBox('old', _button('Remove')));
      expect((await config()).images, hasLength(1));
      expect(find.textContaining("Removed 'old' from the config."), findsOneWidget);
    });

    testWidgets('Tart can serve Linux jobs too', (tester) async {
      await open(tester);
      final toggle = find.text('Also serve Linux jobs with tart (Linux VM)');
      await _tap(tester, toggle);
      expect((await config()).baseImage, 'ghcr.io/cirruslabs/ubuntu:latest');
      expect(find.textContaining('Your fleet labels include “macos”'), findsOneWidget);
      expect(find.textContaining('tart is serving Linux jobs'), findsOneWidget);
      await _choose(tester, find.text('Ubuntu (latest)'), 'Debian (latest)');
      expect((await config()).baseImage, 'ghcr.io/cirruslabs/debian:latest');
      await _tap(tester, toggle);
      expect((await config()).baseImage, isNull);
    });
  });

  group('container pools', () {
    testWidgets('are added, with what is wrong said on the way', (tester) async {
      change((settings) => (settings['container']! as Map).remove('pools'));
      await open(tester);
      expect(find.textContaining('No named pools'), findsOneWidget);
      await _tap(tester, _button('Add Container Pool…'));
      expect(find.textContaining('Named pools replace'), findsOneWidget);
      final save = _button('Save');
      await _tap(tester, save);
      expect(find.text('Enter a pool name.'), findsOneWidget);
      await _type(tester, _field('Name'), 'BIG');
      expect(find.textContaining('A pool name is lowercase'), findsOneWidget);
      await _type(tester, _field('Name'), 'big');
      for (final (label, problem) in const [
        ('CPUs', 'CPUs must be'),
        ('Memory (GB)', 'Memory must be'),
        ('Most at once', 'Most at once must be'),
      ]) {
        final field = _field(label).last;
        await _type(tester, field, '0');
        expect(find.textContaining(problem), findsOneWidget);
        await _type(tester, field, '3');
      }
      await _type(tester, _field('Idle floor'), '4');
      expect(find.text('Idle floor must be at most Most at once (3).'), findsOneWidget);
      await _type(tester, _field('Idle floor'), '99999999999999999999');
      expect(find.text('Idle floor must be a whole number, 0 or more.'), findsOneWidget);
      await _type(tester, _field('Idle floor'), '1');
      await _type(tester, _field('Labels'), 'big');
      await _tap(tester, find.descendant(of: find.byType(AppSegments<bool?>), matching: find.text('On')));
      await _tap(tester, find.text("Takes the jobs no pool's labels claim"));
      await _type(tester, _field('Image'), 'mine');
      await _type(tester, _field('Base image').last, 'debian:12');
      await _type(tester, _field('Run flags (one per line)'), '--a\n--b', enter: false);
      client.config.check = (_) => 'no';
      await _tap(tester, save);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      client.config.check = (_) => null;
      await _tap(tester, save);
      expect(find.text('Add Container Pool'), findsNothing);
      final pool = (await config()).container!.pools!['big']!;
      expect(
        (pool.cpus, pool.memoryGb, pool.max, pool.minIdle, pool.image, pool.baseImage),
        (3, 3, 3, 1, 'mine', 'debian:12'),
      );
      expect(isOn(pool.default_, orElse: false), isTrue);
      expect(find.textContaining('takes unmatched jobs'), findsOneWidget);
    });

    testWidgets('are changed, renamed, marked and removed', (tester) async {
      await open(tester);
      await _tap(tester, _button('Edit…').first);
      await _type(tester, _field('Name'), 'small');
      await _tap(tester, _button('Save'));
      expect(find.text("A pool named 'small' already exists."), findsOneWidget);
      await _type(tester, _field('Name'), 'huge');
      await _tap(tester, _button('Save'));
      expect((await config()).container!.pools!.keys, ['huge', 'small']);
      await _tap(tester, _button('Edit…').first);
      await _tap(tester, _button('Cancel'));
      await _tap(tester, find.text('Default'));
      final pools = (await config()).container!.pools!;
      expect(pools.values.where((pool) => isOn(pool.default_, orElse: false)), hasLength(1));
      final remove = _inCard('Linux (Apple container)', _button('Remove'));
      await _tap(tester, remove);
      expect(find.textContaining('Remove container pool “'), findsOneWidget);
      await _tap(tester, _button('Cancel'));
      expect((await config()).container!.pools, hasLength(2));
      await _tap(tester, remove);
      await tester.tap(_button('Remove').last);
      await tester.pumpAndSettle();
      expect((await config()).container!.pools, hasLength(1));
    });

    testWidgets('that are off, or not built, say what that means', (tester) async {
      change(
        (settings) => (settings['container']! as Map)['pools'] = {
          'a': {'enabled': false},
          'b': {'enabled': false, 'default': true},
          'c': {'platform': 'linux/amd64'},
        },
      );
      await open(tester);
      expect(find.text('takes no jobs, and its runners drain.'), findsOneWidget);
      expect(find.text('takes no jobs, and the Default mark applies again when it is back on.'), findsOneWidget);
      expect(find.textContaining('kinhin image prepare --container --pool c'), findsOneWidget);
      expect(find.textContaining('linux/amd64'), findsOneWidget);
    });
  });

  group('Linux jobs on a Mac', () {
    setUp(
      () => change(
        (settings) => settings
          ..remove('docker')
          ..remove('container')
          ..['runtimes'] = {'default': 'tart'},
      ),
    );

    testWidgets('an installed runtime is turned on, and its service started', (tester) async {
      client.runtimes.containerServiceRunning = false;
      await open(tester);
      await _tap(tester, _button('Set up Linux jobs…'));
      await _tap(tester, _button('Cancel'));
      await _tap(tester, _button('Set up Linux jobs…'));
      await _tap(tester, _button('Use it'));
      expect((await config()).container, isNotNull);
      await _finishJob(tester);
      expect(client.runtimes.containerServiceRunning, isTrue);
      expect(_button('Set up Linux jobs…'), findsNothing);
    });

    testWidgets('Tart gets a Linux image', (tester) async {
      await open(tester, size: const Size(400, 900));
      await _tap(tester, _button('Set up Linux jobs…'));
      await _tap(tester, _button('Use it').last);
      expect((await config()).baseImage, 'ghcr.io/cirruslabs/ubuntu:latest');
    });

    testWidgets('a runtime that is missing is installed first', (tester) async {
      client.runtimes
        ..installed.remove(RuntimeId.docker)
        ..blocked[RuntimeId.appleContainer] = 'needs macOS 26';
      await open(tester);
      await _tap(tester, _button('Set up Linux jobs…'));
      expect(find.text('not supported — needs macOS 26'), findsOneWidget);
      await _tap(tester, _button('Start install'));
      expect(find.text('Install Docker?'), findsOneWidget);
    });
  });

  group('config.yaml', () {
    testWidgets('with a mistake that leaves the settings readable keeps the cards', (tester) async {
      client.config
        ..problem = 'accounts is empty'
        ..isReadable = true;
      await open(tester);
      expect(find.textContaining('config.yaml has a problem — accounts is empty.'), findsOneWidget);
      expect(find.text('Fleet capacity'), findsOneWidget);
    });

    testWidgets('that does not load makes the page read-only, and can be repaired', (tester) async {
      client.config.problem = 'line 4: unknown key';
      await open(tester);
      expect(find.text('config.yaml has a problem — line 4: unknown key. Fix it with Edit YAML…'), findsOneWidget);
      expect(find.text('Fleet capacity'), findsNothing);
      await _tap(tester, _button('Edit YAML…'));
      final editor = _field('config.yaml editor');
      await _type(tester, editor, '{', enter: false);
      await _tap(tester, _button('Save'));
      expect(find.textContaining('config.yaml: Unexpected end'), findsOneWidget);
      await _type(tester, editor, '{"max_runners": 3}', enter: false);
      expect(find.textContaining('Unexpected end'), findsNothing);
      await _tap(tester, _button('Save'));
      expect(find.text('Edit config.yaml'), findsNothing);
      expect((await config()).maxRunners, 3);
      expect(find.text('Fleet capacity'), findsOneWidget);
    });

    testWidgets('with a hidden value says what stands for it', (tester) async {
      await open(tester);
      await _tap(tester, _button('Edit YAML…'));
      final note = find.textContaining('[REDACTED] stands for a hidden value.');
      expect(note, findsNothing);
      await _type(tester, _field('config.yaml editor'), '{"image": "[REDACTED]"}', enter: false);
      expect(note, findsOneWidget);
    });

    testWidgets('that someone else saved is only overwritten on purpose', (tester) async {
      await open(tester);
      await _tap(tester, _button('Edit YAML…'));
      change((settings) => settings['max_runners'] = 9);
      await _type(tester, _field('config.yaml editor'), '{"max_runners": 4}', enter: false);
      await _tap(tester, _button('Save'));
      expect((await config()).maxRunners, 9);
      expect(find.textContaining('Save again to replace that change with this text'), findsOneWidget);
      expect(find.text('Edit config.yaml'), findsOneWidget);
      await _tap(tester, _button('Save'));
      expect((await config()).maxRunners, 4);
      await _tap(tester, _button('Edit YAML…'));
      await _tap(tester, _button('Save'));
      expect(find.text('Edit config.yaml'), findsNothing);
      await _tap(tester, _button('Edit YAML…'));
      await _tap(tester, _button('Cancel'));
      expect(find.text('Edit config.yaml'), findsNothing);
    });

    testWidgets('that cannot be read is not opened, and nothing can be changed', (tester) async {
      await open(tester);
      client.connection.failure = const DaemonNotRunning();
      await _tap(tester, _button('Edit YAML…'));
      expect(find.text("Can't open config.yaml"), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(tester.widget<AppButton>(_button('Add Route…')).onPressed, isNull);
      expect(tester.widget<CommitField>(find.byType(CommitField).last).onCommit, isNull);
    });
  });

  testWidgets('a page without an answer shows only its title', (tester) async {
    client.connection.failure = const DaemonNotRunning();
    await open(tester);
    expect(find.text('Fleet capacity'), findsNothing);
    expect(find.text("Where jobs run, how many, and how they're routed."), findsOneWidget);
  });

  testWidgets('two changes at once are both saved', (tester) async {
    await open(tester);
    tester
        .widget<CommitField>(find.widgetWithText(CommitField, 'Fleet base labels (every runner)'))
        .onCommit!('x')
        .ignore();
    tester.widget<CommitField>(find.widgetWithText(CommitField, 'Container extra labels')).onCommit!('y').ignore();
    await tester.pumpAndSettle();
    final now = await config();
    expect((now.labels!.single?.value, now.container!.labels!.single?.value), ('x', 'y'));
  });

  FakeKinhinClient running() => FakeKinhinClient(DemoFleet.running);

  /// Goes to the page and taps [label], which opens what is tested.
  Future<void> Function(WidgetTester) opening(Finder Function() what) => (tester) async {
    await goTo(tester, Section.runtimes);
    await _tap(tester, what());
  };

  /// The button with [label] in the language of the test.
  Finder button(String Function(Translations t) label) =>
      find.byWidgetPredicate((widget) => widget is AppButton && widget.label == label(t));

  FakeKinhinClient missing({bool homebrew = true}) => running()
    ..runtimes.installed.clear()
    ..runtimes.homebrew = homebrew;

  testLayout(
    'Runtimes',
    () => running()..runtimes.missingTartPath = '/x',
    open: (tester) => goTo(tester, Section.runtimes),
  );
  testLayout('Runtimes without tools', missing, open: (tester) => goTo(tester, Section.runtimes));
  testLayout(
    'Runtimes with a problem in the file',
    () => running()..config.problem = 'line 4: unknown key',
    open: (tester) => goTo(tester, Section.runtimes),
  );
  testLayout(
    'Runtimes with an image to build by hand',
    () => running()..jobs.unavailable.addAll(JobKind.values),
    open: (tester) => goTo(tester, Section.runtimes),
  );
  testLayout('Add Route', running, open: opening(() => button((t) => t.runtimesPage.routes.add)));
  // Without Docker the machine itself is the only runtime, so the sheet asks for the consent at once.
  FakeKinhinClient onLinux() => running()
    ..host.system = HostSystem.linux
    ..config.settings = (demoConfig()
      ..['runtimes'] = <String, Object?>{}
      ..['docker'] = {'enabled': false});
  testLayout('Runtimes on Linux', onLinux, open: (tester) => goTo(tester, Section.runtimes));
  testLayout(
    'Add Route to the machine itself',
    onLinux,
    open: (tester) async {
      await opening(() => button((t) => t.runtimesPage.routes.add))(tester);
      expect(find.descendant(of: find.byType(AddRouteSheet), matching: find.byType(AppCheckbox)), findsOneWidget);
    },
  );
  testLayout('Container pool', running, open: opening(() => button((t) => t.runtimesPage.pools.add)));
  testLayout('Edit config.yaml', running, open: opening(() => button((t) => t.runtimesPage.editYaml)));
  testLayout('Install', missing, open: opening(() => button((t) => t.runtimesPage.tool.install)));
  testLayout(
    'Homebrew missing',
    () => missing(homebrew: false),
    open: opening(() => button((t) => t.runtimesPage.tool.install)),
  );
  testLayout('Rebuild', running, open: opening(() => button((t) => t.runtimesPage.image.rebuild)));
  testLayout(
    'Remove pool',
    running,
    open: opening(
      () => find.descendant(
        of: find.ancestor(of: find.text('big').first, matching: find.byType(SettingBox)),
        matching: button((t) => t.common.remove),
      ),
    ),
  );
  testLayout(
    'Linux runtime',
    () => running()
      ..config.settings = (demoConfig()
        ..remove('docker')
        ..remove('container')),
    open: opening(() => button((t) => t.runtimesPage.linux.open)),
  );
}
