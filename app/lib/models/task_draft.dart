import 'package:kinhin_schema/kinhin_schema.dart';

import '../schema/host_info.dart';
import '../schema/tasks.dart';

/// The ways to say when a task runs: some ready-made schedules, and the three that need more.
enum SchedulePreset {
  /// Every day at 02:00.
  nightly('0 2 * * *'),

  /// Every full hour.
  hourly('0 * * * *'),

  /// From Monday to Friday at 09:00.
  weekdays('0 9 * * 1-5'),

  /// Mondays at 09:00.
  weekly('0 9 * * 1'),

  /// On the first day of the month at 02:00.
  monthly('0 2 1 * *'),

  /// A cron expression that the user types.
  cron(null),

  /// An interval that the user types.
  every(null),

  /// No schedule.
  byHand(null);

  const SchedulePreset(this.expression);

  /// The cron expression of a ready-made schedule.
  final String? expression;
}

/// How a task is kept apart, as the form offers it.
enum TaskMode {
  /// A fresh VM or Apple container.
  virtualMachine,

  /// A fresh Docker container.
  docker,

  /// The sandbox.
  sandboxed,

  /// Nothing.
  none;

  /// The modes that a machine with [host] has.
  static List<TaskMode> of(HostInfo host) => [
    if (vmRuntimes(host).isNotEmpty) virtualMachine,
    if (host.runtimes.contains(RuntimeId.docker)) docker,
    // The sandbox is Seatbelt on a Mac and bubblewrap on Linux.
    if (host.system != HostSystem.windows) sandboxed,
    none,
  ];

  /// The runtimes that [virtualMachine] can use on a machine with [host].
  static List<ConfigTaskRuntime> vmRuntimes(HostInfo host) => [
    if (host.runtimes.contains(RuntimeId.tart)) ConfigTaskRuntime.tart,
    if (host.runtimes.contains(RuntimeId.appleContainer)) ConfigTaskRuntime.container,
  ];

  /// The mode that [task] was saved with.
  static TaskMode ofTask(ConfiguredTask task) => switch ((task.level, task.runsIn)) {
    (ConfigTaskIsolation.none, _) => none,
    (_, ConfigTaskRuntime.sandboxed) || (ConfigTaskIsolation.shared, null) => sandboxed,
    (_, ConfigTaskRuntime.docker) => docker,
    _ => virtualMachine,
  };

  /// The isolation that this mode gets on a machine with [system], if the user did not write another one.
  ConfigTaskIsolation isolationOn(HostSystem system) => switch (this) {
    virtualMachine => ConfigTaskIsolation.strict,
    // All containers of a Mac share one VM, so `strict` refuses Docker there.
    docker => system == HostSystem.macos ? ConfigTaskIsolation.shared : ConfigTaskIsolation.strict,
    // Only a Mac has the sandbox users that `strict` needs.
    sandboxed => system == HostSystem.macos ? ConfigTaskIsolation.strict : ConfigTaskIsolation.shared,
    none => ConfigTaskIsolation.none,
  };
}

/// One line of the form's environment: a plain variable.
final class EnvRow {
  /// Creates the line.
  EnvRow({this.name = '', this.value = ''});

  /// The variable's name.
  String name;

  /// Its value, which `config.yaml` stores as text.
  String value;

  /// Whether nothing was typed yet.
  bool get isEmpty => name.trim().isEmpty && value.isEmpty;
}

/// One line of the form's secrets.
final class SecretRow {
  /// Creates the line.
  SecretRow({this.name = '', this.item = '', this.value = '', this.env = false});

  /// The name that the run sees.
  String name;

  /// The Keychain item; empty for one that belongs to this task alone.
  String item;

  /// The value that was typed. It only goes to the daemon.
  String value;

  /// Whether the run also gets it as an environment variable.
  bool env;

  /// Whether nothing was typed yet.
  bool get isEmpty => name.trim().isEmpty && item.trim().isEmpty && value.isEmpty;
}

/// What the form can say about a draft by itself. All else the daemon knows better (the `problem` of its preview).
enum DraftProblem {
  /// The task has no name.
  noName,

  /// The task has no command.
  noCommand,

  /// The interval is not a number and a unit.
  noInterval,

  /// A variable has a value and no name.
  envWithoutName,

  /// A secret has a value or an item and no name.
  secretWithoutName,

  /// The user has not confirmed that nothing keeps the task apart.
  noConsent,
}

/// What a proposal fills in besides the name.
enum ProposedField {
  /// The command.
  command,

  /// The mode, with the runtime of a VM.
  isolation,

  /// The image.
  image,

  /// What the sandbox allows.
  profile,

  /// The hosts, and whether HTTPS to them is decrypted.
  network,

  /// How long a run may take.
  timeout;

  Object? _of(_Runner runner) => switch (this) {
    command => runner.command,
    isolation => (runner.mode, runner.vmRuntime),
    image => runner.image,
    profile => runner.profile,
    network => (runner.network, runner.inspectTls),
    timeout => runner.timeout,
  };
}

/// The part of a draft that a proposal fills in besides the name.
typedef _Runner = ({
  String command,
  TaskMode mode,
  ConfigTaskRuntime? vmRuntime,
  String image,
  ConfigTaskProfile profile,
  String network,
  bool inspectTls,
  Duration timeout,
});

/// What is typed into the New Task form, or into the form of a task that is there already.
final class TaskDraft {
  /// Creates an empty draft for a machine with [host], whose clock is in [timeZone].
  TaskDraft({required this.host, required this.timeZone})
    : _original = null,
      _impliedZone = null,
      _mode = TaskMode.of(host).first,
      vmRuntime = TaskMode.vmRuntimes(host).firstOrNull ?? ConfigTaskRuntime.tart;

  /// Creates the draft of a change to [task].
  TaskDraft.edit(ConfiguredTask task, {required this.host, required this.timeZone})
    : _original = task,
      // A zone that the file does not name is that of the machine. The form shows it, and does not write it down.
      _impliedZone = task.schedule?.cron != null && task.schedule?.timeZone == null ? timeZone : null,
      _mode = TaskMode.ofTask(task),
      vmRuntime = ConfigTaskRuntime.tart,
      name = task.name,
      retries = task.retries,
      concurrency = task.whenOverlapping,
      missed = task.whenMissed,
      artifacts = task.artifacts {
    _takeRunner(task);
    _takeRest(task);
  }

  /// The machine that will run it.
  final HostInfo host;

  final String? _impliedZone;

  /// What the last proposal filled in, or at first what the form of a new task starts with. All else is the user's.
  late _Runner _proposed = TaskDraft(host: host, timeZone: timeZone)._runner;
  String? _proposedName;
  ({Set<ProposedField> fields, _Runner before})? _overwritten;

  ConfiguredTask? _original;

  /// The task that is changed, as the daemon last told it; null for a new one.
  ConfiguredTask? get original => _original;

  /// Its name.
  String name = '';

  /// Its command or script.
  String command = '';

  /// When it runs.
  SchedulePreset schedule = SchedulePreset.nightly;

  /// The expression of [SchedulePreset.cron].
  String cron = '0 2 * * *';

  /// The interval of [SchedulePreset.every].
  String every = '6h';

  /// The zone whose clock a cron schedule follows.
  String timeZone;

  /// What happens when it is due while an earlier run is still going.
  ConfigTaskConcurrency concurrency = ConfigTaskConcurrency.forbid;

  /// What happens to a run that was due while the daemon was not there.
  ConfigTaskMissed missed = ConfigTaskMissed.skip;

  /// The runtime of [TaskMode.virtualMachine].
  ConfigTaskRuntime vmRuntime;

  /// The image of a VM or container; empty for the default one.
  String image = '';

  /// What the sandbox allows.
  ConfigTaskProfile profile = ConfigTaskProfile.generic;

  /// The hosts that a sandboxed run may reach, with commas or spaces between them.
  String network = '';

  /// Whether the sandbox decrypts HTTPS. It needs a host to do it for ([canInspectTls]).
  bool inspectTls = false;

  /// The plain variables.
  List<EnvRow> envRows = [EnvRow()];

  /// The secrets.
  List<SecretRow> secretRows = [SecretRow()];

  /// What is copied out after a run. The form does not show it.
  List<String> artifacts = const [];

  /// Whether the user confirmed that nothing keeps the task apart. It is never set for them, not even in the form of a
  /// task that is saved that way: someone may have written that into the file.
  bool consent = false;

  /// How long a run may take.
  Duration timeout = const Duration(minutes: 30);

  /// How often a failed run is tried again.
  int retries = 0;

  TaskMode _mode;

  /// How it is kept apart.
  TaskMode get mode => _mode;
  set mode(TaskMode mode) {
    _mode = mode;
    if (allowsEnvSecrets) return;
    // A secret that was ticked in another mode would make the task invalid.
    for (final row in secretRows) {
      row.env = false;
    }
  }

  /// The isolation it is saved with. A change that leaves the mode alone also leaves this alone, unless this machine
  /// refuses the mode with `strict`: then the task could not run.
  ConfigTaskIsolation get isolation {
    final usual = mode.isolationOn(host.system);
    return switch (original) {
      final task?
          when TaskMode.ofTask(task) == mode &&
              (task.level != ConfigTaskIsolation.strict || usual == ConfigTaskIsolation.strict) =>
        task.level,
      _ => usual,
    };
  }

  /// Whether a secret can be an environment variable. Otherwise other jobs of the same user could read it.
  bool get allowsEnvSecrets => isolation == ConfigTaskIsolation.strict;

  /// Whether a sandboxed run is a user of its own.
  bool get hasSandboxUser => isolation == ConfigTaskIsolation.strict;

  /// The hosts in [network].
  List<String> get hosts => [
    for (final host in network.split(RegExp(r'[,\s]+')))
      if (host.isNotEmpty) host,
  ];

  /// Whether there is a host to decrypt HTTPS for. The Node profile brings its registry.
  bool get canInspectTls => profile == ConfigTaskProfile.node || hosts.isNotEmpty;

  /// Whether the clock of a time zone matters.
  bool get usesTimeZone => schedule == SchedulePreset.cron || schedule.expression != null;

  /// What is wrong with it, as far as the form can tell.
  Set<DraftProblem> get problems => {
    if (name.trim().isEmpty) DraftProblem.noName,
    if (command.trim().isEmpty) DraftProblem.noCommand,
    if (schedule == SchedulePreset.every && intervalSeconds(every) == null) DraftProblem.noInterval,
    if (envRows.any((row) => !row.isEmpty && row.name.trim().isEmpty)) DraftProblem.envWithoutName,
    if (secretRows.any((row) => !row.isEmpty && row.name.trim().isEmpty)) DraftProblem.secretWithoutName,
    if (mode == TaskMode.none && !consent) DraftProblem.noConsent,
  };

  /// The Keychain item of [row]. One that the user did not name belongs to this task, so that it cannot take the place
  /// of a value that something else uses.
  String itemOf(SecretRow row) {
    final item = row.item.trim();
    return item.isEmpty ? '${name.trim()}-${row.name.trim()}' : item;
  }

  /// The values that were typed, each for its Keychain item.
  List<TaskSecretValue> get secretValues => [
    for (final row in secretRows)
      if (row.name.trim().isNotEmpty && row.value.isNotEmpty) TaskSecretValue(item: itemOf(row), secret: row.value),
  ];

  /// Goes on from [task], which is what the changed task has become in the meantime. What the form shows stays; what it
  /// does not show comes from there.
  void rebase(ConfiguredTask task) {
    _original = task;
    artifacts = task.artifacts;
  }

  /// Takes over what [proposal] says. A name that the user typed stays; one from the proposal before does not. What else
  /// the user had set is in [overwritten] then. They confirmed nothing for the new command.
  void apply(ConfiguredTask proposal) {
    if (name.isEmpty || name == _proposedName) name = _proposedName = proposal.name;
    final (before, earlier) = (_runner, _proposed);
    final proposed = TaskMode.ofTask(proposal);
    mode = TaskMode.of(host).contains(proposed) ? proposed : mode;
    _takeRunner(proposal);
    consent = false;
    final after = _proposed = _runner;
    bool isLost(ProposedField field) =>
        field._of(before) != field._of(earlier) && field._of(before) != field._of(after);
    _overwritten = (fields: ProposedField.values.where(isLost).toSet(), before: before);
  }

  /// What the user had set and the last proposal replaced. It is empty again once they change one of them.
  Set<ProposedField> get overwritten => switch (_overwritten) {
    (:final fields, before: _) when fields.every((field) => field._of(_runner) == field._of(_proposed)) => fields,
    _ => const {},
  };

  /// Puts back what is [overwritten], and leaves the rest of the proposal.
  void restore() {
    final fields = overwritten;
    if (fields.isEmpty) return;
    final before = _overwritten!.before;
    for (final field in fields) {
      switch (field) {
        case ProposedField.command:
          command = before.command;
        case ProposedField.isolation:
          mode = before.mode;
          vmRuntime = before.vmRuntime ?? vmRuntime;
        case ProposedField.image:
          image = before.image;
        case ProposedField.profile:
          profile = before.profile;
        case ProposedField.network:
          network = before.network;
          inspectTls = before.inspectTls;
        case ProposedField.timeout:
          timeout = before.timeout;
      }
    }
    _overwritten = null;
  }

  _Runner get _runner => (
    command: command,
    mode: mode,
    vmRuntime: mode == TaskMode.virtualMachine ? vmRuntime : null,
    image: image,
    profile: profile,
    network: network,
    inspectTls: inspectTls,
    timeout: timeout,
  );

  /// Fills in all but the name with [template], the task of a ready-made one.
  void fill(ConfiguredTask template) {
    mode = TaskMode.ofTask(template);
    _takeRunner(template);
    _takeRest(template);
    artifacts = template.artifacts;
    _proposed = _runner;
  }

  void _takeRest(ConfiguredTask task) {
    envRows = [for (final MapEntry(:key, :value) in task.env.entries) EnvRow(name: key, value: value)];
    if (envRows.isEmpty) envRows.add(EnvRow());
    secretRows = [
      for (final MapEntry(:key, :value) in task.secrets.entries) SecretRow(name: key, item: value.item, env: value.env),
    ];
    if (secretRows.isEmpty) secretRows.add(SecretRow());
    switch (task.schedule) {
      case null:
        schedule = SchedulePreset.byHand;
      case ConfiguredTaskSchedule(every: final interval?):
        schedule = SchedulePreset.every;
        every = interval;
      case ConfiguredTaskSchedule(:final cron, :final timeZone):
        schedule = SchedulePreset.values.firstWhere(
          (preset) => preset.expression == cron,
          orElse: () => SchedulePreset.cron,
        );
        this.cron = cron ?? '';
        this.timeZone = timeZone ?? this.timeZone;
    }
  }

  void _takeRunner(ConfiguredTask task) {
    command = task.run;
    if (task.runsIn case final runtime? when mode == TaskMode.virtualMachine) vmRuntime = runtime;
    image = task.image ?? '';
    profile = task.allows;
    network = task.network.join(', ');
    inspectTls = task.inspectTls;
    timeout = task.timeout;
  }

  /// The task as it would be saved.
  ConfiguredTask get task => _task(name.trim(), command.trim());

  /// The task to ask the daemon about. It says nothing of the schedule of one that lacks a name or a command, so there
  /// is something in their place.
  ConfiguredTask get previewed => _task(
    name.trim().isEmpty ? original?.name ?? 'not-named-yet' : name.trim(),
    command.trim().isEmpty ? 'true' : command.trim(),
  );

  ConfiguredTask _task(String name, String command) {
    final sandboxed = mode == TaskMode.sandboxed;
    final trimmedImage = image.trim();
    // What the form does not show for a mode stays as it was, as long as the task keeps that mode.
    final kept = switch (original) {
      final task? when TaskMode.ofTask(task) == mode => task,
      _ => null,
    };
    return taskWith(
      name: name,
      run: command,
      schedule: switch (schedule) {
        SchedulePreset.byHand => null,
        SchedulePreset.every => ConfiguredTaskSchedule(everySeconds: intervalSeconds(every)),
        _ => ConfiguredTaskSchedule(
          cron: schedule.expression ?? cron.trim(),
          timeZone: timeZone == _impliedZone ? null : timeZone,
        ),
      },
      runtime: switch (mode) {
        // Without a runtime it has the usual one of its mode already.
        TaskMode.virtualMachine when vmRuntime != ConfigTaskRuntime.tart || kept == null || kept.runtime != null =>
          vmRuntime,
        TaskMode.docker => ConfigTaskRuntime.docker,
        TaskMode.sandboxed when kept == null || kept.runtime != null || isolation != ConfigTaskIsolation.shared =>
          ConfigTaskRuntime.sandboxed,
        _ => null,
      },
      image: trimmedImage.isEmpty || sandboxed || mode == TaskMode.none ? null : trimmedImage,
      isolation: isolation,
      profile: sandboxed ? profile : kept?.allows ?? ConfigTaskProfile.generic,
      timeout: timeout,
      retries: retries,
      concurrency: concurrency,
      missed: missed,
      env: {
        for (final row in envRows)
          if (row.name.trim().isNotEmpty) row.name.trim(): row.value,
      },
      secrets: {
        for (final row in secretRows)
          if (row.name.trim().isNotEmpty) row.name.trim(): ConfiguredTaskSecret(item: itemOf(row), env: row.env),
      },
      network: sandboxed ? hosts : kept?.network ?? const [],
      inspectTls: sandboxed && inspectTls && canInspectTls,
      artifacts: artifacts,
      allowRead: kept?.allowRead ?? const [],
      notify: original?.notify ?? true,
    );
  }
}
