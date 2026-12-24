import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/desktop/fake_desktop.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_app/state/account_status.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/components/fields.dart';
import 'package:kinhin_app/ui/pages/accounts/accounts_words.dart';
import 'package:kinhin_app/ui/pages/accounts/combo_field.dart';
import 'package:kinhin_app/ui/pages/accounts/forge_card.dart';
import 'package:kinhin_app/ui/pages/accounts/forge_picker.dart';
import 'package:kinhin_app/ui/pages/accounts/token_needs_panel.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_driver.dart';
import '../support/form_driver.dart';

Future<void> _open(WidgetTester tester, FakeKinhinClient client, {Size? size, FakeDesktop? desktop}) async {
  await openApp(tester, client, size: size ?? const Size(1000, 680), desktop: desktop);
  await goTo(tester, Section.accounts);
}

Finder _chip(String forge) => find.widgetWithText(ForgeChip, forge);

Finder _card(String forge) => find.widgetWithText(ForgeCard, forge).first;

Finder _in(String forge, Finder what) => find.descendant(of: _card(forge), matching: what);

List<String> _accounts(FakeKinhinClient client, Config config) => [
  for (final account in config.accounts ?? const <ConfigAccount>[])
    '${account.name?.value} ${account.scope?.value} ${account.instance?.value ?? ''}'.trim(),
];

Future<List<String>> _saved(FakeKinhinClient client) async => _accounts(client, (await client.config.read()).config!);

void main() {
  testWidgets('shows a card for each picked forge, and the other accounts', (tester) async {
    await _open(tester, FakeKinhinClient(DemoFleet.running), size: const Size(1440, 1700));
    expect(find.text('Where kinhin picks up jobs. Tokens live in your Keychain, never in a file.'), findsOneWidget);
    expect(find.byType(ForgeCard), findsNWidgets(3));
    expect(find.text('Token stored in your Keychain ✓ — paste a new one only to replace it.'), findsNWidgets(2));
    expect(_in('Gitea', find.text('Not connected yet.')), findsOneWidget);
    expect(find.text('GitHub · client-b @ github.example.com'), findsOneWidget);
    expect(find.text('No token yet — paste one to connect.'), findsOneWidget);
    expect(find.text('Experimental'), findsNothing, reason: 'all seven were tried');
    expect(find.text('Group or project'), findsOneWidget, reason: "GitLab's own word");
  });

  testWidgets('connects a new forge and serves a repository', (tester) async {
    final client = FakeKinhinClient(DemoFleet.running);
    await _open(tester, client);
    await press(tester, _chip('Forgejo'));
    expect(_in('Forgejo', find.text('Connect first to choose a repository')), findsOneWidget);
    await press(tester, _in('Forgejo', buttonNamed('Connect')));
    expect(find.text('Enter your Forgejo server address first.'), findsOneWidget);
    await typeInto(tester, 'Forgejo server address', 'https://git.example.com');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await press(tester, _in('Forgejo', buttonNamed('Connect')));
    expect(find.text('Paste a token first.'), findsOneWidget);
    await typeInto(tester, 'Forgejo access token', 'bad');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.textContaining("That token didn't work — 401 unauthorized\nIt needs — Access token: "), findsOneWidget);
    final field = tester.widget<TextField>(fieldNamed('Forgejo access token'));
    expect([field.controller!.text, field.obscureText], ['bad', true], reason: 'to correct it');

    await typeInto(tester, 'Forgejo access token', 'secret');
    await press(tester, _in('Forgejo', buttonNamed('Connect')));
    expect(find.text('Connected ✓ — 24 repositories visible. Pick one below.'), findsOneWidget);
    expect(field.controller!.text, isEmpty);
    await press(tester, _in('Forgejo', find.byTooltip('Show the repositories that the token can see')));
    await press(tester, find.widgetWithText(MenuItemButton, 'acme/infra'));
    expect(find.text('Now serving acme/infra on Forgejo ✓'), findsOneWidget);
    expect((await _saved(client)).last, 'forgejo acme/infra https://git.example.com');
    expect(tester.widget<TextField>(fieldNamed('Forgejo server address')).enabled, isFalse);
  });

  testWidgets('a forge that lists nothing takes the scope with the token', (tester) async {
    final client = FakeKinhinClient(DemoFleet.running)..accounts.notInUse = 'the pool is gone';
    await _open(tester, client);
    await press(tester, _chip('Azure DevOps'));
    await typeInto(tester, 'Azure DevOps server address', 'https://dev.azure.com/acme');
    await typeInto(tester, 'Azure DevOps access token', 'secret');
    await press(tester, _in('Azure DevOps', buttonNamed('Connect')));
    expect(
      find.text('Fill in “Agent pool” first — kinhin can only check this token together with it.'),
      findsOneWidget,
    );
    await typeInto(tester, 'Azure DevOps repository or organization to serve', 'linux');
    await press(tester, _in('Azure DevOps', buttonNamed('Connect')));
    expect(find.text('Token works against linux'), findsOneWidget);
    expect(await _saved(client), contains('azuredevops linux https://dev.azure.com/acme'));

    await typeInto(tester, 'Azure DevOps access token', 'other');
    await press(tester, _in('Azure DevOps', buttonNamed('Replace')));
    expect(find.text("Token stored ✓, but the fleet doesn't use it yet — the pool is gone"), findsOneWidget);
  });

  testWidgets('the repository can be typed, and is saved with Enter or by leaving the field', (tester) async {
    final client = FakeKinhinClient(DemoFleet.running);
    await _open(tester, client);
    const field = 'GitHub repository or organization to serve';
    await typeInto(tester, field, 'service-1');
    expect(find.byType(MenuItemButton), findsNWidgets(10), reason: 'service-1 and service-10 to 18');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(MenuItemButton), findsNothing);
    expect(await _saved(client), contains('github service-1'));
    expect(find.text('Token works against service-1'), findsOneWidget);

    await typeInto(tester, field, 'acme/mob');
    await press(tester, find.widgetWithText(MenuItemButton, 'acme/mobile'));
    expect(await _saved(client), contains('github acme/mobile'));

    await typeInto(tester, field, 'acme/docs');
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pumpAndSettle();
    expect(await _saved(client), contains('github acme/docs'));

    final list = find.byTooltip('Show the repositories that the token can see').first;
    await press(tester, list);
    expect(find.byType(MenuItemButton), findsAtLeastNWidgets(10), reason: 'the whole list again');
    await press(tester, list);
    expect(find.byType(MenuItemButton), findsNothing);
  });

  testWidgets('what is not saved says why', (tester) async {
    final client = FakeKinhinClient(DemoFleet.running)..config.check = (_) => 'scope is taken';
    await _open(tester, client);
    await typeInto(tester, 'GitLab repository or organization to serve', 'x');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.textContaining('Not saved — '), findsOneWidget);
    expect(find.textContaining('scope is taken'), findsOneWidget);

    await typeInto(tester, 'GitLab access token', 'secret');
    await pressRefused(tester, client, _in('GitLab', buttonNamed('Replace')));
    expect(find.textContaining("Couldn't save the token — "), findsOneWidget);
    final field = tester.widget<TextField>(fieldNamed('GitLab access token'));
    expect([field.controller!.text, field.obscureText], ['secret', true], reason: 'to try again');
    expect(find.textContaining('secret'), findsOneWidget, reason: 'only there');
  });

  testWidgets('stops serving a forge after a question', (tester) async {
    final client = FakeKinhinClient(DemoFleet.running);
    await _open(tester, client);
    await press(tester, _chip('GitLab'));
    expect(find.text('Stop serving GitLab?'), findsOneWidget);
    expect(find.text('This removes its account and token.'), findsOneWidget);
    await press(tester, buttonNamed('Cancel'));
    expect(client.accounts.stored, contains('gitlab'));

    await press(tester, _in('GitLab', buttonNamed('Remove')));
    await pressRefused(tester, client, buttonNamed('Remove account and token'));
    expect(find.textContaining("Couldn't remove — "), findsOneWidget);

    await press(tester, _in('GitLab', buttonNamed('Remove')));
    await press(tester, buttonNamed('Remove account and token'));
    expect(find.widgetWithText(ForgeCard, 'GitLab'), findsNothing);
    expect(client.accounts.stored, isNot(contains('gitlab')));
    expect(await _saved(client), hasLength(3));
  });

  testWidgets('a forge with nothing saved goes without a question', (tester) async {
    await _open(tester, FakeKinhinClient(DemoFleet.running));
    await press(tester, _chip('Buildkite'));
    expect(find.byType(ForgeCard), findsNWidgets(4));
    expect(fieldNamed('Buildkite server address'), findsNothing);
    await press(tester, _chip('Buildkite'));
    expect(find.byType(ForgeCard), findsNWidgets(3));
  });

  testWidgets('adds another account, gives it a token and removes it', (tester) async {
    final client = FakeKinhinClient(DemoFleet.running);
    await _open(tester, client);
    expect(canPress(tester, 'Add account'), isFalse);
    await press(tester, find.byType(AppSelect<ForgeId>));
    await press(tester, find.widgetWithText(MenuItemButton, 'Azure DevOps'));
    expect(find.text('Agent pool'), findsOneWidget);
    await typeInto(tester, 'Name', 'Client-B');
    await typeInto(tester, 'Agent pool', 'linux');
    await press(tester, buttonNamed('Add account'));
    expect(find.text('Not added — enter the Azure DevOps server address.'), findsOneWidget);
    await typeInto(tester, 'Server address', 'https://dev.azure.com/acme');
    await press(tester, buttonNamed('Add account'));
    expect(find.text("Not added — an account named 'client-b' already exists"), findsOneWidget);
    await typeInto(tester, 'Name', 'pool');
    await pressRefused(tester, client, buttonNamed('Add account'));
    expect(find.textContaining('busy'), findsOneWidget);
    await press(tester, buttonNamed('Add account'));
    expect(find.text("Added 'pool' — paste its token below."), findsOneWidget);
    expect(find.text('Azure DevOps · linux @ dev.azure.com'), findsOneWidget);

    await typeInto(tester, 'pool access token', 'secret');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Token works against linux'), findsOneWidget);
    expect(client.accounts.stored, contains('pool'));

    await press(tester, buttonNamed('Remove').last);
    expect(find.text('Stop serving pool?'), findsOneWidget);
    await press(tester, buttonNamed('Remove account and token'));
    expect(find.text("Removed 'pool'."), findsOneWidget);
    expect(await _saved(client), hasLength(4));
  });

  testWidgets('an account whose token could not be deleted stays, to try again', (tester) async {
    final client = FakeKinhinClient(DemoFleet.running)..accounts.stored['client-b'] = ForgeId.github;
    await _open(tester, client);
    await press(tester, buttonNamed('Remove').last);
    // The file is changed; then the connection goes.
    client.config.check = (_) {
      Future.microtask(() => client.connection.failure = const DaemonNotRunning()).ignore();
      return null;
    };
    await press(tester, buttonNamed('Remove account and token'));
    expect(client.accounts.stored, contains('client-b'));
    expect(find.textContaining("Couldn't remove — "), findsOneWidget);
    expect(find.text('GitHub · client-b @ github.example.com'), findsOneWidget);
    expect(canPress(tester, 'Add account'), isFalse);
  });

  testWidgets('opens the page that creates a token', (tester) async {
    final desktop = FakeDesktop();
    await _open(tester, FakeKinhinClient(DemoFleet.running), desktop: desktop);
    await press(tester, _in('GitHub', buttonNamed('Create token…')).first);
    expect(desktop.opened, ['https://github.com/settings/personal-access-tokens/new']);
    desktop.canOpen = false;
    await press(tester, _in('GitHub', buttonNamed('Create token…')).last);
    expect(find.text("Couldn't open it"), findsOneWidget);
    expect(find.text('https://github.com/settings/tokens/new'), findsOneWidget);
    await press(tester, buttonNamed('OK'));

    final handle = tester.ensureSemantics();
    tester.semantics.tap(find.semantics.byLabel('Create token: Fine-grained token').first);
    await tester.pumpAndSettle();
    expect(desktop.opened, hasLength(3));
    handle.dispose();
  });

  testWidgets('the permissions fold, and open again when a token is refused', (tester) async {
    await _open(tester, FakeKinhinClient(DemoFleet.running));
    final panel = _in('Gitea', find.byType(TokenNeedsPanel));
    Finder create() => find.descendant(of: panel, matching: buttonNamed('Create token…'));
    await press(tester, find.descendant(of: panel, matching: find.text('Token permissions needed')));
    expect(create(), findsNothing);
    await typeInto(tester, 'Gitea access token', 'bad');
    await press(tester, _in('Gitea', buttonNamed('Connect')));
    expect(create(), findsOneWidget);
  });

  testWidgets('a file that does not load leaves only the way to mend it', (tester) async {
    final desktop = FakeDesktop();
    final client = FakeKinhinClient(DemoFleet.running)..config.problem = 'line 4: bad indentation';
    await _open(tester, client, desktop: desktop);
    expect(
      find.text('config.yaml has a problem — line 4: bad indentation. Fix it in Runtimes → Edit YAML.'),
      findsOneWidget,
    );
    expect(find.text('The add form is hidden until config.yaml loads.'), findsOneWidget);
    expect(find.byType(ForgePicker), findsNothing);
    await press(tester, buttonNamed('Open config'));
    expect(desktop.opened, ['/Users/me/.kinhin/config.yaml']);
  });

  testWidgets('without the daemon it shows the last answer, and nothing can be changed', (tester) async {
    final client = FakeKinhinClient(DemoFleet.running);
    await _open(tester, client);
    client.failure = const DaemonNotRunning();
    await tester.pump(const Duration(seconds: 31));
    await tester.pumpAndSettle();
    expect(find.textContaining('Fleet not responding'), findsOneWidget);
    expect(find.byType(ForgeCard), findsNWidgets(3));
    for (final label in const ['Remove', 'Replace', 'Connect', 'Add account']) {
      expect(canPress(tester, label), isFalse, reason: label);
    }
    await press(tester, _chip('Forgejo'));
    expect(find.byType(ForgeCard), findsNWidgets(3));
  });

  testWidgets('what is typed survives a resize, and the cards move to more columns', (tester) async {
    await _open(tester, FakeKinhinClient(DemoFleet.running), size: const Size(350, 600));
    await typeInto(tester, 'Gitea access token', 'half');
    for (final width in const [1000.0, 1440.0, 1920.0, 350.0]) {
      await resize(tester, Size(width, 900));
      final field = tester.widget<TextField>(fieldNamed('Gitea access token'));
      expect(field.controller!.text, 'half', reason: '$width');
    }
    await resize(tester, const Size(1440, 900));
    expect(tester.getTopLeft(_card('Gitea')).dx, greaterThan(tester.getTopRight(_card('GitHub')).dx));
  });

  testWidgets('another system has no Keychain', (tester) async {
    final client = FakeKinhinClient(DemoFleet.running)..host.system = HostSystem.linux;
    await _open(tester, client);
    expect(find.textContaining('Keychain'), findsNothing);
    expect(find.text('Token stored on this machine ✓ — paste a new one only to replace it.'), findsNWidgets(2));
    client.accounts.locked = 'no secret service';
    await goTo(tester, Section.fleet);
    await goTo(tester, Section.accounts);
    expect(find.text('Credential store error — no secret service'), findsWidgets);
  });

  testWidgets('a Mac says when its Keychain is locked', (tester) async {
    await _open(tester, FakeKinhinClient(DemoFleet.running)..accounts.locked = 'locked');
    expect(find.text('Keychain error — locked'), findsWidgets);
  });

  testWidgets('a forge that was never tried is marked', (tester) async {
    await showWidget(tester, ForgeChip(const ForgeId('sourcehut'), selected: false, onTap: () {}));
    expect(find.text('sourcehut'), findsOneWidget);
    expect(find.widgetWithText(AppBadge, 'Experimental'), findsOneWidget);
  });

  testWidgets('a field without suggestions is only a field', (tester) async {
    var text = '';
    await showWidget(
      tester,
      StatefulBuilder(
        builder: (context, setState) => ComboField(
          label: 'Repo',
          semanticLabel: 'Repo',
          listLabel: 'Show',
          value: text,
          options: const [],
          onChanged: (next) => setState(() => text = next),
          onCommit: () {},
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'acme');
    await tester.pumpAndSettle();
    expect((text, find.byType(MenuItemButton).evaluate().length), ('acme', 0));
  });

  test('each forge has its own words', () {
    final t = AppLocale.en.buildSync();
    expect({for (final forge in ForgeId.known) t.scopeLabel(forge)}, hasLength(5));
    expect({for (final forge in ForgeId.known) t.scopeHint(forge)}, hasLength(5));
    expect({for (final forge in ForgeId.known) t.serverHint(forge)}, hasLength(4));
    expect({for (final forge in ForgeId.known) t.forgeName(forge)}, hasLength(7));
  });

  test('says when only the token of a removed account is left', () {
    final t = AppLocale.en.buildSync();
    expect(t.listStatus(const TokenLeft(DaemonRefused('busy'))), startsWith("Couldn't remove — "));
  });

  group('a server that strict cannot serve', () {
    FakeKinhinClient refused() {
      final client = FakeKinhinClient(DemoFleet.running);
      client.accounts.stored['gitea'] = ForgeId.gitea;
      client.config.settings = {
        'accounts': [
          {'name': 'gitea', 'forge': 'gitea', 'scope': 'acme/web', 'instance': 'http://10.0.0.8:3000'},
          {'name': 'lab', 'forge': 'gitlab', 'scope': 'acme', 'instance': 'http://lab.lan'},
          {'name': 'github', 'forge': 'github', 'scope': 'acme'},
        ],
      };
      return client;
    }

    final note = find.textContaining('Strict starts no runner for this account, so its jobs wait.');
    const trust = 'shared or none means you trust everything that account runs.';

    testWidgets('is said in its card, where the user can trust it', (tester) async {
      final client = refused();
      await _open(tester, client, size: const Size(1000, 3000));
      expect(note, findsNWidgets(2));
      expect(_in('GitHub', note), findsNothing);
      expect(_in('Gitea', find.textContaining('10.0.0.8 is on this machine or a private network')), findsOneWidget);
      expect(_in('Gitea', find.text(trust)), findsOneWidget);
      await press(tester, _in('Gitea', find.text('Fleet (strict)')));
      await press(tester, find.widgetWithText(MenuItemButton, 'shared'));
      final accounts = (await client.config.read()).config!.accounts!;
      expect([for (final account in accounts) account.isolation], ['shared', null, null]);
      expect(_in('Gitea', note), findsNothing);
      expect(note, findsOneWidget, reason: 'the other account keeps its level');
    });

    testWidgets('is said with the reason of the daemon, and shared is offered only where it helps', (tester) async {
      for (final (code, projects, helps) in const [
        (IsolationRefusalCode.outsideRunner, <Object>[], true),
        (IsolationRefusalCode.widenedContainer, <Object>[], true),
        (IsolationRefusalCode('eclipse'), <Object>[], false),
        (
          IsolationRefusalCode.widenedContainer,
          [
            {'pattern': 'acme/web', 'isolation': 'strict'},
          ],
          false,
        ),
      ]) {
        final client = refused()
          ..isolation.refusedAccounts = const ['github']
          ..isolation.accountRefusals = [
            IsolationRefusedAccount(name: 'github', code: code, reason: 'the reason of ${code.raw}'),
          ];
        client.config.settings = {
          'accounts': [
            {'name': 'github', 'forge': 'github', 'scope': 'acme'},
          ],
          'projects': projects,
        };
        await _open(tester, client, size: const Size(1000, 3000));
        expect(_in('GitHub', find.textContaining('the reason of ${code.raw}')), findsOneWidget, reason: code.raw);
        expect(_in('GitHub', find.text('Fleet (strict)')), helps ? findsOneWidget : findsNothing, reason: code.raw);
        expect(_in('GitHub', find.text(trust)), helps ? findsOneWidget : findsNothing, reason: code.raw);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('says why the level was not saved', (tester) async {
      final client = refused();
      await _open(tester, client, size: const Size(1000, 3000));
      await press(tester, _in('Gitea', find.text('Fleet (strict)')));
      await pressRefused(tester, client, find.widgetWithText(MenuItemButton, 'none'));
      expect(find.text("Couldn't save the setting"), findsOneWidget);
      expect((await client.config.read()).config!.accounts!.first.isolation, isNull);
    });

    // The daemon knows more than the file: this address looks like any other.
    FakeKinhinClient told({bool saved = true, String? mode}) {
      final client = FakeKinhinClient(DemoFleet.running)
        ..accounts.strictRefusal =
            'isolation: strict refuses this: a runner here could never register. Set isolation: shared to use it';
      client.accounts.stored
        ..clear()
        ..['gitea'] = ForgeId.gitea;
      client.config.settings = {
        'isolation': ?mode,
        'accounts': [
          if (saved) {'name': 'gitea', 'forge': 'gitea', 'scope': 'acme/web', 'instance': 'https://git.example.com'},
        ],
      };
      return client;
    }

    testWidgets('has the reason of the daemon, and shared is offered and not chosen', (tester) async {
      final client = told();
      await _open(tester, client, size: const Size(1000, 3000));
      expect(_in('Gitea', find.textContaining('so its jobs wait. ${client.accounts.strictRefusal}')), findsOneWidget);
      expect((await client.config.read()).config!.accounts!.single.isolation, isNull);
      await press(tester, _in('Gitea', find.text('Fleet (strict)')));
      await press(tester, find.widgetWithText(MenuItemButton, 'shared'));
      expect((await client.config.read()).config!.accounts!.single.isolation, 'shared');
      expect(note, findsNothing);
    });

    testWidgets('has the reason before the account is saved, unless the fleet is not strict', (tester) async {
      for (final mode in [null, 'shared']) {
        final client = told(saved: false, mode: mode);
        await _open(tester, client, size: const Size(1000, 3000));
        await tester.enterText(_in('Gitea', find.byType(TextField)).first, 'https://git.example.com');
        await tester.enterText(_in('Gitea', find.byType(TextField)).at(1), 'bad');
        await press(tester, _in('Gitea', find.text('Replace')));
        expect(_in('Gitea', note), mode == null ? findsOneWidget : findsNothing, reason: '$mode');
        expect(find.text('Isolation level'), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testLayout('Accounts that the daemon says strict refuses', told, open: (tester) => goTo(tester, Section.accounts));
    testLayout('Accounts that strict cannot serve', refused, open: (tester) => goTo(tester, Section.accounts));
  });

  testLayout('Accounts', () => FakeKinhinClient(DemoFleet.running), open: (tester) => goTo(tester, Section.accounts));
  testLayout(
    'Accounts with a broken file',
    () => FakeKinhinClient(DemoFleet.running)..config.problem = 'line 4: bad indentation',
    open: (tester) => goTo(tester, Section.accounts),
  );
  testLayout(
    'Accounts with a token that is not in use',
    () => FakeKinhinClient(DemoFleet.running)..accounts.notInUse = 'the forge refused it',
    open: (tester) async {
      await goTo(tester, Section.accounts);
      final token = find.byWidgetPredicate((it) => it is TextField && it.obscureText).first;
      await tester.ensureVisible(token);
      await tester.enterText(token, 'secret');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.textContaining('the forge refused it'), findsOneWidget);
    },
  );
}
