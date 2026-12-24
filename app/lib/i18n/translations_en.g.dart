///
/// Generated file. Do not edit.
///
// coverage:ignore-file
// ignore_for_file: type=lint, unused_import

part of 'translations.g.dart';

// Path: <root>
typedef TranslationsEn = Translations; // ignore: unused_element

class Translations with BaseTranslations<AppLocale, Translations> {
  /// Returns the current translations of the given [context].
  ///
  /// Usage:
  /// final t = Translations.of(context);
  static Translations of(BuildContext context) => InheritedLocaleData.of<AppLocale, Translations>(context).translations;

  /// You can call this constructor and build your own translation instance of this locale.
  /// Constructing via the enum [AppLocale.build] is preferred.
  Translations({
    Map<String, Node>? overrides,
    PluralResolver? cardinalResolver,
    PluralResolver? ordinalResolver,
    TranslationMetadata<AppLocale, Translations>? meta,
  }) : assert(overrides == null, 'Set "translation_overrides: true" in order to enable this feature.'),
       _meta =
           meta ??
           TranslationMetadata(
             locale: AppLocale.en,
             overrides: overrides ?? {},
             cardinalResolver: cardinalResolver,
             ordinalResolver: ordinalResolver,
           );

  /// Metadata for the translations of <en>.
  final TranslationMetadata<AppLocale, Translations> _meta;
  @override
  TranslationMetadata<AppLocale, Translations> get $meta => _meta;

  late final Translations _root = this; // ignore: unused_field

  Translations $copyWith({TranslationMetadata<AppLocale, Translations>? meta}) =>
      Translations(meta: meta ?? this.$meta);

  // Translations
  late final Translations$sections$en sections = Translations$sections$en.internal(_root);
  late final Translations$shell$en shell = Translations$shell$en.internal(_root);
  late final Translations$common$en common = Translations$common$en.internal(_root);
  late final Translations$time$en time = Translations$time$en.internal(_root);
  late final Translations$runtimes$en runtimes = Translations$runtimes$en.internal(_root);
  late final Translations$phases$en phases = Translations$phases$en.internal(_root);
  late final Translations$failures$en failures = Translations$failures$en.internal(_root);
  late final Translations$jobs$en jobs = Translations$jobs$en.internal(_root);
  late final Translations$accounts$en accounts = Translations$accounts$en.internal(_root);
  late final Translations$fleet$en fleet = Translations$fleet$en.internal(_root);
  late final Translations$setup$en setup = Translations$setup$en.internal(_root);
}

// Path: sections
class Translations$sections$en {
  Translations$sections$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Fleet'
  String get fleet => 'Fleet';

  /// en: 'Tasks'
  String get tasks => 'Tasks';

  /// en: 'Runtimes'
  String get runtimes => 'Runtimes';

  /// en: 'Accounts'
  String get accounts => 'Accounts';

  /// en: 'Toolchains'
  String get toolchains => 'Toolchains';

  /// en: 'Isolation'
  String get isolation => 'Isolation';

  /// en: 'Diagnostics'
  String get diagnostics => 'Diagnostics';

  /// en: 'Settings'
  String get settings => 'Settings';
}

// Path: shell
class Translations$shell$en {
  Translations$shell$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Open navigation'
  String get openNavigation => 'Open navigation';

  /// en: 'This page is not in the Flutter app yet. Use the current kinhin app for it.'
  String get pageNotBuilt => 'This page is not in the Flutter app yet. Use the current kinhin app for it.';

  /// en: 'This page needs a newer daemon. Update the daemon to use it.'
  String get updateDaemon => 'This page needs a newer daemon. Update the daemon to use it.';

  /// en: 'Connecting…'
  String get connecting => 'Connecting…';

  /// en: 'Fleet not responding — {reason}'
  String notResponding({required Object reason}) => 'Fleet not responding — ${reason}';
}

// Path: common
class Translations$common$en {
  Translations$common$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Cancel'
  String get cancel => 'Cancel';

  /// en: 'OK'
  String get ok => 'OK';

  /// en: 'Dismiss'
  String get dismiss => 'Dismiss';

  /// en: 'Delete'
  String get delete => 'Delete';

  /// en: 'Save'
  String get save => 'Save';

  /// en: 'Back'
  String get back => 'Back';

  /// en: 'Close'
  String get close => 'Close';

  /// en: 'Copy'
  String get copy => 'Copy';

  /// en: 'Add'
  String get add => 'Add';

  /// en: 'Remove'
  String get remove => 'Remove';

  /// en: 'Edit'
  String get edit => 'Edit';

  /// en: 'Retry'
  String get retry => 'Retry';

  /// en: 'Refresh'
  String get refresh => 'Refresh';

  /// en: 'Apply'
  String get apply => 'Apply';

  /// en: 'Revert'
  String get revert => 'Revert';

  /// en: '{name}: less'
  String less({required Object name}) => '${name}: less';

  /// en: '{name}: more'
  String more({required Object name}) => '${name}: more';

  /// en: 'Show value'
  String get showValue => 'Show value';

  /// en: 'Hide value'
  String get hideValue => 'Hide value';
}

// Path: time
class Translations$time$en {
  Translations$time$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: '{n}s'
  String seconds({required Object n}) => '${n}s';

  /// en: '{n}m'
  String minutes({required Object n}) => '${n}m';

  /// en: '{h}h {m}m'
  String hours({required Object h, required Object m}) => '${h}h ${m}m';

  /// en: '{d}d {h}h'
  String days({required Object d, required Object h}) => '${d}d ${h}h';
}

// Path: runtimes
class Translations$runtimes$en {
  Translations$runtimes$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'macOS (Tart)'
  String get tart => 'macOS (Tart)';

  /// en: 'Linux (Apple container)'
  String get appleContainer => 'Linux (Apple container)';

  /// en: 'Docker'
  String get docker => 'Docker';

  /// en: 'Host'
  String get host => 'Host';
}

// Path: phases
class Translations$phases$en {
  Translations$phases$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'cloning'
  String get cloning => 'cloning';

  /// en: 'booting'
  String get booting => 'booting';

  /// en: 'registering'
  String get registering => 'registering';

  /// en: 'warm'
  String get warm => 'warm';

  /// en: 'ready'
  String get ready => 'ready';

  /// en: 'busy'
  String get busy => 'busy';

  /// en: 'deleting'
  String get deleting => 'deleting';

  /// en: 'failed'
  String get failed => 'failed';
}

// Path: failures
class Translations$failures$en {
  Translations$failures$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'the daemon isn't running'
  String get notRunning => 'the daemon isn\'t running';

  /// en: 'the path of its socket is too long: {path}'
  String pathTooLong({required Object path}) => 'the path of its socket is too long: ${path}';

  /// en: 'no answer within {seconds}s'
  String timedOut({required Object seconds}) => 'no answer within ${seconds}s';

  /// en: '{message}'
  String refused({required Object message}) => '${message}';

  /// en: 'its answer could not be read ({detail})'
  String unreadable({required Object detail}) => 'its answer could not be read (${detail})';

  /// en: 'the daemon is older than this app — update it'
  String get tooOld => 'the daemon is older than this app — update it';

  /// en: 'config.yaml changed in the meantime. It was read again; check it and try once more'
  String get configChanged => 'config.yaml changed in the meantime. It was read again; check it and try once more';
}

// Path: jobs
class Translations$jobs$en {
  Translations$jobs$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Working…'
  String get running => 'Working…';

  /// en: 'Done.'
  String get succeeded => 'Done.';

  /// en: 'It failed: {reason}'
  String failed({required Object reason}) => 'It failed: ${reason}';

  /// en: 'Cancelled.'
  String get cancelled => 'Cancelled.';

  /// en: 'No news from it at the moment: {reason}'
  String lost({required Object reason}) => 'No news from it at the moment: ${reason}';

  /// en: 'Couldn't stop it'
  String get cancelFailed => 'Couldn\'t stop it';
}

// Path: accounts
class Translations$accounts$en {
  Translations$accounts$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations
  late final Translations$accounts$subtitle$en subtitle = Translations$accounts$subtitle$en.internal(_root);

  /// en: 'config.yaml has a problem — {reason}. Fix it in Runtimes → Edit YAML.'
  String configProblem({required Object reason}) =>
      'config.yaml has a problem — ${reason}. Fix it in Runtimes → Edit YAML.';

  /// en: 'Open config'
  String get openConfig => 'Open config';

  /// en: 'Couldn't open it'
  String get openFailed => 'Couldn\'t open it';

  late final Translations$accounts$picker$en picker = Translations$accounts$picker$en.internal(_root);
  late final Translations$accounts$status$en status = Translations$accounts$status$en.internal(_root);
  late final Translations$accounts$card$en card = Translations$accounts$card$en.internal(_root);
  late final Translations$accounts$scopeLabel$en scopeLabel = Translations$accounts$scopeLabel$en.internal(_root);
  late final Translations$accounts$scopeHint$en scopeHint = Translations$accounts$scopeHint$en.internal(_root);
  late final Translations$accounts$serverHint$en serverHint = Translations$accounts$serverHint$en.internal(_root);
  late final Translations$accounts$removal$en removal = Translations$accounts$removal$en.internal(_root);
  late final Translations$accounts$more$en more = Translations$accounts$more$en.internal(_root);
  late final Translations$accounts$needs$en needs = Translations$accounts$needs$en.internal(_root);
}

// Path: fleet
class Translations$fleet$en {
  Translations$fleet$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations
  late final Translations$fleet$state$en state = Translations$fleet$state$en.internal(_root);
  late final Translations$fleet$actions$en actions = Translations$fleet$actions$en.internal(_root);
  late final Translations$fleet$actionFailed$en actionFailed = Translations$fleet$actionFailed$en.internal(_root);
  late final Translations$fleet$notes$en notes = Translations$fleet$notes$en.internal(_root);
  late final Translations$fleet$deleteInstance$en deleteInstance = Translations$fleet$deleteInstance$en.internal(_root);
  late final Translations$fleet$summary$en summary = Translations$fleet$summary$en.internal(_root);
  late final Translations$fleet$lane$en lane = Translations$fleet$lane$en.internal(_root);
  late final Translations$fleet$jobs$en jobs = Translations$fleet$jobs$en.internal(_root);
  late final Translations$fleet$queue$en queue = Translations$fleet$queue$en.internal(_root);
}

// Path: setup
class Translations$setup$en {
  Translations$setup$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Step {n} of {total} — {title}'
  String header({required Object n, required Object total, required Object title}) =>
      'Step ${n} of ${total} — ${title}';

  /// en: 'Step {n} of {total}'
  String badge({required Object n, required Object total}) => 'Step ${n} of ${total}';

  late final Translations$setup$steps$en steps = Translations$setup$steps$en.internal(_root);
  late final Translations$setup$subtitles$en subtitles = Translations$setup$subtitles$en.internal(_root);
  late final Translations$setup$buttons$en buttons = Translations$setup$buttons$en.internal(_root);

  /// en: 'Couldn't start the fleet'
  String get startFailed => 'Couldn\'t start the fleet';

  late final Translations$setup$blockers$en blockers = Translations$setup$blockers$en.internal(_root);
  late final Translations$setup$mac$en mac = Translations$setup$mac$en.internal(_root);
  late final Translations$setup$linux$en linux = Translations$setup$linux$en.internal(_root);
  late final Translations$setup$tools$en tools = Translations$setup$tools$en.internal(_root);
  late final Translations$setup$install$en install = Translations$setup$install$en.internal(_root);

  /// en: 'Couldn't start the build'
  String get buildFailed => 'Couldn\'t start the build';

  /// en: 'Not saved — {reason}'
  String notSaved({required Object reason}) => 'Not saved — ${reason}';

  late final Translations$setup$review$en review = Translations$setup$review$en.internal(_root);
  late final Translations$setup$runsOn$en runsOn = Translations$setup$runsOn$en.internal(_root);
  late final Translations$setup$tune$en tune = Translations$setup$tune$en.internal(_root);
}

// Path: accounts.subtitle
class Translations$accounts$subtitle$en {
  Translations$accounts$subtitle$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Where kinhin picks up jobs. Tokens live in your Keychain, never in a file.'
  String get mac => 'Where kinhin picks up jobs. Tokens live in your Keychain, never in a file.';

  /// en: 'Where kinhin picks up jobs. Tokens live in this machine's credential store, never in config.yaml.'
  String get computer =>
      'Where kinhin picks up jobs. Tokens live in this machine\'s credential store, never in config.yaml.';
}

// Path: accounts.picker
class Translations$accounts$picker$en {
  Translations$accounts$picker$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Where does your code live?'
  String get title => 'Where does your code live?';

  /// en: 'Select every forge kinhin should serve; each gets its own card below.'
  String get hint => 'Select every forge kinhin should serve; each gets its own card below.';

  /// en: 'Experimental'
  String get experimental => 'Experimental';
}

// Path: accounts.status
class Translations$accounts$status$en {
  Translations$accounts$status$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Not connected yet.'
  String get notConnected => 'Not connected yet.';

  /// en: 'No token yet — paste one to connect.'
  String get noToken => 'No token yet — paste one to connect.';

  late final Translations$accounts$status$stored$en stored = Translations$accounts$status$stored$en.internal(_root);
  late final Translations$accounts$status$locked$en locked = Translations$accounts$status$locked$en.internal(_root);

  /// en: 'Enter your {forge} server address first.'
  String needsServer({required Object forge}) => 'Enter your ${forge} server address first.';

  /// en: 'Paste a token first.'
  String get needsToken => 'Paste a token first.';

  /// en: 'Checking the token…'
  String get checking => 'Checking the token…';

  /// en: 'That token didn't work — {reason} It needs — {needs}'
  String refused({required Object reason, required Object needs}) =>
      'That token didn\'t work — ${reason}\nIt needs — ${needs}';

  /// en: '(one) {Connected ✓ — {n} repository visible. Pick one below.} (other) {Connected ✓ — {n} repositories visible. Pick one below.}'
  String connected({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
    n,
    one: 'Connected ✓ — ${n} repository visible. Pick one below.',
    other: 'Connected ✓ — ${n} repositories visible. Pick one below.',
  );

  /// en: 'Now serving {scope} ✓'
  String serving({required Object scope}) => 'Now serving ${scope} ✓';

  /// en: 'Now serving {scope} on {forge} ✓'
  String servingOn({required Object scope, required Object forge}) => 'Now serving ${scope} on ${forge} ✓';

  /// en: 'Couldn't save the token — {reason}'
  String tokenNotSaved({required Object reason}) => 'Couldn\'t save the token — ${reason}';

  /// en: 'Not saved — {reason}'
  String notSaved({required Object reason}) => 'Not saved — ${reason}';

  /// en: 'Couldn't remove — {reason}'
  String notRemoved({required Object reason}) => 'Couldn\'t remove — ${reason}';
}

// Path: accounts.card
class Translations$accounts$card$en {
  Translations$accounts$card$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Server address'
  String get server => 'Server address';

  /// en: '{forge} server address'
  String serverOf({required Object forge}) => '${forge} server address';

  /// en: 'Access token'
  String get token => 'Access token';

  /// en: '{name} access token'
  String tokenOf({required Object name}) => '${name} access token';

  /// en: 'Paste a {forge} access token'
  String pasteToken({required Object forge}) => 'Paste a ${forge} access token';

  /// en: 'Connect'
  String get connect => 'Connect';

  /// en: 'Replace'
  String get replace => 'Replace';

  /// en: 'Connect first to choose a repository'
  String get connectFirst => 'Connect first to choose a repository';

  /// en: 'Show the repositories that the token can see'
  String get showRepositories => 'Show the repositories that the token can see';

  /// en: '{forge} repository or organization to serve'
  String scopeOf({required Object forge}) => '${forge} repository or organization to serve';

  late final Translations$accounts$card$gitHubHint$en gitHubHint = Translations$accounts$card$gitHubHint$en.internal(
    _root,
  );
  late final Translations$accounts$card$hint$en hint = Translations$accounts$card$hint$en.internal(_root);
}

// Path: accounts.scopeLabel
class Translations$accounts$scopeLabel$en {
  Translations$accounts$scopeLabel$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Repository or org'
  String get repository => 'Repository or org';

  /// en: 'Group or project'
  String get gitlab => 'Group or project';

  /// en: 'Organization and cluster'
  String get buildkite => 'Organization and cluster';

  /// en: 'Agent pool'
  String get azuredevops => 'Agent pool';

  /// en: 'Workspace or workspace/repo'
  String get bitbucket => 'Workspace or workspace/repo';
}

// Path: accounts.scopeHint
class Translations$accounts$scopeHint$en {
  Translations$accounts$scopeHint$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'owner/name, or an org name'
  String get repository => 'owner/name, or an org name';

  /// en: 'group/subgroup or group/project'
  String get gitlab => 'group/subgroup or group/project';

  /// en: 'org-slug/cluster'
  String get buildkite => 'org-slug/cluster';

  /// en: 'agent pool name'
  String get azuredevops => 'agent pool name';

  /// en: 'workspace, or workspace/repo-slug'
  String get bitbucket => 'workspace, or workspace/repo-slug';
}

// Path: accounts.serverHint
class Translations$accounts$serverHint$en {
  Translations$accounts$serverHint$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'e.g. https://github.example.com or https://acme.ghe.com'
  String get github => 'e.g. https://github.example.com or https://acme.ghe.com';

  /// en: 'https://gitlab.com (optional)'
  String get gitlab => 'https://gitlab.com (optional)';

  /// en: 'https://gitea.example.com'
  String get gitea => 'https://gitea.example.com';

  /// en: 'https://dev.azure.com/your-org'
  String get azuredevops => 'https://dev.azure.com/your-org';
}

// Path: accounts.removal
class Translations$accounts$removal$en {
  Translations$accounts$removal$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Stop serving {name}?'
  String title({required Object name}) => 'Stop serving ${name}?';

  /// en: 'This removes its account and token.'
  String get message => 'This removes its account and token.';

  /// en: 'Remove account and token'
  String get confirm => 'Remove account and token';
}

// Path: accounts.more
class Translations$accounts$more$en {
  Translations$accounts$more$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'More accounts…'
  String get title => 'More accounts…';

  /// en: 'Serve additional accounts (another org, a second server, a GitLab group) with their own tokens.'
  String get subtitle =>
      'Serve additional accounts (another org, a second server, a GitLab group) with their own tokens.';

  /// en: 'The add form is hidden until config.yaml loads.'
  String get hidden => 'The add form is hidden until config.yaml loads.';

  /// en: 'Paste a personal access token'
  String get pastePersonal => 'Paste a personal access token';

  /// en: 'Add an account'
  String get add => 'Add an account';

  /// en: 'Forge'
  String get forge => 'Forge';

  /// en: 'Name'
  String get name => 'Name';

  /// en: 'name, e.g. work'
  String get nameHint => 'name, e.g. work';

  /// en: 'Add account'
  String get addButton => 'Add account';

  /// en: 'Added '{name}' — paste its token below.'
  String added({required Object name}) => 'Added \'${name}\' — paste its token below.';

  /// en: 'Removed '{name}'.'
  String removed({required Object name}) => 'Removed \'${name}\'.';

  /// en: 'Not added — {reason}'
  String notAdded({required Object reason}) => 'Not added — ${reason}';

  /// en: 'Not added — enter the {forge} server address.'
  String needsServer({required Object forge}) => 'Not added — enter the ${forge} server address.';

  /// en: 'an account named '{name}' already exists'
  String nameTaken({required Object name}) => 'an account named \'${name}\' already exists';
}

// Path: accounts.needs
class Translations$accounts$needs$en {
  Translations$accounts$needs$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Token permissions needed'
  String get title => 'Token permissions needed';

  /// en: 'Create token…'
  String get create => 'Create token…';

  /// en: 'Create token: {kind}'
  String createFor({required Object kind}) => 'Create token: ${kind}';

  late final Translations$accounts$needs$kinds$en kinds = Translations$accounts$needs$kinds$en.internal(_root);
  late final Translations$accounts$needs$github$en github = Translations$accounts$needs$github$en.internal(_root);
  late final Translations$accounts$needs$gitea$en gitea = Translations$accounts$needs$gitea$en.internal(_root);
  late final Translations$accounts$needs$gitlab$en gitlab = Translations$accounts$needs$gitlab$en.internal(_root);
  late final Translations$accounts$needs$buildkite$en buildkite = Translations$accounts$needs$buildkite$en.internal(
    _root,
  );
  late final Translations$accounts$needs$azuredevops$en azuredevops =
      Translations$accounts$needs$azuredevops$en.internal(_root);
  late final Translations$accounts$needs$bitbucket$en bitbucket = Translations$accounts$needs$bitbucket$en.internal(
    _root,
  );
}

// Path: fleet.state
class Translations$fleet$state$en {
  Translations$fleet$state$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Checking…'
  String get checking => 'Checking…';

  /// en: 'Not responding'
  String get unreachable => 'Not responding';

  /// en: 'Stopped'
  String get stopped => 'Stopped';

  /// en: 'Running'
  String get running => 'Running';

  /// en: 'Paused'
  String get paused => 'Paused';

  /// en: 'Starting…'
  String get starting => 'Starting…';

  /// en: 'Stopping…'
  String get stopping => 'Stopping…';
}

// Path: fleet.actions
class Translations$fleet$actions$en {
  Translations$fleet$actions$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Start'
  String get start => 'Start';

  /// en: 'Stop'
  String get stop => 'Stop';

  /// en: 'Pause'
  String get pause => 'Pause';

  /// en: 'Resume'
  String get resume => 'Resume';

  /// en: 'Run next'
  String get runNext => 'Run next';

  /// en: 'Clear'
  String get clearNext => 'Clear';
}

// Path: fleet.actionFailed
class Translations$fleet$actionFailed$en {
  Translations$fleet$actionFailed$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Couldn't start the fleet'
  String get start => 'Couldn\'t start the fleet';

  /// en: 'Couldn't stop the fleet'
  String get stop => 'Couldn\'t stop the fleet';

  /// en: 'Couldn't pause the fleet'
  String get pause => 'Couldn\'t pause the fleet';

  /// en: 'Couldn't resume the fleet'
  String get resume => 'Couldn\'t resume the fleet';

  /// en: 'Couldn't delete {id}'
  String deleteInstance({required Object id}) => 'Couldn\'t delete ${id}';

  /// en: 'Couldn't pin {name}'
  String pinJob({required Object name}) => 'Couldn\'t pin ${name}';

  /// en: 'Couldn't clear {name}'
  String unpinJob({required Object name}) => 'Couldn\'t clear ${name}';
}

// Path: fleet.notes
class Translations$fleet$notes$en {
  Translations$fleet$notes$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Checking the fleet…'
  String get checking => 'Checking the fleet…';

  /// en: 'Fleet not responding — {reason}'
  String unreachable({required Object reason}) => 'Fleet not responding — ${reason}';

  /// en: 'Fleet is stopped. Start it to pick up queued jobs.'
  String get stopped => 'Fleet is stopped. Start it to pick up queued jobs.';

  /// en: 'Auto-resume is on — the fleet releases itself when the queue is empty.'
  String get autoResume => 'Auto-resume is on — the fleet releases itself when the queue is empty.';
}

// Path: fleet.deleteInstance
class Translations$fleet$deleteInstance$en {
  Translations$fleet$deleteInstance$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Delete {id}?'
  String title({required Object id}) => 'Delete ${id}?';

  /// en: 'This stops the VM and removes it. Any job running on it is cancelled.'
  String get message => 'This stops the VM and removes it. Any job running on it is cancelled.';
}

// Path: fleet.summary
class Translations$fleet$summary$en {
  Translations$fleet$summary$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Queue {queue} · Desired {desired} · Cap {cap}'
  String counters({required Object queue, required Object desired, required Object cap}) =>
      'Queue ${queue} · Desired ${desired} · Cap ${cap}';

  /// en: '{n} job slots'
  String jobSlots({required Object n}) => '${n} job slots';

  /// en: 'Queue age {age}'
  String queueAge({required Object age}) => 'Queue age ${age}';

  /// en: 'checking every {seconds}s'
  String checkingEvery({required Object seconds}) => 'checking every ${seconds}s';

  /// en: 'Host'
  String get host => 'Host';

  /// en: 'queued: {repos}'
  String queued({required Object repos}) => 'queued: ${repos}';

  /// en: 'running: {repos}'
  String running({required Object repos}) => 'running: ${repos}';
}

// Path: fleet.lane
class Translations$fleet$lane$en {
  Translations$fleet$lane$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'idle'
  String get idle => 'idle';

  /// en: '(one) {{n} instance} (other) {{n} instances}'
  String instances({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
    n,
    one: '${n} instance',
    other: '${n} instances',
  );

  /// en: '(one) {{n} instance · cap {cap}} (other) {{n} instances · cap {cap}}'
  String instancesWithCap({required num n, required Object cap}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
        n,
        one: '${n} instance · cap ${cap}',
        other: '${n} instances · cap ${cap}',
      );

  /// en: 'pool {name}'
  String pool({required Object name}) => 'pool ${name}';

  /// en: '{n} jobs: {names}'
  String jobs({required Object n, required Object names}) => '${n} jobs: ${names}';

  /// en: 'CPU {percent}%'
  String cpu({required Object percent}) => 'CPU ${percent}%';

  /// en: 'RAM {used} GB'
  String memory({required Object used}) => 'RAM ${used} GB';

  /// en: 'RAM {used}/{limit} GB'
  String memoryOf({required Object used, required Object limit}) => 'RAM ${used}/${limit} GB';
}

// Path: fleet.jobs
class Translations$fleet$jobs$en {
  Translations$fleet$jobs$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Current jobs'
  String get title => 'Current jobs';

  /// en: 'No jobs running.'
  String get none => 'No jobs running.';

  /// en: 'Running a job'
  String get unnamed => 'Running a job';
}

// Path: fleet.queue
class Translations$fleet$queue$en {
  Translations$fleet$queue$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Queued work'
  String get title => 'Queued work';

  /// en: 'Oldest first'
  String get empty => 'Oldest first';

  /// en: 'Oldest first · {total} queued'
  String total({required Object total}) => 'Oldest first · ${total} queued';

  /// en: 'Oldest first · {pinned} pinned · {total} queued'
  String totalPinned({required Object pinned, required Object total}) =>
      'Oldest first · ${pinned} pinned · ${total} queued';

  /// en: 'Next'
  String get next => 'Next';

  /// en: 'waiting {time}'
  String waiting({required Object time}) => 'waiting ${time}';

  /// en: '{n} more'
  String more({required Object n}) => '${n} more';
}

// Path: setup.steps
class Translations$setup$steps$en {
  Translations$setup$steps$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Connect your code'
  String get connect => 'Connect your code';

  late final Translations$setup$steps$machine$en machine = Translations$setup$steps$machine$en.internal(_root);

  /// en: 'Review & Start'
  String get review => 'Review & Start';
}

// Path: setup.subtitles
class Translations$setup$subtitles$en {
  Translations$setup$subtitles$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations
  late final Translations$setup$subtitles$connect$en connect = Translations$setup$subtitles$connect$en.internal(_root);

  /// en: 'Install what you need to run jobs. You can add more later in Runtimes.'
  String get machine => 'Install what you need to run jobs. You can add more later in Runtimes.';

  /// en: 'Check the summary, then start. Change any of it later in Accounts and Runtimes.'
  String get review => 'Check the summary, then start. Change any of it later in Accounts and Runtimes.';
}

// Path: setup.buttons
class Translations$setup$buttons$en {
  Translations$setup$buttons$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Skip for now'
  String get skip => 'Skip for now';

  /// en: 'Open config.yaml'
  String get openConfig => 'Open config.yaml';

  /// en: 'Continue'
  String get next => 'Continue';

  /// en: 'Start fleet'
  String get start => 'Start fleet';
}

// Path: setup.blockers
class Translations$setup$blockers$en {
  Translations$setup$blockers$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Connect {forges} and choose a repository, project or group (step 1).'
  String connect({required Object forges}) => 'Connect ${forges} and choose a repository, project or group (step 1).';

  /// en: 'Set up something to run jobs on (step 2): a Linux runtime (Docker or Apple container), or tart for macOS jobs.'
  String get runtime =>
      'Set up something to run jobs on (step 2): a Linux runtime (Docker or Apple container), or tart for macOS jobs.';

  /// en: 'Set up something to run jobs on (step 2): Docker.'
  String get runtimeDocker => 'Set up something to run jobs on (step 2): Docker.';

  /// en: 'Cannot continue yet: {reasons}'
  String label({required Object reasons}) => 'Cannot continue yet: ${reasons}';

  /// en: 'Ready to start.'
  String get none => 'Ready to start.';
}

// Path: setup.mac
class Translations$setup$mac$en {
  Translations$setup$mac$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'macOS jobs (optional)'
  String get title => 'macOS jobs (optional)';

  /// en: 'Run macOS workflows in disposable virtual machines powered by tart. Skip this if you only need Linux jobs.'
  String get subtitle =>
      'Run macOS workflows in disposable virtual machines powered by tart. Skip this if you only need Linux jobs.';

  /// en: 'tart'
  String get tart => 'tart';

  /// en: 'Base image'
  String get baseImage => 'Base image';

  /// en: 'Prepare image'
  String get prepare => 'Prepare image';

  /// en: 'Rebuild image…'
  String get rebuild => 'Rebuild image…';

  /// en: 'needs tart first'
  String get needsTart => 'needs tart first';

  /// en: '{image} ready ✓'
  String imageReady({required Object image}) => '${image} ready ✓';

  /// en: '{image} not prepared yet — takes a while, once'
  String imageMissing({required Object image}) => '${image} not prepared yet — takes a while, once';

  /// en: 'Preparing the runner image — this takes a while…'
  String get imageBuilding => 'Preparing the runner image — this takes a while…';

  /// en: 'Preparing the macOS image downloads and stores about {gb} GB and takes roughly {time}, once. You can start the fleet while it runs: it continues in the background and macOS jobs begin when it finishes. Linux runtimes are much smaller.'
  String cost({required Object gb, required Object time}) =>
      'Preparing the macOS image downloads and stores about ${gb} GB and takes roughly ${time}, once. You can start the fleet while it runs: it continues in the background and macOS jobs begin when it finishes. Linux runtimes are much smaller.';

  /// en: '20 to 60 minutes'
  String get costTime => '20 to 60 minutes';

  /// en: 'Rebuild the runner image?'
  String get rebuildTitle => 'Rebuild the runner image?';

  /// en: 'This replaces the existing image with a fresh bake from the selected base image and takes a while. Running VMs keep working; new ones use the rebuilt image.'
  String get rebuildMessage =>
      'This replaces the existing image with a fresh bake from the selected base image and takes a while. Running VMs keep working; new ones use the rebuilt image.';

  /// en: 'Rebuild'
  String get rebuildConfirm => 'Rebuild';
}

// Path: setup.linux
class Translations$setup$linux$en {
  Translations$setup$linux$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Linux jobs (optional)'
  String get title => 'Linux jobs (optional)';

  late final Translations$setup$linux$subtitle$en subtitle = Translations$setup$linux$subtitle$en.internal(_root);

  /// en: 'Set up Linux jobs…'
  String get setUp => 'Set up Linux jobs…';

  /// en: 'No Linux runtime is active.'
  String get none => 'No Linux runtime is active.';

  /// en: 'Apple container'
  String get appleContainer => 'Apple container';

  /// en: 'Docker'
  String get docker => 'Docker';

  /// en: 'Tart (Linux VM)'
  String get tart => 'Tart (Linux VM)';

  /// en: 'Build image…'
  String get buildImage => 'Build image…';

  /// en: 'Your fleet labels include “macos”, so macOS jobs would be sent to this Linux VM. In config.yaml, remove “macos” from labels (add “linux” if jobs ask for it).'
  String get macosLabel =>
      'Your fleet labels include “macos”, so macOS jobs would be sent to this Linux VM. In config.yaml, remove “macos” from labels (add “linux” if jobs ask for it).';

  /// en: 'Base image saved. Rebuild the image for it to take effect.'
  String get tartImage => 'Base image saved. Rebuild the image for it to take effect.';

  late final Translations$setup$linux$switchedOn$en switchedOn = Translations$setup$linux$switchedOn$en.internal(_root);

  /// en: 'Choose a Linux runtime'
  String get chooseTitle => 'Choose a Linux runtime';

  /// en: 'Pick how this Mac runs Linux jobs. You can change this later in Runtimes.'
  String get chooseHint => 'Pick how this Mac runs Linux jobs. You can change this later in Runtimes.';

  late final Translations$setup$linux$summaries$en summaries = Translations$setup$linux$summaries$en.internal(_root);
  late final Translations$setup$linux$needs$en needs = Translations$setup$linux$needs$en.internal(_root);

  /// en: 'Use it'
  String get use => 'Use it';

  /// en: 'Install & use it'
  String get installAndUse => 'Install & use it';

  /// en: 'Start service & use it'
  String get startAndUse => 'Start service & use it';

  /// en: 'needs tart first'
  String get unavailable => 'needs tart first';
}

// Path: setup.tools
class Translations$setup$tools$en {
  Translations$setup$tools$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'installed ✓'
  String get installed => 'installed ✓';

  /// en: 'not installed'
  String get missing => 'not installed';

  /// en: 'not installed — {reason}'
  String missingBecause({required Object reason}) => 'not installed — ${reason}';

  /// en: 'installed, but its service isn't running'
  String get stopped => 'installed, but its service isn\'t running';

  /// en: 'not supported — {reason}'
  String unsupported({required Object reason}) => 'not supported — ${reason}';

  /// en: 'Install…'
  String get install => 'Install…';

  /// en: 'Start service'
  String get startService => 'Start service';
}

// Path: setup.install
class Translations$setup$install$en {
  Translations$setup$install$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Install {tool}?'
  String title({required Object tool}) => 'Install ${tool}?';

  /// en: 'kinhin will run this with Homebrew. It may take several minutes, and some installers ask for your password or need a first launch afterwards.'
  String get hint =>
      'kinhin will run this with Homebrew. It may take several minutes, and some installers ask for your password or need a first launch afterwards.';

  /// en: 'Install'
  String get confirm => 'Install';

  /// en: 'Copy Command'
  String get copy => 'Copy Command';

  /// en: 'Copied'
  String get copied => 'Copied';

  /// en: 'Download {tool}'
  String download({required Object tool}) => 'Download ${tool}';

  /// en: 'Couldn't start the install'
  String get failed => 'Couldn\'t start the install';

  /// en: 'Homebrew isn't installed'
  String get brewTitle => 'Homebrew isn\'t installed';

  /// en: 'kinhin installs {tool} with Homebrew. Install Homebrew first, or download {tool} yourself.'
  String brewHint({required Object tool}) =>
      'kinhin installs ${tool} with Homebrew. Install Homebrew first, or download ${tool} yourself.';

  /// en: 'Get Homebrew'
  String get getBrew => 'Get Homebrew';
}

// Path: setup.review
class Translations$setup$review$en {
  Translations$setup$review$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Review'
  String get title => 'Review';

  /// en: 'Serving:'
  String get serving => 'Serving:';

  /// en: 'Serving: — not chosen yet'
  String get servingNothing => 'Serving:  — not chosen yet';

  /// en: '• {target} — {forge}, account {name}'
  String account({required Object target, required Object forge, required Object name}) =>
      '•  ${target} — ${forge}, account ${name}';

  /// en: 'Runs on: {runtimes}'
  String runsOn({required Object runtimes}) => 'Runs on:  ${runtimes}';

  /// en: 'Image: still being prepared (about {gb} GB). It keeps going in the background; macOS jobs start once it finishes.'
  String image({required Object gb}) =>
      'Image:  still being prepared (about ${gb} GB). It keeps going in the background; macOS jobs start once it finishes.';

  /// en: 'Capacity: {shares}'
  String capacity({required Object shares}) => 'Capacity:  ${shares}';

  /// en: 'Still needed:'
  String get needed => 'Still needed:';

  /// en: '• {what}'
  String item({required Object what}) => '•  ${what}';

  /// en: 'Start the fleet automatically at login'
  String get autostart => 'Start the fleet automatically at login';

  late final Translations$setup$review$labels$en labels = Translations$setup$review$labels$en.internal(_root);

  /// en: 'not chosen yet'
  String get nothingChosen => 'not chosen yet';

  /// en: 'still being prepared (about {gb} GB)'
  String imageShort({required Object gb}) => 'still being prepared (about ${gb} GB)';

  /// en: '{target} — {forge}, account {name}'
  String accountShort({required Object target, required Object forge, required Object name}) =>
      '${target} — ${forge}, account ${name}';
}

// Path: setup.runsOn
class Translations$setup$runsOn$en {
  Translations$setup$runsOn$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'macOS jobs (tart)'
  String get mac => 'macOS jobs (tart)';

  /// en: 'macOS jobs (tart) and Linux jobs ({linux})'
  String both({required Object linux}) => 'macOS jobs (tart) and Linux jobs (${linux})';

  /// en: 'Linux jobs only ({linux}) — macOS jobs need tart, which isn't set up'
  String linux({required Object linux}) => 'Linux jobs only (${linux}) — macOS jobs need tart, which isn\'t set up';

  /// en: 'Linux jobs ({linux})'
  String linuxHost({required Object linux}) => 'Linux jobs (${linux})';

  /// en: 'nothing yet'
  String get nothing => 'nothing yet';
}

// Path: setup.tune
class Translations$setup$tune$en {
  Translations$setup$tune$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Tune it (optional)'
  String get title => 'Tune it (optional)';

  /// en: 'Split your capacity and see how toolchains work.'
  String get subtitle => 'Split your capacity and see how toolchains work.';

  late final Translations$setup$tune$single$en single = Translations$setup$tune$single$en.internal(_root);

  /// en: 'Shares always total 100%. {runtime} gets what the others leave: {percent}%.'
  String shares({required Object runtime, required Object percent}) =>
      'Shares always total 100%. ${runtime} gets what the others leave: ${percent}%.';

  /// en: '{runtime}, share in %'
  String share({required Object runtime}) => '${runtime}, share in %';

  /// en: 'Toolchains'
  String get toolchains => 'Toolchains';

  /// en: 'Every repo needs its own toolchains, and nothing is chosen in this app. Declare them in the repo's .kinhin/config.yml (or the older .kinhin.yml; enabled by a projects: entry with repo_file: true in config.yaml), or list them directly under projects[].toolchains in config.yaml.'
  String get intro =>
      'Every repo needs its own toolchains, and nothing is chosen in this app. Declare them in the repo\'s .kinhin/config.yml (or the older .kinhin.yml; enabled by a projects: entry with repo_file: true in config.yaml), or list them directly under projects[].toolchains in config.yaml.';

  /// en: 'In the repo: .kinhin/config.yml'
  String get repoTitle => 'In the repo: .kinhin/config.yml';

  /// en: 'Commit this as .kinhin/config.yml in the repo, then enable it in config.yaml with the second snippet.'
  String get repoNote =>
      'Commit this as .kinhin/config.yml in the repo, then enable it in config.yaml with the second snippet.';

  /// en: 'In config.yaml: honor the repo file'
  String get honorTitle => 'In config.yaml: honor the repo file';

  late final Translations$setup$tune$honorNote$en honorNote = Translations$setup$tune$honorNote$en.internal(_root);

  /// en: 'In config.yaml: toolchains listed directly'
  String get directTitle => 'In config.yaml: toolchains listed directly';

  /// en: 'No repo file needed. These versions apply to every matching repo.'
  String get directNote => 'No repo file needed. These versions apply to every matching repo.';

  /// en: 'Repos with neither get the plain base image, with no toolchains baked in. Their jobs can still run `kinhin-toolchain install` per job.'
  String get none =>
      'Repos with neither get the plain base image, with no toolchains baked in. Their jobs can still run `kinhin-toolchain install` per job.';

  /// en: 'Read the docs: per-project toolchains'
  String get docs => 'Read the docs: per-project toolchains';
}

// Path: accounts.status.stored
class Translations$accounts$status$stored$en {
  Translations$accounts$status$stored$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Token stored in your Keychain ✓ — paste a new one only to replace it.'
  String get mac => 'Token stored in your Keychain ✓ — paste a new one only to replace it.';

  /// en: 'Token stored on this machine ✓ — paste a new one only to replace it.'
  String get computer => 'Token stored on this machine ✓ — paste a new one only to replace it.';
}

// Path: accounts.status.locked
class Translations$accounts$status$locked$en {
  Translations$accounts$status$locked$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Keychain error — {reason}'
  String mac({required Object reason}) => 'Keychain error — ${reason}';

  /// en: 'Credential store error — {reason}'
  String computer({required Object reason}) => 'Credential store error — ${reason}';
}

// Path: accounts.card.gitHubHint
class Translations$accounts$card$gitHubHint$en {
  Translations$accounts$card$gitHubHint$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Use owner/name for one repo, or just an org name to serve every repo in it. The token is kept in your Keychain, never in a file. GitHub is hosted at github.com by default. Add an enterprise host only for GHES (https://github.example.com) or GHEC data residency (https://acme.ghe.com).'
  String get mac =>
      'Use owner/name for one repo, or just an org name to serve every repo in it. The token is kept in your Keychain, never in a file. GitHub is hosted at github.com by default. Add an enterprise host only for GHES (https://github.example.com) or GHEC data residency (https://acme.ghe.com).';

  /// en: 'Use owner/name for one repo, or just an org name to serve every repo in it. The token is kept in this machine's credential store, never in config.yaml. GitHub is hosted at github.com by default. Add an enterprise host only for GHES (https://github.example.com) or GHEC data residency (https://acme.ghe.com).'
  String get computer =>
      'Use owner/name for one repo, or just an org name to serve every repo in it. The token is kept in this machine\'s credential store, never in config.yaml. GitHub is hosted at github.com by default. Add an enterprise host only for GHES (https://github.example.com) or GHEC data residency (https://acme.ghe.com).';
}

// Path: accounts.card.hint
class Translations$accounts$card$hint$en {
  Translations$accounts$card$hint$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Use a path for one repository (or project), or a group/org name to serve everything under it. The token is kept in your Keychain, never in a file.'
  String get mac =>
      'Use a path for one repository (or project), or a group/org name to serve everything under it. The token is kept in your Keychain, never in a file.';

  /// en: 'Use a path for one repository (or project), or a group/org name to serve everything under it. The token is kept in this machine's credential store, never in config.yaml.'
  String get computer =>
      'Use a path for one repository (or project), or a group/org name to serve everything under it. The token is kept in this machine\'s credential store, never in config.yaml.';
}

// Path: accounts.needs.kinds
class Translations$accounts$needs$kinds$en {
  Translations$accounts$needs$kinds$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Fine-grained token'
  String get fineGrained => 'Fine-grained token';

  /// en: 'Classic token'
  String get classic => 'Classic token';

  /// en: '{kind}, one repository'
  String oneRepository({required Object kind}) => '${kind}, one repository';

  /// en: '{kind}, whole organization'
  String organization({required Object kind}) => '${kind}, whole organization';

  /// en: 'Access token'
  String get access => 'Access token';

  /// en: 'Personal access token'
  String get personal => 'Personal access token';

  /// en: 'Project or group access token'
  String get projectOrGroup => 'Project or group access token';

  /// en: 'API access token'
  String get api => 'API access token';

  /// en: 'Repository access token'
  String get repository => 'Repository access token';

  /// en: 'Workspace access token'
  String get workspace => 'Workspace access token';
}

// Path: accounts.needs.github
class Translations$accounts$needs$github$en {
  Translations$accounts$needs$github$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Repository access: only '{scope}''
  String onlyRepository({required Object scope}) => 'Repository access: only \'${scope}\'';

  /// en: 'Repository permissions → Administration: Read and write (register and remove runners)'
  String get administration => 'Repository permissions → Administration: Read and write (register and remove runners)';

  /// en: 'Repository permissions → Actions: Read-only (see queued and running jobs)'
  String get actions => 'Repository permissions → Actions: Read-only (see queued and running jobs)';

  /// en: 'Repository permissions → Metadata: Read-only (added automatically)'
  String get metadata => 'Repository permissions → Metadata: Read-only (added automatically)';

  /// en: 'Resource owner: the organization '{scope}''
  String owner({required Object scope}) => 'Resource owner: the organization \'${scope}\'';

  /// en: 'Repository access: All repositories'
  String get allRepositories => 'Repository access: All repositories';

  /// en: 'Organization permissions → Self-hosted runners: Read and write (register and remove runners; the only fine-grained permission org endpoints accept)'
  String get runners =>
      'Organization permissions → Self-hosted runners: Read and write (register and remove runners; the only fine-grained permission org endpoints accept)';

  /// en: 'Repository permissions → Actions: Read-only (see queued and running jobs — the only fine-grained runs access; GitHub has no organization-level runs permission for tokens)'
  String get orgActions =>
      'Repository permissions → Actions: Read-only (see queued and running jobs — the only fine-grained runs access; GitHub has no organization-level runs permission for tokens)';

  /// en: 'Scope: repo'
  String get classicRepository => 'Scope: repo';

  /// en: 'Scopes: admin:org, repo — repo covers runners and jobs for every repository; admin:org manages runners'
  String get classicOrganization =>
      'Scopes: admin:org, repo — repo covers runners and jobs for every repository; admin:org manages runners';

  /// en: 'Fine-grained and classic tokens cannot read organization-wide runs at once (GitHub documents no org-level runs endpoint) — kinhin reads each repository's runs separately.'
  String get note =>
      'Fine-grained and classic tokens cannot read organization-wide runs at once (GitHub documents no org-level runs endpoint) — kinhin reads each repository\'s runs separately.';
}

// Path: accounts.needs.gitea
class Translations$accounts$needs$gitea$en {
  Translations$accounts$needs$gitea$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Scope: write:repository (register and remove runners, read queued jobs, list repositories)'
  String get repository => 'Scope: write:repository (register and remove runners, read queued jobs, list repositories)';

  /// en: 'Scope: write:organization (register and remove the organization's runners)'
  String get organization => 'Scope: write:organization (register and remove the organization\'s runners)';

  /// en: 'Scope: read:repository (list repositories, read queued jobs)'
  String get read => 'Scope: read:repository (list repositories, read queued jobs)';

  /// en: 'Organization scope only — {scope}'
  String onlyOrganization({required Object scope}) => 'Organization scope only — ${scope}';

  /// en: 'The token's user must own the repository (or be an administrator); scopes alone aren't enough.'
  String get repositoryNote =>
      'The token\'s user must own the repository (or be an administrator); scopes alone aren\'t enough.';

  /// en: 'The token's user must own the organization (or be an administrator); scopes alone aren't enough.'
  String get organizationNote =>
      'The token\'s user must own the organization (or be an administrator); scopes alone aren\'t enough.';
}

// Path: accounts.needs.gitlab
class Translations$accounts$needs$gitlab$en {
  Translations$accounts$needs$gitlab$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Scopes: create_runner, manage_runner, read_api (or api)'
  String get scopes => 'Scopes: create_runner, manage_runner, read_api (or api)';

  /// en: 'Role: Maintainer (project) or Owner (group)'
  String get role => 'Role: Maintainer (project) or Owner (group)';

  /// en: 'Creating runners needs Maintainer on a project or Owner on a group, and GitLab 16.0 or later.'
  String get note => 'Creating runners needs Maintainer on a project or Owner on a group, and GitLab 16.0 or later.';
}

// Path: accounts.needs.buildkite
class Translations$accounts$needs$buildkite$en {
  Translations$accounts$needs$buildkite$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Organization access: {name}'
  String organization({required Object name}) => 'Organization access: ${name}';

  /// en: 'Organization access: the organization to serve'
  String get anyOrganization => 'Organization access: the organization to serve';

  /// en: 'REST API scopes: {scopes}'
  String scopes({required Object scopes}) => 'REST API scopes: ${scopes}';

  /// en: 'kinhin creates a cluster agent token ("kinhin: <account>") for its agents and replaces it on each start.'
  String get note =>
      'kinhin creates a cluster agent token ("kinhin: <account>") for its agents and replaces it on each start.';
}

// Path: accounts.needs.azuredevops
class Translations$accounts$needs$azuredevops$en {
  Translations$accounts$needs$azuredevops$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Scope: Agent Pools (Read & manage) — nothing else'
  String get scope => 'Scope: Agent Pools (Read & manage) — nothing else';

  /// en: 'Role: Administrator on the agent pool'
  String get role => 'Role: Administrator on the agent pool';

  /// en: 'Agents register with this token, so it is copied into every runner instance: use a dedicated token with only this scope.'
  String get note =>
      'Agents register with this token, so it is copied into every runner instance: use a dedicated token with only this scope.';
}

// Path: accounts.needs.bitbucket
class Translations$accounts$needs$bitbucket$en {
  Translations$accounts$needs$bitbucket$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Scopes: runner:write, runner:read, pipeline:read (repository tokens)'
  String get repository => 'Scopes: runner:write, runner:read, pipeline:read (repository tokens)';

  /// en: 'Scopes: runner (or runner:write + runner:read), pipeline (or pipeline:read)'
  String get workspace => 'Scopes: runner (or runner:write + runner:read), pipeline (or pipeline:read)';

  /// en: 'App passwords do not cover runners — use a workspace or repository access token. kinhin creates one runner per instance and captures its OAuth secret at creation.'
  String get note =>
      'App passwords do not cover runners — use a workspace or repository access token. kinhin creates one runner per instance and captures its OAuth secret at creation.';
}

// Path: setup.steps.machine
class Translations$setup$steps$machine$en {
  Translations$setup$steps$machine$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Get this Mac ready'
  String get mac => 'Get this Mac ready';

  /// en: 'Get this machine ready'
  String get computer => 'Get this machine ready';
}

// Path: setup.subtitles.connect
class Translations$setup$subtitles$connect$en {
  Translations$setup$subtitles$connect$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Pick every forge kinhin should serve and paste a token. It stays in your Keychain.'
  String get mac => 'Pick every forge kinhin should serve and paste a token. It stays in your Keychain.';

  /// en: 'Pick every forge kinhin should serve and paste a token. It stays in this machine's credential store.'
  String get computer =>
      'Pick every forge kinhin should serve and paste a token. It stays in this machine\'s credential store.';
}

// Path: setup.linux.subtitle
class Translations$setup$linux$subtitle$en {
  Translations$setup$linux$subtitle$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Turn one on to run Linux workflows. Without tart, this is all you need.'
  String get mac => 'Turn one on to run Linux workflows. Without tart, this is all you need.';

  /// en: 'Turn it on to run Linux workflows.'
  String get computer => 'Turn it on to run Linux workflows.';
}

// Path: setup.linux.switchedOn
class Translations$setup$linux$switchedOn$en {
  Translations$setup$linux$switchedOn$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'tart isn't installed, so {runtime} is on for Linux jobs. Change it below any time.'
  String mac({required Object runtime}) =>
      'tart isn\'t installed, so ${runtime} is on for Linux jobs. Change it below any time.';

  /// en: '{runtime} is installed, so it is on for Linux jobs. Change it any time.'
  String computer({required Object runtime}) =>
      '${runtime} is installed, so it is on for Linux jobs. Change it any time.';
}

// Path: setup.linux.summaries
class Translations$setup$linux$summaries$en {
  Translations$setup$linux$summaries$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'VM-grade isolation, no daemon, high density, 8 GB/instance — Debian/Ubuntu-based image only, no amd64, beta.'
  String get appleContainer =>
      'VM-grade isolation, no daemon, high density, 8 GB/instance — Debian/Ubuntu-based image only, no amd64, beta.';

  /// en: 'Highest density if a Docker provider already runs; amd64 via emulation with JIT/Go/Java/.NET caveats; shared kernel.'
  String get docker =>
      'Highest density if a Docker provider already runs; amd64 via emulation with JIT/Go/Java/.NET caveats; shared kernel.';

  /// en: 'Full control: your distro, kernel modules, long sudo; lowest density, 50 GB/instance, needs an ISO or published image.'
  String get tart =>
      'Full control: your distro, kernel modules, long sudo; lowest density, 50 GB/instance, needs an ISO or published image.';
}

// Path: setup.linux.needs
class Translations$setup$linux$needs$en {
  Translations$setup$linux$needs$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Apple container CLI (brew install container)'
  String get appleContainer => 'Apple container CLI (brew install container)';

  /// en: 'Docker Desktop, OrbStack or colima'
  String get docker => 'Docker Desktop, OrbStack or colima';

  /// en: 'tart (for macOS VMs too)'
  String get tart => 'tart (for macOS VMs too)';
}

// Path: setup.review.labels
class Translations$setup$review$labels$en {
  Translations$setup$review$labels$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Serving'
  String get serving => 'Serving';

  /// en: 'Runs on'
  String get runsOn => 'Runs on';

  /// en: 'Image'
  String get image => 'Image';

  /// en: 'Capacity'
  String get capacity => 'Capacity';

  /// en: 'Still needed'
  String get needed => 'Still needed';
}

// Path: setup.tune.single
class Translations$setup$tune$single$en {
  Translations$setup$tune$single$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Only one runtime is enabled, so there's nothing to split. Enable another on the previous step (Docker, Apple container or tart) to divide this Mac's capacity.'
  String get mac =>
      'Only one runtime is enabled, so there\'s nothing to split. Enable another on the previous step (Docker, Apple container or tart) to divide this Mac\'s capacity.';

  /// en: 'Only one runtime is enabled, so there's nothing to split.'
  String get computer => 'Only one runtime is enabled, so there\'s nothing to split.';
}

// Path: setup.tune.honorNote
class Translations$setup$tune$honorNote$en {
  Translations$setup$tune$honorNote$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Off by default: a repo file chooses what is installed on this Mac.'
  String get mac => 'Off by default: a repo file chooses what is installed on this Mac.';

  /// en: 'Off by default: a repo file chooses what is installed on this machine.'
  String get computer => 'Off by default: a repo file chooses what is installed on this machine.';
}
