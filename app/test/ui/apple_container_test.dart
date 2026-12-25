import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/rpc_kinhin_client.dart';
import 'package:kinhin_app/desktop/fake_system_services.dart';
import 'package:kinhin_app/desktop/fake_tray.dart';
import 'package:kinhin_app/desktop/system_services.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/app_card.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/components/choices.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_driver.dart';
import '../support/form_driver.dart';
import '../support/recorded_daemon.dart';

const _noKernel = 'no Linux kernel is installed, so no container can start: container system kernel set --recommended';
const _stopped = 'the container system service is not running — start it with: container system start';

const _card = 'Linux (Apple container)';

const _options = [
  {
    'id': 'container-brew',
    'method': 'brew',
    'title': 'Apple container via Homebrew',
    'detail': 'Linux containers as lightweight VMs.',
    'command': 'brew install container && container system start --enable-kernel-install',
    'manualURL': 'https://github.com/apple/container/releases',
    'needsHomebrew': true,
    'needsTerminal': false,
  },
];

/// The recording [name] made into the Rust daemon of a Mac with Docker and Apple container. No such daemon was recorded:
/// the parts have the form of `crates/kinhin-daemon/src/tools/container.rs`.
RecordedDaemon _mac(String name, {String? problem, bool broken = false}) {
  final daemon = RecordedDaemon(name);
  daemon.payload('host_info').addAll({
    'system': 'macos',
    'chip': 'Apple M4 Pro',
    'name': 'studio',
    'runtimes': ['docker', 'appleContainer', 'host'],
  });
  const image = {'name': 'kinhin-linux:latest, kinhin-big:latest', 'state': 'missing'};
  (daemon.payload('setup_status')['tools']! as List<Object?>).insert(0, {
    'image': image,
    'options': _options,
    'problem': ?problem,
    'runtime': 'appleContainer',
    'state': broken ? 'stopped' : 'installed',
  });
  (daemon.payload('runtimes_status')['tools']! as List<Object?>).insert(0, {
    'builtImages': ['kinhin-linux:latest'],
    'health': broken ? 'broken' : 'ready',
    'image': image,
    'installOptions': _options,
    'labels': ['self-hosted', 'linux', 'arm64'],
    'path': '/opt/homebrew/bin/container',
    'problem': ?problem,
    'runtime': 'appleContainer',
    'source': 'Homebrew',
  });
  if (daemon.answers['config_get'] case {'payload': {'config': final Map<String, Object?> config}}) {
    config['container'] = {'enabled': true};
    config['runtimes'] = {'default': 'docker'};
  }
  return daemon;
}

/// [finder] in the card with [title].
Finder _inCard(String title, Finder finder) => find.descendant(
  of: find.ancestor(of: find.text(title), matching: find.byType(AppCard)),
  matching: finder,
);

/// The Rust daemon on a Mac lists Apple container as a second tool.
void main() {
  Future<void> runtimes(WidgetTester tester, RecordedDaemon daemon) async {
    await openApp(tester, RpcKinhinClient(daemon), size: const Size(1000, 900));
    await goTo(tester, Section.runtimes);
  }

  testWidgets('Runtimes shows it ready, with its labels', (tester) async {
    await runtimes(tester, _mac('ready'));
    expect(_inCard(_card, find.text('ready')), findsOneWidget);
    expect(_inCard(_card, find.textContaining('self-hosted, linux, arm64')), findsOneWidget);
    expect(_inCard(_card, find.text('Homebrew · /opt/homebrew/bin/container')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (problem, broken) in [(_noKernel, false), (_stopped, true)]) {
    testWidgets('Runtimes says what it lacks${broken ? '' : ', although its service answers'}', (tester) async {
      await runtimes(tester, _mac('ready', problem: problem, broken: broken));
      expect(_inCard(_card, find.text('needs attention')), findsOneWidget);
      expect(_inCard(_card, find.text('ready')), findsNothing);
      expect(_inCard(_card, find.text(problem)), findsOneWidget);
      expect(find.widgetWithText(AppButton, 'Start service'), findsNothing);
    });

    testWidgets('the wizard says what it lacks${broken ? '' : ', although it is installed'}', (tester) async {
      await openApp(
        tester,
        RpcKinhinClient(_mac('no_accounts', problem: problem, broken: broken)),
        size: const Size(1000, 1200),
      );
      await tester.pumpAndSettle();
      await press(tester, buttonNamed('Skip for now'));
      expect(find.widgetWithText(AppCheckbox, 'Apple container'), findsOneWidget);
      expect(find.textContaining("installed, but it doesn't work — $problem"), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Fleet and the tray show each runtime with its own room', (tester) async {
    final daemon = _mac('live');
    final status = daemon.payload('status');
    status['capacityByRuntime'] = {'appleContainer': '19', 'docker': '18'};
    final docker = (status['records']! as List<Object?>).single! as Map<String, Object?>;
    (status['records']! as List<Object?>).add({
      ...docker,
      'id': 'try-container',
      'runtime': 'appleContainer',
      'runningJobs': [
        {...((docker['runningJobs']! as List<Object?>).single! as Map<String, Object?>), 'runner': 'try-container'},
      ],
    });
    (status['queuedJobs']! as List<Object?>).add({
      'forge': 'live',
      'id': 'second',
      'name': 'arm',
      'pool': 'appleContainer',
      'position': 2,
      'repo': 'live/web',
    });
    final tray = FakeTray();
    await openApp(
      tester,
      RpcKinhinClient(daemon),
      size: const Size(1200, 1400),
      services: SystemServices(window: FakeAppWindow(), tray: tray),
    );
    await tester.pumpAndSettle();
    expect(find.text(_card), findsWidgets);
    expect(find.text('Docker'), findsWidgets);
    expect(find.text('try-container'), findsWidgets);
    expect(find.textContaining('19'), findsWidgets);
    expect(find.textContaining('18'), findsWidgets);
    expect(find.text('arm'), findsOneWidget);
    expect(tray.texts, containsAll([contains('try-container — busy'), contains('4985294b — busy')]));
    expect(tester.takeException(), isNull);
  });

  testLayout(
    'Runtimes with an Apple container that lacks its kernel',
    () => RpcKinhinClient(_mac('ready', problem: _noKernel)),
    open: (tester) => goTo(tester, Section.runtimes),
  );
  testLayout(
    'Setup, step 2 with an Apple container that lacks its kernel',
    () => RpcKinhinClient(_mac('no_accounts', problem: _noKernel)),
    open: (tester) async {
      await tester.pumpAndSettle();
      await press(
        tester,
        find.byWidgetPredicate(
          (it) => it is AppButton && const {'Skip for now', 'Vorerst überspringen', 'تخطي الآن'}.contains(it.label),
        ),
      );
    },
  );
}
