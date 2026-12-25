import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/desktop/fake_desktop.dart';
import 'package:kinhin_app/schema/background_job.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/app_row.dart';
import 'package:kinhin_app/ui/components/app_sheet.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/components/choices.dart';
import 'package:kinhin_app/ui/components/fields.dart';
import 'package:kinhin_app/ui/pages/accounts/forge_picker.dart';
import 'package:kinhin_app/ui/pages/setup/setup_wizard.dart';
import 'package:kinhin_app/ui/pages/setup/toolchains_guide.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_driver.dart';
import '../support/form_driver.dart';

/// Opens the wizard at step [step], 1 to 3.
Future<void> _open(
  WidgetTester tester,
  FakeKinhinClient client, {
  int step = 1,
  Size size = const Size(1000, 900),
  FakeDesktop? desktop,
}) async {
  await openApp(tester, client, size: size, desktop: desktop);
  await tester.pumpAndSettle();
  await _skip(tester, step - 1);
}

Future<void> _skip(WidgetTester tester, int steps) async {
  for (var i = 0; i < steps; i++) {
    await tester.tap(find.byWidgetPredicate((it) => it is AppButton && _skipWords.contains(it.label)));
    await tester.pumpAndSettle();
  }
}

const _skipWords = {'Skip for now', 'Vorerst überspringen', 'تخطي الآن'};

/// A Linux machine whose daemon can neither install tools nor build images.
FakeKinhinClient _byHand({SetupToolState docker = SetupToolState.missing}) => _client(docker: docker)
  ..host.system = HostSystem.linux
  ..jobs.unavailable.addAll(JobKind.values)
  ..accounts.hasHomebrew = false
  ..accounts.options[RuntimeId.docker] = const [
    InstallChoice(
      id: 'docker-engine',
      method: 'engine',
      title: 'Docker Engine',
      detail: 'Add your user to the docker group afterwards.',
      manualUrl: 'https://docs.docker.com/engine/install/',
      needsHomebrew: false,
      needsTerminal: true,
    ),
  ];

FakeKinhinClient _client({
  SetupToolState tart = SetupToolState.missing,
  SetupToolState container = SetupToolState.missing,
  SetupToolState docker = SetupToolState.missing,
}) =>
    FakeKinhinClient(DemoFleet.setup)
      ..accounts.tools.addAll({RuntimeId.tart: tart, RuntimeId.appleContainer: container, RuntimeId.docker: docker});

Finder _runtime(String name) => find.widgetWithText(AppCheckbox, name);

bool _isOn(WidgetTester tester, String name) => tester.widget<AppCheckbox>(_runtime(name)).value;

/// Lets a job of the fake run to its end.
Future<void> _finishJob(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('from nothing to a running fleet', (tester) async {
    final client = _client();
    await _open(tester, client);
    expect(find.text('Step 1 of 3 — Connect your code'), findsOneWidget);
    expect(find.textContaining('Connect GitHub / GitLab / Gitea'), findsOneWidget);
    expect((canPress(tester, 'Continue'), buttonNamed('Back').evaluate().length), (false, 0));

    await press(tester, find.widgetWithText(ForgeChip, 'GitHub'));
    expect(find.text('Connect GitHub and choose a repository, project or group (step 1).'), findsOneWidget);
    await typeInto(tester, 'GitHub access token', 'secret');
    await press(tester, buttonNamed('Connect'));
    await typeInto(tester, 'GitHub repository or organization to serve', 'acme');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await press(tester, buttonNamed('Continue'));

    expect(find.text('Get this Mac ready'), findsOneWidget);
    expect(canPress(tester, 'Continue'), isFalse);
    expect(canPress(tester, 'Prepare image'), isFalse, reason: 'it needs tart');
    await press(tester, buttonNamed('Install…').first);
    expect(find.text('Install tart?'), findsOneWidget);
    expect(find.text('brew install openai/tools/tart openai/tools/softnet'), findsOneWidget);
    await tester.ensureVisible(buttonNamed('Install'));
    await tester.tap(buttonNamed('Install'));
    await tester.pump();
    expect(find.text('Working…'), findsOneWidget);
    await _finishJob(tester);
    expect(client.jobs.requests.single.arguments, {'runtime': 'tart', 'method': 'brew'});
    expect(find.widgetWithText(AppRow, 'installed ✓'), findsOneWidget);

    await tester.ensureVisible(buttonNamed('Prepare image'));
    await tester.tap(buttonNamed('Prepare image'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Preparing the runner image — this takes a while…'), findsOneWidget);
    expect(canPress(tester, 'Continue'), isTrue, reason: 'the image can go on in the background');
    await tester.tap(buttonNamed('Continue'));
    await tester.pump();
    expect(find.textContaining('Image:  still being prepared (about 60 GB)'), findsOneWidget);
    expect(find.textContaining('Runs on:  macOS jobs (tart)'), findsOneWidget);
    expect(find.textContaining('•  acme — GitHub, account github'), findsOneWidget);
    expect(find.text('Ready to start.'), findsOneWidget);
    expect(buttonNamed('Skip for now'), findsNothing);
    await _finishJob(tester);
    expect(find.textContaining('Capacity:  tart 100%'), findsOneWidget);

    await press(tester, find.byType(AppSwitch));
    await press(tester, buttonNamed('Start fleet'));
    expect(find.byType(SetupWizard), findsNothing);
    expect(shellOf(tester).section, Section.fleet);
    expect(find.text('Running'), findsOneWidget);
    expect((await client.config.read()).config!.autostart!.value, false);
  });

  testWidgets('Return goes on, and answers the question about an install first', (tester) async {
    final client = _client(docker: SetupToolState.installed);
    await _open(tester, client, step: 2);
    await press(tester, buttonNamed('Install…').first);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(client.jobs.requests.single.arguments['runtime'], 'tart');
    expect(find.text('Get this Mac ready'), findsOneWidget);
    await _finishJob(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Get this Mac ready'), findsNothing);
  });

  testWidgets('an install or a build that fails says so, and an install also what to run by hand', (tester) async {
    final client = _client();
    client.jobs.errors[JobKind.installTool] = 'brew exited with code 1';
    await _open(tester, client, step: 2);
    await press(tester, buttonNamed('Install…').first);
    await tester.ensureVisible(buttonNamed('Install'));
    await tester.tap(buttonNamed('Install'));
    await tester.pump();
    await _finishJob(tester);
    expect(
      find.textContaining('You can also run this in Terminal: brew install openai/tools/tart openai/tools/softnet'),
      findsOneWidget,
    );
    client.accounts.tools[RuntimeId.tart] = SetupToolState.installed;
    client.jobs.errors[JobKind.buildImage] = 'no space left';
    await tester.pumpWidget(const SizedBox());
    await _open(tester, client, step: 2);
    await press(tester, buttonNamed('Prepare image'));
    await _finishJob(tester);
    expect(find.textContaining('no space left'), findsOneWidget);
    expect(find.textContaining('in Terminal'), findsNothing);
  });

  testWidgets('a fleet that does not start says why, and the wizard stays', (tester) async {
    final client = _client(docker: SetupToolState.installed)..accounts.stored['github'] = ForgeId.github;
    client.config.settings = {
      'accounts': [
        {'name': 'github', 'scope': 'acme', 'instance': 'https://github.example.com'},
        {'name': 'work', 'scope': 'other'},
      ],
      'docker': {'enabled': true},
    };
    client.accounts.stored['work'] = ForgeId.github;
    await _open(tester, client, step: 3);
    expect(find.textContaining('•  acme @ https://github.example.com — GitHub, account github'), findsOneWidget);
    expect(find.textContaining('•  other — GitHub, account work'), findsOneWidget);
    await pressRefused(tester, client, buttonNamed('Start fleet'));
    expect(find.text("Couldn't start the fleet"), findsOneWidget);
    await press(tester, buttonNamed('OK'));
    expect(find.byType(SetupWizard), findsOneWidget);
    await press(tester, buttonNamed('Start fleet'));
    expect(find.byType(SetupWizard), findsNothing);
  });

  testWidgets('what is typed survives a resize and going back a step', (tester) async {
    await _open(tester, _client());
    await press(tester, find.widgetWithText(ForgeChip, 'Gitea'));
    await typeInto(tester, 'Gitea server address', 'https://git.example.com');
    await typeInto(tester, 'Gitea access token', 'half');
    String typed(String field) => tester.widget<TextField>(fieldNamed(field)).controller!.text;
    await resize(tester, const Size(350, 500));
    expect(typed('Gitea access token'), 'half');
    expect(find.text('Step 1 of 3'), findsOneWidget);
    await _skip(tester, 1);
    await press(tester, buttonNamed('Back'));
    await resize(tester, const Size(1000, 900));
    expect([typed('Gitea server address'), typed('Gitea access token')], ['https://git.example.com', 'half']);
  });

  testWidgets('says in a narrow window what is there and what is missing', (tester) async {
    await _open(tester, _client(), step: 3, size: const Size(350, 900));
    expect(find.text('not chosen yet'), findsOneWidget);
    expect(find.text('nothing yet'), findsOneWidget);
    expect(find.text('Still needed'), findsOneWidget);
    await press(tester, buttonNamed('Back'));
    await press(tester, buttonNamed('Back'));
    expect(find.text('Connect your code'), findsOneWidget);
  });

  testWidgets('a narrow review of a ready machine', (tester) async {
    final client = _client(tart: SetupToolState.installed, docker: SetupToolState.installed)
      ..accounts.stored['github'] = ForgeId.github
      ..jobs.output[JobKind.buildImage] = List.filled(1000, 'Downloading…');
    client.config.settings = {
      'accounts': [
        {'name': 'github', 'scope': 'acme'},
      ],
      'docker': {'enabled': true},
      'runtimes': {
        'budget': {'tart': 0.7, 'docker': 0.3},
      },
    };
    await _open(tester, client, step: 2, size: const Size(350, 900));
    await press(tester, buttonNamed('Prepare image'));
    await _skip(tester, 1);
    expect(find.text('acme — GitHub, account github'), findsOneWidget);
    expect(find.text('macOS jobs (tart) and Linux jobs (Docker)'), findsOneWidget);
    expect(find.text('still being prepared (about 60 GB)'), findsOneWidget);
    expect(find.text('tart 70% · Docker 30%'), findsOneWidget);
    expect(find.text('Ready to start.'), findsOneWidget);
    await press(tester, buttonNamed('Back'));
    await press(tester, buttonNamed('Cancel'));
    await _finishJob(tester);
  });

  testWidgets('a config that does not load is repaired in the wizard', (tester) async {
    final client = _client()..config.problem = 'line 4: unknown key';
    await _open(tester, client);
    // The sentence names the button beside it, not a page that the wizard does not show.
    expect(find.text('config.yaml has a problem — line 4: unknown key. Fix it with Edit YAML…'), findsOneWidget);
    await press(tester, buttonNamed('Edit YAML…'));
    expect(find.byType(AppSheet), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('switches the only Linux runtime on, and the user can switch it off', (tester) async {
    await _open(tester, _client(docker: SetupToolState.installed), step: 2);
    expect(
      find.text("tart isn't installed, so Docker is on for Linux jobs. Change it below any time."),
      findsOneWidget,
    );
    expect((_isOn(tester, 'Docker'), canPress(tester, 'Continue')), (true, true));
    expect(buttonNamed('Set up Linux jobs…'), findsNothing);
    await _skip(tester, 1);
    expect(find.textContaining("Linux jobs only (Docker) — macOS jobs need tart, which isn't set up"), findsOneWidget);
    await press(tester, buttonNamed('Back'));
    await press(tester, _runtime('Docker'));
    expect((_isOn(tester, 'Docker'), canPress(tester, 'Continue')), (false, false));
  });

  testWidgets('does not say that tart is missing when the engine knows nothing about it', (tester) async {
    final client = _client(docker: SetupToolState.installed)..accounts.tools.remove(RuntimeId.tart);
    await _open(tester, client, step: 2);
    expect(find.text('Docker is installed, so it is on for Linux jobs. Change it any time.'), findsOneWidget);
    expect(find.textContaining("tart isn't installed"), findsNothing);
  });

  testWidgets('helps to choose a Linux runtime', (tester) async {
    final client = _client(container: SetupToolState.stopped, tart: SetupToolState.installed);
    await _open(tester, client, step: 2);
    await press(tester, buttonNamed('Set up Linux jobs…'));
    expect(find.text('Choose a Linux runtime'), findsOneWidget);
    expect(find.text('Docker Desktop, OrbStack or colima'), findsOneWidget);
    expect(buttonNamed('Use it'), findsOneWidget);
    await press(tester, buttonNamed('Install & use it'));
    expect(find.text('Choose a Linux runtime'), findsNothing);
    expect(find.text('Install Docker?'), findsOneWidget);
    expect(_isOn(tester, 'Docker'), isTrue);

    await press(tester, find.widgetWithText(ChoiceBox, 'Colima + Docker CLI'));
    expect(find.text('brew install colima docker && colima start'), findsOneWidget);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await press(tester, buttonNamed('Copy Command'));
    expect((copied, buttonNamed('Copied').evaluate().length), ('brew install colima docker && colima start', 1));
    await press(tester, buttonNamed('Cancel'));
    expect(find.text('Install Docker?'), findsNothing);

    await press(tester, buttonNamed('Set up Linux jobs…'));
    await tester.ensureVisible(buttonNamed('Start service & use it'));
    await tester.tap(buttonNamed('Start service & use it'));
    await tester.pump();
    await tester.pump();
    expect(canPress(tester, 'Install…'), isFalse, reason: 'one thing at a time');
    await _finishJob(tester);
    expect(client.jobs.requests.single.arguments['method'], 'start-service');
    expect(find.text('Done.'), findsOneWidget);
  });

  testWidgets('installs, starts and builds from the list, and says when that does not start', (tester) async {
    final client = _client(container: SetupToolState.stopped);
    client.config.settings = {
      'docker': {'enabled': false},
      'container': {'enabled': true},
    };
    await _open(tester, client, step: 2);
    Future<void> refused(String button, String title) async {
      await pressRefused(tester, client, buttonNamed(button));
      expect(find.text(title), findsOneWidget);
      await press(tester, buttonNamed('OK'));
    }

    await refused('Start service', "Couldn't start the install");
    await press(tester, buttonNamed('Start service'));
    await _finishJob(tester);
    await refused('Build image…', "Couldn't start the build");
    await press(tester, buttonNamed('Build image…'));
    await _finishJob(tester);
    expect(client.jobs.requests.last.kind, JobKind.buildImage);
    expect(client.jobs.requests.last.arguments, {'runtime': 'appleContainer'});

    await press(tester, buttonNamed('Install…').last);
    expect(find.text('Install Docker?'), findsOneWidget);
    await refused('Install', "Couldn't start the install");
  });

  testWidgets('a switch that is not saved says why', (tester) async {
    final client = _client(tart: SetupToolState.installed);
    await _open(tester, client, step: 2);
    client.config.check = (_) => 'read only';
    await press(tester, _runtime('Docker'));
    expect(find.textContaining('Not saved — '), findsOneWidget);
    expect(_isOn(tester, 'Docker'), isFalse);
  });

  testWidgets('tart can run Linux', (tester) async {
    final client = _client(tart: SetupToolState.installed)..accounts.imageState = RunnerImageState.ready;
    await _open(tester, client, step: 2);
    await press(tester, _runtime('Tart (Linux VM)'));
    expect(find.textContaining('Your fleet labels include “macos”'), findsOneWidget);
    expect(find.text('Base image saved. Rebuild the image for it to take effect.'), findsOneWidget);
    await _skip(tester, 1);
    expect(find.textContaining('Runs on:  Linux jobs only (Tart (Linux VM))'), findsOneWidget);
  });

  testWidgets('rebuilds the image after a question', (tester) async {
    final client = _client(tart: SetupToolState.installed)..accounts.imageState = RunnerImageState.ready;
    await _open(tester, client, step: 2);
    expect(find.text('tahoe-base ready ✓'), findsOneWidget);
    await press(tester, buttonNamed('Rebuild image…'));
    expect(find.text('Rebuild the runner image?'), findsOneWidget);
    await press(tester, buttonNamed('Cancel'));
    expect(client.jobs.requests, isEmpty);
    await press(tester, buttonNamed('Rebuild image…'));
    await pressRefused(tester, client, buttonNamed('Rebuild'));
    expect(find.text("Couldn't start the build"), findsOneWidget);
  });

  group('images', () {
    late FakeKinhinClient client;
    setUp(() {
      client = _client(tart: SetupToolState.installed, docker: SetupToolState.installed)
        ..config.settings = {
          'docker': {'enabled': true},
        };
    });
    Future<Config> config() async => (await client.config.read()).config!;
    Future<void> choose(WidgetTester tester, Finder field, String option) async {
      await press(tester, field);
      await press(tester, find.text(option).last);
    }

    testWidgets('the base images and the architecture of Docker', (tester) async {
      await _open(tester, client, step: 2, size: const Size(1000, 1800));
      final selects = find.byType(AppSelect<String>);
      await choose(tester, selects.first, 'macOS 14 Sonoma (base)');
      expect((await config()).baseImage?.value, 'ghcr.io/cirruslabs/macos-sonoma-base:latest');
      expect(find.text('Rebuild the Docker image after changing architecture.'), findsOneWidget);
      await choose(tester, find.byType(AppSelect<bool>), 'amd64 (emulated)');
      expect((await config()).docker!.platform, 'linux/amd64');
      expect(find.textContaining('runs under emulation'), findsOneWidget);
      await choose(tester, selects.last, 'Ubuntu 22.04');
      expect((await config()).docker!.baseImage?.value, 'ubuntu:22.04');
    });

    testWidgets('for Linux on tart, whose own image is chosen there', (tester) async {
      await _open(tester, client, step: 2, size: const Size(1000, 1800));
      await press(tester, _runtime('Tart (Linux VM)'));
      expect(find.textContaining('its base image is chosen under Linux jobs below'), findsOneWidget);
      await choose(tester, find.byType(AppSelect<String>).at(1), 'Debian (latest)');
      expect((await config()).baseImage?.value, 'ghcr.io/cirruslabs/debian:latest');
    });

    testWidgets('further ones, with the VMs that wait saved at once', (tester) async {
      await _open(tester, client, step: 2, size: const Size(1000, 1800));
      expect(find.textContaining('Extra prepared images'), findsOneWidget);
      await typeInto(tester, 'New image name', '');
      Future<void> pressReturn() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
      }

      await pressReturn();
      await typeInto(tester, 'New image name', 'xcode');
      // It adds the image, and does not go on to the next step without it.
      await pressReturn();
      expect((await config()).images!.single.name, 'xcode');
      final more = find.byTooltip('VMs kept ready: more');
      await tester.ensureVisible(more);
      // Faster than the file is written: the last number counts.
      for (var i = 0; i < 3; i++) {
        await tester.tap(more);
        await tester.pump(Duration.zero);
      }
      await tester.pumpAndSettle();
      expect((await config()).images!.single.warmPool, 3);
      await pressRefused(tester, client, more);
      expect(find.text("Couldn't update the routing config"), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect((await config()).images!.single.warmPool, 3);
      await press(tester, buttonNamed('Remove'));
      expect((await config()).images, anyOf(isNull, isEmpty));
    });
  });

  testWidgets('without Homebrew it shows where to get things', (tester) async {
    final desktop = FakeDesktop();
    await _open(tester, _client()..accounts.hasHomebrew = false, step: 2, desktop: desktop);
    await press(tester, buttonNamed('Install…').first);
    expect(find.text("Homebrew isn't installed"), findsOneWidget);
    await press(tester, buttonNamed('Get Homebrew'));
    await press(tester, buttonNamed('Download tart'));
    expect(desktop.opened, ['https://brew.sh', 'https://tart.run/']);
  });

  testWidgets('splits the machine and shows how toolchains work', (tester) async {
    final desktop = FakeDesktop();
    final client = _client(tart: SetupToolState.installed, docker: SetupToolState.installed);
    client.config.settings = {
      'docker': {'enabled': true},
    };
    await _open(tester, client, step: 3, desktop: desktop);
    await press(tester, find.byTooltip('Tune it (optional)'));
    expect(find.text('Shares always total 100%. tart gets what the others leave: 100%.'), findsOneWidget);
    await press(tester, find.byTooltip('Docker, share in %: more'));
    expect(find.text('Shares always total 100%. tart gets what the others leave: 95%.'), findsOneWidget);
    client.config.check = (_) => 'read only';
    await press(tester, find.byTooltip('Docker, share in %: more'));
    expect(find.textContaining('Not saved — '), findsOneWidget);
    expect(tester.widget<AppStepper>(find.byType(AppStepper)).value, 5);

    await press(tester, buttonNamed('Copy').first);
    expect(buttonNamed('Copied'), findsOneWidget);
    await press(tester, buttonNamed('Read the docs: per-project toolchains'));
    expect(desktop.opened, ['${ToolchainsGuide.docs}']);
    expect(find.textContaining('still run kinhin-toolchain install per job'), findsOneWidget);
    await press(tester, find.byTooltip('Tune it (optional)'));
    expect(find.byType(ToolchainsGuide), findsNothing);
  });

  testWidgets('one runtime needs no split', (tester) async {
    await _open(tester, _client(), step: 3);
    await press(tester, find.byTooltip('Tune it (optional)'));
    expect(find.textContaining("Only one runtime is enabled, so there's nothing to split."), findsOneWidget);
  });

  testWidgets('another system has no Mac jobs', (tester) async {
    final client = _client(docker: SetupToolState.installed)..host.system = HostSystem.linux;
    await _open(tester, client, step: 2);
    expect(find.text('Get this machine ready'), findsOneWidget);
    expect(find.text('macOS jobs (optional)'), findsNothing);
    expect(find.byType(AppCheckbox), findsOneWidget);
    expect(find.text('Docker is installed, so it is on for Linux jobs. Change it any time.'), findsOneWidget);
    await press(tester, _runtime('Docker'));
    expect(find.text('Set up something to run jobs on (step 2): Docker.'), findsOneWidget);
    await press(tester, _runtime('Docker'));
    await _skip(tester, 1);
    expect(find.textContaining('Runs on:  Linux jobs (Docker)'), findsOneWidget);
    await press(tester, find.byTooltip('Tune it (optional)'));
    expect(find.textContaining('Mac'), findsNothing);
  });

  testWidgets('a tool that cannot run here says why', (tester) async {
    await _open(tester, _client(container: SetupToolState.unsupported), step: 2);
    expect(find.text('not supported — needs macOS 26 on Apple silicon'), findsOneWidget);
    expect(tester.widget<AppCheckbox>(_runtime('Apple container')).onChanged, isNull);
  });

  testWidgets('opens the file, and says when it does not load', (tester) async {
    final desktop = FakeDesktop();
    await _open(tester, _client()..config.problem = 'line 1: tab', desktop: desktop);
    expect(find.textContaining('config.yaml has a problem — line 1: tab.'), findsOneWidget);
    expect(canPress(tester, 'Continue'), isFalse);
    await press(tester, buttonNamed('Open config.yaml'));
    expect(desktop.opened, ['/Users/me/.kinhin/config.yaml']);
  });

  group('where the app cannot install or build', () {
    testWidgets('it says what to do, and goes on when it is done', (tester) async {
      final desktop = FakeDesktop();
      final client = _byHand();
      await _open(tester, client, step: 2, desktop: desktop);
      await press(tester, buttonNamed('Install…'));
      expect(find.textContaining("kinhin can't install Docker from the app"), findsOneWidget);
      expect(find.text('Add your user to the docker group afterwards.'), findsOneWidget);
      expect(buttonNamed('Install'), findsNothing);
      await press(tester, buttonNamed('Open guide'));
      expect(desktop.opened, ['https://docs.docker.com/engine/install/']);

      client.accounts
        ..tools[RuntimeId.docker] = SetupToolState.stopped
        ..problems[RuntimeId.docker] = 'permission denied';
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(find.text("installed, but it doesn't work — permission denied"), findsOneWidget);
      expect(buttonNamed('Start service'), findsNothing);

      client.accounts
        ..tools[RuntimeId.docker] = SetupToolState.installed
        ..problems.clear();
      client.config.settings = {
        'docker': {'enabled': true, 'image': 'my/runner:1'},
      };
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(buttonNamed('Build image…'), findsNothing);
      expect(find.text('kinhin image prepare --docker --target my/runner:1'), findsOneWidget);
      expect(canPress(tester, 'Continue'), isTrue, reason: 'the image can come later');

      client.accounts.linuxImage = RunnerImageState.ready;
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(find.textContaining('kinhin image prepare'), findsNothing);
    });

    testWidgets('a command to install is there to be copied', (tester) async {
      final client = _client()..jobs.unavailable.addAll(JobKind.values);
      await _open(tester, client, step: 2);
      await press(tester, buttonNamed('Install…').last);
      expect(find.text('brew install --cask docker-desktop'), findsOneWidget);
      expect([buttonNamed('Install').evaluate().length, buttonNamed('Copy Command').evaluate().length], [0, 1]);
    });
  });

  testWidgets('a tool that asks for a password is installed in a terminal', (tester) async {
    final client = _byHand()..jobs.unavailable.clear();
    await _open(tester, client, step: 2);
    await press(tester, buttonNamed('Install…'));
    expect(find.text('This one needs your password, so run it yourself in a terminal.'), findsOneWidget);
    expect(buttonNamed('Install'), findsNothing);
  });

  group('config.yaml', () {
    testWidgets('that is not there yet is no problem, and the first choice makes it', (tester) async {
      final client = _client(docker: SetupToolState.installed)
        ..config.isMissing = true
        ..host.setupProblem = SetupProblem.configMissing;
      await _open(tester, client);
      expect(find.textContaining('has a problem'), findsNothing);
      bool canOpen() => tester.widget<AppButton>(buttonNamed('Open config.yaml')).onPressed != null;
      expect(canOpen(), isFalse);
      await _skip(tester, 1);
      expect(_isOn(tester, 'Docker'), isTrue);
      expect(canOpen(), isTrue);
      expect((client.config.isMissing, (await client.config.read()).config!.autostart?.value), (false, false));
    });

    testWidgets('that cannot be read says so', (tester) async {
      final client = _client()
        ..config.isMissing = true
        ..host.setupProblem = SetupProblem.other;
      await _open(tester, client);
      expect(find.textContaining('config.yaml has a problem'), findsOneWidget);
    });

    testWidgets('that still lacks something can be filled, and shows what it lacks', (tester) async {
      final client = _client(docker: SetupToolState.installed)
        ..host.system = HostSystem.linux
        ..config.problem = 'turn on docker'
        ..config.isReadable = true;
      client.config.settings = {'accounts': <Object?>[]};
      await _open(tester, client);
      expect(find.textContaining('turn on docker'), findsOneWidget);
      await press(tester, find.widgetWithText(ForgeChip, 'GitHub'));
      expect(fieldNamed('GitHub access token'), findsOneWidget);
    });
  });

  testWidgets('a fleet that does not start keeps the wizard, and says why', (tester) async {
    final client = _client(docker: SetupToolState.installed)..accounts.stored['github'] = ForgeId.github;
    client.config.settings = {
      'accounts': [
        {'name': 'github', 'scope': 'acme'},
      ],
      'docker': {'enabled': true},
    };
    client.startProblem = 'the forge does not answer';
    await _open(tester, client, step: 3);
    await press(tester, buttonNamed('Start fleet'));
    expect(find.text("Couldn't start the fleet"), findsOneWidget);
    expect(find.text('the forge does not answer'), findsOneWidget);
    await press(tester, buttonNamed('OK'));
    expect(find.byType(SetupWizard), findsOneWidget);
    client.startProblem = null;
    await press(tester, buttonNamed('Start fleet'));
    expect(find.byType(SetupWizard), findsNothing);
    expect(shellOf(tester).section, Section.fleet);
  });

  group('an account that strict cannot serve', () {
    FakeKinhinClient refused({String server = 'http://127.0.0.1:3000'}) {
      final client = _client(tart: SetupToolState.installed, docker: SetupToolState.installed)
        ..accounts.stored['gitea'] = ForgeId.gitea;
      client.config.settings = {
        'accounts': [
          {'name': 'gitea', 'forge': 'gitea', 'scope': 'acme/web', 'instance': server},
        ],
        'docker': {'enabled': true},
      };
      return client;
    }

    testWidgets('is said before the fleet starts, and the fleet still does not start by itself', (tester) async {
      final client = refused();
      await _open(tester, client);
      final note = find.textContaining('127.0.0.1 is on this machine or a private network');
      expect(note, findsOneWidget, reason: 'where the server is typed');
      await _skip(tester, 2);
      expect(note, findsOneWidget);
      expect(find.text('Ready to start.'), findsNothing);
      expect(canPress(tester, 'Start fleet'), isTrue);
      await press(tester, find.text('Fleet (strict)'));
      await press(tester, find.widgetWithText(MenuItemButton, 'shared'));
      expect(note, findsNothing);
      expect(find.text('Ready to start.'), findsOneWidget);
      final config = (await client.config.read()).config!;
      expect((config.accounts!.single.isolation, config.autostart?.value), ('shared', false));
    });

    testWidgets('is said with the reason of the daemon', (tester) async {
      final client = refused(server: 'https://git.example.com')
        ..accounts.strictRefusal =
            'isolation: strict refuses this: a runner here could never register. Set isolation: shared to use it';
      await _open(tester, client);
      final note = find.textContaining(client.accounts.strictRefusal!);
      expect(note, findsOneWidget);
      await _skip(tester, 2);
      expect(note, findsOneWidget);
      expect(find.text('Ready to start.'), findsNothing);
      expect((await client.config.read()).config!.accounts!.single.isolation, isNull, reason: 'the user chooses');
      await press(tester, find.text('Fleet (strict)'));
      await press(tester, find.widgetWithText(MenuItemButton, 'shared'));
      expect(note, findsNothing);
      expect(find.text('Ready to start.'), findsOneWidget);
    });

    testLayout(
      'Setup, step 3 with an account that strict refuses',
      refused,
      open: (tester) async {
        await tester.pumpAndSettle();
        await _skip(tester, 2);
      },
    );
  });

  testLayout(
    'Setup, step 1',
    _client,
    open: (tester) async {
      await tester.pumpAndSettle();
      await press(tester, find.widgetWithText(ForgeChip, 'GitHub'));
    },
  );
  testLayout('Setup with a config that does not load', () => _client()..config.problem = 'line 4: unknown key');
  testLayout(
    'Setup, step 2',
    _client,
    open: (tester) async {
      await tester.pumpAndSettle();
      await _skip(tester, 1);
      final install = tester.widget<AppButton>(find.byType(AppButton).first);
      install.onPressed!();
      await tester.pumpAndSettle();
    },
  );
  testLayout(
    'Setup, step 2 with images',
    () => _client(tart: SetupToolState.installed, docker: SetupToolState.installed)
      ..config.settings = {
        'images': [
          {
            'name': 'xcode',
            'labels': ['xcode'],
          },
        ],
        'docker': {'enabled': true, 'platform': 'linux/amd64'},
      },
    open: (tester) async {
      await tester.pumpAndSettle();
      await _skip(tester, 1);
    },
  );
  testLayout(
    'Setup, step 3',
    () => _client(tart: SetupToolState.installed, docker: SetupToolState.installed)
      ..config.settings = {
        'docker': {'enabled': true},
      },
    open: (tester) async {
      await tester.pumpAndSettle();
      await _skip(tester, 2);
      await press(tester, find.byType(IconButton).first);
    },
  );
  testLayout(
    'Setup, step 2 by hand',
    _byHand,
    open: (tester) async {
      await tester.pumpAndSettle();
      await _skip(tester, 1);
      tester.widget<AppButton>(find.byType(AppButton).first).onPressed!();
      await tester.pumpAndSettle();
    },
  );
  testLayout(
    'Setup, step 2 with an image to build by hand',
    () => _byHand(docker: SetupToolState.installed),
    open: (tester) async {
      await tester.pumpAndSettle();
      await _skip(tester, 1);
    },
  );
}
