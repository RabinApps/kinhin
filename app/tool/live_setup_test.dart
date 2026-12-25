// The setup for real: the app's own wizard on a real daemon that has nothing yet, with a real forge and a real Docker,
// up to a job that ran. `tool/live_setup.sh` starts the forge and runs this. It is not part of `flutter test`.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/app.dart';
import 'package:kinhin_app/client/rpc_kinhin_client.dart';
import 'package:kinhin_app/desktop/fake_desktop.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/rpc/socket_channel.dart';
import 'package:kinhin_app/state/app_log.dart';
import 'package:kinhin_app/state/config_controller.dart';
import 'package:kinhin_app/state/fleet_controller.dart';
import 'package:kinhin_app/state/preferences_store.dart';
import 'package:kinhin_app/state/setup_controller.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/components/choices.dart';
import 'package:kinhin_app/ui/pages/accounts/forge_picker.dart';
import 'package:kinhin_app/ui/pages/setup/setup_wizard.dart';
import 'package:kinhin_app/ui/shell/app_shell.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../test/support/form_driver.dart';

String _need(String name) =>
    Platform.environment[name] ?? (throw StateError('$name is not set; use tool/live_setup.sh'));

/// The forge.
final class _Gitea {
  final String url = _need('KINHIN_LIVE_URL');
  final String token = File(_need('KINHIN_LIVE_TOKEN')).readAsStringSync().trim();
  final HttpClient _http = HttpClient();

  Future<Object?> call(String method, String path, [Object? body]) async {
    final request = await _http.openUrl(method, Uri.parse('$url/api/v1/$path'));
    request.headers
      ..set('Authorization', 'token $token')
      ..contentType = ContentType.json;
    if (body != null) request.write(jsonEncode(body));
    final response = await request.close();
    final text = await utf8.decodeStream(response);
    if (response.statusCode >= 300) throw StateError('$method $path: ${response.statusCode} $text');
    return text.isEmpty ? null : jsonDecode(text);
  }

  /// Puts a workflow with one job in [repository], which starts it.
  Future<void> push(String repository) => call('POST', 'repos/$repository/contents/.gitea/workflows/ci.yml', {
    'message': 'ci',
    'content': base64Encode(
      utf8.encode(
        'on: push\njobs:\n  hello:\n    runs-on: kinhin-docker\n    steps:\n      - run: echo hello; sleep 15\n',
      ),
    ),
  });

  /// How the last run ended; null while it goes on.
  Future<String?> conclusion(String repository) async {
    final {'workflow_runs': List<Object?> runs} = (await call('GET', 'repos/$repository/actions/runs'))! as Map;
    return switch (runs.firstOrNull) {
      {'conclusion': final String conclusion} when conclusion.isNotEmpty => conclusion,
      _ => null,
    };
  }
}

/// Where Docker listens. Docker Desktop on a Mac makes the usual one only when its settings say so.
final String _socketOfDocker = Uri.parse(Platform.environment['DOCKER_HOST'] ?? 'unix:///var/run/docker.sock').path;

/// The daemon, with a Docker that can be taken away from it. Its token store is the real one, but not on a Mac: the Rust
/// engine has none there yet, and the tokens last until the daemon stops.
final class _Daemon {
  _Daemon(this.folder);

  final Directory folder;
  Process? _process;

  File get config => File('${folder.path}/config.yaml');
  Link get _docker => Link('${folder.path}/docker.sock');

  void connectDocker() => _docker.createSync(_socketOfDocker);
  void takeDockerAway() => _docker.deleteSync();

  Future<void> start() async {
    final process = _process = await Process.start(
      _need('KINHIN_RS'),
      ['daemon'],
      environment: {
        'KINHIN_SUPPORT_DIR': folder.path,
        'KINHIN_INSTANCE_PREFIX': 'try-',
        'DOCKER_HOST': 'unix://${_docker.path}',
        if (Platform.isMacOS) 'KINHIN_TOKEN_STORE': 'env',
      },
    );
    process.stdout.drain<void>().ignore();
    process.stderr.drain<void>().ignore();
    while (!File('${folder.path}/daemon.sock').existsSync()) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  Future<void> stop() async {
    _process?.kill();
    await _process?.exitCode;
  }

  /// Everything it wrote, but the file of the tokens.
  Iterable<String> get written => folder
      .listSync(recursive: true)
      .whereType<File>()
      .where((file) => file.path.endsWith('.yaml') || file.path.contains('/logs/') || file.path.contains('/state/'))
      .map((file) => utf8.decode(file.readAsBytesSync(), allowMalformed: true));
}

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('from a machine with nothing to a job that ran', timeout: const Timeout(Duration(minutes: 15)), (
    tester,
  ) async {
    HttpOverrides.global = null;
    final gitea = _Gitea();
    const repository = 'live/first';
    await gitea.call('POST', 'user/repos', {'name': 'first', 'auto_init': true});
    final daemon = _Daemon(Directory.systemTemp.createTempSync('kh'))..connectDocker();
    addTearDown(() async {
      await daemon.stop();
      daemon.folder.deleteSync(recursive: true);
    });
    await daemon.start();
    final preferences = MemoryPreferencesStore();
    final log = AppLog();

    Future<void> open() async {
      await tester.pumpWidget(
        KinhinApp(
          key: UniqueKey(),
          client: RpcKinhinClient(SocketChannel('${daemon.folder.path}/daemon.sock')),
          desktop: FakeDesktop(),
          preferences: preferences,
          log: log,
        ),
      );
    }

    String shown() => find.byType(Text).evaluate().map((it) => (it.widget as Text).data).join('\n');

    /// Waits until [finder] finds something, for as long as a real forge or Docker may take.
    Future<void> see(Finder finder, {int seconds = 60}) async {
      for (var tries = 0; finder.evaluate().isEmpty; tries++) {
        if (tries == seconds * 4) {
          fail('$finder did not come. On screen:\n${shown()}');
        }
        await tester.pump(const Duration(milliseconds: 250));
      }
    }

    /// Starts the fleet, which ends the wizard.
    Future<void> start() async {
      await see(find.text('Ready to start.'));
      await press(tester, buttonNamed('Start fleet'));
      for (var tries = 0; find.byType(SetupWizard).evaluate().isNotEmpty && tries < 240; tries++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(find.byType(SetupWizard), findsNothing, reason: shown());
    }

    await LocaleSettings.setLocale(AppLocale.en);
    WidgetController.hitTestWarningShouldBeFatal = true;
    await tester.binding.setSurfaceSize(const Size(1000, 1400));

    // Nothing is there, so the wizard is.
    await open();
    await see(find.text('Step 1 of 3 — Connect your code'));
    expect(find.textContaining('has a problem'), findsNothing);

    // Docker is stopped, and comes back.
    daemon.takeDockerAway();
    await press(tester, buttonNamed('Skip for now'));
    await see(find.textContaining("installed, but it doesn't work — "));
    await see(find.text('Docker is installed, so it is on for Linux jobs. Change it any time.'));
    daemon.connectDocker();
    // A machine where kinhin is in use has the image already.
    final image = await Process.run('docker', ['image', 'inspect', 'kinhin-ci-linux']);
    if (image.exitCode != 0) await see(find.text('kinhin image prepare --docker'));
    expect(canPress(tester, 'Continue'), isTrue);
    expect(daemon.config.readAsStringSync(), contains('autostart: false'));
    expect(daemon.config.statSync().mode & 0x3f, 0, reason: 'for its owner only');

    // A forge that does not answer, and one whose address needs a word in the file.
    await press(tester, buttonNamed('Back'));
    await press(tester, find.widgetWithText(ForgeChip, 'Gitea'));

    /// Pastes [token] and presses Connect.
    Future<void> connect(String token) async {
      await typeInto(tester, 'Gitea access token', token);
      await press(tester, find.byWidgetPredicate((it) => it is AppButton && it.label == 'Connect'));
    }

    await typeInto(tester, 'Gitea server address', 'http://127.0.0.1:9');
    await connect('wrong');
    await see(find.textContaining("That token didn't work — Gitea did not answer"));
    await typeInto(tester, 'Gitea server address', gitea.url);
    await connect('wrong');
    await see(find.textContaining('uses plain http'));

    // The user leaves, writes that word, and the image that they have, into the file, and comes back.
    await tester.pumpWidget(const SizedBox());
    await daemon.stop();
    final ownImage = _need('KINHIN_LIVE_IMAGE');
    daemon.config.writeAsStringSync(
      '${daemon.config.readAsStringSync().replaceFirst(RegExp(r'^  image: "?kinhin-ci-linux"?', multiLine: true), '  image: "$ownImage"')}\n'
      'isolation: shared\n'
      'accounts:\n'
      '  - name: gitea\n    forge: gitea\n    instance: ${gitea.url}\n    scope: $repository\n    allow_insecure_http: true\n',
    );
    await daemon.start();
    await open();
    await see(find.text('Step 1 of 3 — Connect your code'));
    await see(fieldNamed('Gitea access token'));
    expect(tester.widget<TextField>(fieldNamed('Gitea server address')).controller!.text, gitea.url);

    // A wrong token, and the right one.
    await connect('wrong');
    await see(find.textContaining("That token didn't work — Gitea rejected the access token (401)"));
    await connect(gitea.token);
    await see(find.textContaining('Token works against $repository'));
    expect(tester.widget<TextField>(fieldNamed('Gitea access token')).controller!.text, isEmpty);
    await see(find.byWidgetPredicate((it) => it is AppButton && it.label == 'Replace'));

    // Everything a fleet needs is there now. It waits for the user all the same.
    final app = tester.element(find.byType(AppShell));
    final fleet = app.read<FleetController>();
    await fleet.refresh();
    expect((app.read<SetupController>().isNeeded, fleet.value?.running ?? false), (true, false));

    // The file changes by hand while the wizard is open.
    daemon.config.writeAsStringSync(daemon.config.readAsStringSync().replaceFirst('max_runners: 2', 'max_runners: 3'));
    await tester.pump(const Duration(seconds: 4));
    await press(tester, buttonNamed('Continue'));
    await see(find.text('Step 2 of 3 — Get this ${Platform.isMacOS ? 'Mac' : 'machine'} ready'));
    final docker = find.byWidgetPredicate((it) => it is AppCheckbox && it.label.startsWith('Docker'));
    expect(tester.widget<AppCheckbox>(docker).value, isTrue);
    final status = app.read<SetupController>().value!.tools.map((it) => it.toJson());
    expect(find.textContaining('kinhin image prepare'), findsNothing, reason: '$status');
    await press(tester, buttonNamed('Continue'));
    await see(find.textContaining('$repository @ ${gitea.url} — Gitea'));
    await start();
    expect(tester.element(find.byType(AppShell)).read<ShellModel>().section, Section.fleet);
    expect(fleet.state, FleetState.running);
    expect(fleet.value!.forges!.map((it) => it.account), ['gitea']);
    final file = daemon.config.readAsStringSync();
    expect((file.contains('autostart: true'), file.contains('max_runners: 3')), (true, true), reason: file);

    // A real job, as the Fleet page shows it.
    await gitea.push(repository);
    String? conclusion;
    final phases = <VmPhase>{};
    var isListed = false;
    for (var tries = 0; conclusion == null && tries < 300; tries++) {
      await tester.pump(const Duration(seconds: 1));
      phases.addAll([for (final record in fleet.value?.records ?? const <VmRecord>[]) record.phase]);
      isListed = isListed || find.textContaining('hello').evaluate().isNotEmpty;
      conclusion = await gitea.conclusion(repository);
    }
    expect((conclusion, isListed), ('success', true), reason: '$phases ${fleet.value?.lastError}');
    expect(phases, contains(VmPhase.busy));

    // The setup is over for the next run of the app too.
    await tester.pumpWidget(const SizedBox());
    await open();
    await see(find.byType(AppShell));
    await tester.pump(const Duration(seconds: 3));
    expect(find.byType(SetupWizard), findsNothing);

    // The token is only in the daemon's store.
    expect(daemon.written.where((text) => text.contains(gitea.token)), isEmpty);
    expect(log.entries.where((entry) => entry.message.contains(gitea.token)), isEmpty);

    // A reset takes the settings and the tokens. The wizard is back, and gets a daemon that still has its old fleet going
    // again.
    final settings = daemon.config.readAsStringSync();
    final reset = await Process.run(
      _need('KINHIN_RS'),
      ['reset', '--scope', 'config', '--yes'],
      environment: {'KINHIN_SUPPORT_DIR': daemon.folder.path},
    );
    expect((reset.exitCode, daemon.config.existsSync()), (0, false), reason: '${reset.stdout}${reset.stderr}');
    // What the app does after a reset of its own.
    final config = tester.element(find.byType(AppShell)).read<ConfigController>();
    await config.refresh();
    await tester.element(find.byType(AppShell)).read<SetupController>().startOver();
    await see(find.text('Step 1 of 3 — Connect your code'));
    daemon.config.writeAsStringSync(settings.replaceFirst('autostart: true', 'autostart: false'));
    await config.refresh();
    await see(find.text('Not connected yet.'));
    await connect(gitea.token);
    await see(find.textContaining('Token works against $repository'));
    await press(tester, buttonNamed('Continue'));
    await press(tester, buttonNamed('Continue'));
    await start();
    final again = tester.element(find.byType(AppShell)).read<FleetController>();
    expect(again.state, FleetState.running);
    await again.stop();
    await tester.pumpWidget(const SizedBox());
  });
}
