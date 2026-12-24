import 'package:kinhin_schema/kinhin_schema.dart';

import '../schema/host_info.dart';
import '../schema/tasks.dart';

/// One value that a template of the gallery asks for.
enum TemplateField {
  /// The repository to work on.
  repository('https://github.com/acme/web.git'),

  /// The npm advisory level that fails the run: one of [levels].
  level('high'),

  /// After how many days without a commit a branch is stale.
  staleDays('90'),

  /// The page to request.
  url('https://example.com/'),

  /// The HTTP status it has to answer with.
  status('200'),

  /// The host whose certificate is looked at.
  host('example.com'),

  /// How many days before the certificate expires to warn.
  warnDays('14'),

  /// The report to fetch.
  reportUrl('https://api.example.com/report'),

  /// Where the token for it is kept.
  tokenItem('api-token'),

  /// The repository that has the review program.
  program('https://github.com/RabinApps/kinhin.git'),

  /// The program's branch or tag.
  programRef('develop'),

  /// The address of Ollama on this machine.
  ollama('127.0.0.1:11434'),

  /// The model that gives the verdict.
  decisionModel('clef-flash'),

  /// The model that writes the review.
  reviewModel('qwen3:8b');

  const TemplateField(this.initial);

  /// What it holds before the user types.
  final String initial;

  /// The choices of [level].
  static const levels = ['moderate', 'high', 'critical'];

  /// Whether a task can be made with [value].
  bool accepts(String value) => switch (this) {
    repository || url || reportUrl || program => _isSafeHttps(value),
    level => levels.contains(value),
    staleDays => _isNumber(value, 1, 3650),
    status => _isNumber(value, 100, 599),
    host => RegExp(r'^[A-Za-z0-9.-]+$').hasMatch(value),
    warnDays => _isNumber(value, 1, 365),
    programRef => value.isNotEmpty && !value.startsWith('-') && !value.contains(RegExp(r'\s')),
    ollama => _isLoopback(value),
    tokenItem || decisionModel || reviewModel => RegExp(r'^[A-Za-z0-9._+:-]+$').hasMatch(value),
  };

  /// An https address without white space, control characters or anything that a shell reads as syntax.
  static bool _isSafeHttps(String text) {
    final uri = Uri.tryParse(text);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        !text.contains(RegExp(r'''[\s\x00-\x1f\x7f-\x9f'"`$;&|<>()\\]'''));
  }

  static bool _isNumber(String text, int min, int max) {
    final value = RegExp(r'^\d{1,4}$').hasMatch(text) ? int.parse(text) : null;
    return value != null && value >= min && value <= max;
  }

  /// `host:port` on this machine. The sandbox lets the review reach no other Ollama.
  static bool _isLoopback(String text) {
    final port = RegExp(r'^(?:127\.0\.0\.1|localhost):(\d{1,5})$').firstMatch(text)?.group(1);
    return port != null && int.parse(port) >= 1 && int.parse(port) <= 65535;
  }
}

/// The ready-made tasks of the gallery, the same as `TaskTemplateCatalog` in the Swift app. Each runs in the sandbox,
/// which may reach only the hosts that its fields name. A value goes into the command as one quoted word, so it can
/// never add a command.
enum TaskTemplate {
  /// Fails when npm knows of a serious advisory.
  dependencyAudit('nightly-dependency-audit', [TemplateField.repository, TemplateField.level]),

  /// Lists the branches that nobody works on.
  staleBranches('stale-branches', [TemplateField.repository, TemplateField.staleDays]),

  /// Lists the npm packages that have a newer version.
  outdatedDependencies('outdated-dependencies', [TemplateField.repository]),

  /// Fails when a page does not answer as it should.
  endpointUptime('endpoint-uptime', [TemplateField.url, TemplateField.status]),

  /// Fails before a certificate expires.
  certificateExpiry('certificate-expiry', [TemplateField.host, TemplateField.warnDays]),

  /// Saves a report that needs a token.
  apiReport('api-report', [TemplateField.reportUrl, TemplateField.tokenItem]),

  /// Saves a copy of a repository.
  repositoryMirror('repository-mirror', [TemplateField.repository]),

  /// Lets a local model review the latest commit.
  aiReview('ai-review', [
    TemplateField.program,
    TemplateField.programRef,
    TemplateField.repository,
    TemplateField.ollama,
    TemplateField.decisionModel,
    TemplateField.reviewModel,
  ]);

  const TaskTemplate(this.taskName, this.fields);

  /// The name of its task, unless another one has it.
  final String taskName;

  /// What it asks for.
  final List<TemplateField> fields;

  /// The templates that work on a machine with [host]. All need the sandbox, which Windows does not have, and the
  /// review downloads a Rust compiler for macOS.
  static List<TaskTemplate> of(HostInfo host) => switch (host.system) {
    HostSystem.macos => values,
    HostSystem.linux => [...values]..remove(aiReview),
    // Windows, or a system this version does not know.
    _ => const [],
  };

  /// What the fields hold before the user types.
  Map<TemplateField, String> get initialValues => {for (final field in fields) field: field.initial};

  /// Its task, with [values] for all [fields], on the clock of [timeZone].
  ConfiguredTask task(Map<TemplateField, String> values, {required String timeZone}) {
    String value(TemplateField field) => values[field]!;
    String word(TemplateField field) => _quoted(value(field));
    String host(TemplateField field) => Uri.tryParse(value(field))?.host ?? '';
    const npm = 'registry.npmjs.org';

    ConfiguredTask sandboxed(
      String run, {
      String? cron,
      ConfigTaskProfile profile = ConfigTaskProfile.generic,
      required List<String> network,
      List<String> artifacts = const [],
      required Duration timeout,
      Map<String, String> env = const {},
      Map<String, ConfiguredTaskSecret> secrets = const {},
    }) => taskWith(
      name: taskName,
      run: run,
      schedule: cron == null ? null : ConfiguredTaskSchedule(cron: cron, timeZone: timeZone),
      runtime: ConfigTaskRuntime.sandboxed,
      profile: profile,
      // Each host once: two repositories are often on the same forge.
      network: {...network}.where((host) => host.isNotEmpty).toList(),
      artifacts: artifacts,
      timeout: timeout,
      env: env,
      secrets: secrets,
    );

    return switch (this) {
      dependencyAudit => sandboxed(
        'git clone --depth 1 ${word(TemplateField.repository)} repo && cd repo && '
        'npm audit --audit-level=${word(TemplateField.level)} --json > ../audit.json',
        cron: '0 3 * * *',
        profile: ConfigTaskProfile.node,
        network: [host(TemplateField.repository), npm],
        artifacts: const ['audit.json'],
        timeout: const Duration(minutes: 15),
      ),
      // The cutoff is a Unix time that the run computes, so the list needs no date tools. A partial clone has the date
      // of every commit without the contents of the files.
      staleBranches => sandboxed(
        'git clone --mirror --filter=blob:none ${word(TemplateField.repository)} mirror.git && '
        r'cutoff=$(( $(date +%s) - STALE_DAYS * 86400 )) && '
        "git -C mirror.git for-each-ref --format='%(committerdate:unix) %(refname:short)' refs/heads | "
        r'''awk -v cutoff="$cutoff" '$1 < cutoff { print $2 }' > stale-branches.txt''',
        cron: '0 8 * * 1',
        env: {'STALE_DAYS': value(TemplateField.staleDays)},
        network: [host(TemplateField.repository)],
        artifacts: const ['stale-branches.txt'],
        timeout: const Duration(minutes: 30),
      ),
      // `npm outdated` ends with 1 when something is outdated. That is a result, so only a higher code fails.
      outdatedDependencies => sandboxed(
        'git clone --depth 1 ${word(TemplateField.repository)} repo && cd repo && npm ci --ignore-scripts && '
        r'(npm outdated --json > ../outdated.json || [ $? -eq 1 ])',
        cron: '0 7 * * 2',
        profile: ConfigTaskProfile.node,
        network: [host(TemplateField.repository), npm],
        artifacts: const ['outdated.json'],
        timeout: const Duration(minutes: 20),
      ),
      endpointUptime => sandboxed(
        "code=\$(curl -sS -o /dev/null -m 10 -w '%{http_code}' ${word(TemplateField.url)} || echo 000); "
        r'echo "$(date -u +%FT%TZ) $code" > uptime.txt; [ "$code" = "$EXPECTED_STATUS" ]',
        cron: '*/15 * * * *',
        env: {'EXPECTED_STATUS': value(TemplateField.status)},
        network: [host(TemplateField.url)],
        artifacts: const ['uptime.txt'],
        timeout: const Duration(minutes: 2),
      ),
      // `checkend` ends with an error when the certificate expires in that time.
      certificateExpiry => sandboxed(
        'echo | openssl s_client -servername ${word(TemplateField.host)} -connect ${word(TemplateField.host)}:443 '
        '2>/dev/null | openssl x509 -noout -subject -enddate '
        '-checkend ${(int.tryParse(value(TemplateField.warnDays)) ?? 14) * Duration.secondsPerDay}',
        cron: '0 9 * * *',
        network: [value(TemplateField.host)],
        timeout: const Duration(minutes: 5),
      ),
      // curl gets the token through its input, so that it is never in the list of processes.
      apiReport => sandboxed(
        r'''printf 'Authorization: Bearer %s' "$(cat "$KINHIN_SECRETS_DIR/API_TOKEN")" | '''
        'curl -fsS -H @- ${word(TemplateField.reportUrl)} -o report.json',
        cron: '0 6 * * *',
        network: [host(TemplateField.reportUrl)],
        secrets: {'API_TOKEN': ConfiguredTaskSecret(item: value(TemplateField.tokenItem), env: false)},
        artifacts: const ['report.json'],
        timeout: const Duration(minutes: 15),
      ),
      repositoryMirror => sandboxed(
        'git clone --mirror ${word(TemplateField.repository)} mirror.git && '
        r'git -C mirror.git bundle create "$PWD/repo.bundle" --all',
        cron: '0 4 * * 0',
        network: [host(TemplateField.repository)],
        artifacts: const ['repo.bundle'],
        timeout: const Duration(hours: 2),
      ),
      aiReview => sandboxed(
        _review(
          program: word(TemplateField.program),
          ref: word(TemplateField.programRef),
          repository: word(TemplateField.repository),
          options:
              '--ollama ${word(TemplateField.ollama)} --decision-model ${word(TemplateField.decisionModel)} '
              '--review-model ${word(TemplateField.reviewModel)}',
        ),
        profile: ConfigTaskProfile.node,
        network: [
          host(TemplateField.program),
          host(TemplateField.repository),
          'static.rust-lang.org',
          value(TemplateField.ollama),
        ],
        artifacts: const ['decision.json', 'review.md'],
        timeout: const Duration(minutes: 30),
      ),
    };
  }

  /// Downloads Rust and checks it against its published SHA-256, builds the program, and reviews the last commit. The
  /// results stay in the run's folder and all else goes.
  static String _review({
    required String program,
    required String ref,
    required String repository,
    required String options,
  }) {
    const rust = 'rust-1.100.1-aarch64-apple-darwin';
    const archive = 'https://static.rust-lang.org/dist/$rust.tar.gz';
    return 'curl -sSfL $archive -o rust.tar.gz && curl -sSfL $archive.sha256 -o rust.sha256 && '
        r"printf '%s  rust.tar.gz\n' $(cut -d' ' -f1 rust.sha256) | shasum -a 256 -c - && "
        'tar -xzf rust.tar.gz && '
        './$rust/install.sh --prefix=\$PWD/rust --components=rustc,cargo,rust-std-aarch64-apple-darwin && '
        r'export PATH=$PWD/rust/bin:$PATH && '
        'git clone --sparse --depth 1 --branch $ref $program kinhin && '
        'git -C kinhin sparse-checkout set examples/ai-review && '
        'git clone --no-checkout --depth 2 $repository repo && git -C repo diff HEAD~1 HEAD > change.diff && '
        'rustc --edition 2021 -O kinhin/examples/ai-review/src/main.rs -o ai-review && '
        './ai-review --diff change.diff $options; '
        'status=\$?; rm -rf rust $rust rust.tar.gz rust.sha256 kinhin repo ai-review; exit \$status';
  }

  /// [value] as one word of a shell command.
  static String _quoted(String value) =>
      RegExp(r'^[A-Za-z0-9_./@:+,-]+$').hasMatch(value) ? value : "'${value.replaceAll("'", r"'\''")}'";
}
