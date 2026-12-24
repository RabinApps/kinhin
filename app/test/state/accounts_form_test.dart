import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/config_file.dart';
import 'package:kinhin_app/state/account_status.dart';
import 'package:kinhin_app/state/accounts_controller.dart';
import 'package:kinhin_app/state/accounts_form.dart';
import 'package:kinhin_app/state/config_controller.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

/// A form on a fake fleet.
final class _Setup {
  _Setup(DemoFleet demo, {this._isSetup = false}) : client = FakeKinhinClient(demo);

  final bool _isSetup;

  final FakeKinhinClient client;
  late final config = ConfigController(client.config);
  late final accounts = AccountsController(client.accounts);
  late final form = AccountsForm(accounts, config, isSetup: _isSetup);

  static Future<_Setup> open([DemoFleet demo = DemoFleet.running]) async {
    final setup = _Setup(demo);
    await setup.config.refresh();
    await setup.accounts.refresh();
    addTearDown(() {
      setup.form.dispose();
      setup.config.dispose();
      setup.accounts.dispose();
    });
    setup.form;
    await pumpEventQueue();
    return setup;
  }

  AccountForm card(ForgeId forge) => form.cards.firstWhere((card) => card.forge == forge);

  SavedScope? saved(String name) {
    for (final account in config.value!.config!.accounts ?? const <ConfigAccount>[]) {
      if ('${account.name?.value}' == name) return ('${account.scope?.value}', account.instance?.value as String?);
    }
    return null;
  }
}

typedef SavedScope = (String scope, String? server);

void main() {
  test('shows a card for each forge with an account or a token', () async {
    final it = await _Setup.open();
    expect(it.form.cards.map((card) => card.name), ['github', 'gitlab', 'gitea']);
    expect(it.form.others.single.name, 'client-b');
    expect(it.form.isConnected, isTrue);
    final gitHub = it.card(ForgeId.github);
    expect([gitHub.scope, gitHub.isConnected, gitHub.status], ['acme', true, isA<TokenStored>()]);
    expect(gitHub.repositories, hasLength(24), reason: 'the picker knows them without a new token');
    expect(it.card(ForgeId.gitea).status, isA<NotConnected>());
  });

  test('a token goes in and is gone from the form once it is stored', () async {
    final it = await _Setup.open(DemoFleet.setup);
    it.form.pick(ForgeId.gitlab);
    final card = it.card(ForgeId.gitlab)..token = ' secret-token ';
    final connecting = card.connect();
    expect([card.token, card.isChecking, card.status], [' secret-token ', true, isA<CheckingToken>()]);
    await card.connect();
    await connecting;
    expect(it.client.accounts.probes, 1, reason: 'a second press does nothing');
    expect([card.token, card.isChecking, card.hasToken], ['', false, true]);
    expect((card.status as Connected).visible, 24);
    expect(card.isConnected, isFalse, reason: 'it serves nothing yet');

    card.scope = 'acme/web';
    await card.commit();
    expect((card.status as NowServing).scope, 'acme/web');
    expect(it.saved('gitlab'), ('acme/web', null));
    expect([card.isConnected, it.form.isConnected], [true, true]);
  });

  test('a scope that was typed first is saved with the token', () async {
    final it = await _Setup.open(DemoFleet.setup);
    it.form.pick(ForgeId.gitea);
    final card = it.card(ForgeId.gitea)
      ..token = 'secret'
      ..scope = 'acme/api';
    await card.connect();
    expect(card.status, isA<NeedsServer>());
    expect(card.token, 'secret', reason: 'it was not sent');
    card.server = 'https://git.example.com';
    await card.connect();
    expect((card.status as TokenChecked).check.message, 'Token works against acme/api');
    expect(it.saved('gitea'), ('acme/api', 'https://git.example.com'));
  });

  test('a token that does not work is not stored', () async {
    final it = await _Setup.open(DemoFleet.setup);
    it.form.pick(ForgeId.github);
    final card = it.card(ForgeId.github);
    await card.connect();
    expect(card.status, isA<NeedsToken>());
    card.token = 'bad';
    await card.connect();
    expect((card.status as TokenRefused).reason, '401 unauthorized');
    expect([card.token, card.hasToken], ['bad', false], reason: 'the user can correct it');

    card.token = 'good';
    it.client.connection.failOnce = const DaemonRefused('busy');
    await card.connect();
    expect([card.status, card.token], [isA<TokenNotSaved>(), 'good']);
    await card.connect();
    expect([card.token, card.hasToken], ['', true]);
  });

  test('GitHub says whether the token can serve a new scope', () async {
    final it = await _Setup.open();
    final card = it.card(ForgeId.github)..scope = 'acme/web';
    await card.commit();
    expect((card.status as TokenChecked).check.message, 'Token works against acme/web');
    final probes = it.client.accounts.probes;
    await card.commit();
    card.scope = ' ';
    await card.commit();
    expect(it.client.accounts.probes, probes, reason: 'nothing changed');
    expect(it.saved('github')!.$1, 'acme/web');
  });

  test('keeps why strict refuses the server that was asked about, and of no other', () async {
    final it = await _Setup.open();
    it.client.accounts.strictRefusal = 'out of reach';
    final card = it.card(ForgeId.gitea)
      ..server = 'https://git.example.com'
      ..token = 'bad';
    expect(it.form.strictRefusals, isEmpty);
    await card.connect();
    expect(card.status, isA<TokenRefused>());
    expect(it.form.strictRefusals, {'gitea': 'out of reach'});
    card.server = 'https://other.example.com';
    expect(it.form.strictRefusals, isEmpty);
    it.client.accounts.strictRefusal = null;
    card.server = 'https://git.example.com';
    await card.connect();
    expect(card.strictRefusal, isNull);
  });

  test('a failed check leaves the scope saved', () async {
    final it = await _Setup.open();
    final card = it.card(ForgeId.github)..scope = 'acme/web';
    it.config.addListener(() {
      if (it.config.pending == null) it.client.connection.failOnce = const DaemonRefused('busy');
    });
    await card.commit();
    expect((card.status as NowServing).scope, 'acme/web');
  });

  test('a scope that is not saved says so', () async {
    final it = await _Setup.open();
    final card = it.card(ForgeId.gitlab)..scope = 'acme/web';
    it.client.config.check = (_) => 'no';
    await card.commit();
    expect(((card.status as NotSaved).failure as DaemonRefused).message, 'no');
    expect(card.scope, 'acme/web', reason: 'what was typed stays');
  });

  test('two changes of the file wait for each other', () async {
    final it = await _Setup.open();
    final gitHub = it.card(ForgeId.github)..scope = 'acme/web';
    final gitLab = it.card(ForgeId.gitlab)..scope = 'acme/docs';
    await Future.wait([gitHub.commit(), gitLab.commit()]);
    expect([it.saved('github')!.$1, it.saved('gitlab')!.$1], ['acme/web', 'acme/docs']);
  });

  test('an extra account keeps no token that cannot serve it', () async {
    final it = await _Setup.open();
    final other = it.form.others.single..token = 'secret';
    it.client.accounts.scopeProblem = 'no access to runners';
    await other.connect();
    expect([(other.status as TokenChecked).check.ok, other.hasToken, other.token], [false, false, 'secret']);

    it.client.accounts.scopeProblem = null;
    other.token = 'secret';
    await other.connect();
    expect([(other.status as TokenChecked).check.ok, other.hasToken], [true, true]);

    it.card(ForgeId.github).token = 'secret';
    it.client.accounts.scopeProblem = 'no access to runners';
    await it.card(ForgeId.github).connect();
    expect(it.card(ForgeId.github).hasToken, isTrue, reason: 'the user can choose another scope');
  });

  test('a form that is closed forgets what was pasted', () async {
    final it = await _Setup.open();
    final form = AccountsForm(it.accounts, it.config);
    final cards = [form.cards.first, form.others.single];
    for (final card in cards) {
      card.token = 'pasted';
    }
    form.dispose();
    expect([for (final card in cards) card.token], ['', '']);
  });

  test('adds an account', () async {
    final it = await _Setup.open();
    final form = it.form;
    expect([form.canAdd, form.newForge], [false, ForgeId.github]);
    form
      ..newName = ' Work '
      ..newScope = 'acme/platform'
      ..newForge = ForgeId.gitea;
    expect(form.canAdd, isTrue);
    await form.add();
    expect((form.listStatus as AddNeedsServer).forge, ForgeId.gitea);
    form.newServer = 'https://git.example.com';
    it.client.connection.failOnce = const DaemonRefused('busy');
    await form.add();
    expect([form.listStatus, form.newName], [isA<NotAdded>(), ' Work ']);
    await form.add();
    expect((form.listStatus as AccountAdded).name, 'work');
    expect([form.newName, form.newScope, form.newServer], ['', '', '']);
    expect(it.saved('work'), ('acme/platform', 'https://git.example.com'));
    expect(form.others.map((account) => account.name), ['client-b', 'work']);

    form
      ..newForge = ForgeId.github
      ..newName = 'WORK'
      ..newScope = 'x';
    await form.add();
    expect((form.listStatus as NameTaken).name, 'work');
  });

  test('removes an account and its token', () async {
    final it = await _Setup.open();
    final gitHub = it.card(ForgeId.github)..token = 'pasted';
    await it.form.remove(gitHub);
    expect(gitHub.token, isEmpty);
    expect([it.saved('github'), it.client.accounts.stored.containsKey('github')], [null, false]);
    expect(it.form.isPicked(ForgeId.github), isFalse);
    await it.form.remove(it.form.others.single);
    expect([(it.form.listStatus as AccountRemoved).name, it.form.others], ['client-b', isEmpty]);
  });

  test('an account that is not removed keeps its token', () async {
    final it = await _Setup.open();
    it.client.connection.failOnce = const DaemonRefused('busy');
    final card = it.card(ForgeId.github);
    await it.form.remove(card);
    expect([card.status, card.hasToken, it.form.isPicked(ForgeId.github)], [isA<NotRemoved>(), true, true]);
  });

  test('says when only the token of an account is left', () async {
    final it = await _Setup.open();
    it.client.accounts.stored['client-b'] = ForgeId.github;
    await it.accounts.refresh();
    it.config.addListener(() {
      if (it.config.pending == null) it.client.connection.failOnce = const DaemonRefused('busy');
    });
    await it.form.remove(it.form.others.single);
    expect([it.form.listStatus, it.form.others], [isA<TokenLeft>(), isEmpty]);
  });

  test('follows the file, and says when the credential store is locked', () async {
    final it = await _Setup.open();
    final card = it.card(ForgeId.github)..scope = 'typed';
    await it.config.refresh();
    expect(card.scope, 'typed');
    await it.config.edit(const [
      UpdateEntry(ConfigList.accounts, 'github', {'scope': 'elsewhere'}),
    ]);
    expect(card.scope, 'elsewhere');

    it.client.accounts.locked = 'the Keychain is locked';
    await it.accounts.refresh();
    expect((it.card(ForgeId.gitlab).status as StoreLocked).problem, 'the Keychain is locked');
  });

  test('the picker stays empty when the forge gives no list', () async {
    final it = _Setup(DemoFleet.running);
    await it.config.refresh();
    await it.accounts.refresh();
    it.client.connection.failure = const DaemonNotRunning();
    it.form;
    await pumpEventQueue();
    expect(it.card(ForgeId.github).repositories, isEmpty);
    it.form.dispose();
    it.config.dispose();
    it.accounts.dispose();
  });

  group('forges that do not say what a token sees', () {
    test('need the scope first, and keep no token that cannot serve it', () async {
      final it = await _Setup.open(DemoFleet.setup);
      it.form.pick(ForgeId.bitbucket);
      final card = it.card(ForgeId.bitbucket)..token = 'secret';
      await card.connect();
      expect([card.status, it.client.accounts.probes], [isA<NeedsScope>(), 0]);
      card.scope = 'acme';
      it.client.accounts.scopeProblem = 'no runners for you';
      await card.connect();
      expect([(card.status as TokenChecked).check.ok, card.token, card.hasToken], [false, 'secret', false]);
      it.client.accounts.scopeProblem = null;
      await card.connect();
      expect([(card.status as TokenChecked).check.ok, card.token, card.hasToken], [true, '', true]);
      expect(it.saved('bitbucket'), ('acme', null));
      expect(card.repositories, isEmpty);
    });

    test('are not asked for a list', () async {
      final it = _Setup(DemoFleet.setup);
      it.client.accounts.stored['azuredevops'] = ForgeId.azuredevops;
      it.form;
      addTearDown(it.form.dispose);
      await it.config.refresh();
      await it.accounts.refresh();
      it.card(ForgeId.azuredevops).server = 'https://dev.azure.com/acme';
      await it.config.refresh();
      await pumpEventQueue();
      expect(it.client.accounts.probes, 0);
    });
  });

  test('a token that the fleet does not use says why, once the account is whole', () async {
    final it = await _Setup.open();
    it.client.accounts.notInUse = 'the forge refused it';
    final card = it.card(ForgeId.github)..token = 'secret';
    await card.connect();
    expect((card.status as TokenNotInUse).reason, 'the forge refused it');
    expect([card.token, card.hasToken], ['', true]);
    card
      ..token = 'secret'
      ..scope = 'acme/web';
    await card.connect();
    expect(card.status, isA<TokenChecked>(), reason: 'the new scope was saved, which starts the fleet again');
  });

  test('what the file allows for a server goes to the forge with the question', () async {
    final it = _Setup(DemoFleet.setup);
    it.client.config.settings = {
      'accounts': [
        {'name': 'home', 'forge': 'gitea', 'instance': 'http://git.lan', 'scope': 'a/b', 'allow_insecure_http': true},
      ],
    };
    it.form;
    addTearDown(it.form.dispose);
    await it.config.refresh();
    await it.accounts.refresh();
    final account = it.form.others.single..token = 'secret';
    await account.connect();
    expect(it.client.accounts.asked.last.allowInsecureHttp, isTrue);
    account
      ..server = 'http://other.lan'
      ..token = 'secret';
    await account.connect();
    expect(it.client.accounts.asked.last.allowInsecureHttp, isNull, reason: 'it was allowed for the other server');
  });

  group('in the wizard', () {
    late _Setup it;
    setUp(() async {
      it = _Setup(DemoFleet.setup, isSetup: true);
      it.form;
      addTearDown(it.form.dispose);
      it.client.config.isMissing = true;
      await it.config.refresh();
      await it.accounts.refresh();
    });

    test('the first account makes the file, and the fleet waits', () async {
      it.form.pick(ForgeId.gitlab);
      it.client.accounts.notInUse = 'there is nothing to run jobs on';
      final card = it.card(ForgeId.gitlab)..token = 'secret';
      await card.connect();
      expect(it.config.value!.isMissing, isTrue, reason: 'a token is not in the file');
      card.scope = 'acme/web';
      await card.commit();
      expect(it.saved('gitlab'), ('acme/web', null));
      expect(it.config.value!.config!.autostart?.value, isFalse);
      card.token = 'other';
      await card.connect();
      expect(card.status, isA<TokenChecked>(), reason: 'the wizard says itself what is missing');
    });
  });

  test('without a file the page offers nothing: only the setup makes one', () async {
    final it = _Setup(DemoFleet.running);
    it.client.config.isMissing = true;
    it.form;
    addTearDown(it.form.dispose);
    await it.config.refresh();
    await it.accounts.refresh();
    expect(it.form.cards, isEmpty);
    it.form
      ..newName = 'work'
      ..newScope = 'acme';
    await it.form.add();
    expect(it.config.value!.isMissing, isTrue);
  });
}
