import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/demo_config.dart';
import 'package:kinhin_app/client/fake/fake_isolation_client.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/desktop/fake_desktop.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/background_job.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/app_card.dart';
import 'package:kinhin_app/ui/components/app_dialog.dart';
import 'package:kinhin_app/ui/components/app_row.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/components/choices.dart';
import 'package:kinhin_app/ui/components/fields.dart';
import 'package:kinhin_app/ui/pages/isolation/fleet_isolation_cards.dart';
import 'package:kinhin_app/ui/pages/isolation/host_card.dart';
import 'package:kinhin_app/ui/pages/isolation/levels_card.dart';
import 'package:kinhin_app/ui/pages/isolation/reach_sheet.dart';
import 'package:kinhin_app/ui/pages/isolation/sandbox_cards.dart';
import 'package:kinhin_app/ui/pages/isolation/sandbox_users_cards.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_driver.dart';

// High enough for the whole page, so that nothing needs scrolling.
const _window = Size(1000, 4000);

Finder _button(String label) => find.widgetWithText(AppButton, label);
Finder _inCard(Type card, Finder finder) => find.descendant(of: find.byType(card), matching: finder);

/// [text] in the row called [title].
Finder _inRow(String title, String text) =>
    find.descendant(of: find.widgetWithText(AppRow, title), matching: find.text(text));

Future<FakeKinhinClient> _open(
  WidgetTester tester, {
  Size size = _window,
  FakeDesktop? desktop,
  Map<String, Object?> settings = const {},
  void Function(FakeKinhinClient client)? prepare,
}) async {
  final client = FakeKinhinClient(DemoFleet.running);
  client.config.settings = {...demoConfig(), ...settings};
  prepare?.call(client);
  await openApp(tester, client, size: size, desktop: desktop);
  await goTo(tester, Section.isolation);
  return client;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// The texts that were copied from now on.
List<String> _copied(WidgetTester tester) {
  final copied = <String>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
    return null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
  return copied;
}

void main() {
  testWidgets('shows the level of the fleet and of what differs from it', (tester) async {
    await _open(
      tester,
      settings: const {
        'runner_sandbox': true,
        'accounts': <Object?>[],
        'runtimes': {
          'routes': [
            {'pattern': 'acme/ios', 'runtime': 'tart', 'isolation': 'none'},
          ],
        },
      },
    );
    expect(find.text('Isolation level'), findsOneWidget);
    expect(_inRow('Fleet-wide isolation:', 'not set (strict)'), findsOneWidget);
    expect(_inRow('Project acme/web', 'shared'), findsOneWidget);
    expect(_inRow('Route acme/ios', 'none'), findsOneWidget);
    expect(_inRow('runner_sandbox', 'On'), findsOneWidget);
    expect(find.text('No effect: every runner here is strict.'), findsOneWidget);
    expect(find.byType(AccountsCard), findsNothing);
    expect(find.text('Nothing is configured to run unisolated on this Mac.'), findsOneWidget);
  });

  testWidgets('shows the level that is written for the fleet', (tester) async {
    await _open(tester, settings: const {'isolation': 'shared'});
    expect(_inRow('Fleet-wide isolation:', 'shared'), findsOneWidget);
    expect(_inCard(AccountsCard, find.text('Fleet (shared)')), findsNWidgets(4));
    expect(_inRow('runner_sandbox', 'Off'), findsOneWidget);
  });

  testWidgets('gVisor cannot be turned on', (tester) async {
    await _open(tester);
    expect(tester.widget<AppSwitch>(_inCard(JobsCard, find.byType(AppSwitch))).onChanged, isNull);
    expect(find.textContaining('no runsc runtime was found on this Mac'), findsOneWidget);
  });

  group('the level of an account', () {
    Future<void> choose(WidgetTester tester, String now, String next) async {
      await _tap(tester, find.descendant(of: find.widgetWithText(AppRow, 'gitlab'), matching: find.text(now)));
      await _tap(tester, find.widgetWithText(MenuItemButton, next));
    }

    testWidgets('is written to config.yaml, and taken out again', (tester) async {
      final client = await _open(tester, prepare: (client) => client.isolation.refusedAccounts = const ['gitlab']);
      expect(find.text('Strict starts no runner for this account, so its jobs wait.'), findsOneWidget);
      Future<String?> written() async => (await client.config.read()).config!.accounts![1].isolation;
      await choose(tester, 'Fleet (strict)', 'none');
      expect(await written(), 'none');
      expect(_inRow('gitlab', 'none'), findsOneWidget);
      await choose(tester, 'none', 'Fleet (strict)');
      expect(await written(), isNull);
    });

    testWidgets('has the reason of the daemon when it gives one', (tester) async {
      const reason = 'the server does not limit a runner to one job.';
      await _open(
        tester,
        prepare: (client) => client.isolation
          ..refusedAccounts = const ['gitlab']
          ..accountRefusals = const [
            IsolationRefusedAccount(code: IsolationRefusalCode.noOneJobLimit, name: 'gitlab', reason: reason),
          ],
      );
      expect(find.text('Strict starts no runner for this account, so its jobs wait. $reason'), findsOneWidget);
    });

    testWidgets('has the reason for every code, also for one that this version does not know', (tester) async {
      for (final code in [...IsolationRefusalCode.known, const IsolationRefusalCode('eclipse')]) {
        await _open(
          tester,
          prepare: (client) => client.isolation
            ..refusedAccounts = const ['gitlab']
            ..accountRefusals = [
              IsolationRefusedAccount(code: code, name: 'gitlab', reason: 'because of ${code.raw}.'),
            ],
        );
        expect(find.textContaining('its jobs wait. because of ${code.raw}.'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('has the words of the daemon when the server is not what is in the way', (tester) async {
      Future<void> openWith(IsolationRefusalCode code) => _open(
        tester,
        settings: const {
          'accounts': [
            {'name': 'gitea', 'forge': 'gitea', 'scope': 'acme/api', 'instance': 'http://10.0.0.8:3000'},
          ],
        },
        prepare: (client) => client.isolation
          ..refusedAccounts = const ['gitea']
          ..accountRefusals = [IsolationRefusedAccount(code: code, name: 'gitea', reason: 'its own words')],
      );
      await openWith(IsolationRefusalCode.privateServer);
      expect(find.textContaining('10.0.0.8 is on this machine or a private network'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await openWith(IsolationRefusalCode.noOneJobLimit);
      expect(find.textContaining('its own words'), findsOneWidget);
      expect(find.textContaining('10.0.0.8 is on this machine or a private network'), findsNothing);
    });

    testWidgets('says when a project holds it strict', (tester) async {
      await _open(
        tester,
        settings: const {
          'accounts': [
            {'name': 'gitea', 'forge': 'gitea', 'scope': 'moon', 'instance': 'http://10.0.0.8:3000'},
          ],
          'projects': [
            {'pattern': 'acme/api', 'isolation': 'strict'},
          ],
        },
      );
      expect(find.textContaining('A project or route in config.yaml asks for strict'), findsOneWidget);
    });

    testWidgets('says why it was not saved', (tester) async {
      final client = await _open(tester);
      client.config.check = (_) => 'gitlab needs strict';
      await choose(tester, 'Fleet (strict)', 'shared');
      expect(find.text("Couldn't save the setting"), findsOneWidget);
      expect(find.text('gitlab needs strict'), findsOneWidget);
      await _tap(tester, _button('OK'));
      expect(_inRow('gitlab', 'Fleet (strict)'), findsOneWidget);
    });
  });

  group('runners per strict VM', () {
    const oneAccount = {
      'accounts': [
        {'name': 'github', 'forge': 'github', 'scope': 'acme'},
      ],
    };

    testWidgets('are off at one, and shared above', (tester) async {
      final client = await _open(tester, settings: oneAccount);
      expect(_inCard(RunnersCard, find.text('Off')), findsOneWidget);
      await _tap(tester, find.byTooltip('Runners per VM: more'));
      expect((await client.config.read()).config!.runnersPerVm, 2);
      expect(_inCard(RunnersCard, find.text('On')), findsOneWidget);
      expect(find.textContaining('Jobs share each strict macOS VM'), findsOneWidget);
    });

    testWidgets('are held at one by an account that cannot share', (tester) async {
      await _open(tester, settings: const {'runners_per_vm': 3});
      expect(_inCard(RunnersCard, find.text('Held at 1')), findsOneWidget);
      expect(find.textContaining("Held at 1: gitlab (GitLab) can't share a strict VM"), findsOneWidget);
    });

    testWidgets('say why the number was not saved', (tester) async {
      final client = await _open(tester);
      client.connection.failOnce = const DaemonRefused('read-only file');
      await _tap(tester, find.byTooltip('Runners per VM: more'));
      expect(find.text('read-only file'), findsOneWidget);
    });
  });

  testWidgets('shows what each sandbox profile allows, and keeps the choice when the window changes', (tester) async {
    await _open(tester);
    expect(find.text('No network.'), findsOneWidget);
    await _tap(tester, find.text('node'));
    expect(find.text('registry.npmjs.org'), findsOneWidget);
    await _tap(tester, find.text('xcode'));
    expect(find.textContaining('<run>/derived-data'), findsOneWidget);
    expect(find.textContaining('opens the temporary folder'), findsOneWidget);
    await resize(tester, const Size(1800, 2500));
    expect(find.textContaining('<run>/derived-data'), findsOneWidget);
  });

  testWidgets('says what the sandbox engine lacks, and copies the command', (tester) async {
    final copied = _copied(tester);
    await _open(tester, prepare: (client) => client.isolation.loseEngine());
    expect(find.text("Sandboxed tasks can't start until everything below is installed."), findsOneWidget);
    expect(_inRow('srt', 'not installed'), findsOneWidget);
    expect(_inRow('ripgrep', '14.1 ✓'), findsOneWidget);
    await _tap(tester, _inCard(EngineCard, _button('Copy command')));
    expect(copied.single, startsWith('brew install node ripgrep'));
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('installs what the sandbox engine lacks, and looks again', (tester) async {
    final client = await _open(
      tester,
      prepare: (client) {
        client.isolation.loseEngine();
        client.jobs.onSucceeded.add((_) => client.isolation.becomeLinux());
      },
    );
    await _tap(tester, _inCard(EngineCard, _button('Install')));
    expect(client.jobs.requests.single.kind, JobKind.installSandbox);
    expect(_inCard(EngineCard, _button('Install')), findsNothing, reason: 'it runs');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(_inCard(EngineCard, find.text('Done.')), findsOneWidget);
    expect(_inRow('srt', '0.0.83 ✓'), findsOneWidget);
  });

  testWidgets('says why the install did not start', (tester) async {
    final client = await _open(tester, prepare: (client) => client.isolation.loseEngine());
    client.connection.failOnce = const DaemonRefused('an image is being made');
    await _tap(tester, _inCard(EngineCard, _button('Install')));
    expect(find.text("Couldn't start the install"), findsOneWidget);
  });

  group('sandboxing as the own user', () {
    bool allowed(WidgetTester tester) => tester.widget<AppSwitch>(_inCard(OwnUserCard, find.byType(AppSwitch))).value;

    testWidgets('is off until an administrator allows it, and then warns', (tester) async {
      await _open(tester);
      expect(allowed(tester), isFalse);
      expect(find.textContaining('Tasks sandboxed as your own user are off'), findsOneWidget);
      await _tap(tester, _inCard(OwnUserCard, find.byType(AppSwitch)));
      expect(allowed(tester), isTrue);
      expect(find.textContaining('A task sandboxed as your own user can read'), findsOneWidget);
    });

    testWidgets('waits for the administrator, for minutes, while the page goes on', (tester) async {
      final answer = Completer<void>();
      final client = await _open(tester, prepare: (client) => client.isolation.administratorAnswers = answer.future);
      AppSwitch control() => tester.widget<AppSwitch>(_inCard(OwnUserCard, find.byType(AppSwitch)));
      await tester.tap(_inCard(OwnUserCard, find.byType(AppSwitch)));
      await tester.pump();
      final waiting = find.textContaining('Waiting for an administrator');
      expect(waiting, findsOneWidget);
      expect((control().value, control().onChanged), (false, null), reason: 'it shows what is so');
      await tester.pump(const Duration(minutes: 5));
      expect(waiting, findsOneWidget);
      // The rest of the page still works.
      await _tap(tester, _button('Details'));
      expect(find.byType(ReachSheet), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      answer.complete();
      await tester.pumpAndSettle();
      expect(waiting, findsNothing);
      expect(control().value, isTrue);
      expect(control().onChanged, isNotNull);
      expect(client.isolation.ownUserAllowed, isTrue);
    });

    testWidgets('stays off without an error when the administrator says no, and is read again', (tester) async {
      final client = await _open(tester, prepare: (client) => client.isolation.administratorRefuses = true);
      client.isolation.gvisorInstalled = true;
      await _tap(tester, _inCard(OwnUserCard, find.byType(AppSwitch)));
      expect(find.byType(AppDialog), findsNothing);
      expect(allowed(tester), isFalse);
      expect(find.textContaining('no runsc runtime was found'), findsNothing, reason: 'a new answer is there');
      client.isolation.administratorRefuses = false;
      await _tap(tester, _inCard(OwnUserCard, find.byType(AppSwitch)));
      expect(allowed(tester), isTrue);
    });

    testWidgets('says why it did not work for any other reason', (tester) async {
      final client = await _open(tester);
      client.connection.failOnce = const DaemonRefused('could not change the setting: no space left');
      await _tap(tester, _inCard(OwnUserCard, find.byType(AppSwitch)));
      expect(find.text('The setting was not changed'), findsOneWidget);
      expect(find.text('could not change the setting: no space left'), findsOneWidget);
      await _tap(tester, _button('OK'));
      expect(allowed(tester), isFalse);
    });
  });

  group('the sandbox users', () {
    Future<void> openWith(WidgetTester tester, IsolationUsers users) =>
        _open(tester, prepare: (client) => client.isolation.users = users);

    testWidgets('are listed with what they do', (tester) async {
      await _open(tester);
      expect(_inRow('Status', 'Installed'), findsOneWidget);
      expect(_inRow('_kinhinsb1', 'Idle'), findsOneWidget);
      expect(_inRow('_kinhinsb2', 'Busy'), findsOneWidget);
      expect(_inRow('Ephemeral per-task users', 'Not checked'), findsOneWidget);
    });

    testWidgets('say whether each task can get its own', (tester) async {
      await openWith(tester, sandboxUsers(perTaskUsers: true));
      expect(_inRow('Ephemeral per-task users', 'Available'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await openWith(tester, sandboxUsers(perTaskUsers: false));
      expect(_inRow('Ephemeral per-task users', 'Not available'), findsOneWidget);
    });

    testWidgets('come with the command that installs them', (tester) async {
      final copied = _copied(tester);
      await openWith(
        tester,
        sandboxUsers(installed: false, ok: false, fix: 'sudo kinhin users', toolProblems: ['srt is missing']),
      );
      expect(_inRow('Status', 'Not installed'), findsOneWidget);
      expect(find.text('srt is missing'), findsOneWidget);
      expect(find.text('Install the sandbox users and their tools in Terminal (one command):'), findsOneWidget);
      await _tap(tester, _inCard(SandboxUsersCard, _button('Copy command')));
      expect(copied, ['sudo kinhin users']);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('say what is wrong, with a command only if there is one', (tester) async {
      await openWith(tester, sandboxUsers(ok: false, fix: 'repair', problems: ['bad shell']));
      expect(_inRow('Status', 'Needs attention'), findsOneWidget);
      expect(find.text('Repair them in Terminal (one command):'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await openWith(tester, sandboxUsers(installed: false, ok: false, problems: ['not trusted']));
      expect(find.text('not trusted'), findsOneWidget);
      expect(_button('Copy command'), findsNothing);
    });
  });

  testWidgets('lists what runs on the host, and what a coming sandbox would block', (tester) async {
    await _open(
      tester,
      settings: const {
        'tasks': [
          {'name': 'deploy', 'run': 'true', 'isolation': 'none'},
        ],
      },
    );
    expect(_inCard(HostCard, find.text('Unisolated')), findsNWidgets(2));
    expect(_inCard(HostCard, find.text('deploy')), findsOneWidget);
    expect(find.textContaining('Host routes run unisolated.'), findsOneWidget);
    expect(find.text('• the iOS Simulator'), findsOneWidget);
    expect(find.textContaining("kinhin's tokens"), findsNothing, reason: 'the Keychain keeps them');
  });

  for (final system in const [HostSystem.linux, HostSystem.windows]) {
    testWidgets('says on $system that a job on the host reads the tokens and uses Docker', (tester) async {
      await _open(
        tester,
        prepare: (client) {
          client.host.system = system;
          client.isolation.becomeLinux();
        },
      );
      expect(
        _inCard(HostCard, find.text("Such a job can read kinhin's tokens, and use Docker if your user can.")),
        findsOneWidget,
      );
      expect(find.text('• reading ~/.ssh and other credentials of the user'), findsOneWidget);
      expect(find.text('• using Docker'), findsOneWidget);
      expect(find.text('• the iOS Simulator'), findsNothing);
    });
  }

  testWidgets('says that no host runner starts when one has to be strict', (tester) async {
    await _open(tester, settings: const {'isolation': 'strict'});
    expect(find.textContaining('no host runner starts (host route acme/legacy asks for isolation)'), findsOneWidget);
  });

  testWidgets('the details say what a task can reach, and open the guide', (tester) async {
    final desktop = FakeDesktop();
    await _open(tester, desktop: desktop);
    await _tap(tester, _button('Details'));
    expect(find.text('With the xcode profile, as your own user'), findsOneWidget);
    await _tap(tester, find.text('Read the Isolation guide'));
    expect(desktop.opened.single, endsWith('docs/isolation.md'));
    await _tap(tester, _button('Close'));
    expect(find.byType(ReachSheet), findsNothing);
  });

  group('a config.yaml that does not load', () {
    testWidgets('hides what depends on it, and can be opened', (tester) async {
      final desktop = FakeDesktop();
      await _open(tester, desktop: desktop, prepare: (client) => client.config.problem = 'accounts: not a list');
      expect(find.text('accounts: not a list'), findsOneWidget);
      for (final card in const [JobsCard, AccountsCard, RunnersCard, HostCard]) {
        expect(find.byType(card), findsNothing);
      }
      expect(find.byType(EngineCard), findsOneWidget);
      await _tap(tester, _button('Open config.yaml'));
      expect(desktop.opened, ['/Users/me/.kinhin/config.yaml']);
      expect(find.byType(Dialog), findsNothing);
    });

    testWidgets('shows its path when nothing opens it', (tester) async {
      await _open(
        tester,
        desktop: FakeDesktop()..canOpen = false,
        prepare: (client) => client.config.problem = 'accounts: not a list',
      );
      await _tap(tester, _button('Open config.yaml'));
      expect(find.text("Couldn't open it"), findsOneWidget);
      expect(find.text('/Users/me/.kinhin/config.yaml'), findsOneWidget);
    });
  });

  testWidgets('leaves out on Linux what only a Mac has', (tester) async {
    await _open(
      tester,
      prepare: (client) {
        client.host.system = HostSystem.linux;
        client.isolation.becomeLinux();
      },
    );
    for (final card in const [RunnersCard, OwnUserCard, SandboxUsersCard, UncheckedCard]) {
      expect(find.byType(card), findsNothing);
    }
    expect(find.byType(ProfileCard), findsOneWidget);
    expect(find.text('Virtual machine'), findsNothing);
    expect(find.text('How jobs and tasks are kept apart from this machine and from each other.'), findsOneWidget);
    expect(find.text('Host (this machine)'), findsOneWidget);
    expect(find.textContaining('Mac'), findsNothing);
    await _tap(tester, _button('Details'));
    expect(find.textContaining(' Mac'), findsNothing);
    expect(find.textContaining('xcode profile'), findsNothing);
    expect(find.textContaining('variables'), findsNothing, reason: 'a task sees only its own processes there');
    expect(find.textContaining('hostile tests'), findsNothing);
    expect(find.textContaining('a kernel exploit gets out'), findsOneWidget);
  });

  group('the sandbox of Linux', () {
    Future<void> openOn(WidgetTester tester, {bool isReady = true}) => _open(
      tester,
      settings: const {'runtimes': <String, Object?>{}},
      prepare: (client) {
        client.host.system = HostSystem.linux;
        client.isolation.becomeLinux(isReady: isReady);
      },
    );

    testWidgets('is never called tested, also when all of it is there', (tester) async {
      await openOn(tester);
      expect(find.textContaining('No physical Linux machine was tried yet'), findsOneWidget);
      expect(find.textContaining('Tested live'), findsNothing);
      for (final (name, version) in [('bubblewrap', '0.9.0 ✓'), ('socat', '1.8.0.0 ✓'), ('srt', '0.0.83 ✓')]) {
        expect(_inRow(name, version), findsOneWidget);
      }
      expect(_inCard(EngineCard, _button('Copy command')), findsNothing);
      expect(find.text('xcode'), findsNothing);
      expect(find.text('Nothing is configured to run unisolated on this machine.'), findsOneWidget);
    });

    testWidgets('says what is missing, with the command of the daemon', (tester) async {
      final copied = _copied(tester);
      await openOn(tester, isReady: false);
      for (final name in ['bubblewrap', 'socat', 'srt']) {
        expect(_inRow(name, 'not installed'), findsOneWidget);
      }
      expect(_inCard(EngineCard, _button('Install')), findsNothing, reason: 'it takes root');
      await _tap(tester, _inCard(EngineCard, _button('Copy command')));
      expect(copied.single, startsWith('sudo apt-get install -y bubblewrap socat ripgrep'));
      await tester.pump(const Duration(seconds: 2));
    });
  });

  testWidgets('says what the engine lacks also when no command helps', (tester) async {
    await _open(
      tester,
      prepare: (client) => client.isolation
        ..loseEngine()
        ..engineInstallCommand = null,
    );
    expect(find.text("Sandboxed tasks can't start until everything below is ready."), findsOneWidget);
    expect(_inCard(EngineCard, _button('Copy command')), findsNothing);
  });

  group('a Mac whose daemon has no sandbox users yet', () {
    FakeKinhinClient partly() {
      final client = FakeKinhinClient(DemoFleet.running);
      client.isolation
        ..users = null
        ..canAllowOwnUser = false
        ..gvisorInstalled = null;
      return client;
    }

    Future<void> open(WidgetTester tester, FakeKinhinClient client) async {
      await openApp(tester, client, size: _window);
      await goTo(tester, Section.isolation);
    }

    testWidgets('shows what was looked at, and names the rest', (tester) async {
      await open(tester, partly());
      expect(_inRow('srt', '0.0.83 ✓'), findsOneWidget);
      expect(_inCard(UncheckedCard, find.byType(AppRow)), findsOneWidget);
      expect(_inRow('Sandbox users', 'Not checked'), findsOneWidget);
      expect(find.textContaining('Not checked: the daemon does not say whether there is a runsc'), findsOneWidget);
      expect(find.textContaining('Tested live'), findsNothing);
    });

    for (final (isAllowed, word) in [(false, 'Off'), (true, 'On')]) {
      testWidgets('has no switch for the own user, which is $word', (tester) async {
        await open(tester, partly()..isolation.ownUserAllowed = isAllowed);
        expect(_inCard(OwnUserCard, find.byType(AppSwitch)), findsNothing);
        expect(_inCard(OwnUserCard, find.text(word)), findsOneWidget);
        expect(find.text("This daemon can't change this setting yet."), findsOneWidget);
      });
    }

    testLayout('Isolation that was checked in part', partly, open: (tester) => goTo(tester, Section.isolation));
  });

  testWidgets('leaves out the sandbox on Windows', (tester) async {
    await _open(
      tester,
      prepare: (client) {
        client.host.system = HostSystem.windows;
        client.isolation.users = null;
      },
    );
    for (final card in const [ProfileCard, EngineCard, OwnUserCard, SandboxUsersCard]) {
      expect(find.byType(card), findsNothing);
    }
    expect(_inCard(LevelsCard, find.byType(ChoiceBox)), findsOneWidget);
    expect(_button('Details'), findsNothing);
  });

  testWidgets('says that the daemon is too old', (tester) async {
    await _open(tester, prepare: (client) => client.failure = const DaemonTooOld());
    expect(find.textContaining('Update the daemon'), findsOneWidget);
    expect(find.byType(AppCard), findsNothing);
  });

  testWidgets('keeps the last picture, greyed and without actions, while the daemon does not answer', (tester) async {
    final client = await _open(tester);
    client.failure = const DaemonNotRunning();
    await tester.pump(const Duration(seconds: 16));
    await tester.pump();
    final grey = find.ancestor(of: find.byType(JobsCard), matching: find.byType(Opacity));
    expect(tester.widget<Opacity>(grey.first).opacity, 0.5);
    expect(tester.widget<AppSwitch>(_inCard(OwnUserCard, find.byType(AppSwitch))).onChanged, isNull);
    expect(tester.widget<AppStepper>(find.byType(AppStepper)).onChanged, isNull);
  });

  testWidgets('the cards go into one, two, then three columns', (tester) async {
    await _open(tester);
    int columns() =>
        {for (final card in find.byType(AppCard).evaluate()) tester.getTopLeft(find.byWidget(card.widget)).dx}.length;
    expect(columns(), 1);
    await resize(tester, const Size(1240, 2000));
    expect(columns(), 2);
    await resize(tester, const Size(1728, 2000));
    expect(columns(), 3);
  });

  group('a daemon that says nothing about the sandbox', () {
    FakeKinhinClient old([HostSystem system = HostSystem.macos]) {
      final client = FakeKinhinClient(DemoFleet.running)..host.system = system;
      client.isolation.isUnknown = true;
      return client;
    }

    testWidgets('still has the settings, and they can be changed', (tester) async {
      final client = await _open(tester, prepare: (client) => client.isolation.isUnknown = true);
      expect(
        find.textContaining('This page needs a newer daemon.'),
        findsNothing,
        reason: 'the rest of the page works',
      );
      for (final card in const [JobsCard, AccountsCard, RunnersCard, HostCard]) {
        expect(find.byType(card), findsOneWidget);
        final grey = find.ancestor(of: find.byType(card), matching: find.byType(Opacity));
        expect(tester.widget<Opacity>(grey.first).opacity, 1);
      }
      await _tap(tester, find.byTooltip('Runners per VM: more'));
      expect((await client.config.read()).config!.runnersPerVm, 2);
    });

    testWidgets('does not look ready', (tester) async {
      await _open(tester, prepare: (client) => client.isolation.isUnknown = true);
      for (final part in const ['Sandbox engine', 'Sandbox as your own user', 'Sandbox users']) {
        expect(_inRow(part, 'Not checked'), findsOneWidget);
      }
      expect(find.textContaining('nothing in this list counts as ready'), findsOneWidget);
      expect(find.textContaining('Not checked: the daemon does not say whether there is a runsc'), findsOneWidget);
      for (final card in const [ProfileCard, EngineCard, OwnUserCard, SandboxUsersCard]) {
        expect(find.byType(card), findsNothing);
      }
      expect(find.textContaining('Tested live'), findsNothing);
    });

    for (final (system, parts) in const [(HostSystem.linux, 1), (HostSystem.windows, 0)]) {
      testWidgets('speaks on ${system.raw} only of what that has', (tester) async {
        await _open(
          tester,
          prepare: (client) => client
            ..host.system = system
            ..isolation.isUnknown = true,
        );
        expect(find.byType(UncheckedCard), parts == 0 ? findsNothing : findsOneWidget);
        expect(_inCard(UncheckedCard, find.byType(AppRow)), findsNWidgets(parts));
        expect(find.byType(JobsCard), findsOneWidget);
      });
    }

    testLayout('Isolation that was not checked', old, open: (tester) => goTo(tester, Section.isolation));
  });

  testWidgets('says why an account gets no runner, by the file and by the fleet', (tester) async {
    await _open(
      tester,
      settings: const {
        'accounts': [
          {'name': 'gitea', 'forge': 'gitea', 'scope': 'acme/api', 'instance': 'http://10.0.0.8:3000'},
          {'name': 'github', 'forge': 'github', 'scope': 'acme'},
          {'name': 'gitlab', 'forge': 'gitlab', 'scope': 'acme'},
        ],
      },
      prepare: (client) => client.strictRefuses = 'accounts.github, accounts.gitlab on tart',
    );
    const refused = 'Strict starts no runner for this account, so its jobs wait.';
    expect(find.textContaining(refused), findsNWidgets(2));
    expect(find.textContaining('$refused 10.0.0.8 is on this machine or a private network'), findsOneWidget);
  });

  testWidgets('shows that gVisor is on in the file', (tester) async {
    await _open(
      tester,
      settings: const {
        'docker': {'runtime_sandbox': 'gvisor'},
      },
      prepare: (client) => client.isolation.gvisorInstalled = true,
    );
    final on = tester.widget<AppSwitch>(_inCard(JobsCard, find.byType(AppSwitch)));
    expect((on.value, on.onChanged), (true, null));
    final how = find.text('runsc was found. docker.runtime_sandbox: gvisor in config.yaml turns this on.');
    expect(how, findsNothing);
    await tester.pumpWidget(const SizedBox());
    await _open(tester, prepare: (client) => client.isolation.gvisorInstalled = true);
    expect(how, findsOneWidget);
  });

  // With everything that can go wrong, which is the longest page.
  FakeKinhinClient client() {
    final client = FakeKinhinClient(DemoFleet.running);
    client.config.settings = {...demoConfig(), 'runners_per_vm': 3};
    client.isolation
      ..loseEngine()
      ..refusedAccounts = const ['gitlab']
      ..users = sandboxUsers(installed: false, ok: false, fix: 'sudo kinhin users', toolProblems: ['no srt']);
    return client;
  }

  testLayout('Isolation', () => FakeKinhinClient(DemoFleet.running), open: (tester) => goTo(tester, Section.isolation));
  testLayout('Isolation on Linux without a sandbox', () {
    final linux = FakeKinhinClient(DemoFleet.running)..host.system = HostSystem.linux;
    linux.isolation.becomeLinux(isReady: false);
    return linux;
  }, open: (tester) => goTo(tester, Section.isolation));
  testLayout('Isolation without a sandbox', client, open: (tester) => goTo(tester, Section.isolation));
  testLayout(
    'the details of the sandbox',
    client,
    open: (tester) async {
      await goTo(tester, Section.isolation);
      await _tap(tester, find.byType(AppButton).first);
      expect(find.byType(ReachSheet), findsOneWidget);
    },
  );
}
