// Generated from docs/schema/rpc.schema.json by crates/kinhin-schema/tests/codegen. Do not edit.
// dart format off

import '../methods.dart';
import '../wire.dart';
import 'config.dart';

/// The protocol number these types describe.
const int protocol = 1;

/// Every method, by name.
const List<MethodSpec> methods = [
  MethodSpec(RpcMethod.alertsTest, gated: false, request: PayloadSpec('AlertsTestRequest', optional: false)),
  MethodSpec(RpcMethod.allowOwnUserSandbox, gated: true, request: PayloadSpec('AllowOwnUserSandboxRequest', optional: false)),
  MethodSpec(RpcMethod.benchCancel, gated: false, request: PayloadSpec('BenchStatusRequest', optional: true)),
  MethodSpec(RpcMethod.benchReport, gated: false, request: PayloadSpec('BenchReportRequest', optional: false), response: PayloadSpec('BenchmarkReport', optional: false)),
  MethodSpec(RpcMethod.benchReports, gated: false, response: PayloadSpec('BenchReportsReply', optional: false)),
  MethodSpec(RpcMethod.benchStart, gated: true, request: PayloadSpec('BenchmarkOptions', optional: false), response: PayloadSpec('BenchStartReply', optional: false)),
  MethodSpec(RpcMethod.benchStatus, gated: false, request: PayloadSpec('BenchStatusRequest', optional: true), response: PayloadSpec('BenchmarkRunStatus', optional: false)),
  MethodSpec(RpcMethod.cancelTasks, gated: false),
  MethodSpec(RpcMethod.configEdit, gated: true, request: PayloadSpec('ConfigEditRequest', optional: false), response: PayloadSpec('ConfigEditReply', optional: false)),
  MethodSpec(RpcMethod.configGet, gated: false, response: PayloadSpec('ConfigReply', optional: false)),
  MethodSpec(RpcMethod.configValidate, gated: false, request: PayloadSpec('ConfigValidateRequest', optional: true), response: PayloadSpec('ConfigValidation', optional: false)),
  MethodSpec(RpcMethod.containerDelete, gated: true, request: PayloadSpec('ContainerRequest', optional: false)),
  MethodSpec(RpcMethod.containerRestart, gated: true, request: PayloadSpec('ContainerRequest', optional: false)),
  MethodSpec(RpcMethod.containerStart, gated: true, request: PayloadSpec('ContainerRequest', optional: false)),
  MethodSpec(RpcMethod.containerStop, gated: true, request: PayloadSpec('ContainerRequest', optional: false)),
  MethodSpec(RpcMethod.containersList, gated: false, request: PayloadSpec('ContainersListRequest', optional: true), response: PayloadSpec('ContainersListReply', optional: false)),
  MethodSpec(RpcMethod.credentialDelete, gated: true, request: PayloadSpec('CredentialDeleteRequest', optional: false)),
  MethodSpec(RpcMethod.credentialRepair, gated: false, response: PayloadSpec('CredentialRepairReply', optional: false)),
  MethodSpec(RpcMethod.credentialSet, gated: true, request: PayloadSpec('CredentialSetRequest', optional: false), response: PayloadSpec('CredentialSetReply', optional: false)),
  MethodSpec(RpcMethod.credentialStatus, gated: false, response: PayloadSpec('CredentialStatusReply', optional: false)),
  MethodSpec(RpcMethod.deleteVm, gated: true, request: PayloadSpec('VMDeleteRequest', optional: false)),
  MethodSpec(RpcMethod.doctor, gated: false, request: PayloadSpec('DoctorRequest', optional: true), response: PayloadSpec('DoctorReply', optional: false)),
  MethodSpec(RpcMethod.drain, gated: true),
  MethodSpec(RpcMethod.etaClear, gated: true, request: PayloadSpec('ETAStoreRequest', optional: false)),
  MethodSpec(RpcMethod.etaRebuild, gated: true, request: PayloadSpec('ETAStoreRequest', optional: false), response: PayloadSpec('ETARebuildReply', optional: false)),
  MethodSpec(RpcMethod.etaStatus, gated: false, response: PayloadSpec('ETAStatus', optional: false)),
  MethodSpec(RpcMethod.forgeProbe, gated: false, request: PayloadSpec('ForgeProbeRequest', optional: false), response: PayloadSpec('ForgeProbeReply', optional: false)),
  MethodSpec(RpcMethod.healingApprove, gated: true, request: PayloadSpec('HealingEventRequest', optional: false)),
  MethodSpec(RpcMethod.healingDismiss, gated: true, request: PayloadSpec('HealingEventRequest', optional: false)),
  MethodSpec(RpcMethod.healingStatus, gated: false, response: PayloadSpec('HealingSnapshot', optional: false)),
  MethodSpec(RpcMethod.hostInfo, gated: false, response: PayloadSpec('HostInfoReply', optional: false)),
  MethodSpec(RpcMethod.isolationStatus, gated: false, response: PayloadSpec('IsolationStatusReply', optional: false)),
  MethodSpec(RpcMethod.jobCancel, gated: false, request: PayloadSpec('JobCancelRequest', optional: false)),
  MethodSpec(RpcMethod.jobStart, gated: false, request: PayloadSpec('JobStartRequest', optional: false), response: PayloadSpec('JobStartReply', optional: false)),
  MethodSpec(RpcMethod.jobStatus, gated: false, request: PayloadSpec('JobStatusRequest', optional: true), response: PayloadSpec('JobStatusReply', optional: true)),
  MethodSpec(RpcMethod.library, gated: false, request: PayloadSpec('LibraryRequest', optional: true), response: PayloadSpec('LibraryReply', optional: false)),
  MethodSpec(RpcMethod.libraryDelete, gated: false, request: PayloadSpec('LibraryDeleteRequest', optional: false)),
  MethodSpec(RpcMethod.libraryImage, gated: false, request: PayloadSpec('LibraryImageRequest', optional: false), response: PayloadSpec('LibraryImageReply', optional: false)),
  MethodSpec(RpcMethod.librarySavePlan, gated: false, request: PayloadSpec('LibrarySavePlanRequest', optional: false), response: PayloadSpec('LibrarySavePlanReply', optional: false)),
  MethodSpec(RpcMethod.librarySignIn, gated: false, response: PayloadSpec('LibrarySignInReply', optional: false)),
  MethodSpec(RpcMethod.librarySignInCancel, gated: false),
  MethodSpec(RpcMethod.librarySignInStatus, gated: false, response: PayloadSpec('LibrarySignInStatusReply', optional: false)),
  MethodSpec(RpcMethod.librarySignOut, gated: false, response: PayloadSpec('LibrarySignOutReply', optional: false)),
  MethodSpec(RpcMethod.libraryUsePlan, gated: false, request: PayloadSpec('LibraryUsePlanRequest', optional: false), response: PayloadSpec('LibraryUsePlanReply', optional: false)),
  MethodSpec(RpcMethod.logs, gated: false, response: PayloadSpec('LogEntries', optional: false)),
  MethodSpec(RpcMethod.pause, gated: true),
  MethodSpec(RpcMethod.pinImage, gated: false, request: PayloadSpec('PinImageRequest', optional: false), response: PayloadSpec('PinImageReply', optional: false)),
  MethodSpec(RpcMethod.pinQueuedJob, gated: true, request: PayloadSpec('QueuedJobRequest', optional: false)),
  MethodSpec(RpcMethod.ping, gated: false, response: PayloadSpec('PingReply', optional: false)),
  MethodSpec(RpcMethod.pipelineDetail, gated: false, request: PayloadSpec('VMDeleteRequest', optional: false), response: PayloadSpec('PipelineDetail', optional: true)),
  MethodSpec(RpcMethod.pipelineLog, gated: false, request: PayloadSpec('PipelineLogRequest', optional: false), response: PayloadSpec('PipelineLog', optional: true)),
  MethodSpec(RpcMethod.reloadConfig, gated: true),
  MethodSpec(RpcMethod.replaceAccountToken, gated: true, request: PayloadSpec('AccountTokenReplaceRequest', optional: false)),
  MethodSpec(RpcMethod.replaceForgejoToken, gated: true, request: PayloadSpec('ForgejoTokenReplaceRequest', optional: false)),
  MethodSpec(RpcMethod.replaceGiteaToken, gated: true, request: PayloadSpec('GiteaTokenReplaceRequest', optional: false)),
  MethodSpec(RpcMethod.replaceToken, gated: true, request: PayloadSpec('TokenReplaceRequest', optional: false)),
  MethodSpec(RpcMethod.requeueQueuedJobs, gated: true, request: PayloadSpec('ForgeJobsRequest', optional: false)),
  MethodSpec(RpcMethod.resume, gated: true),
  MethodSpec(RpcMethod.runtimesStatus, gated: false, response: PayloadSpec('RuntimesStatusReply', optional: false)),
  MethodSpec(RpcMethod.setupStatus, gated: false, response: PayloadSpec('SetupStatusReply', optional: false)),
  MethodSpec(RpcMethod.shutdown, gated: true),
  MethodSpec(RpcMethod.skipQueuedJobs, gated: true, request: PayloadSpec('ForgeJobsRequest', optional: false)),
  MethodSpec(RpcMethod.start, gated: true),
  MethodSpec(RpcMethod.status, gated: false, request: PayloadSpec('StatusRequest', optional: true), response: PayloadSpec('FleetStatus', optional: false)),
  MethodSpec(RpcMethod.stop, gated: true),
  MethodSpec(RpcMethod.taskAnalyze, gated: false, request: PayloadSpec('TaskAnalyzeRequest', optional: false), response: PayloadSpec('TaskAnalyzeReply', optional: false)),
  MethodSpec(RpcMethod.taskCancel, gated: false, request: PayloadSpec('TaskRunIDRequest', optional: false)),
  MethodSpec(RpcMethod.taskCheck, gated: false, request: PayloadSpec('TaskCheckRequest', optional: false), response: PayloadSpec('TaskCheckReply', optional: false)),
  MethodSpec(RpcMethod.taskCheckReport, gated: false, request: PayloadSpec('TaskRunIDRequest', optional: false), response: PayloadSpec('TaskCheckReportReply', optional: false)),
  MethodSpec(RpcMethod.taskDetail, gated: false, request: PayloadSpec('TaskNameRequest', optional: false), response: PayloadSpec('TaskDetailReply', optional: false)),
  MethodSpec(RpcMethod.taskList, gated: false, response: PayloadSpec('TaskListReply', optional: false)),
  MethodSpec(RpcMethod.taskLog, gated: false, request: PayloadSpec('TaskRunIDRequest', optional: false), response: PayloadSpec('TaskLogReply', optional: false)),
  MethodSpec(RpcMethod.taskPreview, gated: false, request: PayloadSpec('TaskPreviewRequest', optional: false), response: PayloadSpec('TaskPreviewReply', optional: false)),
  MethodSpec(RpcMethod.taskRun, gated: false, request: PayloadSpec('TaskNameRequest', optional: false)),
  MethodSpec(RpcMethod.taskSave, gated: true, request: PayloadSpec('TaskSaveRequest', optional: false), response: PayloadSpec('TaskSaveReply', optional: false)),
  MethodSpec(RpcMethod.taskSetEnabled, gated: true, request: PayloadSpec('TaskEnabledRequest', optional: false)),
  MethodSpec(RpcMethod.telemetryStatus, gated: false, response: PayloadSpec('TelemetryStatus', optional: false)),
  MethodSpec(RpcMethod.toolchainsInspect, gated: false, request: PayloadSpec('ToolchainsInspectRequest', optional: true), response: PayloadSpec('ToolchainsInspectReply', optional: false)),
  MethodSpec(RpcMethod.toolchainsOverview, gated: false, response: PayloadSpec('ToolchainsOverviewReply', optional: false)),
  MethodSpec(RpcMethod.undrain, gated: true),
  MethodSpec(RpcMethod.unpinQueuedJob, gated: true, request: PayloadSpec('QueuedJobRequest', optional: false)),
  MethodSpec(RpcMethod.videoCreate, gated: false, request: PayloadSpec('VideoCreateRequest', optional: false), response: PayloadSpec('VideoProjectsReply', optional: false)),
  MethodSpec(RpcMethod.videoMusicAdd, gated: false, request: PayloadSpec('VideoMusicAddRequest', optional: false), response: PayloadSpec('VideoMusicAddReply', optional: false)),
  MethodSpec(RpcMethod.videoMusicSearch, gated: false, request: PayloadSpec('VideoMusicSearchRequest', optional: false), response: PayloadSpec('VideoMusicSearchReply', optional: false)),
  MethodSpec(RpcMethod.videoProjects, gated: false, request: PayloadSpec('VideoProjectsRequest', optional: false), response: PayloadSpec('VideoProjectsReply', optional: false)),
  MethodSpec(RpcMethod.volumeDelete, gated: true, request: PayloadSpec('VolumeDeleteRequest', optional: false)),
  MethodSpec(RpcMethod.workflowRead, gated: false, request: PayloadSpec('WorkflowReadRequest', optional: false), response: PayloadSpec('WorkflowReadReply', optional: false)),
];

/// `AccountTokenReplaceRequest`.
final class AccountTokenReplaceRequest {
  /// Creates the value from its fields.
  const AccountTokenReplaceRequest({
    required this.account,
    required this.token,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory AccountTokenReplaceRequest.fromJson(Object? json) {
    final object = readObject(json);
    return AccountTokenReplaceRequest(
      account: readField(object, 'account', readString),
      token: readField(object, 'token', readString),
    );
  }

  /// `account`.
  final String account;

  /// `token`.
  final String token;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'account': account,
    'token': token,
  };
}

/// `AlertsTestRequest`.
final class AlertsTestRequest {
  /// Creates the value from its fields.
  const AlertsTestRequest({
    required this.name,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory AlertsTestRequest.fromJson(Object? json) {
    final object = readObject(json);
    return AlertsTestRequest(
      name: readField(object, 'name', readString),
    );
  }

  /// `name`.
  final String name;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'name': name,
  };
}

/// `AllowOwnUserSandboxRequest`.
final class AllowOwnUserSandboxRequest {
  /// Creates the value from its fields.
  const AllowOwnUserSandboxRequest({
    required this.allowed,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory AllowOwnUserSandboxRequest.fromJson(Object? json) {
    final object = readObject(json);
    return AllowOwnUserSandboxRequest(
      allowed: readField(object, 'allowed', readBool),
    );
  }

  /// `allowed`.
  final bool allowed;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'allowed': allowed,
  };
}

/// `AttachedForge`.
final class AttachedForge {
  /// Creates the value from its fields.
  const AttachedForge({
    required this.account,
    required this.attributesByRepo,
    required this.forge,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory AttachedForge.fromJson(Object? json) {
    final object = readObject(json);
    return AttachedForge(
      account: readField(object, 'account', readString),
      attributesByRepo: readField(object, 'attributesByRepo', readBool),
      forge: readField(object, 'forge', ForgeId.fromJson),
    );
  }

  /// `account`.
  final String account;

  /// `attributesByRepo`.
  final bool attributesByRepo;

  /// `forge`.
  final ForgeId forge;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'account': account,
    'attributesByRepo': attributesByRepo,
    'forge': forge,
  };
}

/// `BenchReportEntry`.
final class BenchReportEntry {
  /// Creates the value from its fields.
  const BenchReportEntry({
    required this.runId,
    required this.startedAt,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory BenchReportEntry.fromJson(Object? json) {
    final object = readObject(json);
    return BenchReportEntry(
      runId: readField(object, 'runID', readString),
      startedAt: readField(object, 'startedAt', Iso8601Date.fromJson),
    );
  }

  /// `runID`.
  final String runId;

  /// `startedAt`.
  final Iso8601Date startedAt;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'runID': runId,
    'startedAt': startedAt,
  };
}

/// `BenchReportRequest`.
final class BenchReportRequest {
  /// Creates the value from its fields.
  const BenchReportRequest({
    required this.runId,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory BenchReportRequest.fromJson(Object? json) {
    final object = readObject(json);
    return BenchReportRequest(
      runId: readField(object, 'runID', readString),
    );
  }

  /// `runID`.
  final String runId;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'runID': runId,
  };
}

/// `BenchReportsReply`.
final class BenchReportsReply {
  /// Creates the value from its fields.
  const BenchReportsReply({
    required this.reports,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory BenchReportsReply.fromJson(Object? json) {
    final object = readObject(json);
    return BenchReportsReply(
      reports: readField(object, 'reports', listOf(BenchReportEntry.fromJson)),
    );
  }

  /// `reports`.
  final List<BenchReportEntry> reports;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'reports': reports,
  };
}

/// `BenchStartReply`.
final class BenchStartReply {
  /// Creates the value from its fields.
  const BenchStartReply({
    required this.runId,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory BenchStartReply.fromJson(Object? json) {
    final object = readObject(json);
    return BenchStartReply(
      runId: readField(object, 'runID', readString),
    );
  }

  /// `runID`.
  final String runId;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'runID': runId,
  };
}

/// `BenchStatusRequest`.
final class BenchStatusRequest {
  /// Creates the value from its fields.
  const BenchStatusRequest({
    this.runId,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory BenchStatusRequest.fromJson(Object? json) {
    final object = readObject(json);
    return BenchStatusRequest(
      runId: readOptional(object, 'runID', readString),
    );
  }

  /// `runID`.
  final String? runId;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'runID': ?runId,
  };
}

/// `BenchmarkOptions`.
final class BenchmarkOptions {
  /// Creates the value from its fields.
  const BenchmarkOptions({
    required this.allToolchains,
    required this.confirmed,
    required this.force,
    required this.includeHost,
    required this.intensity,
    this.iterations,
    required this.keep,
    this.networkUrl,
    this.projectPath,
    this.runtimes,
    required this.suites,
    required this.toolchains,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory BenchmarkOptions.fromJson(Object? json) {
    final object = readObject(json);
    return BenchmarkOptions(
      allToolchains: readField(object, 'allToolchains', readBool),
      confirmed: readField(object, 'confirmed', readBool),
      force: readField(object, 'force', readBool),
      includeHost: readField(object, 'includeHost', readBool),
      intensity: readField(object, 'intensity', BenchmarkOptionsIntensity.fromJson),
      iterations: readOptional(object, 'iterations', readInt),
      keep: readField(object, 'keep', readBool),
      networkUrl: readOptional(object, 'networkURL', readString),
      projectPath: readOptional(object, 'projectPath', readString),
      runtimes: readOptional(object, 'runtimes', listOf(RuntimeId.fromJson)),
      suites: readField(object, 'suites', listOf(BenchmarkOptionsSuite.fromJson)),
      toolchains: readField(object, 'toolchains', listOf(readString)),
    );
  }

  /// `allToolchains`.
  final bool allToolchains;

  /// `confirmed`.
  final bool confirmed;

  /// `force`.
  final bool force;

  /// `includeHost`.
  final bool includeHost;

  /// `intensity`.
  final BenchmarkOptionsIntensity intensity;

  /// `iterations`.
  final int? iterations;

  /// `keep`.
  final bool keep;

  /// `networkURL`.
  final String? networkUrl;

  /// `projectPath`.
  final String? projectPath;

  /// `runtimes`.
  final List<RuntimeId>? runtimes;

  /// `suites`.
  final List<BenchmarkOptionsSuite> suites;

  /// `toolchains`.
  final List<String> toolchains;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'allToolchains': allToolchains,
    'confirmed': confirmed,
    'force': force,
    'includeHost': includeHost,
    'intensity': intensity,
    'iterations': ?iterations,
    'keep': keep,
    'networkURL': ?networkUrl,
    'projectPath': ?projectPath,
    'runtimes': ?runtimes,
    'suites': suites,
    'toolchains': toolchains,
  };
}

/// `BenchmarkOptionsIntensity`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const BenchmarkOptionsIntensity(String raw) {
  /// Reads the JSON form.
  factory BenchmarkOptionsIntensity.fromJson(Object? json) => BenchmarkOptionsIntensity(readString(json));

  /// `quick`.
  static const quick = BenchmarkOptionsIntensity('quick');
  /// `thorough`.
  static const thorough = BenchmarkOptionsIntensity('thorough');

  /// Every value this version knows.
  static const List<BenchmarkOptionsIntensity> known = [quick, thorough];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `BenchmarkOptionsSuite`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const BenchmarkOptionsSuite(String raw) {
  /// Reads the JSON form.
  factory BenchmarkOptionsSuite.fromJson(Object? json) => BenchmarkOptionsSuite(readString(json));

  /// `boot`.
  static const boot = BenchmarkOptionsSuite('boot');
  /// `casual`.
  static const casual = BenchmarkOptionsSuite('casual');
  /// `xcode`.
  static const xcode = BenchmarkOptionsSuite('xcode');
  /// `large`.
  static const large = BenchmarkOptionsSuite('large');
  /// `toolchains`.
  static const toolchains = BenchmarkOptionsSuite('toolchains');
  /// `video`.
  static const video = BenchmarkOptionsSuite('video');

  /// Every value this version knows.
  static const List<BenchmarkOptionsSuite> known = [boot, casual, xcode, large, toolchains, video];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `BenchmarkOutcome`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const BenchmarkOutcome(String raw) {
  /// Reads the JSON form.
  factory BenchmarkOutcome.fromJson(Object? json) => BenchmarkOutcome(readString(json));

  /// `ran`.
  static const ran = BenchmarkOutcome('ran');
  /// `skipped`.
  static const skipped = BenchmarkOutcome('skipped');
  /// `failed`.
  static const failed = BenchmarkOutcome('failed');

  /// Every value this version knows.
  static const List<BenchmarkOutcome> known = [ran, skipped, failed];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `BenchmarkProgress`.
final class BenchmarkProgress {
  /// Creates the value from its fields.
  const BenchmarkProgress({
    required this.completed,
    required this.phase,
    this.runtime,
    this.step,
    this.suite,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory BenchmarkProgress.fromJson(Object? json) {
    final object = readObject(json);
    return BenchmarkProgress(
      completed: readField(object, 'completed', listOf(BenchmarkSuiteResult.fromJson)),
      phase: readField(object, 'phase', readString),
      runtime: readOptional(object, 'runtime', readString),
      step: readOptional(object, 'step', readString),
      suite: readOptional(object, 'suite', readString),
    );
  }

  /// `completed`.
  final List<BenchmarkSuiteResult> completed;

  /// `phase`.
  final String phase;

  /// `runtime`.
  final String? runtime;

  /// `step`.
  final String? step;

  /// `suite`.
  final String? suite;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'completed': completed,
    'phase': phase,
    'runtime': ?runtime,
    'step': ?step,
    'suite': ?suite,
  };
}

/// `BenchmarkReport`.
final class BenchmarkReport {
  /// Creates the value from its fields.
  const BenchmarkReport({
    required this.finishedAt,
    required this.host,
    required this.intensity,
    required this.kinhinVersion,
    required this.runId,
    required this.setup,
    required this.startedAt,
    required this.suites,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory BenchmarkReport.fromJson(Object? json) {
    final object = readObject(json);
    return BenchmarkReport(
      finishedAt: readField(object, 'finishedAt', Iso8601Date.fromJson),
      host: readField(object, 'host', BenchmarkReportHost.fromJson),
      intensity: readField(object, 'intensity', readString),
      kinhinVersion: readField(object, 'kinhinVersion', readString),
      runId: readField(object, 'runID', readString),
      setup: readField(object, 'setup', BenchmarkReportSetup.fromJson),
      startedAt: readField(object, 'startedAt', Iso8601Date.fromJson),
      suites: readField(object, 'suites', listOf(BenchmarkSuiteResult.fromJson)),
    );
  }

  /// `finishedAt`.
  final Iso8601Date finishedAt;

  /// `host`.
  final BenchmarkReportHost host;

  /// `intensity`.
  final String intensity;

  /// `kinhinVersion`.
  final String kinhinVersion;

  /// `runID`.
  final String runId;

  /// `setup`.
  final BenchmarkReportSetup setup;

  /// `startedAt`.
  final Iso8601Date startedAt;

  /// `suites`.
  final List<BenchmarkSuiteResult> suites;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'finishedAt': finishedAt,
    'host': host,
    'intensity': intensity,
    'kinhinVersion': kinhinVersion,
    'runID': runId,
    'setup': setup,
    'startedAt': startedAt,
    'suites': suites,
  };
}

/// `BenchmarkReportHost`.
final class BenchmarkReportHost {
  /// Creates the value from its fields.
  const BenchmarkReportHost({
    required this.arm64,
    required this.chip,
    required this.cores,
    required this.freeDiskGb,
    required this.memoryGb,
    required this.os,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory BenchmarkReportHost.fromJson(Object? json) {
    final object = readObject(json);
    return BenchmarkReportHost(
      arm64: readField(object, 'arm64', readBool),
      chip: readField(object, 'chip', readString),
      cores: readField(object, 'cores', readInt),
      freeDiskGb: readField(object, 'freeDiskGB', readInt),
      memoryGb: readField(object, 'memoryGB', readInt),
      os: readField(object, 'os', readString),
    );
  }

  /// `arm64`.
  final bool arm64;

  /// `chip`.
  final String chip;

  /// `cores`.
  final int cores;

  /// `freeDiskGB`.
  final int freeDiskGb;

  /// `memoryGB`.
  final int memoryGb;

  /// `os`.
  final String os;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'arm64': arm64,
    'chip': chip,
    'cores': cores,
    'freeDiskGB': freeDiskGb,
    'memoryGB': memoryGb,
    'os': os,
  };
}

/// `BenchmarkReportSetup`.
final class BenchmarkReportSetup {
  /// Creates the value from its fields.
  const BenchmarkReportSetup({
    this.containerImage,
    this.dockerImage,
    required this.image,
    required this.runtimes,
    required this.softnet,
    required this.vmCpu,
    required this.vmMemoryGb,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory BenchmarkReportSetup.fromJson(Object? json) {
    final object = readObject(json);
    return BenchmarkReportSetup(
      containerImage: readOptional(object, 'containerImage', readString),
      dockerImage: readOptional(object, 'dockerImage', readString),
      image: readField(object, 'image', readString),
      runtimes: readField(object, 'runtimes', listOf(readString)),
      softnet: readField(object, 'softnet', readBool),
      vmCpu: readField(object, 'vmCPU', readInt),
      vmMemoryGb: readField(object, 'vmMemoryGB', readInt),
    );
  }

  /// `containerImage`.
  final String? containerImage;

  /// `dockerImage`.
  final String? dockerImage;

  /// `image`.
  final String image;

  /// `runtimes`.
  final List<String> runtimes;

  /// `softnet`.
  final bool softnet;

  /// `vmCPU`.
  final int vmCpu;

  /// `vmMemoryGB`.
  final int vmMemoryGb;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'containerImage': ?containerImage,
    'dockerImage': ?dockerImage,
    'image': image,
    'runtimes': runtimes,
    'softnet': softnet,
    'vmCPU': vmCpu,
    'vmMemoryGB': vmMemoryGb,
  };
}

/// `BenchmarkRunStatus`.
final class BenchmarkRunStatus {
  /// Creates the value from its fields.
  const BenchmarkRunStatus({
    required this.elapsedSeconds,
    this.error,
    required this.progress,
    this.report,
    required this.runId,
    required this.startedAt,
    required this.state,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory BenchmarkRunStatus.fromJson(Object? json) {
    final object = readObject(json);
    return BenchmarkRunStatus(
      elapsedSeconds: readField(object, 'elapsedSeconds', readDouble),
      error: readOptional(object, 'error', readString),
      progress: readField(object, 'progress', BenchmarkProgress.fromJson),
      report: readOptional(object, 'report', BenchmarkReport.fromJson),
      runId: readField(object, 'runID', readString),
      startedAt: readField(object, 'startedAt', Iso8601Date.fromJson),
      state: readField(object, 'state', BenchmarkRunStatusState.fromJson),
    );
  }

  /// `elapsedSeconds`.
  final double elapsedSeconds;

  /// `error`.
  final String? error;

  /// `progress`.
  final BenchmarkProgress progress;

  /// `report`.
  final BenchmarkReport? report;

  /// `runID`.
  final String runId;

  /// `startedAt`.
  final Iso8601Date startedAt;

  /// `state`.
  final BenchmarkRunStatusState state;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'elapsedSeconds': elapsedSeconds,
    'error': ?error,
    'progress': progress,
    'report': ?report,
    'runID': runId,
    'startedAt': startedAt,
    'state': state,
  };
}

/// `BenchmarkRunStatusState`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const BenchmarkRunStatusState(String raw) {
  /// Reads the JSON form.
  factory BenchmarkRunStatusState.fromJson(Object? json) => BenchmarkRunStatusState(readString(json));

  /// `running`.
  static const running = BenchmarkRunStatusState('running');
  /// `finished`.
  static const finished = BenchmarkRunStatusState('finished');
  /// `failed`.
  static const failed = BenchmarkRunStatusState('failed');
  /// `cancelled`.
  static const cancelled = BenchmarkRunStatusState('cancelled');

  /// Every value this version knows.
  static const List<BenchmarkRunStatusState> known = [running, finished, failed, cancelled];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `BenchmarkStep`.
final class BenchmarkStep {
  /// Creates the value from its fields.
  const BenchmarkStep({
    required this.durationMs,
    this.maxMs,
    this.minMs,
    required this.name,
    this.note,
    this.samples,
    this.skipped,
    this.throughput,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory BenchmarkStep.fromJson(Object? json) {
    final object = readObject(json);
    return BenchmarkStep(
      durationMs: readField(object, 'durationMs', readDouble),
      maxMs: readOptional(object, 'maxMs', readDouble),
      minMs: readOptional(object, 'minMs', readDouble),
      name: readField(object, 'name', readString),
      note: readOptional(object, 'note', readString),
      samples: readOptional(object, 'samples', readInt),
      skipped: readOptional(object, 'skipped', readBool),
      throughput: readOptional(object, 'throughput', readDouble),
    );
  }

  /// `durationMs`.
  final double durationMs;

  /// `maxMs`.
  final double? maxMs;

  /// `minMs`.
  final double? minMs;

  /// `name`.
  final String name;

  /// `note`.
  final String? note;

  /// `samples`.
  final int? samples;

  /// `skipped`.
  final bool? skipped;

  /// `throughput`.
  final double? throughput;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'durationMs': durationMs,
    'maxMs': ?maxMs,
    'minMs': ?minMs,
    'name': name,
    'note': ?note,
    'samples': ?samples,
    'skipped': ?skipped,
    'throughput': ?throughput,
  };
}

/// `BenchmarkSuiteResult`.
final class BenchmarkSuiteResult {
  /// Creates the value from its fields.
  const BenchmarkSuiteResult({
    this.error,
    required this.name,
    required this.notes,
    this.platform,
    required this.runtime,
    this.skipReason,
    required this.status,
    required this.steps,
    this.toolchains,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory BenchmarkSuiteResult.fromJson(Object? json) {
    final object = readObject(json);
    return BenchmarkSuiteResult(
      error: readOptional(object, 'error', readString),
      name: readField(object, 'name', readString),
      notes: readField(object, 'notes', listOf(readString)),
      platform: readOptional(object, 'platform', readString),
      runtime: readField(object, 'runtime', readString),
      skipReason: readOptional(object, 'skipReason', readString),
      status: readField(object, 'status', BenchmarkOutcome.fromJson),
      steps: readField(object, 'steps', listOf(BenchmarkStep.fromJson)),
      toolchains: readOptional(object, 'toolchains', listOf(ToolchainBenchRow.fromJson)),
    );
  }

  /// `error`.
  final String? error;

  /// `name`.
  final String name;

  /// `notes`.
  final List<String> notes;

  /// `platform`.
  final String? platform;

  /// `runtime`.
  final String runtime;

  /// `skipReason`.
  final String? skipReason;

  /// `status`.
  final BenchmarkOutcome status;

  /// `steps`.
  final List<BenchmarkStep> steps;

  /// `toolchains`.
  final List<ToolchainBenchRow>? toolchains;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'error': ?error,
    'name': name,
    'notes': notes,
    'platform': ?platform,
    'runtime': runtime,
    'skipReason': ?skipReason,
    'status': status,
    'steps': steps,
    'toolchains': ?toolchains,
  };
}

/// `ConfigEditReply`.
final class ConfigEditReply {
  /// Creates the value from its fields.
  const ConfigEditReply({
    required this.config,
    required this.outcome,
    this.reloadProblem,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigEditReply.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigEditReply(
      config: readField(object, 'config', ConfigReply.fromJson),
      outcome: readField(object, 'outcome', ConfigEditReplyOutcome.fromJson),
      reloadProblem: readOptional(object, 'reloadProblem', readString),
    );
  }

  /// `config`.
  final ConfigReply config;

  /// `outcome`.
  final ConfigEditReplyOutcome outcome;

  /// `reloadProblem`.
  final String? reloadProblem;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'config': config,
    'outcome': outcome,
    'reloadProblem': ?reloadProblem,
  };
}

/// `ConfigEditReplyOutcome`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ConfigEditReplyOutcome(String raw) {
  /// Reads the JSON form.
  factory ConfigEditReplyOutcome.fromJson(Object? json) => ConfigEditReplyOutcome(readString(json));

  /// `saved`.
  static const saved = ConfigEditReplyOutcome('saved');
  /// `unchanged`.
  static const unchanged = ConfigEditReplyOutcome('unchanged');
  /// `conflict`.
  static const conflict = ConfigEditReplyOutcome('conflict');

  /// Every value this version knows.
  static const List<ConfigEditReplyOutcome> known = [saved, unchanged, conflict];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `ConfigEditRequest`.
final class ConfigEditRequest {
  /// Creates the value from its fields.
  const ConfigEditRequest({
    this.edits,
    required this.revision,
    this.text,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigEditRequest.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigEditRequest(
      edits: readOptional(object, 'edits', listOf(ConfigEditRequestEdit.fromJson)),
      revision: readField(object, 'revision', readString),
      text: readOptional(object, 'text', readString),
    );
  }

  /// `edits`.
  final List<ConfigEditRequestEdit>? edits;

  /// `revision`.
  final String revision;

  /// `text`.
  final String? text;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'edits': ?edits,
    'revision': revision,
    'text': ?text,
  };
}

/// `ConfigEditRequestEdit`.
final class ConfigEditRequestEdit {
  /// Creates the value from its fields.
  const ConfigEditRequestEdit({
    required this.action,
    this.list,
    this.name,
    this.newName,
    this.values,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigEditRequestEdit.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigEditRequestEdit(
      action: readField(object, 'action', ConfigEditRequestEditAction.fromJson),
      list: readOptional(object, 'list', ConfigEditRequestEditList.fromJson),
      name: readOptional(object, 'name', readString),
      newName: readOptional(object, 'newName', readString),
      values: readOptional(object, 'values', listOf(ConfigEditRequestEditValue.fromJson)),
    );
  }

  /// `action`.
  final ConfigEditRequestEditAction action;

  /// `list`.
  final ConfigEditRequestEditList? list;

  /// `name`.
  final String? name;

  /// `newName`.
  final String? newName;

  /// `values`.
  final List<ConfigEditRequestEditValue>? values;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'action': action,
    'list': ?list,
    'name': ?name,
    'newName': ?newName,
    'values': ?values,
  };
}

/// `ConfigEditRequestEditAction`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ConfigEditRequestEditAction(String raw) {
  /// Reads the JSON form.
  factory ConfigEditRequestEditAction.fromJson(Object? json) => ConfigEditRequestEditAction(readString(json));

  /// `set`.
  static const set = ConfigEditRequestEditAction('set');
  /// `add`.
  static const add = ConfigEditRequestEditAction('add');
  /// `update`.
  static const update = ConfigEditRequestEditAction('update');
  /// `remove`.
  static const remove = ConfigEditRequestEditAction('remove');

  /// Every value this version knows.
  static const List<ConfigEditRequestEditAction> known = [set, add, update, remove];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `ConfigEditRequestEditList`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ConfigEditRequestEditList(String raw) {
  /// Reads the JSON form.
  factory ConfigEditRequestEditList.fromJson(Object? json) => ConfigEditRequestEditList(readString(json));

  /// `accounts`.
  static const accounts = ConfigEditRequestEditList('accounts');
  /// `images`.
  static const images = ConfigEditRequestEditList('images');
  /// `containerPools`.
  static const containerPools = ConfigEditRequestEditList('containerPools');
  /// `routes`.
  static const routes = ConfigEditRequestEditList('routes');
  /// `webhooks`.
  static const webhooks = ConfigEditRequestEditList('webhooks');

  /// Every value this version knows.
  static const List<ConfigEditRequestEditList> known = [accounts, images, containerPools, routes, webhooks];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `ConfigEditRequestEditValue`.
final class ConfigEditRequestEditValue {
  /// Creates the value from its fields.
  const ConfigEditRequestEditValue({
    this.flag,
    required this.key,
    this.list,
    this.number,
    this.shares,
    this.text,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigEditRequestEditValue.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigEditRequestEditValue(
      flag: readOptional(object, 'flag', readBool),
      key: readField(object, 'key', readString),
      list: readOptional(object, 'list', listOf(readString)),
      number: readOptional(object, 'number', readInt),
      shares: readOptional(object, 'shares', mapOf(readDouble)),
      text: readOptional(object, 'text', readString),
    );
  }

  /// `flag`.
  final bool? flag;

  /// `key`.
  final String key;

  /// `list`.
  final List<String>? list;

  /// `number`.
  final int? number;

  /// `shares`.
  final Map<String, double>? shares;

  /// `text`.
  final String? text;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'flag': ?flag,
    'key': key,
    'list': ?list,
    'number': ?number,
    'shares': ?shares,
    'text': ?text,
  };
}

/// `ConfigReply`.
final class ConfigReply {
  /// Creates the value from its fields.
  const ConfigReply({
    this.config,
    required this.masked,
    required this.path,
    this.problem,
    required this.revision,
    required this.text,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigReply.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigReply(
      config: readOptional(object, 'config', Config.fromJson),
      masked: readField(object, 'masked', readBool),
      path: readField(object, 'path', readString),
      problem: readOptional(object, 'problem', readString),
      revision: readField(object, 'revision', readString),
      text: readField(object, 'text', readString),
    );
  }

  /// `config`.
  final Config? config;

  /// `masked`.
  final bool masked;

  /// `path`.
  final String path;

  /// `problem`.
  final String? problem;

  /// `revision`.
  final String revision;

  /// `text`.
  final String text;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'config': ?config,
    'masked': masked,
    'path': path,
    'problem': ?problem,
    'revision': revision,
    'text': text,
  };
}

/// `ConfigValidateRequest`.
final class ConfigValidateRequest {
  /// Creates the value from its fields.
  const ConfigValidateRequest({
    this.text,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigValidateRequest.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigValidateRequest(
      text: readOptional(object, 'text', readString),
    );
  }

  /// `text`.
  final String? text;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'text': ?text,
  };
}

/// `ConfigValidation`.
final class ConfigValidation {
  /// Creates the value from its fields.
  const ConfigValidation({
    required this.accounts,
    this.error,
    required this.labels,
    this.notes,
    required this.path,
    required this.runtimeRoutes,
    this.unsupported,
    required this.valid,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigValidation.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigValidation(
      accounts: readField(object, 'accounts', listOf(ConfigValidationAccount.fromJson)),
      error: readOptional(object, 'error', readString),
      labels: readField(object, 'labels', listOf(readString)),
      notes: readOptional(object, 'notes', listOf(readString)),
      path: readField(object, 'path', readString),
      runtimeRoutes: readField(object, 'runtimeRoutes', readInt),
      unsupported: readOptional(object, 'unsupported', listOf(readString)),
      valid: readField(object, 'valid', readBool),
    );
  }

  /// `accounts`.
  final List<ConfigValidationAccount> accounts;

  /// `error`.
  final String? error;

  /// `labels`.
  final List<String> labels;

  /// `notes`.
  final List<String>? notes;

  /// `path`.
  final String path;

  /// `runtimeRoutes`.
  final int runtimeRoutes;

  /// `unsupported`.
  final List<String>? unsupported;

  /// `valid`.
  final bool valid;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'accounts': accounts,
    'error': ?error,
    'labels': labels,
    'notes': ?notes,
    'path': path,
    'runtimeRoutes': runtimeRoutes,
    'unsupported': ?unsupported,
    'valid': valid,
  };
}

/// `ConfigValidationAccount`.
final class ConfigValidationAccount {
  /// Creates the value from its fields.
  const ConfigValidationAccount({
    required this.forge,
    required this.name,
    required this.scope,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigValidationAccount.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigValidationAccount(
      forge: readField(object, 'forge', readString),
      name: readField(object, 'name', readString),
      scope: readField(object, 'scope', readString),
    );
  }

  /// `forge`.
  final String forge;

  /// `name`.
  final String name;

  /// `scope`.
  final String scope;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'forge': forge,
    'name': name,
    'scope': scope,
  };
}

/// `ConfiguredTask`.
final class ConfiguredTask {
  /// Creates the value from its fields.
  const ConfiguredTask({
    required this.allowRead,
    required this.artifacts,
    required this.concurrency,
    required this.env,
    this.image,
    required this.inspectTls,
    required this.isolation,
    required this.masked,
    required this.missed,
    required this.name,
    required this.network,
    required this.notify,
    required this.profile,
    required this.retries,
    required this.run,
    this.runtime,
    this.schedule,
    required this.secrets,
    required this.timeoutSeconds,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfiguredTask.fromJson(Object? json) {
    final object = readObject(json);
    return ConfiguredTask(
      allowRead: readField(object, 'allowRead', listOf(readString)),
      artifacts: readField(object, 'artifacts', listOf(readString)),
      concurrency: readField(object, 'concurrency', readString),
      env: readField(object, 'env', mapOf(readString)),
      image: readOptional(object, 'image', readString),
      inspectTls: readField(object, 'inspectTLS', readBool),
      isolation: readField(object, 'isolation', readString),
      masked: readField(object, 'masked', readBool),
      missed: readField(object, 'missed', readString),
      name: readField(object, 'name', readString),
      network: readField(object, 'network', listOf(readString)),
      notify: readField(object, 'notify', readBool),
      profile: readField(object, 'profile', readString),
      retries: readField(object, 'retries', readInt),
      run: readField(object, 'run', readString),
      runtime: readOptional(object, 'runtime', readString),
      schedule: readOptional(object, 'schedule', ConfiguredTaskSchedule.fromJson),
      secrets: readField(object, 'secrets', mapOf(ConfiguredTaskSecret.fromJson)),
      timeoutSeconds: readField(object, 'timeoutSeconds', readInt),
    );
  }

  /// `allowRead`.
  final List<String> allowRead;

  /// `artifacts`.
  final List<String> artifacts;

  /// `concurrency`.
  final String concurrency;

  /// `env`.
  final Map<String, String> env;

  /// `image`.
  final String? image;

  /// `inspectTLS`.
  final bool inspectTls;

  /// `isolation`.
  final String isolation;

  /// `masked`.
  final bool masked;

  /// `missed`.
  final String missed;

  /// `name`.
  final String name;

  /// `network`.
  final List<String> network;

  /// `notify`.
  final bool notify;

  /// `profile`.
  final String profile;

  /// `retries`.
  final int retries;

  /// `run`.
  final String run;

  /// `runtime`.
  final String? runtime;

  /// `schedule`.
  final ConfiguredTaskSchedule? schedule;

  /// `secrets`.
  final Map<String, ConfiguredTaskSecret> secrets;

  /// `timeoutSeconds`.
  final int timeoutSeconds;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'allowRead': allowRead,
    'artifacts': artifacts,
    'concurrency': concurrency,
    'env': env,
    'image': ?image,
    'inspectTLS': inspectTls,
    'isolation': isolation,
    'masked': masked,
    'missed': missed,
    'name': name,
    'network': network,
    'notify': notify,
    'profile': profile,
    'retries': retries,
    'run': run,
    'runtime': ?runtime,
    'schedule': ?schedule,
    'secrets': secrets,
    'timeoutSeconds': timeoutSeconds,
  };
}

/// `ConfiguredTaskSchedule`.
final class ConfiguredTaskSchedule {
  /// Creates the value from its fields.
  const ConfiguredTaskSchedule({
    this.cron,
    this.everySeconds,
    this.timeZone,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfiguredTaskSchedule.fromJson(Object? json) {
    final object = readObject(json);
    return ConfiguredTaskSchedule(
      cron: readOptional(object, 'cron', readString),
      everySeconds: readOptional(object, 'everySeconds', readInt),
      timeZone: readOptional(object, 'timeZone', readString),
    );
  }

  /// `cron`.
  final String? cron;

  /// `everySeconds`.
  final int? everySeconds;

  /// `timeZone`.
  final String? timeZone;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'cron': ?cron,
    'everySeconds': ?everySeconds,
    'timeZone': ?timeZone,
  };
}

/// `ConfiguredTaskSecret`.
final class ConfiguredTaskSecret {
  /// Creates the value from its fields.
  const ConfiguredTaskSecret({
    required this.env,
    required this.item,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfiguredTaskSecret.fromJson(Object? json) {
    final object = readObject(json);
    return ConfiguredTaskSecret(
      env: readField(object, 'env', readBool),
      item: readField(object, 'item', readString),
    );
  }

  /// `env`.
  final bool env;

  /// `item`.
  final String item;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'env': env,
    'item': item,
  };
}

/// `ContainerRequest`.
final class ContainerRequest {
  /// Creates the value from its fields.
  const ContainerRequest({
    required this.id,
    required this.runtime,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ContainerRequest.fromJson(Object? json) {
    final object = readObject(json);
    return ContainerRequest(
      id: readField(object, 'id', readString),
      runtime: readField(object, 'runtime', RuntimeId.fromJson),
    );
  }

  /// `id`.
  final String id;

  /// `runtime`.
  final RuntimeId runtime;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'id': id,
    'runtime': runtime,
  };
}

/// `ContainersListReply`.
final class ContainersListReply {
  /// Creates the value from its fields.
  const ContainersListReply({
    required this.containers,
    required this.installed,
    required this.runtime,
    required this.volumes,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ContainersListReply.fromJson(Object? json) {
    final object = readObject(json);
    return ContainersListReply(
      containers: readField(object, 'containers', listOf(ContainersListReplyContainer.fromJson)),
      installed: readField(object, 'installed', listOf(RuntimeId.fromJson)),
      runtime: readField(object, 'runtime', RuntimeId.fromJson),
      volumes: readField(object, 'volumes', listOf(readString)),
    );
  }

  /// `containers`.
  final List<ContainersListReplyContainer> containers;

  /// `installed`.
  final List<RuntimeId> installed;

  /// `runtime`.
  final RuntimeId runtime;

  /// `volumes`.
  final List<String> volumes;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'containers': containers,
    'installed': installed,
    'runtime': runtime,
    'volumes': volumes,
  };
}

/// `ContainersListReplyContainer`.
final class ContainersListReplyContainer {
  /// Creates the value from its fields.
  const ContainersListReplyContainer({
    required this.id,
    required this.image,
    required this.managed,
    required this.name,
    this.pool,
    required this.state,
    this.status,
    this.usage,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ContainersListReplyContainer.fromJson(Object? json) {
    final object = readObject(json);
    return ContainersListReplyContainer(
      id: readField(object, 'id', readString),
      image: readField(object, 'image', readString),
      managed: readField(object, 'managed', readBool),
      name: readField(object, 'name', readString),
      pool: readOptional(object, 'pool', readString),
      state: readField(object, 'state', readString),
      status: readOptional(object, 'status', readString),
      usage: readOptional(object, 'usage', ResourceUsage.fromJson),
    );
  }

  /// `id`.
  final String id;

  /// `image`.
  final String image;

  /// `managed`.
  final bool managed;

  /// `name`.
  final String name;

  /// `pool`.
  final String? pool;

  /// `state`.
  final String state;

  /// `status`.
  final String? status;

  /// `usage`.
  final ResourceUsage? usage;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'id': id,
    'image': image,
    'managed': managed,
    'name': name,
    'pool': ?pool,
    'state': state,
    'status': ?status,
    'usage': ?usage,
  };
}

/// `ContainersListRequest`.
final class ContainersListRequest {
  /// Creates the value from its fields.
  const ContainersListRequest({
    this.runtime,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ContainersListRequest.fromJson(Object? json) {
    final object = readObject(json);
    return ContainersListRequest(
      runtime: readOptional(object, 'runtime', RuntimeId.fromJson),
    );
  }

  /// `runtime`.
  final RuntimeId? runtime;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'runtime': ?runtime,
  };
}

/// `CredentialDeleteRequest`.
final class CredentialDeleteRequest {
  /// Creates the value from its fields.
  const CredentialDeleteRequest({
    this.forge,
    this.name,
    this.webhook,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory CredentialDeleteRequest.fromJson(Object? json) {
    final object = readObject(json);
    return CredentialDeleteRequest(
      forge: readOptional(object, 'forge', ForgeId.fromJson),
      name: readOptional(object, 'name', readString),
      webhook: readOptional(object, 'webhook', readString),
    );
  }

  /// `forge`.
  final ForgeId? forge;

  /// `name`.
  final String? name;

  /// `webhook`.
  final String? webhook;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'forge': ?forge,
    'name': ?name,
    'webhook': ?webhook,
  };
}

/// `CredentialRepairReply`.
final class CredentialRepairReply {
  /// Creates the value from its fields.
  const CredentialRepairReply({
    required this.blocked,
    required this.environmentMode,
    required this.gone,
    required this.restored,
    required this.total,
    required this.verified,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory CredentialRepairReply.fromJson(Object? json) {
    final object = readObject(json);
    return CredentialRepairReply(
      blocked: readField(object, 'blocked', listOf(readString)),
      environmentMode: readField(object, 'environmentMode', readBool),
      gone: readField(object, 'gone', listOf(readString)),
      restored: readField(object, 'restored', readInt),
      total: readField(object, 'total', readInt),
      verified: readField(object, 'verified', readBool),
    );
  }

  /// `blocked`.
  final List<String> blocked;

  /// `environmentMode`.
  final bool environmentMode;

  /// `gone`.
  final List<String> gone;

  /// `restored`.
  final int restored;

  /// `total`.
  final int total;

  /// `verified`.
  final bool verified;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'blocked': blocked,
    'environmentMode': environmentMode,
    'gone': gone,
    'restored': restored,
    'total': total,
    'verified': verified,
  };
}

/// `CredentialSetReply`.
final class CredentialSetReply {
  /// Creates the value from its fields.
  const CredentialSetReply({
    this.problem,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory CredentialSetReply.fromJson(Object? json) {
    final object = readObject(json);
    return CredentialSetReply(
      problem: readOptional(object, 'problem', readString),
    );
  }

  /// `problem`.
  final String? problem;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'problem': ?problem,
  };
}

/// `CredentialSetRequest`.
final class CredentialSetRequest {
  /// Creates the value from its fields.
  const CredentialSetRequest({
    this.forge,
    this.name,
    required this.token,
    this.webhook,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory CredentialSetRequest.fromJson(Object? json) {
    final object = readObject(json);
    return CredentialSetRequest(
      forge: readOptional(object, 'forge', ForgeId.fromJson),
      name: readOptional(object, 'name', readString),
      token: readField(object, 'token', readString),
      webhook: readOptional(object, 'webhook', readString),
    );
  }

  /// `forge`.
  final ForgeId? forge;

  /// `name`.
  final String? name;

  /// `token`.
  final String token;

  /// `webhook`.
  final String? webhook;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'forge': ?forge,
    'name': ?name,
    'token': token,
    'webhook': ?webhook,
  };
}

/// `CredentialState`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const CredentialState(String raw) {
  /// Reads the JSON form.
  factory CredentialState.fromJson(Object? json) => CredentialState(readString(json));

  /// `present`.
  static const present = CredentialState('present');
  /// `missing`.
  static const missing = CredentialState('missing');
  /// `locked`.
  static const locked = CredentialState('locked');

  /// Every value this version knows.
  static const List<CredentialState> known = [present, missing, locked];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `CredentialStatusReply`.
final class CredentialStatusReply {
  /// Creates the value from its fields.
  const CredentialStatusReply({
    required this.credentials,
    required this.place,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory CredentialStatusReply.fromJson(Object? json) {
    final object = readObject(json);
    return CredentialStatusReply(
      credentials: readField(object, 'credentials', listOf(StoredCredential.fromJson)),
      place: readField(object, 'place', readString),
    );
  }

  /// `credentials`.
  final List<StoredCredential> credentials;

  /// `place`.
  final String place;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'credentials': credentials,
    'place': place,
  };
}

/// `DoctorReply`.
final class DoctorReply {
  /// Creates the value from its fields.
  const DoctorReply({
    this.alerts,
    required this.auth,
    required this.blockedTasks,
    this.capacity,
    required this.checks,
    this.container,
    this.diskPressure,
    this.docker,
    required this.dockerAvailability,
    required this.host,
    this.hostRuntime,
    this.imagePrune,
    this.imageTotalGb,
    this.install,
    required this.notChecked,
    required this.ready,
    this.sandbox,
    this.sandboxUser,
    this.security,
    this.setupProblem,
    this.storage,
    this.tart,
    this.tartBaseImage,
    this.tokenChecks,
    this.toolchainCache,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReply.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReply(
      alerts: readOptional(object, 'alerts', DoctorReplyAlerts.fromJson),
      auth: readField(object, 'auth', DoctorReplyAuth.fromJson),
      blockedTasks: readField(object, 'blockedTasks', listOf(DoctorReplyBlockedTask.fromJson)),
      capacity: readOptional(object, 'capacity', DoctorReplyCapacity.fromJson),
      checks: readField(object, 'checks', listOf(DoctorReplyCheck.fromJson)),
      container: readOptional(object, 'container', DoctorReplyContainer.fromJson),
      diskPressure: readOptional(object, 'diskPressure', DoctorReplyDiskPressure.fromJson),
      docker: readOptional(object, 'docker', DoctorReplyDocker.fromJson),
      dockerAvailability: readField(object, 'dockerAvailability', DoctorReplyDockerAvailability.fromJson),
      host: readField(object, 'host', DoctorReplyHost.fromJson),
      hostRuntime: readOptional(object, 'hostRuntime', DoctorReplyHostRuntime.fromJson),
      imagePrune: readOptional(object, 'imagePrune', DoctorReplyImagePrune.fromJson),
      imageTotalGb: readOptional(object, 'imageTotalGB', mapOf(readInt)),
      install: readOptional(object, 'install', DoctorReplyInstall.fromJson),
      notChecked: readField(object, 'notChecked', listOf(readString)),
      ready: readField(object, 'ready', readBool),
      sandbox: readOptional(object, 'sandbox', DoctorReplySandbox.fromJson),
      sandboxUser: readOptional(object, 'sandboxUser', DoctorReplySandboxUser.fromJson),
      security: readOptional(object, 'security', DoctorReplySecurity.fromJson),
      setupProblem: readOptional(object, 'setupProblem', SetupProblem.fromJson),
      storage: readOptional(object, 'storage', DoctorReplyStorage.fromJson),
      tart: readOptional(object, 'tart', DoctorReplyTart.fromJson),
      tartBaseImage: readOptional(object, 'tartBaseImage', DoctorReplyTartBaseImage.fromJson),
      tokenChecks: readOptional(object, 'tokenChecks', listOf(DoctorReplyTokenCheck.fromJson)),
      toolchainCache: readOptional(object, 'toolchainCache', DoctorReplyToolchainCache.fromJson),
    );
  }

  /// `alerts`.
  final DoctorReplyAlerts? alerts;

  /// `auth`.
  final DoctorReplyAuth auth;

  /// `blockedTasks`.
  final List<DoctorReplyBlockedTask> blockedTasks;

  /// `capacity`.
  final DoctorReplyCapacity? capacity;

  /// `checks`.
  final List<DoctorReplyCheck> checks;

  /// `container`.
  final DoctorReplyContainer? container;

  /// `diskPressure`.
  final DoctorReplyDiskPressure? diskPressure;

  /// `docker`.
  final DoctorReplyDocker? docker;

  /// `dockerAvailability`.
  final DoctorReplyDockerAvailability dockerAvailability;

  /// `host`.
  final DoctorReplyHost host;

  /// `hostRuntime`.
  final DoctorReplyHostRuntime? hostRuntime;

  /// `imagePrune`.
  final DoctorReplyImagePrune? imagePrune;

  /// `imageTotalGB`.
  final Map<String, int>? imageTotalGb;

  /// `install`.
  final DoctorReplyInstall? install;

  /// `notChecked`.
  final List<String> notChecked;

  /// `ready`.
  final bool ready;

  /// `sandbox`.
  final DoctorReplySandbox? sandbox;

  /// `sandboxUser`.
  final DoctorReplySandboxUser? sandboxUser;

  /// `security`.
  final DoctorReplySecurity? security;

  /// `setupProblem`.
  final SetupProblem? setupProblem;

  /// `storage`.
  final DoctorReplyStorage? storage;

  /// `tart`.
  final DoctorReplyTart? tart;

  /// `tartBaseImage`.
  final DoctorReplyTartBaseImage? tartBaseImage;

  /// `tokenChecks`.
  final List<DoctorReplyTokenCheck>? tokenChecks;

  /// `toolchainCache`.
  final DoctorReplyToolchainCache? toolchainCache;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'alerts': ?alerts,
    'auth': auth,
    'blockedTasks': blockedTasks,
    'capacity': ?capacity,
    'checks': checks,
    'container': ?container,
    'diskPressure': ?diskPressure,
    'docker': ?docker,
    'dockerAvailability': dockerAvailability,
    'host': host,
    'hostRuntime': ?hostRuntime,
    'imagePrune': ?imagePrune,
    'imageTotalGB': ?imageTotalGb,
    'install': ?install,
    'notChecked': notChecked,
    'ready': ready,
    'sandbox': ?sandbox,
    'sandboxUser': ?sandboxUser,
    'security': ?security,
    'setupProblem': ?setupProblem,
    'storage': ?storage,
    'tart': ?tart,
    'tartBaseImage': ?tartBaseImage,
    'tokenChecks': ?tokenChecks,
    'toolchainCache': ?toolchainCache,
  };
}

/// `DoctorReplyAlerts`.
final class DoctorReplyAlerts {
  /// Creates the value from its fields.
  const DoctorReplyAlerts({
    required this.enabled,
    required this.ok,
    required this.webhooks,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplyAlerts.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplyAlerts(
      enabled: readField(object, 'enabled', readBool),
      ok: readField(object, 'ok', readBool),
      webhooks: readField(object, 'webhooks', listOf(DoctorReplyAlertsWebhook.fromJson)),
    );
  }

  /// `enabled`.
  final bool enabled;

  /// `ok`.
  final bool ok;

  /// `webhooks`.
  final List<DoctorReplyAlertsWebhook> webhooks;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'ok': ok,
    'webhooks': webhooks,
  };
}

/// `DoctorReplyAlertsWebhook`.
final class DoctorReplyAlertsWebhook {
  /// Creates the value from its fields.
  const DoctorReplyAlertsWebhook({
    this.endpoint,
    this.events,
    this.fix,
    required this.format,
    required this.name,
    required this.ok,
    this.problem,
    this.tokenStored,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplyAlertsWebhook.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplyAlertsWebhook(
      endpoint: readOptional(object, 'endpoint', readString),
      events: readOptional(object, 'events', listOf(readString)),
      fix: readOptional(object, 'fix', readString),
      format: readField(object, 'format', readString),
      name: readField(object, 'name', readString),
      ok: readField(object, 'ok', readBool),
      problem: readOptional(object, 'problem', readString),
      tokenStored: readOptional(object, 'tokenStored', readBool),
    );
  }

  /// `endpoint`.
  final String? endpoint;

  /// `events`.
  final List<String>? events;

  /// `fix`.
  final String? fix;

  /// `format`.
  final String format;

  /// `name`.
  final String name;

  /// `ok`.
  final bool ok;

  /// `problem`.
  final String? problem;

  /// `tokenStored`.
  final bool? tokenStored;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'endpoint': ?endpoint,
    'events': ?events,
    'fix': ?fix,
    'format': format,
    'name': name,
    'ok': ok,
    'problem': ?problem,
    'tokenStored': ?tokenStored,
  };
}

/// `DoctorReplyAuth`.
final class DoctorReplyAuth {
  /// Creates the value from its fields.
  const DoctorReplyAuth({
    required this.accounts,
    required this.allGood,
    required this.forges,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplyAuth.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplyAuth(
      accounts: readField(object, 'accounts', listOf(DoctorReplyAuthAccount.fromJson)),
      allGood: readField(object, 'allGood', readBool),
      forges: readField(object, 'forges', listOf(DoctorReplyAuthForge.fromJson)),
    );
  }

  /// `accounts`.
  final List<DoctorReplyAuthAccount> accounts;

  /// `allGood`.
  final bool allGood;

  /// `forges`.
  final List<DoctorReplyAuthForge> forges;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'accounts': accounts,
    'allGood': allGood,
    'forges': forges,
  };
}

/// `DoctorReplyAuthAccount`.
final class DoctorReplyAuthAccount {
  /// Creates the value from its fields.
  const DoctorReplyAuthAccount({
    required this.detail,
    required this.forge,
    this.instance,
    required this.name,
    required this.scope,
    required this.stored,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplyAuthAccount.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplyAuthAccount(
      detail: readField(object, 'detail', readString),
      forge: readField(object, 'forge', readString),
      instance: readOptional(object, 'instance', readString),
      name: readField(object, 'name', readString),
      scope: readField(object, 'scope', readString),
      stored: readField(object, 'stored', readBool),
    );
  }

  /// `detail`.
  final String detail;

  /// `forge`.
  final String forge;

  /// `instance`.
  final String? instance;

  /// `name`.
  final String name;

  /// `scope`.
  final String scope;

  /// `stored`.
  final bool stored;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'detail': detail,
    'forge': forge,
    'instance': ?instance,
    'name': name,
    'scope': scope,
    'stored': stored,
  };
}

/// `DoctorReplyAuthForge`.
final class DoctorReplyAuthForge {
  /// Creates the value from its fields.
  const DoctorReplyAuthForge({
    required this.configured,
    required this.detail,
    required this.id,
    this.instance,
    this.scope,
    required this.stored,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplyAuthForge.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplyAuthForge(
      configured: readField(object, 'configured', readBool),
      detail: readField(object, 'detail', readString),
      id: readField(object, 'id', readString),
      instance: readOptional(object, 'instance', readString),
      scope: readOptional(object, 'scope', readString),
      stored: readField(object, 'stored', readBool),
    );
  }

  /// `configured`.
  final bool configured;

  /// `detail`.
  final String detail;

  /// `id`.
  final String id;

  /// `instance`.
  final String? instance;

  /// `scope`.
  final String? scope;

  /// `stored`.
  final bool stored;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'configured': configured,
    'detail': detail,
    'id': id,
    'instance': ?instance,
    'scope': ?scope,
    'stored': stored,
  };
}

/// `DoctorReplyBlockedTask`.
final class DoctorReplyBlockedTask {
  /// Creates the value from its fields.
  const DoctorReplyBlockedTask({
    required this.name,
    required this.problem,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplyBlockedTask.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplyBlockedTask(
      name: readField(object, 'name', readString),
      problem: readField(object, 'problem', readString),
    );
  }

  /// `name`.
  final String name;

  /// `problem`.
  final String problem;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'name': name,
    'problem': problem,
  };
}

/// `DoctorReplyCapacity`.
final class DoctorReplyCapacity {
  /// Creates the value from its fields.
  const DoctorReplyCapacity({
    required this.bindingConstraint,
    required this.fits,
    required this.jobSlots,
    required this.maxConcurrent,
    required this.runnersPerVmIgnored,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplyCapacity.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplyCapacity(
      bindingConstraint: readField(object, 'bindingConstraint', readString),
      fits: readField(object, 'fits', readBool),
      jobSlots: readField(object, 'jobSlots', readInt),
      maxConcurrent: readField(object, 'maxConcurrent', readInt),
      runnersPerVmIgnored: readField(object, 'runnersPerVMIgnored', readBool),
    );
  }

  /// `bindingConstraint`.
  final String bindingConstraint;

  /// `fits`.
  final bool fits;

  /// `jobSlots`.
  final int jobSlots;

  /// `maxConcurrent`.
  final int maxConcurrent;

  /// `runnersPerVMIgnored`.
  final bool runnersPerVmIgnored;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'bindingConstraint': bindingConstraint,
    'fits': fits,
    'jobSlots': jobSlots,
    'maxConcurrent': maxConcurrent,
    'runnersPerVMIgnored': runnersPerVmIgnored,
  };
}

/// `DoctorReplyCheck`.
final class DoctorReplyCheck {
  /// Creates the value from its fields.
  const DoctorReplyCheck({
    this.action,
    required this.detail,
    required this.id,
    required this.ok,
    required this.title,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplyCheck.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplyCheck(
      action: readOptional(object, 'action', readString),
      detail: readField(object, 'detail', readString),
      id: readField(object, 'id', readString),
      ok: readField(object, 'ok', readBool),
      title: readField(object, 'title', readString),
    );
  }

  /// `action`.
  final String? action;

  /// `detail`.
  final String detail;

  /// `id`.
  final String id;

  /// `ok`.
  final bool ok;

  /// `title`.
  final String title;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'action': ?action,
    'detail': detail,
    'id': id,
    'ok': ok,
    'title': title,
  };
}

/// `DoctorReplyContainer`.
final class DoctorReplyContainer {
  /// Creates the value from its fields.
  const DoctorReplyContainer({
    this.fix,
    required this.image,
    required this.imageFound,
    required this.ok,
    this.pools,
    required this.state,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplyContainer.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplyContainer(
      fix: readOptional(object, 'fix', readString),
      image: readField(object, 'image', readString),
      imageFound: readField(object, 'imageFound', readBool),
      ok: readField(object, 'ok', readBool),
      pools: readOptional(object, 'pools', listOf(DoctorReplyContainerPool.fromJson)),
      state: readField(object, 'state', readString),
    );
  }

  /// `fix`.
  final String? fix;

  /// `image`.
  final String image;

  /// `imageFound`.
  final bool imageFound;

  /// `ok`.
  final bool ok;

  /// `pools`.
  final List<DoctorReplyContainerPool>? pools;

  /// `state`.
  final String state;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'fix': ?fix,
    'image': image,
    'imageFound': imageFound,
    'ok': ok,
    'pools': ?pools,
    'state': state,
  };
}

/// `DoctorReplyContainerPool`.
final class DoctorReplyContainerPool {
  /// Creates the value from its fields.
  const DoctorReplyContainerPool({
    required this.budgetCpu,
    required this.budgetMemoryGb,
    required this.cpus,
    required this.docker,
    required this.fits,
    required this.image,
    required this.imageFound,
    this.max,
    required this.memoryGb,
    required this.name,
    required this.platform,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplyContainerPool.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplyContainerPool(
      budgetCpu: readField(object, 'budgetCPU', readInt),
      budgetMemoryGb: readField(object, 'budgetMemoryGB', readInt),
      cpus: readField(object, 'cpus', readInt),
      docker: readField(object, 'docker', readBool),
      fits: readField(object, 'fits', readBool),
      image: readField(object, 'image', readString),
      imageFound: readField(object, 'imageFound', readBool),
      max: readOptional(object, 'max', readInt),
      memoryGb: readField(object, 'memoryGB', readInt),
      name: readField(object, 'name', readString),
      platform: readField(object, 'platform', readString),
    );
  }

  /// `budgetCPU`.
  final int budgetCpu;

  /// `budgetMemoryGB`.
  final int budgetMemoryGb;

  /// `cpus`.
  final int cpus;

  /// `docker`.
  final bool docker;

  /// `fits`.
  final bool fits;

  /// `image`.
  final String image;

  /// `imageFound`.
  final bool imageFound;

  /// `max`.
  final int? max;

  /// `memoryGB`.
  final int memoryGb;

  /// `name`.
  final String name;

  /// `platform`.
  final String platform;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'budgetCPU': budgetCpu,
    'budgetMemoryGB': budgetMemoryGb,
    'cpus': cpus,
    'docker': docker,
    'fits': fits,
    'image': image,
    'imageFound': imageFound,
    'max': ?max,
    'memoryGB': memoryGb,
    'name': name,
    'platform': platform,
  };
}

/// `DoctorReplyDiskPressure`.
final class DoctorReplyDiskPressure {
  /// Creates the value from its fields.
  const DoctorReplyDiskPressure({
    required this.freeGb,
    required this.instanceDiskGb,
    required this.reserveGb,
    required this.runtime,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplyDiskPressure.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplyDiskPressure(
      freeGb: readField(object, 'freeGB', readInt),
      instanceDiskGb: readField(object, 'instanceDiskGB', readInt),
      reserveGb: readField(object, 'reserveGB', readInt),
      runtime: readField(object, 'runtime', readString),
    );
  }

  /// `freeGB`.
  final int freeGb;

  /// `instanceDiskGB`.
  final int instanceDiskGb;

  /// `reserveGB`.
  final int reserveGb;

  /// `runtime`.
  final String runtime;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'freeGB': freeGb,
    'instanceDiskGB': instanceDiskGb,
    'reserveGB': reserveGb,
    'runtime': runtime,
  };
}

/// `DoctorReplyDocker`.
final class DoctorReplyDocker {
  /// Creates the value from its fields.
  const DoctorReplyDocker({
    this.fix,
    required this.image,
    this.imageArchitecture,
    required this.imageFound,
    this.note,
    required this.ok,
    required this.platform,
    this.runtimeSandbox,
    this.sandboxFound,
    required this.state,
    this.versions,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplyDocker.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplyDocker(
      fix: readOptional(object, 'fix', readString),
      image: readField(object, 'image', readString),
      imageArchitecture: readOptional(object, 'imageArchitecture', readString),
      imageFound: readField(object, 'imageFound', readBool),
      note: readOptional(object, 'note', readString),
      ok: readField(object, 'ok', readBool),
      platform: readField(object, 'platform', readString),
      runtimeSandbox: readOptional(object, 'runtimeSandbox', readString),
      sandboxFound: readOptional(object, 'sandboxFound', readBool),
      state: readField(object, 'state', readString),
      versions: readOptional(object, 'versions', DoctorReplyDockerVersions.fromJson),
    );
  }

  /// `fix`.
  final String? fix;

  /// `image`.
  final String image;

  /// `imageArchitecture`.
  final String? imageArchitecture;

  /// `imageFound`.
  final bool imageFound;

  /// `note`.
  final String? note;

  /// `ok`.
  final bool ok;

  /// `platform`.
  final String platform;

  /// `runtimeSandbox`.
  final String? runtimeSandbox;

  /// `sandboxFound`.
  final bool? sandboxFound;

  /// `state`.
  final String state;

  /// `versions`.
  final DoctorReplyDockerVersions? versions;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'fix': ?fix,
    'image': image,
    'imageArchitecture': ?imageArchitecture,
    'imageFound': imageFound,
    'note': ?note,
    'ok': ok,
    'platform': platform,
    'runtimeSandbox': ?runtimeSandbox,
    'sandboxFound': ?sandboxFound,
    'state': state,
    'versions': ?versions,
  };
}

/// `DoctorReplyDockerAvailability`.
final class DoctorReplyDockerAvailability {
  /// Creates the value from its fields.
  const DoctorReplyDockerAvailability({
    required this.installed,
    this.reason,
    required this.supported,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplyDockerAvailability.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplyDockerAvailability(
      installed: readField(object, 'installed', readBool),
      reason: readOptional(object, 'reason', readString),
      supported: readField(object, 'supported', readBool),
    );
  }

  /// `installed`.
  final bool installed;

  /// `reason`.
  final String? reason;

  /// `supported`.
  final bool supported;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'installed': installed,
    'reason': ?reason,
    'supported': supported,
  };
}

/// `DoctorReplyDockerVersions`.
final class DoctorReplyDockerVersions {
  /// Creates the value from its fields.
  const DoctorReplyDockerVersions({
    this.desktop,
    this.runc,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplyDockerVersions.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplyDockerVersions(
      desktop: readOptional(object, 'desktop', readString),
      runc: readOptional(object, 'runc', readString),
    );
  }

  /// `desktop`.
  final String? desktop;

  /// `runc`.
  final String? runc;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'desktop': ?desktop,
    'runc': ?runc,
  };
}

/// `DoctorReplyHost`.
final class DoctorReplyHost {
  /// Creates the value from its fields.
  const DoctorReplyHost({
    required this.arm64,
    required this.freeDiskGb,
    required this.logicalCores,
    required this.memoryGb,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplyHost.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplyHost(
      arm64: readField(object, 'arm64', readBool),
      freeDiskGb: readField(object, 'freeDiskGB', readInt),
      logicalCores: readField(object, 'logicalCores', readInt),
      memoryGb: readField(object, 'memoryGB', readInt),
    );
  }

  /// `arm64`.
  final bool arm64;

  /// `freeDiskGB`.
  final int freeDiskGb;

  /// `logicalCores`.
  final int logicalCores;

  /// `memoryGB`.
  final int memoryGb;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'arm64': arm64,
    'freeDiskGB': freeDiskGb,
    'logicalCores': logicalCores,
    'memoryGB': memoryGb,
  };
}

/// `DoctorReplyHostRuntime`.
final class DoctorReplyHostRuntime {
  /// Creates the value from its fields.
  const DoctorReplyHostRuntime({
    this.fix,
    required this.ok,
    required this.routes,
    required this.state,
    required this.warning,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplyHostRuntime.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplyHostRuntime(
      fix: readOptional(object, 'fix', readString),
      ok: readField(object, 'ok', readBool),
      routes: readField(object, 'routes', listOf(readString)),
      state: readField(object, 'state', readString),
      warning: readField(object, 'warning', readString),
    );
  }

  /// `fix`.
  final String? fix;

  /// `ok`.
  final bool ok;

  /// `routes`.
  final List<String> routes;

  /// `state`.
  final String state;

  /// `warning`.
  final String warning;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'fix': ?fix,
    'ok': ok,
    'routes': routes,
    'state': state,
    'warning': warning,
  };
}

/// `DoctorReplyImagePrune`.
final class DoctorReplyImagePrune {
  /// Creates the value from its fields.
  const DoctorReplyImagePrune({
    required this.command,
    required this.count,
    this.reclaimGb,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplyImagePrune.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplyImagePrune(
      command: readField(object, 'command', readString),
      count: readField(object, 'count', readInt),
      reclaimGb: readOptional(object, 'reclaimGB', readInt),
    );
  }

  /// `command`.
  final String command;

  /// `count`.
  final int count;

  /// `reclaimGB`.
  final int? reclaimGb;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'command': command,
    'count': count,
    'reclaimGB': ?reclaimGb,
  };
}

/// `DoctorReplyInstall`.
final class DoctorReplyInstall {
  /// Creates the value from its fields.
  const DoctorReplyInstall({
    this.missingDaemonBinary,
    required this.path,
    this.pathCopies,
    required this.source,
    required this.version,
    required this.warnings,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplyInstall.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplyInstall(
      missingDaemonBinary: readOptional(object, 'missingDaemonBinary', readString),
      path: readField(object, 'path', readString),
      pathCopies: readOptional(object, 'pathCopies', listOf(readString)),
      source: readField(object, 'source', readString),
      version: readField(object, 'version', readString),
      warnings: readField(object, 'warnings', listOf(readString)),
    );
  }

  /// `missingDaemonBinary`.
  final String? missingDaemonBinary;

  /// `path`.
  final String path;

  /// `pathCopies`.
  final List<String>? pathCopies;

  /// `source`.
  final String source;

  /// `version`.
  final String version;

  /// `warnings`.
  final List<String> warnings;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'missingDaemonBinary': ?missingDaemonBinary,
    'path': path,
    'pathCopies': ?pathCopies,
    'source': source,
    'version': version,
    'warnings': warnings,
  };
}

/// `DoctorReplySandbox`.
final class DoctorReplySandbox {
  /// Creates the value from its fields.
  const DoctorReplySandbox({
    required this.checks,
    this.fix,
    required this.hostWouldBlock,
    required this.ok,
    required this.required,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplySandbox.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplySandbox(
      checks: readField(object, 'checks', listOf(IsolationEngineCheck.fromJson)),
      fix: readOptional(object, 'fix', readString),
      hostWouldBlock: readField(object, 'hostWouldBlock', listOf(readString)),
      ok: readField(object, 'ok', readBool),
      required: readField(object, 'required', readBool),
    );
  }

  /// `checks`.
  final List<IsolationEngineCheck> checks;

  /// `fix`.
  final String? fix;

  /// `hostWouldBlock`.
  final List<String> hostWouldBlock;

  /// `ok`.
  final bool ok;

  /// `required`.
  final bool required;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'checks': checks,
    'fix': ?fix,
    'hostWouldBlock': hostWouldBlock,
    'ok': ok,
    'required': required,
  };
}

/// `DoctorReplySandboxUser`.
final class DoctorReplySandboxUser {
  /// Creates the value from its fields.
  const DoctorReplySandboxUser({
    required this.required,
    required this.status,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplySandboxUser.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplySandboxUser(
      required: readField(object, 'required', readBool),
      status: readField(object, 'status', IsolationUsers.fromJson),
    );
  }

  /// `required`.
  final bool required;

  /// `status`.
  final IsolationUsers status;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'required': required,
    'status': status,
  };
}

/// `DoctorReplySecurity`.
final class DoctorReplySecurity {
  /// Creates the value from its fields.
  const DoctorReplySecurity({
    required this.insecureHttpAccounts,
    required this.isolation,
    required this.ok,
    required this.refusedAccounts,
    this.sharedCacheWritable,
    this.softnetEnabled,
    this.softnetInstalled,
    this.softnetRequired,
    required this.warnings,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplySecurity.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplySecurity(
      insecureHttpAccounts: readField(object, 'insecureHTTPAccounts', listOf(readString)),
      isolation: readField(object, 'isolation', DoctorReplySecurityIsolation.fromJson),
      ok: readField(object, 'ok', readBool),
      refusedAccounts: readField(object, 'refusedAccounts', listOf(readString)),
      sharedCacheWritable: readOptional(object, 'sharedCacheWritable', readBool),
      softnetEnabled: readOptional(object, 'softnetEnabled', readBool),
      softnetInstalled: readOptional(object, 'softnetInstalled', readBool),
      softnetRequired: readOptional(object, 'softnetRequired', readBool),
      warnings: readField(object, 'warnings', listOf(readString)),
    );
  }

  /// `insecureHTTPAccounts`.
  final List<String> insecureHttpAccounts;

  /// `isolation`.
  final DoctorReplySecurityIsolation isolation;

  /// `ok`.
  final bool ok;

  /// `refusedAccounts`.
  final List<String> refusedAccounts;

  /// `sharedCacheWritable`.
  final bool? sharedCacheWritable;

  /// `softnetEnabled`.
  final bool? softnetEnabled;

  /// `softnetInstalled`.
  final bool? softnetInstalled;

  /// `softnetRequired`.
  final bool? softnetRequired;

  /// `warnings`.
  final List<String> warnings;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'insecureHTTPAccounts': insecureHttpAccounts,
    'isolation': isolation,
    'ok': ok,
    'refusedAccounts': refusedAccounts,
    'sharedCacheWritable': ?sharedCacheWritable,
    'softnetEnabled': ?softnetEnabled,
    'softnetInstalled': ?softnetInstalled,
    'softnetRequired': ?softnetRequired,
    'warnings': warnings,
  };
}

/// `DoctorReplySecurityIsolation`.
final class DoctorReplySecurityIsolation {
  /// Creates the value from its fields.
  const DoctorReplySecurityIsolation({
    this.fleetMode,
    required this.overrides,
    required this.runnerSandbox,
    this.sharedGuestsWithoutRunnerUsers,
    required this.unisolated,
    required this.untrustedDefault,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplySecurityIsolation.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplySecurityIsolation(
      fleetMode: readOptional(object, 'fleetMode', readString),
      overrides: readField(object, 'overrides', mapOf(readString)),
      runnerSandbox: readField(object, 'runnerSandbox', readBool),
      sharedGuestsWithoutRunnerUsers: readOptional(object, 'sharedGuestsWithoutRunnerUsers', listOf(readString)),
      unisolated: readField(object, 'unisolated', listOf(readString)),
      untrustedDefault: readField(object, 'untrustedDefault', readString),
    );
  }

  /// `fleetMode`.
  final String? fleetMode;

  /// `overrides`.
  final Map<String, String> overrides;

  /// `runnerSandbox`.
  final bool runnerSandbox;

  /// `sharedGuestsWithoutRunnerUsers`.
  final List<String>? sharedGuestsWithoutRunnerUsers;

  /// `unisolated`.
  final List<String> unisolated;

  /// `untrustedDefault`.
  final String untrustedDefault;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'fleetMode': ?fleetMode,
    'overrides': overrides,
    'runnerSandbox': runnerSandbox,
    'sharedGuestsWithoutRunnerUsers': ?sharedGuestsWithoutRunnerUsers,
    'unisolated': unisolated,
    'untrustedDefault': untrustedDefault,
  };
}

/// `DoctorReplyStorage`.
final class DoctorReplyStorage {
  /// Creates the value from its fields.
  const DoctorReplyStorage({
    required this.ok,
    required this.paths,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplyStorage.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplyStorage(
      ok: readField(object, 'ok', readBool),
      paths: readField(object, 'paths', listOf(DoctorReplyStoragePath.fromJson)),
    );
  }

  /// `ok`.
  final bool ok;

  /// `paths`.
  final List<DoctorReplyStoragePath> paths;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'ok': ok,
    'paths': paths,
  };
}

/// `DoctorReplyStoragePath`.
final class DoctorReplyStoragePath {
  /// Creates the value from its fields.
  const DoctorReplyStoragePath({
    this.fix,
    required this.key,
    this.mountPoint,
    required this.ok,
    required this.path,
    this.problem,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplyStoragePath.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplyStoragePath(
      fix: readOptional(object, 'fix', readString),
      key: readField(object, 'key', readString),
      mountPoint: readOptional(object, 'mountPoint', readString),
      ok: readField(object, 'ok', readBool),
      path: readField(object, 'path', readString),
      problem: readOptional(object, 'problem', readString),
    );
  }

  /// `fix`.
  final String? fix;

  /// `key`.
  final String key;

  /// `mountPoint`.
  final String? mountPoint;

  /// `ok`.
  final bool ok;

  /// `path`.
  final String path;

  /// `problem`.
  final String? problem;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'fix': ?fix,
    'key': key,
    'mountPoint': ?mountPoint,
    'ok': ok,
    'path': path,
    'problem': ?problem,
  };
}

/// `DoctorReplyTart`.
final class DoctorReplyTart {
  /// Creates the value from its fields.
  const DoctorReplyTart({
    required this.ok,
    this.reason,
    required this.repairCommands,
    required this.state,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplyTart.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplyTart(
      ok: readField(object, 'ok', readBool),
      reason: readOptional(object, 'reason', readString),
      repairCommands: readField(object, 'repairCommands', listOf(readString)),
      state: readField(object, 'state', readString),
    );
  }

  /// `ok`.
  final bool ok;

  /// `reason`.
  final String? reason;

  /// `repairCommands`.
  final List<String> repairCommands;

  /// `state`.
  final String state;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'ok': ok,
    'reason': ?reason,
    'repairCommands': repairCommands,
    'state': state,
  };
}

/// `DoctorReplyTartBaseImage`.
final class DoctorReplyTartBaseImage {
  /// Creates the value from its fields.
  const DoctorReplyTartBaseImage({
    this.fix,
    required this.ok,
    required this.pinned,
    required this.reference,
    required this.state,
    this.warning,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplyTartBaseImage.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplyTartBaseImage(
      fix: readOptional(object, 'fix', readString),
      ok: readField(object, 'ok', readBool),
      pinned: readField(object, 'pinned', readBool),
      reference: readField(object, 'reference', readString),
      state: readField(object, 'state', readString),
      warning: readOptional(object, 'warning', readString),
    );
  }

  /// `fix`.
  final String? fix;

  /// `ok`.
  final bool ok;

  /// `pinned`.
  final bool pinned;

  /// `reference`.
  final String reference;

  /// `state`.
  final String state;

  /// `warning`.
  final String? warning;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'fix': ?fix,
    'ok': ok,
    'pinned': pinned,
    'reference': reference,
    'state': state,
    'warning': ?warning,
  };
}

/// `DoctorReplyTokenCheck`.
final class DoctorReplyTokenCheck {
  /// Creates the value from its fields.
  const DoctorReplyTokenCheck({
    required this.account,
    this.fix,
    required this.forge,
    required this.message,
    required this.ok,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplyTokenCheck.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplyTokenCheck(
      account: readField(object, 'account', readString),
      fix: readOptional(object, 'fix', readString),
      forge: readField(object, 'forge', readString),
      message: readField(object, 'message', readString),
      ok: readField(object, 'ok', readBool),
    );
  }

  /// `account`.
  final String account;

  /// `fix`.
  final String? fix;

  /// `forge`.
  final String forge;

  /// `message`.
  final String message;

  /// `ok`.
  final bool ok;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'account': account,
    'fix': ?fix,
    'forge': forge,
    'message': message,
    'ok': ok,
  };
}

/// `DoctorReplyToolchainCache`.
final class DoctorReplyToolchainCache {
  /// Creates the value from its fields.
  const DoctorReplyToolchainCache({
    required this.root,
    required this.sharedWithRunners,
    required this.totalBytes,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorReplyToolchainCache.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorReplyToolchainCache(
      root: readField(object, 'root', readString),
      sharedWithRunners: readField(object, 'sharedWithRunners', readBool),
      totalBytes: readField(object, 'totalBytes', readInt),
    );
  }

  /// `root`.
  final String root;

  /// `sharedWithRunners`.
  final bool sharedWithRunners;

  /// `totalBytes`.
  final int totalBytes;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'root': root,
    'sharedWithRunners': sharedWithRunners,
    'totalBytes': totalBytes,
  };
}

/// `DoctorRequest`.
final class DoctorRequest {
  /// Creates the value from its fields.
  const DoctorRequest({
    this.checkTokens,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory DoctorRequest.fromJson(Object? json) {
    final object = readObject(json);
    return DoctorRequest(
      checkTokens: readOptional(object, 'checkTokens', readBool),
    );
  }

  /// `checkTokens`.
  final bool? checkTokens;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'checkTokens': ?checkTokens,
  };
}

/// `ETAConfidence`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const EtaConfidence(String raw) {
  /// Reads the JSON form.
  factory EtaConfidence.fromJson(Object? json) => EtaConfidence(readString(json));

  /// `low`.
  static const low = EtaConfidence('low');
  /// `medium`.
  static const medium = EtaConfidence('medium');
  /// `high`.
  static const high = EtaConfidence('high');

  /// Every value this version knows.
  static const List<EtaConfidence> known = [low, medium, high];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `ETARebuildReply`.
final class EtaRebuildReply {
  /// Creates the value from its fields.
  const EtaRebuildReply({
    required this.enabled,
    required this.rebuilt,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory EtaRebuildReply.fromJson(Object? json) {
    final object = readObject(json);
    return EtaRebuildReply(
      enabled: readField(object, 'enabled', readBool),
      rebuilt: readField(object, 'rebuilt', readBool),
    );
  }

  /// `enabled`.
  final bool enabled;

  /// `rebuilt`.
  final bool rebuilt;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'rebuilt': rebuilt,
  };
}

/// `ETAStatus`.
final class EtaStatus {
  /// Creates the value from its fields.
  const EtaStatus({
    required this.enabled,
    this.lookbackDays,
    this.minSamples,
    this.queueClear,
    this.runningJobEstimates,
    this.samples,
    required this.storeBuilt,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory EtaStatus.fromJson(Object? json) {
    final object = readObject(json);
    return EtaStatus(
      enabled: readField(object, 'enabled', readBool),
      lookbackDays: readOptional(object, 'lookbackDays', readInt),
      minSamples: readOptional(object, 'minSamples', readInt),
      queueClear: readOptional(object, 'queueClear', QueueClearEta.fromJson),
      runningJobEstimates: readOptional(object, 'runningJobEstimates', listOf(RunningJobEta.fromJson)),
      samples: readOptional(object, 'samples', readInt),
      storeBuilt: readField(object, 'storeBuilt', readBool),
    );
  }

  /// `enabled`.
  final bool enabled;

  /// `lookbackDays`.
  final int? lookbackDays;

  /// `minSamples`.
  final int? minSamples;

  /// `queueClear`.
  final QueueClearEta? queueClear;

  /// `runningJobEstimates`.
  final List<RunningJobEta>? runningJobEstimates;

  /// `samples`.
  final int? samples;

  /// `storeBuilt`.
  final bool storeBuilt;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'lookbackDays': ?lookbackDays,
    'minSamples': ?minSamples,
    'queueClear': ?queueClear,
    'runningJobEstimates': ?runningJobEstimates,
    'samples': ?samples,
    'storeBuilt': storeBuilt,
  };
}

/// `ETAStoreRequest`.
final class EtaStoreRequest {
  /// Creates the value, which has no fields.
  const EtaStoreRequest();

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when it is no object.
  factory EtaStoreRequest.fromJson(Object? json) {
    readObject(json);
    return const EtaStoreRequest();
  }

  /// The JSON form, for `jsonEncode`.
  Map<String, Object?> toJson() => {};
}

/// `FleetJobsReportEntry`.
final class FleetJobsReportEntry {
  /// Creates the value from its fields.
  const FleetJobsReportEntry({
    this.enqueuedAt,
    required this.forge,
    this.id,
    this.image,
    required this.name,
    this.pinned,
    this.pool,
    this.position,
    this.repo,
    this.runner,
    this.startedAt,
    this.unservable,
    this.vm,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory FleetJobsReportEntry.fromJson(Object? json) {
    final object = readObject(json);
    return FleetJobsReportEntry(
      enqueuedAt: readOptional(object, 'enqueuedAt', ReferenceDate.fromJson),
      forge: readField(object, 'forge', readString),
      id: readOptional(object, 'id', readString),
      image: readOptional(object, 'image', readString),
      name: readField(object, 'name', readString),
      pinned: readOptional(object, 'pinned', readBool),
      pool: readOptional(object, 'pool', readString),
      position: readOptional(object, 'position', readInt),
      repo: readOptional(object, 'repo', readString),
      runner: readOptional(object, 'runner', readString),
      startedAt: readOptional(object, 'startedAt', ReferenceDate.fromJson),
      unservable: readOptional(object, 'unservable', readString),
      vm: readOptional(object, 'vm', readString),
    );
  }

  /// `enqueuedAt`.
  final ReferenceDate? enqueuedAt;

  /// `forge`.
  final String forge;

  /// `id`.
  final String? id;

  /// `image`.
  final String? image;

  /// `name`.
  final String name;

  /// `pinned`.
  final bool? pinned;

  /// `pool`.
  final String? pool;

  /// `position`.
  final int? position;

  /// `repo`.
  final String? repo;

  /// `runner`.
  final String? runner;

  /// `startedAt`.
  final ReferenceDate? startedAt;

  /// `unservable`.
  final String? unservable;

  /// `vm`.
  final String? vm;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'enqueuedAt': ?enqueuedAt,
    'forge': forge,
    'id': ?id,
    'image': ?image,
    'name': name,
    'pinned': ?pinned,
    'pool': ?pool,
    'position': ?position,
    'repo': ?repo,
    'runner': ?runner,
    'startedAt': ?startedAt,
    'unservable': ?unservable,
    'vm': ?vm,
  };
}

/// `FleetStatus`.
final class FleetStatus {
  /// Creates the value from its fields.
  const FleetStatus({
    this.alerts,
    this.autoResume,
    this.capacityByRuntime,
    required this.capacityCap,
    this.configChanged,
    this.currentPollInterval,
    required this.desired,
    this.diskPressureNotice,
    this.draining,
    this.forges,
    this.healing,
    this.host,
    this.imageNotice,
    required this.jobCapacity,
    this.lastError,
    this.machineJob,
    required this.paused,
    this.pollInterval,
    this.pollSlowdown,
    this.queueByForge,
    this.queueByRepo,
    required this.queueDepth,
    this.queuePolledAt,
    this.queuedJobs,
    this.rateLimitResetAt,
    required this.records,
    required this.running,
    this.runningByRepo,
    this.runningTasks,
    this.runtime,
    this.startRetryAt,
    required this.updatedAt,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory FleetStatus.fromJson(Object? json) {
    final object = readObject(json);
    return FleetStatus(
      alerts: readOptional(object, 'alerts', listOf(FleetStatusAlert.fromJson)),
      autoResume: readOptional(object, 'autoResume', readBool),
      capacityByRuntime: readOptional(object, 'capacityByRuntime', mapOf(readString)),
      capacityCap: readField(object, 'capacityCap', readInt),
      configChanged: readOptional(object, 'configChanged', readBool),
      currentPollInterval: readOptional(object, 'currentPollInterval', readInt),
      desired: readField(object, 'desired', readInt),
      diskPressureNotice: readOptional(object, 'diskPressureNotice', readString),
      draining: readOptional(object, 'draining', readBool),
      forges: readOptional(object, 'forges', listOf(AttachedForge.fromJson)),
      healing: readOptional(object, 'healing', HealingSnapshot.fromJson),
      host: readOptional(object, 'host', HostUsage.fromJson),
      imageNotice: readOptional(object, 'imageNotice', readString),
      jobCapacity: readField(object, 'jobCapacity', readInt),
      lastError: readOptional(object, 'lastError', readString),
      machineJob: readOptional(object, 'machineJob', MachineJobKind.fromJson),
      paused: readField(object, 'paused', readBool),
      pollInterval: readOptional(object, 'pollInterval', readInt),
      pollSlowdown: readOptional(object, 'pollSlowdown', readString),
      queueByForge: readOptional(object, 'queueByForge', mapOf(readInt)),
      queueByRepo: readOptional(object, 'queueByRepo', mapOf(readInt)),
      queueDepth: readField(object, 'queueDepth', readInt),
      queuePolledAt: readOptional(object, 'queuePolledAt', ReferenceDate.fromJson),
      queuedJobs: readOptional(object, 'queuedJobs', listOf(FleetJobsReportEntry.fromJson)),
      rateLimitResetAt: readOptional(object, 'rateLimitResetAt', ReferenceDate.fromJson),
      records: readField(object, 'records', listOf(VmRecord.fromJson)),
      running: readField(object, 'running', readBool),
      runningByRepo: readOptional(object, 'runningByRepo', mapOf(readInt)),
      runningTasks: readOptional(object, 'runningTasks', readInt),
      runtime: readOptional(object, 'runtime', readString),
      startRetryAt: readOptional(object, 'startRetryAt', ReferenceDate.fromJson),
      updatedAt: readField(object, 'updatedAt', ReferenceDate.fromJson),
    );
  }

  /// `alerts`.
  final List<FleetStatusAlert>? alerts;

  /// `autoResume`.
  final bool? autoResume;

  /// `capacityByRuntime`.
  final Map<String, String>? capacityByRuntime;

  /// `capacityCap`.
  final int capacityCap;

  /// `configChanged`.
  final bool? configChanged;

  /// `currentPollInterval`.
  final int? currentPollInterval;

  /// `desired`.
  final int desired;

  /// `diskPressureNotice`.
  final String? diskPressureNotice;

  /// `draining`.
  final bool? draining;

  /// `forges`.
  final List<AttachedForge>? forges;

  /// `healing`.
  final HealingSnapshot? healing;

  /// `host`.
  final HostUsage? host;

  /// `imageNotice`.
  final String? imageNotice;

  /// `jobCapacity`.
  final int jobCapacity;

  /// `lastError`.
  final String? lastError;

  /// `machineJob`.
  final MachineJobKind? machineJob;

  /// `paused`.
  final bool paused;

  /// `pollInterval`.
  final int? pollInterval;

  /// `pollSlowdown`.
  final String? pollSlowdown;

  /// `queueByForge`.
  final Map<String, int>? queueByForge;

  /// `queueByRepo`.
  final Map<String, int>? queueByRepo;

  /// `queueDepth`.
  final int queueDepth;

  /// `queuePolledAt`.
  final ReferenceDate? queuePolledAt;

  /// `queuedJobs`.
  final List<FleetJobsReportEntry>? queuedJobs;

  /// `rateLimitResetAt`.
  final ReferenceDate? rateLimitResetAt;

  /// `records`.
  final List<VmRecord> records;

  /// `running`.
  final bool running;

  /// `runningByRepo`.
  final Map<String, int>? runningByRepo;

  /// `runningTasks`.
  final int? runningTasks;

  /// `runtime`.
  final String? runtime;

  /// `startRetryAt`.
  final ReferenceDate? startRetryAt;

  /// `updatedAt`.
  final ReferenceDate updatedAt;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'alerts': ?alerts,
    'autoResume': ?autoResume,
    'capacityByRuntime': ?capacityByRuntime,
    'capacityCap': capacityCap,
    'configChanged': ?configChanged,
    'currentPollInterval': ?currentPollInterval,
    'desired': desired,
    'diskPressureNotice': ?diskPressureNotice,
    'draining': ?draining,
    'forges': ?forges,
    'healing': ?healing,
    'host': ?host,
    'imageNotice': ?imageNotice,
    'jobCapacity': jobCapacity,
    'lastError': ?lastError,
    'machineJob': ?machineJob,
    'paused': paused,
    'pollInterval': ?pollInterval,
    'pollSlowdown': ?pollSlowdown,
    'queueByForge': ?queueByForge,
    'queueByRepo': ?queueByRepo,
    'queueDepth': queueDepth,
    'queuePolledAt': ?queuePolledAt,
    'queuedJobs': ?queuedJobs,
    'rateLimitResetAt': ?rateLimitResetAt,
    'records': records,
    'running': running,
    'runningByRepo': ?runningByRepo,
    'runningTasks': ?runningTasks,
    'runtime': ?runtime,
    'startRetryAt': ?startRetryAt,
    'updatedAt': updatedAt,
  };
}

/// `FleetStatusAlert`.
final class FleetStatusAlert {
  /// Creates the value from its fields.
  const FleetStatusAlert({
    required this.message,
    required this.source,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory FleetStatusAlert.fromJson(Object? json) {
    final object = readObject(json);
    return FleetStatusAlert(
      message: readField(object, 'message', readString),
      source: readField(object, 'source', readString),
    );
  }

  /// `message`.
  final String message;

  /// `source`.
  final String source;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'message': message,
    'source': source,
  };
}

/// `ForgeID`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ForgeId(String raw) {
  /// Reads the JSON form.
  factory ForgeId.fromJson(Object? json) => ForgeId(readString(json));

  /// `github`.
  static const github = ForgeId('github');
  /// `gitlab`.
  static const gitlab = ForgeId('gitlab');
  /// `gitea`.
  static const gitea = ForgeId('gitea');
  /// `forgejo`.
  static const forgejo = ForgeId('forgejo');
  /// `buildkite`.
  static const buildkite = ForgeId('buildkite');
  /// `azuredevops`.
  static const azuredevops = ForgeId('azuredevops');
  /// `bitbucket`.
  static const bitbucket = ForgeId('bitbucket');

  /// Every value this version knows.
  static const List<ForgeId> known = [github, gitlab, gitea, forgejo, buildkite, azuredevops, bitbucket];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `ForgeJobsRequest`.
final class ForgeJobsRequest {
  /// Creates the value from its fields.
  const ForgeJobsRequest({
    required this.forge,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ForgeJobsRequest.fromJson(Object? json) {
    final object = readObject(json);
    return ForgeJobsRequest(
      forge: readField(object, 'forge', ForgeId.fromJson),
    );
  }

  /// `forge`.
  final ForgeId forge;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'forge': forge,
  };
}

/// `ForgeProbeCheck`.
final class ForgeProbeCheck {
  /// Creates the value from its fields.
  const ForgeProbeCheck({
    required this.message,
    required this.ok,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ForgeProbeCheck.fromJson(Object? json) {
    final object = readObject(json);
    return ForgeProbeCheck(
      message: readField(object, 'message', readString),
      ok: readField(object, 'ok', readBool),
    );
  }

  /// `message`.
  final String message;

  /// `ok`.
  final bool ok;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'message': message,
    'ok': ok,
  };
}

/// `ForgeProbeCode`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ForgeProbeCode(String raw) {
  /// Reads the JSON form.
  factory ForgeProbeCode.fromJson(Object? json) => ForgeProbeCode(readString(json));

  /// `insecure_address`.
  static const insecureAddress = ForgeProbeCode('insecure_address');
  /// `missing_permission`.
  static const missingPermission = ForgeProbeCode('missing_permission');
  /// `no_token`.
  static const noToken = ForgeProbeCode('no_token');
  /// `not_found`.
  static const notFound = ForgeProbeCode('not_found');
  /// `other`.
  static const other = ForgeProbeCode('other');
  /// `rate_limited`.
  static const rateLimited = ForgeProbeCode('rate_limited');
  /// `server_error`.
  static const serverError = ForgeProbeCode('server_error');
  /// `token_refused`.
  static const tokenRefused = ForgeProbeCode('token_refused');
  /// `unreachable`.
  static const unreachable = ForgeProbeCode('unreachable');

  /// Every value this version knows.
  static const List<ForgeProbeCode> known = [insecureAddress, missingPermission, noToken, notFound, other, rateLimited, serverError, tokenRefused, unreachable];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `ForgeProbeReply`.
final class ForgeProbeReply {
  /// Creates the value from its fields.
  const ForgeProbeReply({
    this.check,
    this.code,
    this.problem,
    this.repositories,
    this.strictRefusal,
    this.visible,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ForgeProbeReply.fromJson(Object? json) {
    final object = readObject(json);
    return ForgeProbeReply(
      check: readOptional(object, 'check', ForgeProbeCheck.fromJson),
      code: readOptional(object, 'code', ForgeProbeCode.fromJson),
      problem: readOptional(object, 'problem', readString),
      repositories: readOptional(object, 'repositories', listOf(readString)),
      strictRefusal: readOptional(object, 'strictRefusal', readString),
      visible: readOptional(object, 'visible', readInt),
    );
  }

  /// `check`.
  final ForgeProbeCheck? check;

  /// `code`.
  final ForgeProbeCode? code;

  /// `problem`.
  final String? problem;

  /// `repositories`.
  final List<String>? repositories;

  /// `strictRefusal`.
  final String? strictRefusal;

  /// `visible`.
  final int? visible;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'check': ?check,
    'code': ?code,
    'problem': ?problem,
    'repositories': ?repositories,
    'strictRefusal': ?strictRefusal,
    'visible': ?visible,
  };
}

/// `ForgeProbeRequest`.
final class ForgeProbeRequest {
  /// Creates the value from its fields.
  const ForgeProbeRequest({
    this.allowInsecureHttp,
    required this.forge,
    this.instance,
    required this.name,
    this.scope,
    this.token,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ForgeProbeRequest.fromJson(Object? json) {
    final object = readObject(json);
    return ForgeProbeRequest(
      allowInsecureHttp: readOptional(object, 'allowInsecureHTTP', readBool),
      forge: readField(object, 'forge', ForgeId.fromJson),
      instance: readOptional(object, 'instance', readString),
      name: readField(object, 'name', readString),
      scope: readOptional(object, 'scope', readString),
      token: readOptional(object, 'token', readString),
    );
  }

  /// `allowInsecureHTTP`.
  final bool? allowInsecureHttp;

  /// `forge`.
  final ForgeId forge;

  /// `instance`.
  final String? instance;

  /// `name`.
  final String name;

  /// `scope`.
  final String? scope;

  /// `token`.
  final String? token;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'allowInsecureHTTP': ?allowInsecureHttp,
    'forge': forge,
    'instance': ?instance,
    'name': name,
    'scope': ?scope,
    'token': ?token,
  };
}

/// `ForgejoTokenReplaceRequest`.
final class ForgejoTokenReplaceRequest {
  /// Creates the value from its fields.
  const ForgejoTokenReplaceRequest({
    required this.token,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ForgejoTokenReplaceRequest.fromJson(Object? json) {
    final object = readObject(json);
    return ForgejoTokenReplaceRequest(
      token: readField(object, 'token', readString),
    );
  }

  /// `token`.
  final String token;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'token': token,
  };
}

/// `GiteaTokenReplaceRequest`.
final class GiteaTokenReplaceRequest {
  /// Creates the value from its fields.
  const GiteaTokenReplaceRequest({
    required this.token,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory GiteaTokenReplaceRequest.fromJson(Object? json) {
    final object = readObject(json);
    return GiteaTokenReplaceRequest(
      token: readField(object, 'token', readString),
    );
  }

  /// `token`.
  final String token;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'token': token,
  };
}

/// `HealingEvent`.
final class HealingEvent {
  /// Creates the value from its fields.
  const HealingEvent({
    required this.createdAt,
    required this.detail,
    this.explanation,
    required this.id,
    required this.outcome,
    this.remediation,
    required this.signal,
    required this.source,
    required this.updatedAt,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory HealingEvent.fromJson(Object? json) {
    final object = readObject(json);
    return HealingEvent(
      createdAt: readField(object, 'createdAt', ReferenceDate.fromJson),
      detail: readField(object, 'detail', readString),
      explanation: readOptional(object, 'explanation', readString),
      id: readField(object, 'id', readString),
      outcome: readField(object, 'outcome', HealingEventOutcome.fromJson),
      remediation: readOptional(object, 'remediation', Remediation.fromJson),
      signal: readField(object, 'signal', HealingSignal.fromJson),
      source: readField(object, 'source', HealingEventSource.fromJson),
      updatedAt: readField(object, 'updatedAt', ReferenceDate.fromJson),
    );
  }

  /// `createdAt`.
  final ReferenceDate createdAt;

  /// `detail`.
  final String detail;

  /// `explanation`.
  final String? explanation;

  /// `id`.
  final String id;

  /// `outcome`.
  final HealingEventOutcome outcome;

  /// `remediation`.
  final Remediation? remediation;

  /// `signal`.
  final HealingSignal signal;

  /// `source`.
  final HealingEventSource source;

  /// `updatedAt`.
  final ReferenceDate updatedAt;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'createdAt': createdAt,
    'detail': detail,
    'explanation': ?explanation,
    'id': id,
    'outcome': outcome,
    'remediation': ?remediation,
    'signal': signal,
    'source': source,
    'updatedAt': updatedAt,
  };
}

/// `HealingEventOutcome`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const HealingEventOutcome(String raw) {
  /// Reads the JSON form.
  factory HealingEventOutcome.fromJson(Object? json) => HealingEventOutcome(readString(json));

  /// `pending`.
  static const pending = HealingEventOutcome('pending');
  /// `running`.
  static const running = HealingEventOutcome('running');
  /// `succeeded`.
  static const succeeded = HealingEventOutcome('succeeded');
  /// `failed`.
  static const failed = HealingEventOutcome('failed');
  /// `surfaced`.
  static const surfaced = HealingEventOutcome('surfaced');
  /// `dismissed`.
  static const dismissed = HealingEventOutcome('dismissed');
  /// `resolved`.
  static const resolved = HealingEventOutcome('resolved');
  /// `expired`.
  static const expired = HealingEventOutcome('expired');

  /// Every value this version knows.
  static const List<HealingEventOutcome> known = [pending, running, succeeded, failed, surfaced, dismissed, resolved, expired];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `HealingEventRequest`.
final class HealingEventRequest {
  /// Creates the value from its fields.
  const HealingEventRequest({
    required this.id,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory HealingEventRequest.fromJson(Object? json) {
    final object = readObject(json);
    return HealingEventRequest(
      id: readField(object, 'id', readString),
    );
  }

  /// `id`.
  final String id;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'id': id,
  };
}

/// `HealingEventSource`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const HealingEventSource(String raw) {
  /// Reads the JSON form.
  factory HealingEventSource.fromJson(Object? json) => HealingEventSource(readString(json));

  /// `playbook`.
  static const playbook = HealingEventSource('playbook');
  /// `advisor`.
  static const advisor = HealingEventSource('advisor');

  /// Every value this version knows.
  static const List<HealingEventSource> known = [playbook, advisor];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `HealingSignal`.
final class HealingSignal {
  /// Creates the value from its fields.
  const HealingSignal({
    required this.detail,
    this.evidence,
    required this.kind,
    this.setupAction,
    this.subject,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory HealingSignal.fromJson(Object? json) {
    final object = readObject(json);
    return HealingSignal(
      detail: readField(object, 'detail', readString),
      evidence: readOptional(object, 'evidence', HealingSignalEvidence.fromJson),
      kind: readField(object, 'kind', HealingSignalKind.fromJson),
      setupAction: readOptional(object, 'setupAction', readString),
      subject: readOptional(object, 'subject', readString),
    );
  }

  /// `detail`.
  final String detail;

  /// `evidence`.
  final HealingSignalEvidence? evidence;

  /// `kind`.
  final HealingSignalKind kind;

  /// `setupAction`.
  final String? setupAction;

  /// `subject`.
  final String? subject;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'detail': detail,
    'evidence': ?evidence,
    'kind': kind,
    'setupAction': ?setupAction,
    'subject': ?subject,
  };
}

/// `HealingSignalEvidence`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const HealingSignalEvidence(String raw) {
  /// Reads the JSON form.
  factory HealingSignalEvidence.fromJson(Object? json) => HealingSignalEvidence(readString(json));

  /// `instance_stopped`.
  static const instanceStopped = HealingSignalEvidence('instance_stopped');
  /// `runtime_missing`.
  static const runtimeMissing = HealingSignalEvidence('runtime_missing');
  /// `runtime_broken`.
  static const runtimeBroken = HealingSignalEvidence('runtime_broken');
  /// `container_system_stopped`.
  static const containerSystemStopped = HealingSignalEvidence('container_system_stopped');
  /// `tart_killed_on_launch`.
  static const tartKilledOnLaunch = HealingSignalEvidence('tart_killed_on_launch');
  /// `tart_broken`.
  static const tartBroken = HealingSignalEvidence('tart_broken');
  /// `auth_rejected`.
  static const authRejected = HealingSignalEvidence('auth_rejected');

  /// Every value this version knows.
  static const List<HealingSignalEvidence> known = [instanceStopped, runtimeMissing, runtimeBroken, containerSystemStopped, tartKilledOnLaunch, tartBroken, authRejected];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `HealingSignalKind`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const HealingSignalKind(String raw) {
  /// Reads the JSON form.
  factory HealingSignalKind.fromJson(Object? json) => HealingSignalKind(readString(json));

  /// `instance_gone`.
  static const instanceGone = HealingSignalKind('instance_gone');
  /// `teardown_stuck`.
  static const teardownStuck = HealingSignalKind('teardown_stuck');
  /// `disk_pressure`.
  static const diskPressure = HealingSignalKind('disk_pressure');
  /// `spawn_failures`.
  static const spawnFailures = HealingSignalKind('spawn_failures');
  /// `account_detached`.
  static const accountDetached = HealingSignalKind('account_detached');
  /// `credentials`.
  static const credentials = HealingSignalKind('credentials');
  /// `queue_unreadable`.
  static const queueUnreadable = HealingSignalKind('queue_unreadable');
  /// `reconcile_failing`.
  static const reconcileFailing = HealingSignalKind('reconcile_failing');
  /// `setup_check`.
  static const setupCheck = HealingSignalKind('setup_check');
  /// `image_stale`.
  static const imageStale = HealingSignalKind('image_stale');
  /// `host_pressure`.
  static const hostPressure = HealingSignalKind('host_pressure');
  /// `fleet_idle`.
  static const fleetIdle = HealingSignalKind('fleet_idle');

  /// Every value this version knows.
  static const List<HealingSignalKind> known = [instanceGone, teardownStuck, diskPressure, spawnFailures, accountDetached, credentials, queueUnreadable, reconcileFailing, setupCheck, imageStale, hostPressure, fleetIdle];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `HealingSnapshot`.
final class HealingSnapshot {
  /// Creates the value from its fields.
  const HealingSnapshot({
    this.advisor,
    required this.automatic,
    required this.enabled,
    required this.events,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory HealingSnapshot.fromJson(Object? json) {
    final object = readObject(json);
    return HealingSnapshot(
      advisor: readOptional(object, 'advisor', readString),
      automatic: readField(object, 'automatic', readBool),
      enabled: readField(object, 'enabled', readBool),
      events: readField(object, 'events', listOf(HealingEvent.fromJson)),
    );
  }

  /// `advisor`.
  final String? advisor;

  /// `automatic`.
  final bool automatic;

  /// `enabled`.
  final bool enabled;

  /// `events`.
  final List<HealingEvent> events;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'advisor': ?advisor,
    'automatic': automatic,
    'enabled': enabled,
    'events': events,
  };
}

/// `HostInfoReply`.
final class HostInfoReply {
  /// Creates the value from its fields.
  const HostInfoReply({
    required this.chip,
    required this.cpus,
    required this.daemonVersion,
    required this.memoryGb,
    required this.name,
    required this.runtimes,
    required this.setupComplete,
    this.setupProblem,
    required this.system,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory HostInfoReply.fromJson(Object? json) {
    final object = readObject(json);
    return HostInfoReply(
      chip: readField(object, 'chip', readString),
      cpus: readField(object, 'cpus', readInt),
      daemonVersion: readField(object, 'daemonVersion', readString),
      memoryGb: readField(object, 'memoryGB', readInt),
      name: readField(object, 'name', readString),
      runtimes: readField(object, 'runtimes', listOf(RuntimeId.fromJson)),
      setupComplete: readField(object, 'setupComplete', readBool),
      setupProblem: readOptional(object, 'setupProblem', SetupProblem.fromJson),
      system: readField(object, 'system', HostInfoReplySystem.fromJson),
    );
  }

  /// `chip`.
  final String chip;

  /// `cpus`.
  final int cpus;

  /// `daemonVersion`.
  final String daemonVersion;

  /// `memoryGB`.
  final int memoryGb;

  /// `name`.
  final String name;

  /// `runtimes`.
  final List<RuntimeId> runtimes;

  /// `setupComplete`.
  final bool setupComplete;

  /// `setupProblem`.
  final SetupProblem? setupProblem;

  /// `system`.
  final HostInfoReplySystem system;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'chip': chip,
    'cpus': cpus,
    'daemonVersion': daemonVersion,
    'memoryGB': memoryGb,
    'name': name,
    'runtimes': runtimes,
    'setupComplete': setupComplete,
    'setupProblem': ?setupProblem,
    'system': system,
  };
}

/// `HostInfoReplySystem`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const HostInfoReplySystem(String raw) {
  /// Reads the JSON form.
  factory HostInfoReplySystem.fromJson(Object? json) => HostInfoReplySystem(readString(json));

  /// `linux`.
  static const linux = HostInfoReplySystem('linux');
  /// `macos`.
  static const macos = HostInfoReplySystem('macos');
  /// `windows`.
  static const windows = HostInfoReplySystem('windows');

  /// Every value this version knows.
  static const List<HostInfoReplySystem> known = [linux, macos, windows];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `HostUsage`.
final class HostUsage {
  /// Creates the value from its fields.
  const HostUsage({
    this.cpuPercent,
    required this.memoryTotalGb,
    required this.memoryUsedGb,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory HostUsage.fromJson(Object? json) {
    final object = readObject(json);
    return HostUsage(
      cpuPercent: readOptional(object, 'cpuPercent', readDouble),
      memoryTotalGb: readField(object, 'memoryTotalGB', readDouble),
      memoryUsedGb: readField(object, 'memoryUsedGB', readDouble),
    );
  }

  /// `cpuPercent`.
  final double? cpuPercent;

  /// `memoryTotalGB`.
  final double memoryTotalGb;

  /// `memoryUsedGB`.
  final double memoryUsedGb;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'cpuPercent': ?cpuPercent,
    'memoryTotalGB': memoryTotalGb,
    'memoryUsedGB': memoryUsedGb,
  };
}

/// `InstallChoice`.
final class InstallChoice {
  /// Creates the value from its fields.
  const InstallChoice({
    this.command,
    required this.detail,
    required this.id,
    this.manualUrl,
    required this.method,
    required this.needsHomebrew,
    required this.needsTerminal,
    required this.title,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory InstallChoice.fromJson(Object? json) {
    final object = readObject(json);
    return InstallChoice(
      command: readOptional(object, 'command', readString),
      detail: readField(object, 'detail', readString),
      id: readField(object, 'id', readString),
      manualUrl: readOptional(object, 'manualURL', readString),
      method: readField(object, 'method', readString),
      needsHomebrew: readField(object, 'needsHomebrew', readBool),
      needsTerminal: readField(object, 'needsTerminal', readBool),
      title: readField(object, 'title', readString),
    );
  }

  /// `command`.
  final String? command;

  /// `detail`.
  final String detail;

  /// `id`.
  final String id;

  /// `manualURL`.
  final String? manualUrl;

  /// `method`.
  final String method;

  /// `needsHomebrew`.
  final bool needsHomebrew;

  /// `needsTerminal`.
  final bool needsTerminal;

  /// `title`.
  final String title;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'command': ?command,
    'detail': detail,
    'id': id,
    'manualURL': ?manualUrl,
    'method': method,
    'needsHomebrew': needsHomebrew,
    'needsTerminal': needsTerminal,
    'title': title,
  };
}

/// `IsolationEngineCheck`.
final class IsolationEngineCheck {
  /// Creates the value from its fields.
  const IsolationEngineCheck({
    required this.detail,
    this.minimum,
    required this.name,
    required this.ok,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory IsolationEngineCheck.fromJson(Object? json) {
    final object = readObject(json);
    return IsolationEngineCheck(
      detail: readField(object, 'detail', readString),
      minimum: readOptional(object, 'minimum', readString),
      name: readField(object, 'name', readString),
      ok: readField(object, 'ok', readBool),
    );
  }

  /// `detail`.
  final String detail;

  /// `minimum`.
  final String? minimum;

  /// `name`.
  final String name;

  /// `ok`.
  final bool ok;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'detail': detail,
    'minimum': ?minimum,
    'name': name,
    'ok': ok,
  };
}

/// `IsolationProfile`.
final class IsolationProfile {
  /// Creates the value from its fields.
  const IsolationProfile({
    required this.hosts,
    required this.name,
    required this.opensSharedTemp,
    required this.unreadable,
    required this.writable,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory IsolationProfile.fromJson(Object? json) {
    final object = readObject(json);
    return IsolationProfile(
      hosts: readField(object, 'hosts', listOf(readString)),
      name: readField(object, 'name', readString),
      opensSharedTemp: readField(object, 'opensSharedTemp', readBool),
      unreadable: readField(object, 'unreadable', listOf(readString)),
      writable: readField(object, 'writable', listOf(readString)),
    );
  }

  /// `hosts`.
  final List<String> hosts;

  /// `name`.
  final String name;

  /// `opensSharedTemp`.
  final bool opensSharedTemp;

  /// `unreadable`.
  final List<String> unreadable;

  /// `writable`.
  final List<String> writable;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'hosts': hosts,
    'name': name,
    'opensSharedTemp': opensSharedTemp,
    'unreadable': unreadable,
    'writable': writable,
  };
}

/// `IsolationRefusalCode`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const IsolationRefusalCode(String raw) {
  /// Reads the JSON form.
  factory IsolationRefusalCode.fromJson(Object? json) => IsolationRefusalCode(readString(json));

  /// `privateServer`.
  static const privateServer = IsolationRefusalCode('privateServer');
  /// `sharedVirtualMachine`.
  static const sharedVirtualMachine = IsolationRefusalCode('sharedVirtualMachine');
  /// `noOneJobLimit`.
  static const noOneJobLimit = IsolationRefusalCode('noOneJobLimit');
  /// `outsideRunner`.
  static const outsideRunner = IsolationRefusalCode('outsideRunner');
  /// `widenedContainer`.
  static const widenedContainer = IsolationRefusalCode('widenedContainer');

  /// Every value this version knows.
  static const List<IsolationRefusalCode> known = [privateServer, sharedVirtualMachine, noOneJobLimit, outsideRunner, widenedContainer];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `IsolationRefusedAccount`.
final class IsolationRefusedAccount {
  /// Creates the value from its fields.
  const IsolationRefusedAccount({
    required this.code,
    required this.name,
    required this.reason,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory IsolationRefusedAccount.fromJson(Object? json) {
    final object = readObject(json);
    return IsolationRefusedAccount(
      code: readField(object, 'code', IsolationRefusalCode.fromJson),
      name: readField(object, 'name', readString),
      reason: readField(object, 'reason', readString),
    );
  }

  /// `code`.
  final IsolationRefusalCode code;

  /// `name`.
  final String name;

  /// `reason`.
  final String reason;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'code': code,
    'name': name,
    'reason': reason,
  };
}

/// `IsolationStatusReply`.
final class IsolationStatusReply {
  /// Creates the value from its fields.
  const IsolationStatusReply({
    this.accountRefusals,
    this.engine,
    this.engineInstallCommand,
    this.gvisorInstalled,
    this.ownUserAllowed,
    this.profiles,
    required this.refusedAccounts,
    this.users,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory IsolationStatusReply.fromJson(Object? json) {
    final object = readObject(json);
    return IsolationStatusReply(
      accountRefusals: readOptional(object, 'accountRefusals', listOf(IsolationRefusedAccount.fromJson)),
      engine: readOptional(object, 'engine', listOf(IsolationEngineCheck.fromJson)),
      engineInstallCommand: readOptional(object, 'engineInstallCommand', readString),
      gvisorInstalled: readOptional(object, 'gvisorInstalled', readBool),
      ownUserAllowed: readOptional(object, 'ownUserAllowed', readBool),
      profiles: readOptional(object, 'profiles', listOf(IsolationProfile.fromJson)),
      refusedAccounts: readField(object, 'refusedAccounts', listOf(readString)),
      users: readOptional(object, 'users', IsolationUsers.fromJson),
    );
  }

  /// `accountRefusals`.
  final List<IsolationRefusedAccount>? accountRefusals;

  /// `engine`.
  final List<IsolationEngineCheck>? engine;

  /// `engineInstallCommand`.
  final String? engineInstallCommand;

  /// `gvisorInstalled`.
  final bool? gvisorInstalled;

  /// `ownUserAllowed`.
  final bool? ownUserAllowed;

  /// `profiles`.
  final List<IsolationProfile>? profiles;

  /// `refusedAccounts`.
  final List<String> refusedAccounts;

  /// `users`.
  final IsolationUsers? users;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'accountRefusals': ?accountRefusals,
    'engine': ?engine,
    'engineInstallCommand': ?engineInstallCommand,
    'gvisorInstalled': ?gvisorInstalled,
    'ownUserAllowed': ?ownUserAllowed,
    'profiles': ?profiles,
    'refusedAccounts': refusedAccounts,
    'users': ?users,
  };
}

/// `IsolationUser`.
final class IsolationUser {
  /// Creates the value from its fields.
  const IsolationUser({
    required this.busy,
    required this.name,
    required this.uid,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory IsolationUser.fromJson(Object? json) {
    final object = readObject(json);
    return IsolationUser(
      busy: readField(object, 'busy', readBool),
      name: readField(object, 'name', readString),
      uid: readField(object, 'uid', readInt),
    );
  }

  /// `busy`.
  final bool busy;

  /// `name`.
  final String name;

  /// `uid`.
  final int uid;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'busy': busy,
    'name': name,
    'uid': uid,
  };
}

/// `IsolationUsers`.
final class IsolationUsers {
  /// Creates the value from its fields.
  const IsolationUsers({
    this.fix,
    required this.installed,
    required this.ok,
    this.perTaskUsers,
    required this.problems,
    required this.toolProblems,
    required this.users,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory IsolationUsers.fromJson(Object? json) {
    final object = readObject(json);
    return IsolationUsers(
      fix: readOptional(object, 'fix', readString),
      installed: readField(object, 'installed', readBool),
      ok: readField(object, 'ok', readBool),
      perTaskUsers: readOptional(object, 'perTaskUsers', readBool),
      problems: readField(object, 'problems', listOf(readString)),
      toolProblems: readField(object, 'toolProblems', listOf(readString)),
      users: readField(object, 'users', listOf(IsolationUser.fromJson)),
    );
  }

  /// `fix`.
  final String? fix;

  /// `installed`.
  final bool installed;

  /// `ok`.
  final bool ok;

  /// `perTaskUsers`.
  final bool? perTaskUsers;

  /// `problems`.
  final List<String> problems;

  /// `toolProblems`.
  final List<String> toolProblems;

  /// `users`.
  final List<IsolationUser> users;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'fix': ?fix,
    'installed': installed,
    'ok': ok,
    'perTaskUsers': ?perTaskUsers,
    'problems': problems,
    'toolProblems': toolProblems,
    'users': users,
  };
}

/// `JobCancelRequest`.
final class JobCancelRequest {
  /// Creates the value from its fields.
  const JobCancelRequest({
    required this.id,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory JobCancelRequest.fromJson(Object? json) {
    final object = readObject(json);
    return JobCancelRequest(
      id: readField(object, 'id', readString),
    );
  }

  /// `id`.
  final String id;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'id': id,
  };
}

/// `JobStartReply`.
final class JobStartReply {
  /// Creates the value from its fields.
  const JobStartReply({
    required this.id,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory JobStartReply.fromJson(Object? json) {
    final object = readObject(json);
    return JobStartReply(
      id: readField(object, 'id', readString),
    );
  }

  /// `id`.
  final String id;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'id': id,
  };
}

/// `JobStartRequest`.
final class JobStartRequest {
  /// Creates the value from its fields.
  const JobStartRequest({
    this.arguments,
    this.confirmation,
    this.fast,
    this.image,
    this.job,
    required this.kind,
    this.method,
    this.part,
    this.path,
    this.repository,
    this.runtime,
    this.save,
    this.scope,
    this.timeoutSeconds,
    this.use,
    this.video,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory JobStartRequest.fromJson(Object? json) {
    final object = readObject(json);
    return JobStartRequest(
      arguments: readOptional(object, 'arguments', listOf(readString)),
      confirmation: readOptional(object, 'confirmation', readString),
      fast: readOptional(object, 'fast', readBool),
      image: readOptional(object, 'image', readString),
      job: readOptional(object, 'job', readString),
      kind: readField(object, 'kind', MachineJobKind.fromJson),
      method: readOptional(object, 'method', readString),
      part: readOptional(object, 'part', SandboxPart.fromJson),
      path: readOptional(object, 'path', readString),
      repository: readOptional(object, 'repository', readString),
      runtime: readOptional(object, 'runtime', RuntimeId.fromJson),
      save: readOptional(object, 'save', LibrarySaveRequest.fromJson),
      scope: readOptional(object, 'scope', readString),
      timeoutSeconds: readOptional(object, 'timeoutSeconds', readInt),
      use: readOptional(object, 'use', LibraryUseRequest.fromJson),
      video: readOptional(object, 'video', readString),
    );
  }

  /// `arguments`.
  final List<String>? arguments;

  /// `confirmation`.
  final String? confirmation;

  /// `fast`.
  final bool? fast;

  /// `image`.
  final String? image;

  /// `job`.
  final String? job;

  /// `kind`.
  final MachineJobKind kind;

  /// `method`.
  final String? method;

  /// `part`.
  final SandboxPart? part;

  /// `path`.
  final String? path;

  /// `repository`.
  final String? repository;

  /// `runtime`.
  final RuntimeId? runtime;

  /// `save`.
  final LibrarySaveRequest? save;

  /// `scope`.
  final String? scope;

  /// `timeoutSeconds`.
  final int? timeoutSeconds;

  /// `use`.
  final LibraryUseRequest? use;

  /// `video`.
  final String? video;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'arguments': ?arguments,
    'confirmation': ?confirmation,
    'fast': ?fast,
    'image': ?image,
    'job': ?job,
    'kind': kind,
    'method': ?method,
    'part': ?part,
    'path': ?path,
    'repository': ?repository,
    'runtime': ?runtime,
    'save': ?save,
    'scope': ?scope,
    'timeoutSeconds': ?timeoutSeconds,
    'use': ?use,
    'video': ?video,
  };
}

/// `JobStatusReply`.
final class JobStatusReply {
  /// Creates the value from its fields.
  const JobStatusReply({
    this.command,
    required this.droppedLines,
    this.endedAt,
    required this.id,
    this.image,
    required this.kind,
    this.library,
    required this.lines,
    required this.nextLine,
    this.problem,
    this.runtime,
    required this.startedAt,
    required this.state,
    this.workflow,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory JobStatusReply.fromJson(Object? json) {
    final object = readObject(json);
    return JobStatusReply(
      command: readOptional(object, 'command', readString),
      droppedLines: readField(object, 'droppedLines', readInt),
      endedAt: readOptional(object, 'endedAt', Iso8601Date.fromJson),
      id: readField(object, 'id', readString),
      image: readOptional(object, 'image', readString),
      kind: readField(object, 'kind', MachineJobKind.fromJson),
      library: readOptional(object, 'library', LibraryJobStatus.fromJson),
      lines: readField(object, 'lines', listOf(readString)),
      nextLine: readField(object, 'nextLine', readInt),
      problem: readOptional(object, 'problem', readString),
      runtime: readOptional(object, 'runtime', RuntimeId.fromJson),
      startedAt: readField(object, 'startedAt', Iso8601Date.fromJson),
      state: readField(object, 'state', MachineJobState.fromJson),
      workflow: readOptional(object, 'workflow', WorkflowTestStatus.fromJson),
    );
  }

  /// `command`.
  final String? command;

  /// `droppedLines`.
  final int droppedLines;

  /// `endedAt`.
  final Iso8601Date? endedAt;

  /// `id`.
  final String id;

  /// `image`.
  final String? image;

  /// `kind`.
  final MachineJobKind kind;

  /// `library`.
  final LibraryJobStatus? library;

  /// `lines`.
  final List<String> lines;

  /// `nextLine`.
  final int nextLine;

  /// `problem`.
  final String? problem;

  /// `runtime`.
  final RuntimeId? runtime;

  /// `startedAt`.
  final Iso8601Date startedAt;

  /// `state`.
  final MachineJobState state;

  /// `workflow`.
  final WorkflowTestStatus? workflow;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'command': ?command,
    'droppedLines': droppedLines,
    'endedAt': ?endedAt,
    'id': id,
    'image': ?image,
    'kind': kind,
    'library': ?library,
    'lines': lines,
    'nextLine': nextLine,
    'problem': ?problem,
    'runtime': ?runtime,
    'startedAt': startedAt,
    'state': state,
    'workflow': ?workflow,
  };
}

/// `JobStatusRequest`.
final class JobStatusRequest {
  /// Creates the value from its fields.
  const JobStatusRequest({
    this.afterLine,
    this.id,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory JobStatusRequest.fromJson(Object? json) {
    final object = readObject(json);
    return JobStatusRequest(
      afterLine: readOptional(object, 'afterLine', readInt),
      id: readOptional(object, 'id', readString),
    );
  }

  /// `afterLine`.
  final int? afterLine;

  /// `id`.
  final String? id;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'afterLine': ?afterLine,
    'id': ?id,
  };
}

/// `LibraryAccount`.
final class LibraryAccount {
  /// Creates the value from its fields.
  const LibraryAccount({
    required this.name,
    required this.workspaces,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibraryAccount.fromJson(Object? json) {
    final object = readObject(json);
    return LibraryAccount(
      name: readField(object, 'name', readString),
      workspaces: readField(object, 'workspaces', listOf(LibraryWorkspace.fromJson)),
    );
  }

  /// `name`.
  final String name;

  /// `workspaces`.
  final List<LibraryWorkspace> workspaces;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'name': name,
    'workspaces': workspaces,
  };
}

/// `LibraryChange`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const LibraryChange(String raw) {
  /// Reads the JSON form.
  factory LibraryChange.fromJson(Object? json) => LibraryChange(readString(json));

  /// `add`.
  static const add = LibraryChange('add');
  /// `replace`.
  static const replace = LibraryChange('replace');
  /// `keep`.
  static const keep = LibraryChange('keep');
  /// `by_hand`.
  static const byHand = LibraryChange('by_hand');

  /// Every value this version knows.
  static const List<LibraryChange> known = [add, replace, keep, byHand];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `LibraryDeleteRequest`.
final class LibraryDeleteRequest {
  /// Creates the value from its fields.
  const LibraryDeleteRequest({
    this.imageOfVersion,
    required this.name,
    required this.workspace,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibraryDeleteRequest.fromJson(Object? json) {
    final object = readObject(json);
    return LibraryDeleteRequest(
      imageOfVersion: readOptional(object, 'imageOfVersion', readInt),
      name: readField(object, 'name', readString),
      workspace: readField(object, 'workspace', readString),
    );
  }

  /// `imageOfVersion`.
  final int? imageOfVersion;

  /// `name`.
  final String name;

  /// `workspace`.
  final String workspace;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'imageOfVersion': ?imageOfVersion,
    'name': name,
    'workspace': workspace,
  };
}

/// `LibraryEvent`.
final class LibraryEvent {
  /// Creates the value from its fields.
  const LibraryEvent({
    required this.action,
    this.at,
    required this.by,
    this.version,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibraryEvent.fromJson(Object? json) {
    final object = readObject(json);
    return LibraryEvent(
      action: readField(object, 'action', readString),
      at: readOptional(object, 'at', Iso8601Date.fromJson),
      by: readField(object, 'by', readString),
      version: readOptional(object, 'version', readInt),
    );
  }

  /// `action`.
  final String action;

  /// `at`.
  final Iso8601Date? at;

  /// `by`.
  final String by;

  /// `version`.
  final int? version;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'action': action,
    'at': ?at,
    'by': by,
    'version': ?version,
  };
}

/// `LibraryFinishedImage`.
final class LibraryFinishedImage {
  /// Creates the value from its fields.
  const LibraryFinishedImage({
    required this.platform,
    this.savedAt,
    required this.savedBy,
    required this.sizeBytes,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibraryFinishedImage.fromJson(Object? json) {
    final object = readObject(json);
    return LibraryFinishedImage(
      platform: readField(object, 'platform', readString),
      savedAt: readOptional(object, 'savedAt', Iso8601Date.fromJson),
      savedBy: readField(object, 'savedBy', readString),
      sizeBytes: readField(object, 'sizeBytes', readInt),
    );
  }

  /// `platform`.
  final String platform;

  /// `savedAt`.
  final Iso8601Date? savedAt;

  /// `savedBy`.
  final String savedBy;

  /// `sizeBytes`.
  final int sizeBytes;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'platform': platform,
    'savedAt': ?savedAt,
    'savedBy': savedBy,
    'sizeBytes': sizeBytes,
  };
}

/// `LibraryGuest`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const LibraryGuest(String raw) {
  /// Reads the JSON form.
  factory LibraryGuest.fromJson(Object? json) => LibraryGuest(readString(json));

  /// `macos`.
  static const macos = LibraryGuest('macos');
  /// `linux`.
  static const linux = LibraryGuest('linux');

  /// Every value this version knows.
  static const List<LibraryGuest> known = [macos, linux];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `LibraryImageReply`.
final class LibraryImageReply {
  /// Creates the value from its fields.
  const LibraryImageReply({
    this.activity,
    required this.content,
    required this.version,
    required this.versions,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibraryImageReply.fromJson(Object? json) {
    final object = readObject(json);
    return LibraryImageReply(
      activity: readOptional(object, 'activity', listOf(LibraryEvent.fromJson)),
      content: readField(object, 'content', LibraryRecipeContent.fromJson),
      version: readField(object, 'version', LibraryVersion.fromJson),
      versions: readField(object, 'versions', listOf(LibraryVersion.fromJson)),
    );
  }

  /// `activity`.
  final List<LibraryEvent>? activity;

  /// `content`.
  final LibraryRecipeContent content;

  /// `version`.
  final LibraryVersion version;

  /// `versions`.
  final List<LibraryVersion> versions;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'activity': ?activity,
    'content': content,
    'version': version,
    'versions': versions,
  };
}

/// `LibraryImageRequest`.
final class LibraryImageRequest {
  /// Creates the value from its fields.
  const LibraryImageRequest({
    required this.name,
    this.version,
    required this.workspace,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibraryImageRequest.fromJson(Object? json) {
    final object = readObject(json);
    return LibraryImageRequest(
      name: readField(object, 'name', readString),
      version: readOptional(object, 'version', readInt),
      workspace: readField(object, 'workspace', readString),
    );
  }

  /// `name`.
  final String name;

  /// `version`.
  final int? version;

  /// `workspace`.
  final String workspace;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'name': name,
    'version': ?version,
    'workspace': workspace,
  };
}

/// `LibraryImageSource`.
final class LibraryImageSource {
  /// Creates the value from its fields.
  const LibraryImageSource({
    this.name,
    required this.runtime,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibraryImageSource.fromJson(Object? json) {
    final object = readObject(json);
    return LibraryImageSource(
      name: readOptional(object, 'name', readString),
      runtime: readField(object, 'runtime', RuntimeId.fromJson),
    );
  }

  /// `name`.
  final String? name;

  /// `runtime`.
  final RuntimeId runtime;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'name': ?name,
    'runtime': runtime,
  };
}

/// `LibraryJobStatus`.
final class LibraryJobStatus {
  /// Creates the value from its fields.
  const LibraryJobStatus({
    this.doneBytes,
    this.phase,
    this.refusal,
    this.totalBytes,
    this.version,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibraryJobStatus.fromJson(Object? json) {
    final object = readObject(json);
    return LibraryJobStatus(
      doneBytes: readOptional(object, 'doneBytes', readInt),
      phase: readOptional(object, 'phase', LibraryPhase.fromJson),
      refusal: readOptional(object, 'refusal', LibraryRefusal.fromJson),
      totalBytes: readOptional(object, 'totalBytes', readInt),
      version: readOptional(object, 'version', readInt),
    );
  }

  /// `doneBytes`.
  final int? doneBytes;

  /// `phase`.
  final LibraryPhase? phase;

  /// `refusal`.
  final LibraryRefusal? refusal;

  /// `totalBytes`.
  final int? totalBytes;

  /// `version`.
  final int? version;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'doneBytes': ?doneBytes,
    'phase': ?phase,
    'refusal': ?refusal,
    'totalBytes': ?totalBytes,
    'version': ?version,
  };
}

/// `LibraryLocalImage`.
final class LibraryLocalImage {
  /// Creates the value from its fields.
  const LibraryLocalImage({
    this.guest,
    required this.hasScript,
    required this.name,
    this.problem,
    this.recipe,
    required this.source,
    required this.state,
    required this.tools,
    this.version,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibraryLocalImage.fromJson(Object? json) {
    final object = readObject(json);
    return LibraryLocalImage(
      guest: readOptional(object, 'guest', LibraryGuest.fromJson),
      hasScript: readField(object, 'hasScript', readBool),
      name: readField(object, 'name', readString),
      problem: readOptional(object, 'problem', readString),
      recipe: readOptional(object, 'recipe', readString),
      source: readField(object, 'source', LibraryImageSource.fromJson),
      state: readField(object, 'state', LibraryRecipeState.fromJson),
      tools: readField(object, 'tools', readInt),
      version: readOptional(object, 'version', readInt),
    );
  }

  /// `guest`.
  final LibraryGuest? guest;

  /// `hasScript`.
  final bool hasScript;

  /// `name`.
  final String name;

  /// `problem`.
  final String? problem;

  /// `recipe`.
  final String? recipe;

  /// `source`.
  final LibraryImageSource source;

  /// `state`.
  final LibraryRecipeState state;

  /// `tools`.
  final int tools;

  /// `version`.
  final int? version;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'guest': ?guest,
    'hasScript': hasScript,
    'name': name,
    'problem': ?problem,
    'recipe': ?recipe,
    'source': source,
    'state': state,
    'tools': tools,
    'version': ?version,
  };
}

/// `LibraryPhase`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const LibraryPhase(String raw) {
  /// Reads the JSON form.
  factory LibraryPhase.fromJson(Object? json) => LibraryPhase(readString(json));

  /// `reading`.
  static const reading = LibraryPhase('reading');
  /// `checking`.
  static const checking = LibraryPhase('checking');
  /// `uploading`.
  static const uploading = LibraryPhase('uploading');
  /// `downloading`.
  static const downloading = LibraryPhase('downloading');
  /// `loading`.
  static const loading = LibraryPhase('loading');
  /// `building`.
  static const building = LibraryPhase('building');

  /// Every value this version knows.
  static const List<LibraryPhase> known = [reading, checking, uploading, downloading, loading, building];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `LibraryRecipe`.
final class LibraryRecipe {
  /// Creates the value from its fields.
  const LibraryRecipe({
    required this.guest,
    this.image,
    this.localVersion,
    required this.name,
    this.problem,
    required this.runtime,
    this.savedAt,
    required this.savedBy,
    required this.state,
    required this.version,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibraryRecipe.fromJson(Object? json) {
    final object = readObject(json);
    return LibraryRecipe(
      guest: readField(object, 'guest', LibraryGuest.fromJson),
      image: readOptional(object, 'image', LibraryFinishedImage.fromJson),
      localVersion: readOptional(object, 'localVersion', readInt),
      name: readField(object, 'name', readString),
      problem: readOptional(object, 'problem', readString),
      runtime: readField(object, 'runtime', RuntimeId.fromJson),
      savedAt: readOptional(object, 'savedAt', Iso8601Date.fromJson),
      savedBy: readField(object, 'savedBy', readString),
      state: readField(object, 'state', LibraryRecipeState.fromJson),
      version: readField(object, 'version', readInt),
    );
  }

  /// `guest`.
  final LibraryGuest guest;

  /// `image`.
  final LibraryFinishedImage? image;

  /// `localVersion`.
  final int? localVersion;

  /// `name`.
  final String name;

  /// `problem`.
  final String? problem;

  /// `runtime`.
  final RuntimeId runtime;

  /// `savedAt`.
  final Iso8601Date? savedAt;

  /// `savedBy`.
  final String savedBy;

  /// `state`.
  final LibraryRecipeState state;

  /// `version`.
  final int version;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'guest': guest,
    'image': ?image,
    'localVersion': ?localVersion,
    'name': name,
    'problem': ?problem,
    'runtime': runtime,
    'savedAt': ?savedAt,
    'savedBy': savedBy,
    'state': state,
    'version': version,
  };
}

/// `LibraryRecipeContent`.
final class LibraryRecipeContent {
  /// Creates the value from its fields.
  const LibraryRecipeContent({
    required this.base,
    required this.dockerInside,
    required this.guest,
    required this.isPinned,
    required this.labels,
    this.platform,
    required this.runtime,
    this.script,
    required this.tools,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibraryRecipeContent.fromJson(Object? json) {
    final object = readObject(json);
    return LibraryRecipeContent(
      base: readField(object, 'base', readString),
      dockerInside: readField(object, 'dockerInside', readBool),
      guest: readField(object, 'guest', LibraryGuest.fromJson),
      isPinned: readField(object, 'isPinned', readBool),
      labels: readField(object, 'labels', listOf(readString)),
      platform: readOptional(object, 'platform', readString),
      runtime: readField(object, 'runtime', RuntimeId.fromJson),
      script: readOptional(object, 'script', readString),
      tools: readField(object, 'tools', listOf(readString)),
    );
  }

  /// `base`.
  final String base;

  /// `dockerInside`.
  final bool dockerInside;

  /// `guest`.
  final LibraryGuest guest;

  /// `isPinned`.
  final bool isPinned;

  /// `labels`.
  final List<String> labels;

  /// `platform`.
  final String? platform;

  /// `runtime`.
  final RuntimeId runtime;

  /// `script`.
  final String? script;

  /// `tools`.
  final List<String> tools;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'base': base,
    'dockerInside': dockerInside,
    'guest': guest,
    'isPinned': isPinned,
    'labels': labels,
    'platform': ?platform,
    'runtime': runtime,
    'script': ?script,
    'tools': tools,
  };
}

/// `LibraryRecipeState`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const LibraryRecipeState(String raw) {
  /// Reads the JSON form.
  factory LibraryRecipeState.fromJson(Object? json) => LibraryRecipeState(readString(json));

  /// `absent`.
  static const absent = LibraryRecipeState('absent');
  /// `current`.
  static const current = LibraryRecipeState('current');
  /// `outdated`.
  static const outdated = LibraryRecipeState('outdated');
  /// `changed`.
  static const changed = LibraryRecipeState('changed');

  /// Every value this version knows.
  static const List<LibraryRecipeState> known = [absent, current, outdated, changed];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `LibraryRefusal`.
final class LibraryRefusal {
  /// Creates the value from its fields.
  const LibraryRefusal({
    required this.findings,
    this.latestVersion,
    required this.reason,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibraryRefusal.fromJson(Object? json) {
    final object = readObject(json);
    return LibraryRefusal(
      findings: readField(object, 'findings', listOf(readString)),
      latestVersion: readOptional(object, 'latestVersion', readInt),
      reason: readField(object, 'reason', LibraryRefusalReason.fromJson),
    );
  }

  /// `findings`.
  final List<String> findings;

  /// `latestVersion`.
  final int? latestVersion;

  /// `reason`.
  final LibraryRefusalReason reason;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'findings': findings,
    'latestVersion': ?latestVersion,
    'reason': reason,
  };
}

/// `LibraryRefusalReason`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const LibraryRefusalReason(String raw) {
  /// Reads the JSON form.
  factory LibraryRefusalReason.fromJson(Object? json) => LibraryRefusalReason(readString(json));

  /// `secrets`.
  static const secrets = LibraryRefusalReason('secrets');
  /// `apple_software`.
  static const appleSoftware = LibraryRefusalReason('apple_software');
  /// `conflict`.
  static const conflict = LibraryRefusalReason('conflict');
  /// `storage_full`.
  static const storageFull = LibraryRefusalReason('storage_full');
  /// `changed`.
  static const changed = LibraryRefusalReason('changed');

  /// Every value this version knows.
  static const List<LibraryRefusalReason> known = [secrets, appleSoftware, conflict, storageFull, changed];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `LibraryReply`.
final class LibraryReply {
  /// Creates the value from its fields.
  const LibraryReply({
    this.account,
    required this.images,
    this.problem,
    required this.recipes,
    required this.server,
    required this.signedIn,
    this.usage,
    this.workspace,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibraryReply.fromJson(Object? json) {
    final object = readObject(json);
    return LibraryReply(
      account: readOptional(object, 'account', LibraryAccount.fromJson),
      images: readField(object, 'images', listOf(LibraryLocalImage.fromJson)),
      problem: readOptional(object, 'problem', readString),
      recipes: readField(object, 'recipes', listOf(LibraryRecipe.fromJson)),
      server: readField(object, 'server', readString),
      signedIn: readField(object, 'signedIn', readBool),
      usage: readOptional(object, 'usage', LibraryUsage.fromJson),
      workspace: readOptional(object, 'workspace', readString),
    );
  }

  /// `account`.
  final LibraryAccount? account;

  /// `images`.
  final List<LibraryLocalImage> images;

  /// `problem`.
  final String? problem;

  /// `recipes`.
  final List<LibraryRecipe> recipes;

  /// `server`.
  final String server;

  /// `signedIn`.
  final bool signedIn;

  /// `usage`.
  final LibraryUsage? usage;

  /// `workspace`.
  final String? workspace;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'account': ?account,
    'images': images,
    'problem': ?problem,
    'recipes': recipes,
    'server': server,
    'signedIn': signedIn,
    'usage': ?usage,
    'workspace': ?workspace,
  };
}

/// `LibraryRequest`.
final class LibraryRequest {
  /// Creates the value from its fields.
  const LibraryRequest({
    this.workspace,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibraryRequest.fromJson(Object? json) {
    final object = readObject(json);
    return LibraryRequest(
      workspace: readOptional(object, 'workspace', readString),
    );
  }

  /// `workspace`.
  final String? workspace;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'workspace': ?workspace,
  };
}

/// `LibrarySavePlanReply`.
final class LibrarySavePlanReply {
  /// Creates the value from its fields.
  const LibrarySavePlanReply({
    required this.canUpload,
    required this.content,
    required this.image,
    required this.notes,
    required this.secrets,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibrarySavePlanReply.fromJson(Object? json) {
    final object = readObject(json);
    return LibrarySavePlanReply(
      canUpload: readField(object, 'canUpload', readBool),
      content: readField(object, 'content', LibraryRecipeContent.fromJson),
      image: readField(object, 'image', readString),
      notes: readField(object, 'notes', listOf(readString)),
      secrets: readField(object, 'secrets', listOf(readString)),
    );
  }

  /// `canUpload`.
  final bool canUpload;

  /// `content`.
  final LibraryRecipeContent content;

  /// `image`.
  final String image;

  /// `notes`.
  final List<String> notes;

  /// `secrets`.
  final List<String> secrets;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'canUpload': canUpload,
    'content': content,
    'image': image,
    'notes': notes,
    'secrets': secrets,
  };
}

/// `LibrarySavePlanRequest`.
final class LibrarySavePlanRequest {
  /// Creates the value from its fields.
  const LibrarySavePlanRequest({
    this.guest,
    required this.source,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibrarySavePlanRequest.fromJson(Object? json) {
    final object = readObject(json);
    return LibrarySavePlanRequest(
      guest: readOptional(object, 'guest', LibraryGuest.fromJson),
      source: readField(object, 'source', LibraryImageSource.fromJson),
    );
  }

  /// `guest`.
  final LibraryGuest? guest;

  /// `source`.
  final LibraryImageSource source;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'guest': ?guest,
    'source': source,
  };
}

/// `LibrarySaveRequest`.
final class LibrarySaveRequest {
  /// Creates the value from its fields.
  const LibrarySaveRequest({
    required this.allowSecrets,
    required this.force,
    this.guest,
    required this.name,
    required this.source,
    required this.withImage,
    required this.workspace,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibrarySaveRequest.fromJson(Object? json) {
    final object = readObject(json);
    return LibrarySaveRequest(
      allowSecrets: readField(object, 'allowSecrets', readBool),
      force: readField(object, 'force', readBool),
      guest: readOptional(object, 'guest', LibraryGuest.fromJson),
      name: readField(object, 'name', readString),
      source: readField(object, 'source', LibraryImageSource.fromJson),
      withImage: readField(object, 'withImage', readBool),
      workspace: readField(object, 'workspace', readString),
    );
  }

  /// `allowSecrets`.
  final bool allowSecrets;

  /// `force`.
  final bool force;

  /// `guest`.
  final LibraryGuest? guest;

  /// `name`.
  final String name;

  /// `source`.
  final LibraryImageSource source;

  /// `withImage`.
  final bool withImage;

  /// `workspace`.
  final String workspace;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'allowSecrets': allowSecrets,
    'force': force,
    'guest': ?guest,
    'name': name,
    'source': source,
    'withImage': withImage,
    'workspace': workspace,
  };
}

/// `LibrarySignInReply`.
final class LibrarySignInReply {
  /// Creates the value from its fields.
  const LibrarySignInReply({
    required this.code,
    required this.page,
    required this.seconds,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibrarySignInReply.fromJson(Object? json) {
    final object = readObject(json);
    return LibrarySignInReply(
      code: readField(object, 'code', readString),
      page: readField(object, 'page', readString),
      seconds: readField(object, 'seconds', readInt),
    );
  }

  /// `code`.
  final String code;

  /// `page`.
  final String page;

  /// `seconds`.
  final int seconds;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'code': code,
    'page': page,
    'seconds': seconds,
  };
}

/// `LibrarySignInState`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const LibrarySignInState(String raw) {
  /// Reads the JSON form.
  factory LibrarySignInState.fromJson(Object? json) => LibrarySignInState(readString(json));

  /// `idle`.
  static const idle = LibrarySignInState('idle');
  /// `waiting`.
  static const waiting = LibrarySignInState('waiting');
  /// `signed_in`.
  static const signedIn = LibrarySignInState('signed_in');
  /// `failed`.
  static const failed = LibrarySignInState('failed');

  /// Every value this version knows.
  static const List<LibrarySignInState> known = [idle, waiting, signedIn, failed];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `LibrarySignInStatusReply`.
final class LibrarySignInStatusReply {
  /// Creates the value from its fields.
  const LibrarySignInStatusReply({
    this.problem,
    required this.state,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibrarySignInStatusReply.fromJson(Object? json) {
    final object = readObject(json);
    return LibrarySignInStatusReply(
      problem: readOptional(object, 'problem', readString),
      state: readField(object, 'state', LibrarySignInState.fromJson),
    );
  }

  /// `problem`.
  final String? problem;

  /// `state`.
  final LibrarySignInState state;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'problem': ?problem,
    'state': state,
  };
}

/// `LibrarySignOutReply`.
final class LibrarySignOutReply {
  /// Creates the value from its fields.
  const LibrarySignOutReply({
    this.warning,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibrarySignOutReply.fromJson(Object? json) {
    final object = readObject(json);
    return LibrarySignOutReply(
      warning: readOptional(object, 'warning', readString),
    );
  }

  /// `warning`.
  final String? warning;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'warning': ?warning,
  };
}

/// `LibraryUsage`.
final class LibraryUsage {
  /// Creates the value from its fields.
  const LibraryUsage({
    required this.limitBytes,
    required this.usedBytes,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibraryUsage.fromJson(Object? json) {
    final object = readObject(json);
    return LibraryUsage(
      limitBytes: readField(object, 'limitBytes', readInt),
      usedBytes: readField(object, 'usedBytes', readInt),
    );
  }

  /// `limitBytes`.
  final int limitBytes;

  /// `usedBytes`.
  final int usedBytes;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'limitBytes': limitBytes,
    'usedBytes': usedBytes,
  };
}

/// `LibraryUsePlanReply`.
final class LibraryUsePlanReply {
  /// Creates the value from its fields.
  const LibraryUsePlanReply({
    required this.config,
    required this.configFile,
    this.configText,
    required this.confirmation,
    required this.content,
    required this.entry,
    required this.image,
    this.imageChange,
    required this.notes,
    this.script,
    this.scriptFile,
    required this.version,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibraryUsePlanReply.fromJson(Object? json) {
    final object = readObject(json);
    return LibraryUsePlanReply(
      config: readField(object, 'config', LibraryChange.fromJson),
      configFile: readField(object, 'configFile', readString),
      configText: readOptional(object, 'configText', readString),
      confirmation: readField(object, 'confirmation', readString),
      content: readField(object, 'content', LibraryRecipeContent.fromJson),
      entry: readField(object, 'entry', readString),
      image: readField(object, 'image', readString),
      imageChange: readOptional(object, 'imageChange', LibraryChange.fromJson),
      notes: readField(object, 'notes', listOf(readString)),
      script: readOptional(object, 'script', LibraryChange.fromJson),
      scriptFile: readOptional(object, 'scriptFile', readString),
      version: readField(object, 'version', LibraryVersion.fromJson),
    );
  }

  /// `config`.
  final LibraryChange config;

  /// `configFile`.
  final String configFile;

  /// `configText`.
  final String? configText;

  /// `confirmation`.
  final String confirmation;

  /// `content`.
  final LibraryRecipeContent content;

  /// `entry`.
  final String entry;

  /// `image`.
  final String image;

  /// `imageChange`.
  final LibraryChange? imageChange;

  /// `notes`.
  final List<String> notes;

  /// `script`.
  final LibraryChange? script;

  /// `scriptFile`.
  final String? scriptFile;

  /// `version`.
  final LibraryVersion version;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'config': config,
    'configFile': configFile,
    'configText': ?configText,
    'confirmation': confirmation,
    'content': content,
    'entry': entry,
    'image': image,
    'imageChange': ?imageChange,
    'notes': notes,
    'script': ?script,
    'scriptFile': ?scriptFile,
    'version': version,
  };
}

/// `LibraryUsePlanRequest`.
final class LibraryUsePlanRequest {
  /// Creates the value from its fields.
  const LibraryUsePlanRequest({
    required this.download,
    this.localName,
    required this.name,
    this.version,
    required this.workspace,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibraryUsePlanRequest.fromJson(Object? json) {
    final object = readObject(json);
    return LibraryUsePlanRequest(
      download: readField(object, 'download', readBool),
      localName: readOptional(object, 'localName', readString),
      name: readField(object, 'name', readString),
      version: readOptional(object, 'version', readInt),
      workspace: readField(object, 'workspace', readString),
    );
  }

  /// `download`.
  final bool download;

  /// `localName`.
  final String? localName;

  /// `name`.
  final String name;

  /// `version`.
  final int? version;

  /// `workspace`.
  final String workspace;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'download': download,
    'localName': ?localName,
    'name': name,
    'version': ?version,
    'workspace': workspace,
  };
}

/// `LibraryUseRequest`.
final class LibraryUseRequest {
  /// Creates the value from its fields.
  const LibraryUseRequest({
    required this.build,
    required this.confirmation,
    required this.download,
    this.localName,
    required this.name,
    required this.version,
    required this.workspace,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibraryUseRequest.fromJson(Object? json) {
    final object = readObject(json);
    return LibraryUseRequest(
      build: readField(object, 'build', readBool),
      confirmation: readField(object, 'confirmation', readString),
      download: readField(object, 'download', readBool),
      localName: readOptional(object, 'localName', readString),
      name: readField(object, 'name', readString),
      version: readField(object, 'version', readInt),
      workspace: readField(object, 'workspace', readString),
    );
  }

  /// `build`.
  final bool build;

  /// `confirmation`.
  final String confirmation;

  /// `download`.
  final bool download;

  /// `localName`.
  final String? localName;

  /// `name`.
  final String name;

  /// `version`.
  final int version;

  /// `workspace`.
  final String workspace;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'build': build,
    'confirmation': confirmation,
    'download': download,
    'localName': ?localName,
    'name': name,
    'version': version,
    'workspace': workspace,
  };
}

/// `LibraryVersion`.
final class LibraryVersion {
  /// Creates the value from its fields.
  const LibraryVersion({
    this.image,
    this.savedAt,
    required this.savedBy,
    required this.version,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibraryVersion.fromJson(Object? json) {
    final object = readObject(json);
    return LibraryVersion(
      image: readOptional(object, 'image', LibraryFinishedImage.fromJson),
      savedAt: readOptional(object, 'savedAt', Iso8601Date.fromJson),
      savedBy: readField(object, 'savedBy', readString),
      version: readField(object, 'version', readInt),
    );
  }

  /// `image`.
  final LibraryFinishedImage? image;

  /// `savedAt`.
  final Iso8601Date? savedAt;

  /// `savedBy`.
  final String savedBy;

  /// `version`.
  final int version;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'image': ?image,
    'savedAt': ?savedAt,
    'savedBy': savedBy,
    'version': version,
  };
}

/// `LibraryWorkspace`.
final class LibraryWorkspace {
  /// Creates the value from its fields.
  const LibraryWorkspace({
    required this.id,
    this.name,
    required this.role,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LibraryWorkspace.fromJson(Object? json) {
    final object = readObject(json);
    return LibraryWorkspace(
      id: readField(object, 'id', readString),
      name: readOptional(object, 'name', readString),
      role: readField(object, 'role', readString),
    );
  }

  /// `id`.
  final String id;

  /// `name`.
  final String? name;

  /// `role`.
  final String role;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'id': id,
    'name': ?name,
    'role': role,
  };
}

/// `LogEntries`.
typedef LogEntries = List<LogEntry>;

/// `LogEntry`.
final class LogEntry {
  /// Creates the value from its fields.
  const LogEntry({
    required this.component,
    required this.level,
    required this.message,
    required this.seq,
    required this.timestamp,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory LogEntry.fromJson(Object? json) {
    final object = readObject(json);
    return LogEntry(
      component: readField(object, 'component', readString),
      level: readField(object, 'level', readString),
      message: readField(object, 'message', readString),
      seq: readField(object, 'seq', readInt),
      timestamp: readField(object, 'timestamp', ReferenceDate.fromJson),
    );
  }

  /// `component`.
  final String component;

  /// `level`.
  final String level;

  /// `message`.
  final String message;

  /// `seq`.
  final int seq;

  /// `timestamp`.
  final ReferenceDate timestamp;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'component': component,
    'level': level,
    'message': message,
    'seq': seq,
    'timestamp': timestamp,
  };
}

/// `MachineJobKind`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const MachineJobKind(String raw) {
  /// Reads the JSON form.
  factory MachineJobKind.fromJson(Object? json) => MachineJobKind(readString(json));

  /// `install`.
  static const install = MachineJobKind('install');
  /// `start_container_service`.
  static const startContainerService = MachineJobKind('start_container_service');
  /// `prepare_image`.
  static const prepareImage = MachineJobKind('prepare_image');
  /// `install_sandbox`.
  static const installSandbox = MachineJobKind('install_sandbox');
  /// `run_command`.
  static const runCommand = MachineJobKind('run_command');
  /// `reset`.
  static const reset = MachineJobKind('reset');
  /// `test_workflow`.
  static const testWorkflow = MachineJobKind('test_workflow');
  /// `make_video`.
  static const makeVideo = MachineJobKind('make_video');
  /// `use_library_image`.
  static const useLibraryImage = MachineJobKind('use_library_image');
  /// `save_library_image`.
  static const saveLibraryImage = MachineJobKind('save_library_image');
  /// `benchmark`.
  static const benchmark = MachineJobKind('benchmark');

  /// Every value this version knows.
  static const List<MachineJobKind> known = [install, startContainerService, prepareImage, installSandbox, runCommand, reset, testWorkflow, makeVideo, useLibraryImage, saveLibraryImage, benchmark];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `MachineJobState`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const MachineJobState(String raw) {
  /// Reads the JSON form.
  factory MachineJobState.fromJson(Object? json) => MachineJobState(readString(json));

  /// `running`.
  static const running = MachineJobState('running');
  /// `succeeded`.
  static const succeeded = MachineJobState('succeeded');
  /// `failed`.
  static const failed = MachineJobState('failed');
  /// `cancelled`.
  static const cancelled = MachineJobState('cancelled');

  /// Every value this version knows.
  static const List<MachineJobState> known = [running, succeeded, failed, cancelled];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `PinImageReply`.
final class PinImageReply {
  /// Creates the value from its fields.
  const PinImageReply({
    required this.message,
    required this.reference,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory PinImageReply.fromJson(Object? json) {
    final object = readObject(json);
    return PinImageReply(
      message: readField(object, 'message', readString),
      reference: readField(object, 'reference', readString),
    );
  }

  /// `message`.
  final String message;

  /// `reference`.
  final String reference;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'message': message,
    'reference': reference,
  };
}

/// `PinImageRequest`.
final class PinImageRequest {
  /// Creates the value from its fields.
  const PinImageRequest({
    required this.reference,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory PinImageRequest.fromJson(Object? json) {
    final object = readObject(json);
    return PinImageRequest(
      reference: readField(object, 'reference', readString),
    );
  }

  /// `reference`.
  final String reference;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'reference': reference,
  };
}

/// `PingReply`.
final class PingReply {
  /// Creates the value from its fields.
  const PingReply({
    this.capabilities,
    required this.pong,
    this.protocol,
    this.version,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory PingReply.fromJson(Object? json) {
    final object = readObject(json);
    return PingReply(
      capabilities: readOptional(object, 'capabilities', listOf(readString)),
      pong: readField(object, 'pong', readBool),
      protocol: readOptional(object, 'protocol', readInt),
      version: readOptional(object, 'version', readString),
    );
  }

  /// `capabilities`.
  final List<String>? capabilities;

  /// `pong`.
  final bool pong;

  /// `protocol`.
  final int? protocol;

  /// `version`.
  final String? version;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'capabilities': ?capabilities,
    'pong': pong,
    'protocol': ?protocol,
    'version': ?version,
  };
}

/// `PipelineDetail`.
final class PipelineDetail {
  /// Creates the value from its fields.
  const PipelineDetail({
    required this.fetchedAt,
    required this.forge,
    required this.granularity,
    required this.jobs,
    this.ref,
    this.repository,
    this.sha,
    this.startedAt,
    required this.state,
    required this.title,
    this.url,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory PipelineDetail.fromJson(Object? json) {
    final object = readObject(json);
    return PipelineDetail(
      fetchedAt: readField(object, 'fetchedAt', ReferenceDate.fromJson),
      forge: readField(object, 'forge', ForgeId.fromJson),
      granularity: readField(object, 'granularity', PipelineGranularity.fromJson),
      jobs: readField(object, 'jobs', listOf(PipelineJob.fromJson)),
      ref: readOptional(object, 'ref', readString),
      repository: readOptional(object, 'repository', readString),
      sha: readOptional(object, 'sha', readString),
      startedAt: readOptional(object, 'startedAt', ReferenceDate.fromJson),
      state: readField(object, 'state', PipelineStepState.fromJson),
      title: readField(object, 'title', readString),
      url: readOptional(object, 'url', readString),
    );
  }

  /// `fetchedAt`.
  final ReferenceDate fetchedAt;

  /// `forge`.
  final ForgeId forge;

  /// `granularity`.
  final PipelineGranularity granularity;

  /// `jobs`.
  final List<PipelineJob> jobs;

  /// `ref`.
  final String? ref;

  /// `repository`.
  final String? repository;

  /// `sha`.
  final String? sha;

  /// `startedAt`.
  final ReferenceDate? startedAt;

  /// `state`.
  final PipelineStepState state;

  /// `title`.
  final String title;

  /// `url`.
  final String? url;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'fetchedAt': fetchedAt,
    'forge': forge,
    'granularity': granularity,
    'jobs': jobs,
    'ref': ?ref,
    'repository': ?repository,
    'sha': ?sha,
    'startedAt': ?startedAt,
    'state': state,
    'title': title,
    'url': ?url,
  };
}

/// `PipelineGranularity`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const PipelineGranularity(String raw) {
  /// Reads the JSON form.
  factory PipelineGranularity.fromJson(Object? json) => PipelineGranularity(readString(json));

  /// `step`.
  static const step = PipelineGranularity('step');
  /// `job`.
  static const job = PipelineGranularity('job');

  /// Every value this version knows.
  static const List<PipelineGranularity> known = [step, job];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `PipelineJob`.
final class PipelineJob {
  /// Creates the value from its fields.
  const PipelineJob({
    this.estimatedDurationSeconds,
    this.finishedAt,
    required this.id,
    required this.isCurrent,
    this.logRef,
    required this.name,
    this.runnerName,
    this.startedAt,
    required this.state,
    required this.steps,
    this.url,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory PipelineJob.fromJson(Object? json) {
    final object = readObject(json);
    return PipelineJob(
      estimatedDurationSeconds: readOptional(object, 'estimatedDurationSeconds', readDouble),
      finishedAt: readOptional(object, 'finishedAt', ReferenceDate.fromJson),
      id: readField(object, 'id', readString),
      isCurrent: readField(object, 'isCurrent', readBool),
      logRef: readOptional(object, 'logRef', readString),
      name: readField(object, 'name', readString),
      runnerName: readOptional(object, 'runnerName', readString),
      startedAt: readOptional(object, 'startedAt', ReferenceDate.fromJson),
      state: readField(object, 'state', PipelineStepState.fromJson),
      steps: readField(object, 'steps', listOf(PipelineStep.fromJson)),
      url: readOptional(object, 'url', readString),
    );
  }

  /// `estimatedDurationSeconds`.
  final double? estimatedDurationSeconds;

  /// `finishedAt`.
  final ReferenceDate? finishedAt;

  /// `id`.
  final String id;

  /// `isCurrent`.
  final bool isCurrent;

  /// `logRef`.
  final String? logRef;

  /// `name`.
  final String name;

  /// `runnerName`.
  final String? runnerName;

  /// `startedAt`.
  final ReferenceDate? startedAt;

  /// `state`.
  final PipelineStepState state;

  /// `steps`.
  final List<PipelineStep> steps;

  /// `url`.
  final String? url;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'estimatedDurationSeconds': ?estimatedDurationSeconds,
    'finishedAt': ?finishedAt,
    'id': id,
    'isCurrent': isCurrent,
    'logRef': ?logRef,
    'name': name,
    'runnerName': ?runnerName,
    'startedAt': ?startedAt,
    'state': state,
    'steps': steps,
    'url': ?url,
  };
}

/// `PipelineLog`.
final class PipelineLog {
  /// Creates the value from its fields.
  const PipelineLog({
    required this.fetchedAt,
    required this.scope,
    required this.text,
    required this.truncated,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory PipelineLog.fromJson(Object? json) {
    final object = readObject(json);
    return PipelineLog(
      fetchedAt: readField(object, 'fetchedAt', ReferenceDate.fromJson),
      scope: readField(object, 'scope', PipelineLogScope.fromJson),
      text: readField(object, 'text', readString),
      truncated: readField(object, 'truncated', readBool),
    );
  }

  /// `fetchedAt`.
  final ReferenceDate fetchedAt;

  /// `scope`.
  final PipelineLogScope scope;

  /// `text`.
  final String text;

  /// `truncated`.
  final bool truncated;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'fetchedAt': fetchedAt,
    'scope': scope,
    'text': text,
    'truncated': truncated,
  };
}

/// `PipelineLogRequest`.
final class PipelineLogRequest {
  /// Creates the value from its fields.
  const PipelineLogRequest({
    required this.id,
    required this.jobId,
    this.stepIndex,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory PipelineLogRequest.fromJson(Object? json) {
    final object = readObject(json);
    return PipelineLogRequest(
      id: readField(object, 'id', readString),
      jobId: readField(object, 'jobID', readString),
      stepIndex: readOptional(object, 'stepIndex', readInt),
    );
  }

  /// `id`.
  final String id;

  /// `jobID`.
  final String jobId;

  /// `stepIndex`.
  final int? stepIndex;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'id': id,
    'jobID': jobId,
    'stepIndex': ?stepIndex,
  };
}

/// `PipelineLogScope`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const PipelineLogScope(String raw) {
  /// Reads the JSON form.
  factory PipelineLogScope.fromJson(Object? json) => PipelineLogScope(readString(json));

  /// `step`.
  static const step = PipelineLogScope('step');
  /// `job`.
  static const job = PipelineLogScope('job');

  /// Every value this version knows.
  static const List<PipelineLogScope> known = [step, job];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `PipelineStep`.
final class PipelineStep {
  /// Creates the value from its fields.
  const PipelineStep({
    this.estimatedDurationSeconds,
    this.finishedAt,
    this.logRef,
    required this.name,
    this.startedAt,
    required this.state,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory PipelineStep.fromJson(Object? json) {
    final object = readObject(json);
    return PipelineStep(
      estimatedDurationSeconds: readOptional(object, 'estimatedDurationSeconds', readDouble),
      finishedAt: readOptional(object, 'finishedAt', ReferenceDate.fromJson),
      logRef: readOptional(object, 'logRef', readString),
      name: readField(object, 'name', readString),
      startedAt: readOptional(object, 'startedAt', ReferenceDate.fromJson),
      state: readField(object, 'state', PipelineStepState.fromJson),
    );
  }

  /// `estimatedDurationSeconds`.
  final double? estimatedDurationSeconds;

  /// `finishedAt`.
  final ReferenceDate? finishedAt;

  /// `logRef`.
  final String? logRef;

  /// `name`.
  final String name;

  /// `startedAt`.
  final ReferenceDate? startedAt;

  /// `state`.
  final PipelineStepState state;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'estimatedDurationSeconds': ?estimatedDurationSeconds,
    'finishedAt': ?finishedAt,
    'logRef': ?logRef,
    'name': name,
    'startedAt': ?startedAt,
    'state': state,
  };
}

/// `PipelineStepState`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const PipelineStepState(String raw) {
  /// Reads the JSON form.
  factory PipelineStepState.fromJson(Object? json) => PipelineStepState(readString(json));

  /// `pending`.
  static const pending = PipelineStepState('pending');
  /// `running`.
  static const running = PipelineStepState('running');
  /// `succeeded`.
  static const succeeded = PipelineStepState('succeeded');
  /// `failed`.
  static const failed = PipelineStepState('failed');
  /// `skipped`.
  static const skipped = PipelineStepState('skipped');
  /// `cancelled`.
  static const cancelled = PipelineStepState('cancelled');

  /// Every value this version knows.
  static const List<PipelineStepState> known = [pending, running, succeeded, failed, skipped, cancelled];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `QueueClearETA`.
final class QueueClearEta {
  /// Creates the value from its fields.
  const QueueClearEta({
    this.confidence,
    required this.effectiveJobCapacity,
    this.estimatedClearSeconds,
    this.jobEstimates,
    this.medianDurationSeconds,
    required this.queueDepth,
    required this.samples,
    this.typicalDurationSeconds,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory QueueClearEta.fromJson(Object? json) {
    final object = readObject(json);
    return QueueClearEta(
      confidence: readOptional(object, 'confidence', EtaConfidence.fromJson),
      effectiveJobCapacity: readField(object, 'effectiveJobCapacity', readInt),
      estimatedClearSeconds: readOptional(object, 'estimatedClearSeconds', readDouble),
      jobEstimates: readOptional(object, 'jobEstimates', listOf(QueueJobEta.fromJson)),
      medianDurationSeconds: readOptional(object, 'medianDurationSeconds', readDouble),
      queueDepth: readField(object, 'queueDepth', readInt),
      samples: readField(object, 'samples', readInt),
      typicalDurationSeconds: readOptional(object, 'typicalDurationSeconds', readDouble),
    );
  }

  /// `confidence`.
  final EtaConfidence? confidence;

  /// `effectiveJobCapacity`.
  final int effectiveJobCapacity;

  /// `estimatedClearSeconds`.
  final double? estimatedClearSeconds;

  /// `jobEstimates`.
  final List<QueueJobEta>? jobEstimates;

  /// `medianDurationSeconds`.
  final double? medianDurationSeconds;

  /// `queueDepth`.
  final int queueDepth;

  /// `samples`.
  final int samples;

  /// `typicalDurationSeconds`.
  final double? typicalDurationSeconds;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'confidence': ?confidence,
    'effectiveJobCapacity': effectiveJobCapacity,
    'estimatedClearSeconds': ?estimatedClearSeconds,
    'jobEstimates': ?jobEstimates,
    'medianDurationSeconds': ?medianDurationSeconds,
    'queueDepth': queueDepth,
    'samples': samples,
    'typicalDurationSeconds': ?typicalDurationSeconds,
  };
}

/// `QueueJobETA`.
final class QueueJobEta {
  /// Creates the value from its fields.
  const QueueJobEta({
    this.estimatedFinishSeconds,
    this.id,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory QueueJobEta.fromJson(Object? json) {
    final object = readObject(json);
    return QueueJobEta(
      estimatedFinishSeconds: readOptional(object, 'estimatedFinishSeconds', readDouble),
      id: readOptional(object, 'id', readString),
    );
  }

  /// `estimatedFinishSeconds`.
  final double? estimatedFinishSeconds;

  /// `id`.
  final String? id;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'estimatedFinishSeconds': ?estimatedFinishSeconds,
    'id': ?id,
  };
}

/// `QueuedJobRequest`.
final class QueuedJobRequest {
  /// Creates the value from its fields.
  const QueuedJobRequest({
    required this.id,
    this.index,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory QueuedJobRequest.fromJson(Object? json) {
    final object = readObject(json);
    return QueuedJobRequest(
      id: readField(object, 'id', readString),
      index: readOptional(object, 'index', readInt),
    );
  }

  /// `id`.
  final String id;

  /// `index`.
  final int? index;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'id': id,
    'index': ?index,
  };
}

/// `RPCMethod`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const RpcMethod(String raw) {
  /// Reads the JSON form.
  factory RpcMethod.fromJson(Object? json) => RpcMethod(readString(json));

  /// `status`.
  static const status = RpcMethod('status');
  /// `start`.
  static const start = RpcMethod('start');
  /// `stop`.
  static const stop = RpcMethod('stop');
  /// `pause`.
  static const pause = RpcMethod('pause');
  /// `resume`.
  static const resume = RpcMethod('resume');
  /// `drain`.
  static const drain = RpcMethod('drain');
  /// `undrain`.
  static const undrain = RpcMethod('undrain');
  /// `cancel_tasks`.
  static const cancelTasks = RpcMethod('cancel_tasks');
  /// `delete_vm`.
  static const deleteVm = RpcMethod('delete_vm');
  /// `pipeline_detail`.
  static const pipelineDetail = RpcMethod('pipeline_detail');
  /// `pipeline_log`.
  static const pipelineLog = RpcMethod('pipeline_log');
  /// `requeue_queued_jobs`.
  static const requeueQueuedJobs = RpcMethod('requeue_queued_jobs');
  /// `skip_queued_jobs`.
  static const skipQueuedJobs = RpcMethod('skip_queued_jobs');
  /// `pin_queued_job`.
  static const pinQueuedJob = RpcMethod('pin_queued_job');
  /// `unpin_queued_job`.
  static const unpinQueuedJob = RpcMethod('unpin_queued_job');
  /// `replace_token`.
  static const replaceToken = RpcMethod('replace_token');
  /// `replace_gitea_token`.
  static const replaceGiteaToken = RpcMethod('replace_gitea_token');
  /// `replace_forgejo_token`.
  static const replaceForgejoToken = RpcMethod('replace_forgejo_token');
  /// `replace_account_token`.
  static const replaceAccountToken = RpcMethod('replace_account_token');
  /// `reload_config`.
  static const reloadConfig = RpcMethod('reload_config');
  /// `logs`.
  static const logs = RpcMethod('logs');
  /// `ping`.
  static const ping = RpcMethod('ping');
  /// `bench_start`.
  static const benchStart = RpcMethod('bench_start');
  /// `bench_status`.
  static const benchStatus = RpcMethod('bench_status');
  /// `bench_cancel`.
  static const benchCancel = RpcMethod('bench_cancel');
  /// `healing_status`.
  static const healingStatus = RpcMethod('healing_status');
  /// `healing_approve`.
  static const healingApprove = RpcMethod('healing_approve');
  /// `healing_dismiss`.
  static const healingDismiss = RpcMethod('healing_dismiss');
  /// `telemetry_status`.
  static const telemetryStatus = RpcMethod('telemetry_status');
  /// `eta_status`.
  static const etaStatus = RpcMethod('eta_status');
  /// `eta_clear`.
  static const etaClear = RpcMethod('eta_clear');
  /// `eta_rebuild`.
  static const etaRebuild = RpcMethod('eta_rebuild');
  /// `alerts_test`.
  static const alertsTest = RpcMethod('alerts_test');
  /// `allow_own_user_sandbox`.
  static const allowOwnUserSandbox = RpcMethod('allow_own_user_sandbox');
  /// `bench_report`.
  static const benchReport = RpcMethod('bench_report');
  /// `bench_reports`.
  static const benchReports = RpcMethod('bench_reports');
  /// `config_edit`.
  static const configEdit = RpcMethod('config_edit');
  /// `config_get`.
  static const configGet = RpcMethod('config_get');
  /// `config_validate`.
  static const configValidate = RpcMethod('config_validate');
  /// `container_delete`.
  static const containerDelete = RpcMethod('container_delete');
  /// `container_restart`.
  static const containerRestart = RpcMethod('container_restart');
  /// `container_start`.
  static const containerStart = RpcMethod('container_start');
  /// `container_stop`.
  static const containerStop = RpcMethod('container_stop');
  /// `containers_list`.
  static const containersList = RpcMethod('containers_list');
  /// `credential_delete`.
  static const credentialDelete = RpcMethod('credential_delete');
  /// `credential_repair`.
  static const credentialRepair = RpcMethod('credential_repair');
  /// `credential_set`.
  static const credentialSet = RpcMethod('credential_set');
  /// `credential_status`.
  static const credentialStatus = RpcMethod('credential_status');
  /// `doctor`.
  static const doctor = RpcMethod('doctor');
  /// `forge_probe`.
  static const forgeProbe = RpcMethod('forge_probe');
  /// `host_info`.
  static const hostInfo = RpcMethod('host_info');
  /// `isolation_status`.
  static const isolationStatus = RpcMethod('isolation_status');
  /// `job_cancel`.
  static const jobCancel = RpcMethod('job_cancel');
  /// `job_start`.
  static const jobStart = RpcMethod('job_start');
  /// `job_status`.
  static const jobStatus = RpcMethod('job_status');
  /// `library`.
  static const library = RpcMethod('library');
  /// `library_delete`.
  static const libraryDelete = RpcMethod('library_delete');
  /// `library_image`.
  static const libraryImage = RpcMethod('library_image');
  /// `library_save_plan`.
  static const librarySavePlan = RpcMethod('library_save_plan');
  /// `library_sign_in`.
  static const librarySignIn = RpcMethod('library_sign_in');
  /// `library_sign_in_cancel`.
  static const librarySignInCancel = RpcMethod('library_sign_in_cancel');
  /// `library_sign_in_status`.
  static const librarySignInStatus = RpcMethod('library_sign_in_status');
  /// `library_sign_out`.
  static const librarySignOut = RpcMethod('library_sign_out');
  /// `library_use_plan`.
  static const libraryUsePlan = RpcMethod('library_use_plan');
  /// `pin_image`.
  static const pinImage = RpcMethod('pin_image');
  /// `runtimes_status`.
  static const runtimesStatus = RpcMethod('runtimes_status');
  /// `setup_status`.
  static const setupStatus = RpcMethod('setup_status');
  /// `shutdown`.
  static const shutdown = RpcMethod('shutdown');
  /// `task_analyze`.
  static const taskAnalyze = RpcMethod('task_analyze');
  /// `task_cancel`.
  static const taskCancel = RpcMethod('task_cancel');
  /// `task_check`.
  static const taskCheck = RpcMethod('task_check');
  /// `task_check_report`.
  static const taskCheckReport = RpcMethod('task_check_report');
  /// `task_detail`.
  static const taskDetail = RpcMethod('task_detail');
  /// `task_list`.
  static const taskList = RpcMethod('task_list');
  /// `task_log`.
  static const taskLog = RpcMethod('task_log');
  /// `task_preview`.
  static const taskPreview = RpcMethod('task_preview');
  /// `task_run`.
  static const taskRun = RpcMethod('task_run');
  /// `task_save`.
  static const taskSave = RpcMethod('task_save');
  /// `task_set_enabled`.
  static const taskSetEnabled = RpcMethod('task_set_enabled');
  /// `toolchains_inspect`.
  static const toolchainsInspect = RpcMethod('toolchains_inspect');
  /// `toolchains_overview`.
  static const toolchainsOverview = RpcMethod('toolchains_overview');
  /// `video_create`.
  static const videoCreate = RpcMethod('video_create');
  /// `video_music_add`.
  static const videoMusicAdd = RpcMethod('video_music_add');
  /// `video_music_search`.
  static const videoMusicSearch = RpcMethod('video_music_search');
  /// `video_projects`.
  static const videoProjects = RpcMethod('video_projects');
  /// `volume_delete`.
  static const volumeDelete = RpcMethod('volume_delete');
  /// `workflow_read`.
  static const workflowRead = RpcMethod('workflow_read');

  /// Every value this version knows.
  static const List<RpcMethod> known = [status, start, stop, pause, resume, drain, undrain, cancelTasks, deleteVm, pipelineDetail, pipelineLog, requeueQueuedJobs, skipQueuedJobs, pinQueuedJob, unpinQueuedJob, replaceToken, replaceGiteaToken, replaceForgejoToken, replaceAccountToken, reloadConfig, logs, ping, benchStart, benchStatus, benchCancel, healingStatus, healingApprove, healingDismiss, telemetryStatus, etaStatus, etaClear, etaRebuild, alertsTest, allowOwnUserSandbox, benchReport, benchReports, configEdit, configGet, configValidate, containerDelete, containerRestart, containerStart, containerStop, containersList, credentialDelete, credentialRepair, credentialSet, credentialStatus, doctor, forgeProbe, hostInfo, isolationStatus, jobCancel, jobStart, jobStatus, library, libraryDelete, libraryImage, librarySavePlan, librarySignIn, librarySignInCancel, librarySignInStatus, librarySignOut, libraryUsePlan, pinImage, runtimesStatus, setupStatus, shutdown, taskAnalyze, taskCancel, taskCheck, taskCheckReport, taskDetail, taskList, taskLog, taskPreview, taskRun, taskSave, taskSetEnabled, toolchainsInspect, toolchainsOverview, videoCreate, videoMusicAdd, videoMusicSearch, videoProjects, volumeDelete, workflowRead];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `RPCRequest`.
final class RpcRequest {
  /// Creates the value from its fields.
  const RpcRequest({
    required this.id,
    required this.method,
    this.payload,
    this.withoutCommands,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory RpcRequest.fromJson(Object? json) {
    final object = readObject(json);
    return RpcRequest(
      id: readField(object, 'id', readInt),
      method: readField(object, 'method', RpcMethod.fromJson),
      payload: readOptional(object, 'payload', Base64Json.fromJson),
      withoutCommands: readOptional(object, 'withoutCommands', readBool),
    );
  }

  /// `id`.
  final int id;

  /// `method`.
  final RpcMethod method;

  /// `payload`.
  final Base64Json? payload;

  /// `withoutCommands`.
  final bool? withoutCommands;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'id': id,
    'method': method,
    'payload': ?payload,
    'withoutCommands': ?withoutCommands,
  };
}

/// `RPCResponse`.
final class RpcResponse {
  /// Creates the value from its fields.
  const RpcResponse({
    this.error,
    required this.id,
    required this.ok,
    this.payload,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory RpcResponse.fromJson(Object? json) {
    final object = readObject(json);
    return RpcResponse(
      error: readOptional(object, 'error', readString),
      id: readField(object, 'id', readInt),
      ok: readField(object, 'ok', readBool),
      payload: readOptional(object, 'payload', Base64Json.fromJson),
    );
  }

  /// `error`.
  final String? error;

  /// `id`.
  final int id;

  /// `ok`.
  final bool ok;

  /// `payload`.
  final Base64Json? payload;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'error': ?error,
    'id': id,
    'ok': ok,
    'payload': ?payload,
  };
}

/// `Remediation`.
final class Remediation {
  /// Creates the value from its fields.
  const Remediation({
    required this.kind,
    this.subject,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory Remediation.fromJson(Object? json) {
    final object = readObject(json);
    return Remediation(
      kind: readField(object, 'kind', RemediationKind.fromJson),
      subject: readOptional(object, 'subject', readString),
    );
  }

  /// `kind`.
  final RemediationKind kind;

  /// `subject`.
  final String? subject;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'kind': kind,
    'subject': ?subject,
  };
}

/// `RemediationKind`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const RemediationKind(String raw) {
  /// Reads the JSON form.
  factory RemediationKind.fromJson(Object? json) => RemediationKind(readString(json));

  /// `recycle_instance`.
  static const recycleInstance = RemediationKind('recycle_instance');
  /// `retry_forge_attach`.
  static const retryForgeAttach = RemediationKind('retry_forge_attach');
  /// `prune_toolchain_cache`.
  static const pruneToolchainCache = RemediationKind('prune_toolchain_cache');
  /// `prune_tart_cache`.
  static const pruneTartCache = RemediationKind('prune_tart_cache');
  /// `start_container_system`.
  static const startContainerSystem = RemediationKind('start_container_system');
  /// `prune_images`.
  static const pruneImages = RemediationKind('prune_images');
  /// `repair_runtime`.
  static const repairRuntime = RemediationKind('repair_runtime');
  /// `repair_tart`.
  static const repairTart = RemediationKind('repair_tart');
  /// `replace_token`.
  static const replaceToken = RemediationKind('replace_token');
  /// `prepare_image`.
  static const prepareImage = RemediationKind('prepare_image');
  /// `inspect_instance`.
  static const inspectInstance = RemediationKind('inspect_instance');
  /// `review_setup`.
  static const reviewSetup = RemediationKind('review_setup');
  /// `update_image`.
  static const updateImage = RemediationKind('update_image');
  /// `reclaim_idle_instances`.
  static const reclaimIdleInstances = RemediationKind('reclaim_idle_instances');

  /// Every value this version knows.
  static const List<RemediationKind> known = [recycleInstance, retryForgeAttach, pruneToolchainCache, pruneTartCache, startContainerSystem, pruneImages, repairRuntime, repairTart, replaceToken, prepareImage, inspectInstance, reviewSetup, updateImage, reclaimIdleInstances];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `ResourceUsage`.
final class ResourceUsage {
  /// Creates the value from its fields.
  const ResourceUsage({
    this.cpuPercent,
    this.diskUsedGb,
    this.memoryLimitMb,
    this.memoryUsedMb,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ResourceUsage.fromJson(Object? json) {
    final object = readObject(json);
    return ResourceUsage(
      cpuPercent: readOptional(object, 'cpuPercent', readDouble),
      diskUsedGb: readOptional(object, 'diskUsedGB', readInt),
      memoryLimitMb: readOptional(object, 'memoryLimitMB', readInt),
      memoryUsedMb: readOptional(object, 'memoryUsedMB', readInt),
    );
  }

  /// `cpuPercent`.
  final double? cpuPercent;

  /// `diskUsedGB`.
  final int? diskUsedGb;

  /// `memoryLimitMB`.
  final int? memoryLimitMb;

  /// `memoryUsedMB`.
  final int? memoryUsedMb;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'cpuPercent': ?cpuPercent,
    'diskUsedGB': ?diskUsedGb,
    'memoryLimitMB': ?memoryLimitMb,
    'memoryUsedMB': ?memoryUsedMb,
  };
}

/// `RunnerImage`.
final class RunnerImage {
  /// Creates the value from its fields.
  const RunnerImage({
    required this.name,
    this.problem,
    required this.state,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory RunnerImage.fromJson(Object? json) {
    final object = readObject(json);
    return RunnerImage(
      name: readField(object, 'name', readString),
      problem: readOptional(object, 'problem', readString),
      state: readField(object, 'state', RunnerImageState.fromJson),
    );
  }

  /// `name`.
  final String name;

  /// `problem`.
  final String? problem;

  /// `state`.
  final RunnerImageState state;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'name': name,
    'problem': ?problem,
    'state': state,
  };
}

/// `RunnerImageState`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const RunnerImageState(String raw) {
  /// Reads the JSON form.
  factory RunnerImageState.fromJson(Object? json) => RunnerImageState(readString(json));

  /// `missing`.
  static const missing = RunnerImageState('missing');
  /// `ready`.
  static const ready = RunnerImageState('ready');
  /// `unclear`.
  static const unclear = RunnerImageState('unclear');

  /// Every value this version knows.
  static const List<RunnerImageState> known = [missing, ready, unclear];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `RunningJobETA`.
final class RunningJobEta {
  /// Creates the value from its fields.
  const RunningJobEta({
    this.estimatedRemainingSeconds,
    required this.runner,
    required this.vm,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory RunningJobEta.fromJson(Object? json) {
    final object = readObject(json);
    return RunningJobEta(
      estimatedRemainingSeconds: readOptional(object, 'estimatedRemainingSeconds', readDouble),
      runner: readField(object, 'runner', readString),
      vm: readField(object, 'vm', readString),
    );
  }

  /// `estimatedRemainingSeconds`.
  final double? estimatedRemainingSeconds;

  /// `runner`.
  final String runner;

  /// `vm`.
  final String vm;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'estimatedRemainingSeconds': ?estimatedRemainingSeconds,
    'runner': runner,
    'vm': vm,
  };
}

/// `RunningJobStamp`.
final class RunningJobStamp {
  /// Creates the value from its fields.
  const RunningJobStamp({
    this.enqueuedAt,
    required this.job,
    this.repo,
    required this.runner,
    this.startedAt,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory RunningJobStamp.fromJson(Object? json) {
    final object = readObject(json);
    return RunningJobStamp(
      enqueuedAt: readOptional(object, 'enqueuedAt', ReferenceDate.fromJson),
      job: readField(object, 'job', readString),
      repo: readOptional(object, 'repo', readString),
      runner: readField(object, 'runner', readString),
      startedAt: readOptional(object, 'startedAt', ReferenceDate.fromJson),
    );
  }

  /// `enqueuedAt`.
  final ReferenceDate? enqueuedAt;

  /// `job`.
  final String job;

  /// `repo`.
  final String? repo;

  /// `runner`.
  final String runner;

  /// `startedAt`.
  final ReferenceDate? startedAt;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'enqueuedAt': ?enqueuedAt,
    'job': job,
    'repo': ?repo,
    'runner': runner,
    'startedAt': ?startedAt,
  };
}

/// `RuntimeID`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const RuntimeId(String raw) {
  /// Reads the JSON form.
  factory RuntimeId.fromJson(Object? json) => RuntimeId(readString(json));

  /// `tart`.
  static const tart = RuntimeId('tart');
  /// `appleContainer`.
  static const appleContainer = RuntimeId('appleContainer');
  /// `docker`.
  static const docker = RuntimeId('docker');
  /// `host`.
  static const host = RuntimeId('host');

  /// Every value this version knows.
  static const List<RuntimeId> known = [tart, appleContainer, docker, host];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `RuntimeToolHealth`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const RuntimeToolHealth(String raw) {
  /// Reads the JSON form.
  factory RuntimeToolHealth.fromJson(Object? json) => RuntimeToolHealth(readString(json));

  /// `ready`.
  static const ready = RuntimeToolHealth('ready');
  /// `missing`.
  static const missing = RuntimeToolHealth('missing');
  /// `broken`.
  static const broken = RuntimeToolHealth('broken');

  /// Every value this version knows.
  static const List<RuntimeToolHealth> known = [ready, missing, broken];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `RuntimeToolStatus`.
final class RuntimeToolStatus {
  /// Creates the value from its fields.
  const RuntimeToolStatus({
    this.appPath,
    this.blocked,
    this.builtImages,
    required this.health,
    required this.image,
    required this.installOptions,
    required this.labels,
    this.path,
    this.problem,
    required this.runtime,
    this.source,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory RuntimeToolStatus.fromJson(Object? json) {
    final object = readObject(json);
    return RuntimeToolStatus(
      appPath: readOptional(object, 'appPath', readString),
      blocked: readOptional(object, 'blocked', readString),
      builtImages: readOptional(object, 'builtImages', listOf(readString)),
      health: readField(object, 'health', RuntimeToolHealth.fromJson),
      image: readField(object, 'image', RunnerImage.fromJson),
      installOptions: readField(object, 'installOptions', listOf(InstallChoice.fromJson)),
      labels: readField(object, 'labels', listOf(readString)),
      path: readOptional(object, 'path', readString),
      problem: readOptional(object, 'problem', readString),
      runtime: readField(object, 'runtime', RuntimeId.fromJson),
      source: readOptional(object, 'source', readString),
    );
  }

  /// `appPath`.
  final String? appPath;

  /// `blocked`.
  final String? blocked;

  /// `builtImages`.
  final List<String>? builtImages;

  /// `health`.
  final RuntimeToolHealth health;

  /// `image`.
  final RunnerImage image;

  /// `installOptions`.
  final List<InstallChoice> installOptions;

  /// `labels`.
  final List<String> labels;

  /// `path`.
  final String? path;

  /// `problem`.
  final String? problem;

  /// `runtime`.
  final RuntimeId runtime;

  /// `source`.
  final String? source;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'appPath': ?appPath,
    'blocked': ?blocked,
    'builtImages': ?builtImages,
    'health': health,
    'image': image,
    'installOptions': installOptions,
    'labels': labels,
    'path': ?path,
    'problem': ?problem,
    'runtime': runtime,
    'source': ?source,
  };
}

/// `RuntimesStatusReply`.
final class RuntimesStatusReply {
  /// Creates the value from its fields.
  const RuntimesStatusReply({
    required this.homebrew,
    required this.tools,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory RuntimesStatusReply.fromJson(Object? json) {
    final object = readObject(json);
    return RuntimesStatusReply(
      homebrew: readField(object, 'homebrew', readBool),
      tools: readField(object, 'tools', listOf(RuntimeToolStatus.fromJson)),
    );
  }

  /// `homebrew`.
  final bool homebrew;

  /// `tools`.
  final List<RuntimeToolStatus> tools;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'homebrew': homebrew,
    'tools': tools,
  };
}

/// `SandboxPart`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const SandboxPart(String raw) {
  /// Reads the JSON form.
  factory SandboxPart.fromJson(Object? json) => SandboxPart(readString(json));

  /// `engine`.
  static const engine = SandboxPart('engine');
  /// `users`.
  static const users = SandboxPart('users');

  /// Every value this version knows.
  static const List<SandboxPart> known = [engine, users];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `SetupProblem`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const SetupProblem(String raw) {
  /// Reads the JSON form.
  factory SetupProblem.fromJson(Object? json) => SetupProblem(readString(json));

  /// `config_missing`.
  static const configMissing = SetupProblem('config_missing');
  /// `no_accounts`.
  static const noAccounts = SetupProblem('no_accounts');
  /// `config_invalid`.
  static const configInvalid = SetupProblem('config_invalid');
  /// `unsupported`.
  static const unsupported = SetupProblem('unsupported');
  /// `no_token`.
  static const noToken = SetupProblem('no_token');
  /// `other`.
  static const other = SetupProblem('other');

  /// Every value this version knows.
  static const List<SetupProblem> known = [configMissing, noAccounts, configInvalid, unsupported, noToken, other];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `SetupStatusReply`.
final class SetupStatusReply {
  /// Creates the value from its fields.
  const SetupStatusReply({
    required this.homebrew,
    required this.tools,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory SetupStatusReply.fromJson(Object? json) {
    final object = readObject(json);
    return SetupStatusReply(
      homebrew: readField(object, 'homebrew', readBool),
      tools: readField(object, 'tools', listOf(SetupToolStatus.fromJson)),
    );
  }

  /// `homebrew`.
  final bool homebrew;

  /// `tools`.
  final List<SetupToolStatus> tools;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'homebrew': homebrew,
    'tools': tools,
  };
}

/// `SetupToolState`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const SetupToolState(String raw) {
  /// Reads the JSON form.
  factory SetupToolState.fromJson(Object? json) => SetupToolState(readString(json));

  /// `missing`.
  static const missing = SetupToolState('missing');
  /// `stopped`.
  static const stopped = SetupToolState('stopped');
  /// `installed`.
  static const installed = SetupToolState('installed');
  /// `unsupported`.
  static const unsupported = SetupToolState('unsupported');

  /// Every value this version knows.
  static const List<SetupToolState> known = [missing, stopped, installed, unsupported];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `SetupToolStatus`.
final class SetupToolStatus {
  /// Creates the value from its fields.
  const SetupToolStatus({
    required this.image,
    required this.options,
    this.problem,
    required this.runtime,
    required this.state,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory SetupToolStatus.fromJson(Object? json) {
    final object = readObject(json);
    return SetupToolStatus(
      image: readField(object, 'image', RunnerImage.fromJson),
      options: readField(object, 'options', listOf(InstallChoice.fromJson)),
      problem: readOptional(object, 'problem', readString),
      runtime: readField(object, 'runtime', RuntimeId.fromJson),
      state: readField(object, 'state', SetupToolState.fromJson),
    );
  }

  /// `image`.
  final RunnerImage image;

  /// `options`.
  final List<InstallChoice> options;

  /// `problem`.
  final String? problem;

  /// `runtime`.
  final RuntimeId runtime;

  /// `state`.
  final SetupToolState state;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'image': image,
    'options': options,
    'problem': ?problem,
    'runtime': runtime,
    'state': state,
  };
}

/// `StatusRequest`.
final class StatusRequest {
  /// Creates the value from its fields.
  const StatusRequest({
    required this.includeUsage,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory StatusRequest.fromJson(Object? json) {
    final object = readObject(json);
    return StatusRequest(
      includeUsage: readField(object, 'includeUsage', readBool),
    );
  }

  /// `includeUsage`.
  final bool includeUsage;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'includeUsage': includeUsage,
  };
}

/// `StoredCredential`.
final class StoredCredential {
  /// Creates the value from its fields.
  const StoredCredential({
    this.forge,
    this.name,
    this.problem,
    required this.state,
    this.webhook,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory StoredCredential.fromJson(Object? json) {
    final object = readObject(json);
    return StoredCredential(
      forge: readOptional(object, 'forge', ForgeId.fromJson),
      name: readOptional(object, 'name', readString),
      problem: readOptional(object, 'problem', readString),
      state: readField(object, 'state', CredentialState.fromJson),
      webhook: readOptional(object, 'webhook', readString),
    );
  }

  /// `forge`.
  final ForgeId? forge;

  /// `name`.
  final String? name;

  /// `problem`.
  final String? problem;

  /// `state`.
  final CredentialState state;

  /// `webhook`.
  final String? webhook;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'forge': ?forge,
    'name': ?name,
    'problem': ?problem,
    'state': state,
    'webhook': ?webhook,
  };
}

/// `TaskAnalyzeReply`.
final class TaskAnalyzeReply {
  /// Creates the value from its fields.
  const TaskAnalyzeReply({
    required this.languages,
    required this.task,
    required this.tools,
    this.warningReasons,
    required this.warnings,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TaskAnalyzeReply.fromJson(Object? json) {
    final object = readObject(json);
    return TaskAnalyzeReply(
      languages: readField(object, 'languages', listOf(readString)),
      task: readField(object, 'task', ConfiguredTask.fromJson),
      tools: readField(object, 'tools', listOf(TaskAnalyzeReplyTool.fromJson)),
      warningReasons: readOptional(object, 'warningReasons', listOf(TaskAnalyzeReplyWarning.fromJson)),
      warnings: readField(object, 'warnings', listOf(readString)),
    );
  }

  /// `languages`.
  final List<String> languages;

  /// `task`.
  final ConfiguredTask task;

  /// `tools`.
  final List<TaskAnalyzeReplyTool> tools;

  /// `warningReasons`.
  final List<TaskAnalyzeReplyWarning>? warningReasons;

  /// `warnings`.
  final List<String> warnings;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'languages': languages,
    'task': task,
    'tools': tools,
    'warningReasons': ?warningReasons,
    'warnings': warnings,
  };
}

/// `TaskAnalyzeReplyTool`.
final class TaskAnalyzeReplyTool {
  /// Creates the value from its fields.
  const TaskAnalyzeReplyTool({
    this.calledAs,
    required this.command,
    this.spec,
    this.verify,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TaskAnalyzeReplyTool.fromJson(Object? json) {
    final object = readObject(json);
    return TaskAnalyzeReplyTool(
      calledAs: readOptional(object, 'calledAs', readString),
      command: readField(object, 'command', readString),
      spec: readOptional(object, 'spec', readString),
      verify: readOptional(object, 'verify', readString),
    );
  }

  /// `calledAs`.
  final String? calledAs;

  /// `command`.
  final String command;

  /// `spec`.
  final String? spec;

  /// `verify`.
  final String? verify;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'calledAs': ?calledAs,
    'command': command,
    'spec': ?spec,
    'verify': ?verify,
  };
}

/// `TaskAnalyzeReplyWarning`.
final class TaskAnalyzeReplyWarning {
  /// Creates the value from its fields.
  const TaskAnalyzeReplyWarning({
    this.image,
    required this.kind,
    this.language,
    required this.message,
    this.names,
    this.xcodeVersion,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TaskAnalyzeReplyWarning.fromJson(Object? json) {
    final object = readObject(json);
    return TaskAnalyzeReplyWarning(
      image: readOptional(object, 'image', readString),
      kind: readField(object, 'kind', TaskAnalyzeReplyWarningKind.fromJson),
      language: readOptional(object, 'language', readString),
      message: readField(object, 'message', readString),
      names: readOptional(object, 'names', listOf(readString)),
      xcodeVersion: readOptional(object, 'xcodeVersion', readString),
    );
  }

  /// `image`.
  final String? image;

  /// `kind`.
  final TaskAnalyzeReplyWarningKind kind;

  /// `language`.
  final String? language;

  /// `message`.
  final String message;

  /// `names`.
  final List<String>? names;

  /// `xcodeVersion`.
  final String? xcodeVersion;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'image': ?image,
    'kind': kind,
    'language': ?language,
    'message': message,
    'names': ?names,
    'xcodeVersion': ?xcodeVersion,
  };
}

/// `TaskAnalyzeReplyWarningKind`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const TaskAnalyzeReplyWarningKind(String raw) {
  /// Reads the JSON form.
  factory TaskAnalyzeReplyWarningKind.fromJson(Object? json) => TaskAnalyzeReplyWarningKind(readString(json));

  /// `noCommand`.
  static const noCommand = TaskAnalyzeReplyWarningKind('noCommand');
  /// `unknownTools`.
  static const unknownTools = TaskAnalyzeReplyWarningKind('unknownTools');
  /// `noRemote`.
  static const noRemote = TaskAnalyzeReplyWarningKind('noRemote');
  /// `nothingDetected`.
  static const nothingDetected = TaskAnalyzeReplyWarningKind('nothingDetected');
  /// `notAShellScript`.
  static const notAShellScript = TaskAnalyzeReplyWarningKind('notAShellScript');
  /// `configUnreadable`.
  static const configUnreadable = TaskAnalyzeReplyWarningKind('configUnreadable');
  /// `environmentVariables`.
  static const environmentVariables = TaskAnalyzeReplyWarningKind('environmentVariables');
  /// `xcodeImage`.
  static const xcodeImage = TaskAnalyzeReplyWarningKind('xcodeImage');
  /// `xcodeBaseImage`.
  static const xcodeBaseImage = TaskAnalyzeReplyWarningKind('xcodeBaseImage');
  /// `xcodeNeedsMac`.
  static const xcodeNeedsMac = TaskAnalyzeReplyWarningKind('xcodeNeedsMac');
  /// `hiddenCredential`.
  static const hiddenCredential = TaskAnalyzeReplyWarningKind('hiddenCredential');

  /// Every value this version knows.
  static const List<TaskAnalyzeReplyWarningKind> known = [noCommand, unknownTools, noRemote, nothingDetected, notAShellScript, configUnreadable, environmentVariables, xcodeImage, xcodeBaseImage, xcodeNeedsMac, hiddenCredential];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `TaskAnalyzeRequest`.
final class TaskAnalyzeRequest {
  /// Creates the value from its fields.
  const TaskAnalyzeRequest({
    required this.path,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TaskAnalyzeRequest.fromJson(Object? json) {
    final object = readObject(json);
    return TaskAnalyzeRequest(
      path: readField(object, 'path', readString),
    );
  }

  /// `path`.
  final String path;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'path': path,
  };
}

/// `TaskCheckReply`.
final class TaskCheckReply {
  /// Creates the value from its fields.
  const TaskCheckReply({
    required this.id,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TaskCheckReply.fromJson(Object? json) {
    final object = readObject(json);
    return TaskCheckReply(
      id: readField(object, 'id', readString),
    );
  }

  /// `id`.
  final String id;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'id': id,
  };
}

/// `TaskCheckReportReply`.
final class TaskCheckReportReply {
  /// Creates the value from its fields.
  const TaskCheckReportReply({
    this.report,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TaskCheckReportReply.fromJson(Object? json) {
    final object = readObject(json);
    return TaskCheckReportReply(
      report: readOptional(object, 'report', TaskCheckResult.fromJson),
    );
  }

  /// `report`.
  final TaskCheckResult? report;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'report': ?report,
  };
}

/// `TaskCheckRequest`.
final class TaskCheckRequest {
  /// Creates the value from its fields.
  const TaskCheckRequest({
    this.replaces,
    this.secretValues,
    required this.task,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TaskCheckRequest.fromJson(Object? json) {
    final object = readObject(json);
    return TaskCheckRequest(
      replaces: readOptional(object, 'replaces', readString),
      secretValues: readOptional(object, 'secretValues', listOf(TaskSecretValue.fromJson)),
      task: readField(object, 'task', ConfiguredTask.fromJson),
    );
  }

  /// `replaces`.
  final String? replaces;

  /// `secretValues`.
  final List<TaskSecretValue>? secretValues;

  /// `task`.
  final ConfiguredTask task;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'replaces': ?replaces,
    'secretValues': ?secretValues,
    'task': task,
  };
}

/// `TaskCheckResult`.
final class TaskCheckResult {
  /// Creates the value from its fields.
  const TaskCheckResult({
    required this.checkedAt,
    this.exitCode,
    required this.logTail,
    required this.passed,
    this.runReason,
    required this.runStatus,
    required this.summary,
    required this.tools,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TaskCheckResult.fromJson(Object? json) {
    final object = readObject(json);
    return TaskCheckResult(
      checkedAt: readField(object, 'checkedAt', Iso8601Date.fromJson),
      exitCode: readOptional(object, 'exitCode', readInt),
      logTail: readField(object, 'logTail', listOf(readString)),
      passed: readField(object, 'passed', readBool),
      runReason: readOptional(object, 'runReason', TaskRunRecordReason.fromJson),
      runStatus: readField(object, 'runStatus', TaskRunRecordStatus.fromJson),
      summary: readField(object, 'summary', readString),
      tools: readField(object, 'tools', listOf(TaskCheckResultTool.fromJson)),
    );
  }

  /// `checkedAt`.
  final Iso8601Date checkedAt;

  /// `exitCode`.
  final int? exitCode;

  /// `logTail`.
  final List<String> logTail;

  /// `passed`.
  final bool passed;

  /// `runReason`.
  final TaskRunRecordReason? runReason;

  /// `runStatus`.
  final TaskRunRecordStatus runStatus;

  /// `summary`.
  final String summary;

  /// `tools`.
  final List<TaskCheckResultTool> tools;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'checkedAt': checkedAt,
    'exitCode': ?exitCode,
    'logTail': logTail,
    'passed': passed,
    'runReason': ?runReason,
    'runStatus': runStatus,
    'summary': summary,
    'tools': tools,
  };
}

/// `TaskCheckResultTool`.
final class TaskCheckResultTool {
  /// Creates the value from its fields.
  const TaskCheckResultTool({
    required this.command,
    required this.state,
    this.version,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TaskCheckResultTool.fromJson(Object? json) {
    final object = readObject(json);
    return TaskCheckResultTool(
      command: readField(object, 'command', readString),
      state: readField(object, 'state', TaskCheckResultToolState.fromJson),
      version: readOptional(object, 'version', readString),
    );
  }

  /// `command`.
  final String command;

  /// `state`.
  final TaskCheckResultToolState state;

  /// `version`.
  final String? version;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'command': command,
    'state': state,
    'version': ?version,
  };
}

/// `TaskCheckResultToolState`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const TaskCheckResultToolState(String raw) {
  /// Reads the JSON form.
  factory TaskCheckResultToolState.fromJson(Object? json) => TaskCheckResultToolState(readString(json));

  /// `found`.
  static const found = TaskCheckResultToolState('found');
  /// `missing`.
  static const missing = TaskCheckResultToolState('missing');
  /// `unchecked`.
  static const unchecked = TaskCheckResultToolState('unchecked');

  /// Every value this version knows.
  static const List<TaskCheckResultToolState> known = [found, missing, unchecked];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `TaskDetailReply`.
final class TaskDetailReply {
  /// Creates the value from its fields.
  const TaskDetailReply({
    this.revision,
    required this.runs,
    this.secretsProblem,
    required this.storedSecrets,
    required this.summary,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TaskDetailReply.fromJson(Object? json) {
    final object = readObject(json);
    return TaskDetailReply(
      revision: readOptional(object, 'revision', readString),
      runs: readField(object, 'runs', listOf(TaskRunRecord.fromJson)),
      secretsProblem: readOptional(object, 'secretsProblem', readString),
      storedSecrets: readField(object, 'storedSecrets', listOf(readString)),
      summary: readField(object, 'summary', TaskListReplyTask.fromJson),
    );
  }

  /// `revision`.
  final String? revision;

  /// `runs`.
  final List<TaskRunRecord> runs;

  /// `secretsProblem`.
  final String? secretsProblem;

  /// `storedSecrets`.
  final List<String> storedSecrets;

  /// `summary`.
  final TaskListReplyTask summary;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'revision': ?revision,
    'runs': runs,
    'secretsProblem': ?secretsProblem,
    'storedSecrets': storedSecrets,
    'summary': summary,
  };
}

/// `TaskEnabledRequest`.
final class TaskEnabledRequest {
  /// Creates the value from its fields.
  const TaskEnabledRequest({
    required this.enabled,
    required this.name,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TaskEnabledRequest.fromJson(Object? json) {
    final object = readObject(json);
    return TaskEnabledRequest(
      enabled: readField(object, 'enabled', readBool),
      name: readField(object, 'name', readString),
    );
  }

  /// `enabled`.
  final bool enabled;

  /// `name`.
  final String name;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'name': name,
  };
}

/// `TaskListReply`.
final class TaskListReply {
  /// Creates the value from its fields.
  const TaskListReply({
    required this.failed,
    required this.localTimeZone,
    required this.missed,
    this.missedRun,
    this.revision,
    required this.succeeded,
    required this.tasks,
    required this.timeZones,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TaskListReply.fromJson(Object? json) {
    final object = readObject(json);
    return TaskListReply(
      failed: readField(object, 'failed', readInt),
      localTimeZone: readField(object, 'localTimeZone', readString),
      missed: readField(object, 'missed', readInt),
      missedRun: readOptional(object, 'missedRun', TaskRunRecord.fromJson),
      revision: readOptional(object, 'revision', readString),
      succeeded: readField(object, 'succeeded', readInt),
      tasks: readField(object, 'tasks', listOf(TaskListReplyTask.fromJson)),
      timeZones: readField(object, 'timeZones', listOf(readString)),
    );
  }

  /// `failed`.
  final int failed;

  /// `localTimeZone`.
  final String localTimeZone;

  /// `missed`.
  final int missed;

  /// `missedRun`.
  final TaskRunRecord? missedRun;

  /// `revision`.
  final String? revision;

  /// `succeeded`.
  final int succeeded;

  /// `tasks`.
  final List<TaskListReplyTask> tasks;

  /// `timeZones`.
  final List<String> timeZones;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'failed': failed,
    'localTimeZone': localTimeZone,
    'missed': missed,
    'missedRun': ?missedRun,
    'revision': ?revision,
    'succeeded': succeeded,
    'tasks': tasks,
    'timeZones': timeZones,
  };
}

/// `TaskListReplyTask`.
final class TaskListReplyTask {
  /// Creates the value from its fields.
  const TaskListReplyTask({
    required this.enabled,
    this.lastRun,
    this.nextRun,
    required this.place,
    this.placeProblem,
    required this.running,
    required this.task,
    this.waiting,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TaskListReplyTask.fromJson(Object? json) {
    final object = readObject(json);
    return TaskListReplyTask(
      enabled: readField(object, 'enabled', readBool),
      lastRun: readOptional(object, 'lastRun', TaskRunRecord.fromJson),
      nextRun: readOptional(object, 'nextRun', Iso8601Date.fromJson),
      place: readField(object, 'place', TaskListReplyTaskPlace.fromJson),
      placeProblem: readOptional(object, 'placeProblem', readString),
      running: readField(object, 'running', readInt),
      task: readField(object, 'task', ConfiguredTask.fromJson),
      waiting: readOptional(object, 'waiting', readInt),
    );
  }

  /// `enabled`.
  final bool enabled;

  /// `lastRun`.
  final TaskRunRecord? lastRun;

  /// `nextRun`.
  final Iso8601Date? nextRun;

  /// `place`.
  final TaskListReplyTaskPlace place;

  /// `placeProblem`.
  final String? placeProblem;

  /// `running`.
  final int running;

  /// `task`.
  final ConfiguredTask task;

  /// `waiting`.
  final int? waiting;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'lastRun': ?lastRun,
    'nextRun': ?nextRun,
    'place': place,
    'placeProblem': ?placeProblem,
    'running': running,
    'task': task,
    'waiting': ?waiting,
  };
}

/// `TaskListReplyTaskPlace`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const TaskListReplyTaskPlace(String raw) {
  /// Reads the JSON form.
  factory TaskListReplyTaskPlace.fromJson(Object? json) => TaskListReplyTaskPlace(readString(json));

  /// `virtualMachine`.
  static const virtualMachine = TaskListReplyTaskPlace('virtualMachine');
  /// `docker`.
  static const docker = TaskListReplyTaskPlace('docker');
  /// `sandboxUser`.
  static const sandboxUser = TaskListReplyTaskPlace('sandboxUser');
  /// `sandboxYou`.
  static const sandboxYou = TaskListReplyTaskPlace('sandboxYou');
  /// `unisolated`.
  static const unisolated = TaskListReplyTaskPlace('unisolated');
  /// `unavailable`.
  static const unavailable = TaskListReplyTaskPlace('unavailable');

  /// Every value this version knows.
  static const List<TaskListReplyTaskPlace> known = [virtualMachine, docker, sandboxUser, sandboxYou, unisolated, unavailable];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `TaskLogReply`.
final class TaskLogReply {
  /// Creates the value from its fields.
  const TaskLogReply({
    required this.lines,
    required this.truncated,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TaskLogReply.fromJson(Object? json) {
    final object = readObject(json);
    return TaskLogReply(
      lines: readField(object, 'lines', listOf(readString)),
      truncated: readField(object, 'truncated', readBool),
    );
  }

  /// `lines`.
  final List<String> lines;

  /// `truncated`.
  final bool truncated;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'lines': lines,
    'truncated': truncated,
  };
}

/// `TaskNameRequest`.
final class TaskNameRequest {
  /// Creates the value from its fields.
  const TaskNameRequest({
    required this.name,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TaskNameRequest.fromJson(Object? json) {
    final object = readObject(json);
    return TaskNameRequest(
      name: readField(object, 'name', readString),
    );
  }

  /// `name`.
  final String name;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'name': name,
  };
}

/// `TaskPreviewReply`.
final class TaskPreviewReply {
  /// Creates the value from its fields.
  const TaskPreviewReply({
    required this.nextRuns,
    this.placeProblem,
    this.problem,
    this.secretsProblem,
    required this.storedSecrets,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TaskPreviewReply.fromJson(Object? json) {
    final object = readObject(json);
    return TaskPreviewReply(
      nextRuns: readField(object, 'nextRuns', listOf(Iso8601Date.fromJson)),
      placeProblem: readOptional(object, 'placeProblem', readString),
      problem: readOptional(object, 'problem', readString),
      secretsProblem: readOptional(object, 'secretsProblem', readString),
      storedSecrets: readField(object, 'storedSecrets', listOf(readString)),
    );
  }

  /// `nextRuns`.
  final List<Iso8601Date> nextRuns;

  /// `placeProblem`.
  final String? placeProblem;

  /// `problem`.
  final String? problem;

  /// `secretsProblem`.
  final String? secretsProblem;

  /// `storedSecrets`.
  final List<String> storedSecrets;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'nextRuns': nextRuns,
    'placeProblem': ?placeProblem,
    'problem': ?problem,
    'secretsProblem': ?secretsProblem,
    'storedSecrets': storedSecrets,
  };
}

/// `TaskPreviewRequest`.
final class TaskPreviewRequest {
  /// Creates the value from its fields.
  const TaskPreviewRequest({
    this.replaces,
    required this.task,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TaskPreviewRequest.fromJson(Object? json) {
    final object = readObject(json);
    return TaskPreviewRequest(
      replaces: readOptional(object, 'replaces', readString),
      task: readField(object, 'task', ConfiguredTask.fromJson),
    );
  }

  /// `replaces`.
  final String? replaces;

  /// `task`.
  final ConfiguredTask task;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'replaces': ?replaces,
    'task': task,
  };
}

/// `TaskRunIDRequest`.
final class TaskRunIdRequest {
  /// Creates the value from its fields.
  const TaskRunIdRequest({
    required this.id,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TaskRunIdRequest.fromJson(Object? json) {
    final object = readObject(json);
    return TaskRunIdRequest(
      id: readField(object, 'id', readString),
    );
  }

  /// `id`.
  final String id;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'id': id,
  };
}

/// `TaskRunRecord`.
final class TaskRunRecord {
  /// Creates the value from its fields.
  const TaskRunRecord({
    required this.artifacts,
    required this.attempts,
    this.endedAt,
    this.exitCode,
    required this.id,
    this.reason,
    required this.startedAt,
    required this.status,
    required this.task,
    required this.trigger,
    this.waitingFor,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TaskRunRecord.fromJson(Object? json) {
    final object = readObject(json);
    return TaskRunRecord(
      artifacts: readField(object, 'artifacts', listOf(TaskRunRecordArtifact.fromJson)),
      attempts: readField(object, 'attempts', readInt),
      endedAt: readOptional(object, 'endedAt', Iso8601Date.fromJson),
      exitCode: readOptional(object, 'exitCode', readInt),
      id: readField(object, 'id', readString),
      reason: readOptional(object, 'reason', TaskRunRecordReason.fromJson),
      startedAt: readField(object, 'startedAt', Iso8601Date.fromJson),
      status: readField(object, 'status', TaskRunRecordStatus.fromJson),
      task: readField(object, 'task', readString),
      trigger: readField(object, 'trigger', TaskRunRecordTrigger.fromJson),
      waitingFor: readOptional(object, 'waitingFor', readString),
    );
  }

  /// `artifacts`.
  final List<TaskRunRecordArtifact> artifacts;

  /// `attempts`.
  final int attempts;

  /// `endedAt`.
  final Iso8601Date? endedAt;

  /// `exitCode`.
  final int? exitCode;

  /// `id`.
  final String id;

  /// `reason`.
  final TaskRunRecordReason? reason;

  /// `startedAt`.
  final Iso8601Date startedAt;

  /// `status`.
  final TaskRunRecordStatus status;

  /// `task`.
  final String task;

  /// `trigger`.
  final TaskRunRecordTrigger trigger;

  /// `waitingFor`.
  final String? waitingFor;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'artifacts': artifacts,
    'attempts': attempts,
    'endedAt': ?endedAt,
    'exitCode': ?exitCode,
    'id': id,
    'reason': ?reason,
    'startedAt': startedAt,
    'status': status,
    'task': task,
    'trigger': trigger,
    'waitingFor': ?waitingFor,
  };
}

/// `TaskRunRecordArtifact`.
final class TaskRunRecordArtifact {
  /// Creates the value from its fields.
  const TaskRunRecordArtifact({
    this.bytes,
    required this.path,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TaskRunRecordArtifact.fromJson(Object? json) {
    final object = readObject(json);
    return TaskRunRecordArtifact(
      bytes: readOptional(object, 'bytes', readInt),
      path: readField(object, 'path', readString),
    );
  }

  /// `bytes`.
  final int? bytes;

  /// `path`.
  final String path;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'bytes': ?bytes,
    'path': path,
  };
}

/// `TaskRunRecordReason`.
final class TaskRunRecordReason {
  /// Creates the value from its fields.
  const TaskRunRecordReason({
    this.code,
    this.count,
    required this.kind,
    this.limitSeconds,
    required this.message,
    this.since,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TaskRunRecordReason.fromJson(Object? json) {
    final object = readObject(json);
    return TaskRunRecordReason(
      code: readOptional(object, 'code', readInt),
      count: readOptional(object, 'count', readInt),
      kind: readField(object, 'kind', TaskRunRecordReasonKind.fromJson),
      limitSeconds: readOptional(object, 'limitSeconds', readInt),
      message: readField(object, 'message', readString),
      since: readOptional(object, 'since', Iso8601Date.fromJson),
    );
  }

  /// `code`.
  final int? code;

  /// `count`.
  final int? count;

  /// `kind`.
  final TaskRunRecordReasonKind kind;

  /// `limitSeconds`.
  final int? limitSeconds;

  /// `message`.
  final String message;

  /// `since`.
  final Iso8601Date? since;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'code': ?code,
    'count': ?count,
    'kind': kind,
    'limitSeconds': ?limitSeconds,
    'message': message,
    'since': ?since,
  };
}

/// `TaskRunRecordReasonKind`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const TaskRunRecordReasonKind(String raw) {
  /// Reads the JSON form.
  factory TaskRunRecordReasonKind.fromJson(Object? json) => TaskRunRecordReasonKind(readString(json));

  /// `exited`.
  static const exited = TaskRunRecordReasonKind('exited');
  /// `timedOut`.
  static const timedOut = TaskRunRecordReasonKind('timedOut');
  /// `cancelled`.
  static const cancelled = TaskRunRecordReasonKind('cancelled');
  /// `interrupted`.
  static const interrupted = TaskRunRecordReasonKind('interrupted');
  /// `overlapped`.
  static const overlapped = TaskRunRecordReasonKind('overlapped');
  /// `queueFull`.
  static const queueFull = TaskRunRecordReasonKind('queueFull');
  /// `missed`.
  static const missed = TaskRunRecordReasonKind('missed');
  /// `failed`.
  static const failed = TaskRunRecordReasonKind('failed');

  /// Every value this version knows.
  static const List<TaskRunRecordReasonKind> known = [exited, timedOut, cancelled, interrupted, overlapped, queueFull, missed, failed];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `TaskRunRecordStatus`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const TaskRunRecordStatus(String raw) {
  /// Reads the JSON form.
  factory TaskRunRecordStatus.fromJson(Object? json) => TaskRunRecordStatus(readString(json));

  /// `running`.
  static const running = TaskRunRecordStatus('running');
  /// `succeeded`.
  static const succeeded = TaskRunRecordStatus('succeeded');
  /// `failed`.
  static const failed = TaskRunRecordStatus('failed');
  /// `timedOut`.
  static const timedOut = TaskRunRecordStatus('timedOut');
  /// `cancelled`.
  static const cancelled = TaskRunRecordStatus('cancelled');
  /// `skipped`.
  static const skipped = TaskRunRecordStatus('skipped');
  /// `missed`.
  static const missed = TaskRunRecordStatus('missed');

  /// Every value this version knows.
  static const List<TaskRunRecordStatus> known = [running, succeeded, failed, timedOut, cancelled, skipped, missed];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `TaskRunRecordTrigger`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const TaskRunRecordTrigger(String raw) {
  /// Reads the JSON form.
  factory TaskRunRecordTrigger.fromJson(Object? json) => TaskRunRecordTrigger(readString(json));

  /// `schedule`.
  static const schedule = TaskRunRecordTrigger('schedule');
  /// `manual`.
  static const manual = TaskRunRecordTrigger('manual');
  /// `catch-up`.
  static const catchUp = TaskRunRecordTrigger('catch-up');
  /// `check`.
  static const check = TaskRunRecordTrigger('check');

  /// Every value this version knows.
  static const List<TaskRunRecordTrigger> known = [schedule, manual, catchUp, check];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `TaskSaveReply`.
final class TaskSaveReply {
  /// Creates the value from its fields.
  const TaskSaveReply({
    required this.outcome,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TaskSaveReply.fromJson(Object? json) {
    final object = readObject(json);
    return TaskSaveReply(
      outcome: readField(object, 'outcome', ConfigEditReplyOutcome.fromJson),
    );
  }

  /// `outcome`.
  final ConfigEditReplyOutcome outcome;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'outcome': outcome,
  };
}

/// `TaskSaveRequest`.
final class TaskSaveRequest {
  /// Creates the value from its fields.
  const TaskSaveRequest({
    this.replaces,
    this.revision,
    this.secretValues,
    required this.task,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TaskSaveRequest.fromJson(Object? json) {
    final object = readObject(json);
    return TaskSaveRequest(
      replaces: readOptional(object, 'replaces', readString),
      revision: readOptional(object, 'revision', readString),
      secretValues: readOptional(object, 'secretValues', listOf(TaskSecretValue.fromJson)),
      task: readField(object, 'task', ConfiguredTask.fromJson),
    );
  }

  /// `replaces`.
  final String? replaces;

  /// `revision`.
  final String? revision;

  /// `secretValues`.
  final List<TaskSecretValue>? secretValues;

  /// `task`.
  final ConfiguredTask task;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'replaces': ?replaces,
    'revision': ?revision,
    'secretValues': ?secretValues,
    'task': task,
  };
}

/// `TaskSecretValue`.
final class TaskSecretValue {
  /// Creates the value from its fields.
  const TaskSecretValue({
    required this.item,
    required this.secret,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TaskSecretValue.fromJson(Object? json) {
    final object = readObject(json);
    return TaskSecretValue(
      item: readField(object, 'item', readString),
      secret: readField(object, 'secret', readString),
    );
  }

  /// `item`.
  final String item;

  /// `secret`.
  final String secret;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'item': item,
    'secret': secret,
  };
}

/// `TelemetryStatus`.
final class TelemetryStatus {
  /// Creates the value from its fields.
  const TelemetryStatus({
    required this.enabled,
    required this.endpoints,
    required this.exportFailures,
    required this.jobAttributes,
    this.lastFailure,
    this.lastFailureAt,
    this.otlpProtocol,
    this.persist,
    this.prometheus,
    this.samplingRatio,
    required this.signals,
    this.startedAt,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TelemetryStatus.fromJson(Object? json) {
    final object = readObject(json);
    return TelemetryStatus(
      enabled: readField(object, 'enabled', readBool),
      endpoints: readField(object, 'endpoints', mapOf(readString)),
      exportFailures: readField(object, 'exportFailures', readInt),
      jobAttributes: readField(object, 'jobAttributes', listOf(readString)),
      lastFailure: readOptional(object, 'lastFailure', readString),
      lastFailureAt: readOptional(object, 'lastFailureAt', ReferenceDate.fromJson),
      otlpProtocol: readOptional(object, 'otlpProtocol', readString),
      persist: readOptional(object, 'persist', readBool),
      prometheus: readOptional(object, 'prometheus', readString),
      samplingRatio: readOptional(object, 'samplingRatio', readDouble),
      signals: readField(object, 'signals', listOf(readString)),
      startedAt: readOptional(object, 'startedAt', ReferenceDate.fromJson),
    );
  }

  /// `enabled`.
  final bool enabled;

  /// `endpoints`.
  final Map<String, String> endpoints;

  /// `exportFailures`.
  final int exportFailures;

  /// `jobAttributes`.
  final List<String> jobAttributes;

  /// `lastFailure`.
  final String? lastFailure;

  /// `lastFailureAt`.
  final ReferenceDate? lastFailureAt;

  /// `otlpProtocol`.
  final String? otlpProtocol;

  /// `persist`.
  final bool? persist;

  /// `prometheus`.
  final String? prometheus;

  /// `samplingRatio`.
  final double? samplingRatio;

  /// `signals`.
  final List<String> signals;

  /// `startedAt`.
  final ReferenceDate? startedAt;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'endpoints': endpoints,
    'exportFailures': exportFailures,
    'jobAttributes': jobAttributes,
    'lastFailure': ?lastFailure,
    'lastFailureAt': ?lastFailureAt,
    'otlpProtocol': ?otlpProtocol,
    'persist': ?persist,
    'prometheus': ?prometheus,
    'samplingRatio': ?samplingRatio,
    'signals': signals,
    'startedAt': ?startedAt,
  };
}

/// `TokenReplaceRequest`.
final class TokenReplaceRequest {
  /// Creates the value from its fields.
  const TokenReplaceRequest({
    required this.pat,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory TokenReplaceRequest.fromJson(Object? json) {
    final object = readObject(json);
    return TokenReplaceRequest(
      pat: readField(object, 'pat', readString),
    );
  }

  /// `pat`.
  final String pat;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'pat': pat,
  };
}

/// `ToolchainBenchRow`.
final class ToolchainBenchRow {
  /// Creates the value from its fields.
  const ToolchainBenchRow({
    this.installMs,
    required this.installer,
    this.note,
    required this.platform,
    required this.runtime,
    this.skipReason,
    required this.status,
    required this.tool,
    this.verifyMs,
    this.workload,
    this.workloadMs,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ToolchainBenchRow.fromJson(Object? json) {
    final object = readObject(json);
    return ToolchainBenchRow(
      installMs: readOptional(object, 'installMs', readDouble),
      installer: readField(object, 'installer', readString),
      note: readOptional(object, 'note', readString),
      platform: readField(object, 'platform', readString),
      runtime: readField(object, 'runtime', readString),
      skipReason: readOptional(object, 'skipReason', readString),
      status: readField(object, 'status', BenchmarkOutcome.fromJson),
      tool: readField(object, 'tool', readString),
      verifyMs: readOptional(object, 'verifyMs', readDouble),
      workload: readOptional(object, 'workload', readString),
      workloadMs: readOptional(object, 'workloadMs', readDouble),
    );
  }

  /// `installMs`.
  final double? installMs;

  /// `installer`.
  final String installer;

  /// `note`.
  final String? note;

  /// `platform`.
  final String platform;

  /// `runtime`.
  final String runtime;

  /// `skipReason`.
  final String? skipReason;

  /// `status`.
  final BenchmarkOutcome status;

  /// `tool`.
  final String tool;

  /// `verifyMs`.
  final double? verifyMs;

  /// `workload`.
  final String? workload;

  /// `workloadMs`.
  final double? workloadMs;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'installMs': ?installMs,
    'installer': installer,
    'note': ?note,
    'platform': platform,
    'runtime': runtime,
    'skipReason': ?skipReason,
    'status': status,
    'tool': tool,
    'verifyMs': ?verifyMs,
    'workload': ?workload,
    'workloadMs': ?workloadMs,
  };
}

/// `ToolchainsBaseImage`.
final class ToolchainsBaseImage {
  /// Creates the value from its fields.
  const ToolchainsBaseImage({
    required this.name,
    required this.runtime,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ToolchainsBaseImage.fromJson(Object? json) {
    final object = readObject(json);
    return ToolchainsBaseImage(
      name: readField(object, 'name', readString),
      runtime: readField(object, 'runtime', RuntimeId.fromJson),
    );
  }

  /// `name`.
  final String name;

  /// `runtime`.
  final RuntimeId runtime;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'name': name,
    'runtime': runtime,
  };
}

/// `ToolchainsCatalogEntry`.
final class ToolchainsCatalogEntry {
  /// Creates the value from its fields.
  const ToolchainsCatalogEntry({
    required this.category,
    this.defaultVersion,
    required this.id,
    required this.linux,
    required this.macos,
    required this.requires,
    required this.spec,
    required this.summary,
    required this.takesVersion,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ToolchainsCatalogEntry.fromJson(Object? json) {
    final object = readObject(json);
    return ToolchainsCatalogEntry(
      category: readField(object, 'category', readString),
      defaultVersion: readOptional(object, 'defaultVersion', readString),
      id: readField(object, 'id', readString),
      linux: readField(object, 'linux', readBool),
      macos: readField(object, 'macos', readBool),
      requires: readField(object, 'requires', listOf(readString)),
      spec: readField(object, 'spec', readString),
      summary: readField(object, 'summary', readString),
      takesVersion: readField(object, 'takesVersion', readBool),
    );
  }

  /// `category`.
  final String category;

  /// `defaultVersion`.
  final String? defaultVersion;

  /// `id`.
  final String id;

  /// `linux`.
  final bool linux;

  /// `macos`.
  final bool macos;

  /// `requires`.
  final List<String> requires;

  /// `spec`.
  final String spec;

  /// `summary`.
  final String summary;

  /// `takesVersion`.
  final bool takesVersion;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'category': category,
    'defaultVersion': ?defaultVersion,
    'id': id,
    'linux': linux,
    'macos': macos,
    'requires': requires,
    'spec': spec,
    'summary': summary,
    'takesVersion': takesVersion,
  };
}

/// `ToolchainsFinding`.
final class ToolchainsFinding {
  /// Creates the value from its fields.
  const ToolchainsFinding({
    required this.reason,
    required this.source,
    required this.spec,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ToolchainsFinding.fromJson(Object? json) {
    final object = readObject(json);
    return ToolchainsFinding(
      reason: readField(object, 'reason', readString),
      source: readField(object, 'source', readString),
      spec: readField(object, 'spec', readString),
    );
  }

  /// `reason`.
  final String reason;

  /// `source`.
  final String source;

  /// `spec`.
  final String spec;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'reason': reason,
    'source': source,
    'spec': spec,
  };
}

/// `ToolchainsImage`.
final class ToolchainsImage {
  /// Creates the value from its fields.
  const ToolchainsImage({
    required this.contents,
    this.lastUsed,
    required this.name,
    this.problem,
    this.sizeGb,
    required this.state,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ToolchainsImage.fromJson(Object? json) {
    final object = readObject(json);
    return ToolchainsImage(
      contents: readField(object, 'contents', readString),
      lastUsed: readOptional(object, 'lastUsed', ReferenceDate.fromJson),
      name: readField(object, 'name', readString),
      problem: readOptional(object, 'problem', readString),
      sizeGb: readOptional(object, 'sizeGB', readInt),
      state: readField(object, 'state', ToolchainsImageState.fromJson),
    );
  }

  /// `contents`.
  final String contents;

  /// `lastUsed`.
  final ReferenceDate? lastUsed;

  /// `name`.
  final String name;

  /// `problem`.
  final String? problem;

  /// `sizeGB`.
  final int? sizeGb;

  /// `state`.
  final ToolchainsImageState state;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'contents': contents,
    'lastUsed': ?lastUsed,
    'name': name,
    'problem': ?problem,
    'sizeGB': ?sizeGb,
    'state': state,
  };
}

/// `ToolchainsImageState`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ToolchainsImageState(String raw) {
  /// Reads the JSON form.
  factory ToolchainsImageState.fromJson(Object? json) => ToolchainsImageState(readString(json));

  /// `ready`.
  static const ready = ToolchainsImageState('ready');
  /// `building`.
  static const building = ToolchainsImageState('building');
  /// `missing`.
  static const missing = ToolchainsImageState('missing');
  /// `failed`.
  static const failed = ToolchainsImageState('failed');
  /// `unclear`.
  static const unclear = ToolchainsImageState('unclear');

  /// Every value this version knows.
  static const List<ToolchainsImageState> known = [ready, building, missing, failed, unclear];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `ToolchainsInspectReply`.
final class ToolchainsInspectReply {
  /// Creates the value from its fields.
  const ToolchainsInspectReply({
    required this.repos,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ToolchainsInspectReply.fromJson(Object? json) {
    final object = readObject(json);
    return ToolchainsInspectReply(
      repos: readField(object, 'repos', listOf(ToolchainsInspection.fromJson)),
    );
  }

  /// `repos`.
  final List<ToolchainsInspection> repos;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'repos': repos,
  };
}

/// `ToolchainsInspectRequest`.
final class ToolchainsInspectRequest {
  /// Creates the value from its fields.
  const ToolchainsInspectRequest({
    this.project,
    this.ref,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ToolchainsInspectRequest.fromJson(Object? json) {
    final object = readObject(json);
    return ToolchainsInspectRequest(
      project: readOptional(object, 'project', readString),
      ref: readOptional(object, 'ref', readString),
    );
  }

  /// `project`.
  final String? project;

  /// `ref`.
  final String? ref;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'project': ?project,
    'ref': ?ref,
  };
}

/// `ToolchainsInspection`.
final class ToolchainsInspection {
  /// Creates the value from its fields.
  const ToolchainsInspection({
    this.account,
    this.advice,
    required this.declared,
    required this.findings,
    required this.hasRepoFile,
    required this.missing,
    required this.pattern,
    this.problem,
    required this.recommended,
    required this.recommendedYaml,
    this.repoFileProblem,
    required this.repository,
    required this.unmatched,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ToolchainsInspection.fromJson(Object? json) {
    final object = readObject(json);
    return ToolchainsInspection(
      account: readOptional(object, 'account', readString),
      advice: readOptional(object, 'advice', readString),
      declared: readField(object, 'declared', ToolchainsSet.fromJson),
      findings: readField(object, 'findings', listOf(ToolchainsFinding.fromJson)),
      hasRepoFile: readField(object, 'hasRepoFile', readBool),
      missing: readField(object, 'missing', ToolchainsSet.fromJson),
      pattern: readField(object, 'pattern', readString),
      problem: readOptional(object, 'problem', readString),
      recommended: readField(object, 'recommended', ToolchainsSet.fromJson),
      recommendedYaml: readField(object, 'recommendedYaml', readString),
      repoFileProblem: readOptional(object, 'repoFileProblem', readString),
      repository: readField(object, 'repository', readString),
      unmatched: readField(object, 'unmatched', listOf(readString)),
    );
  }

  /// `account`.
  final String? account;

  /// `advice`.
  final String? advice;

  /// `declared`.
  final ToolchainsSet declared;

  /// `findings`.
  final List<ToolchainsFinding> findings;

  /// `hasRepoFile`.
  final bool hasRepoFile;

  /// `missing`.
  final ToolchainsSet missing;

  /// `pattern`.
  final String pattern;

  /// `problem`.
  final String? problem;

  /// `recommended`.
  final ToolchainsSet recommended;

  /// `recommendedYaml`.
  final String recommendedYaml;

  /// `repoFileProblem`.
  final String? repoFileProblem;

  /// `repository`.
  final String repository;

  /// `unmatched`.
  final List<String> unmatched;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'account': ?account,
    'advice': ?advice,
    'declared': declared,
    'findings': findings,
    'hasRepoFile': hasRepoFile,
    'missing': missing,
    'pattern': pattern,
    'problem': ?problem,
    'recommended': recommended,
    'recommendedYaml': recommendedYaml,
    'repoFileProblem': ?repoFileProblem,
    'repository': repository,
    'unmatched': unmatched,
  };
}

/// `ToolchainsOverviewReply`.
final class ToolchainsOverviewReply {
  /// Creates the value from its fields.
  const ToolchainsOverviewReply({
    required this.baseImages,
    required this.catalog,
    this.problem,
    required this.projectImages,
    required this.repoFileImages,
    required this.repos,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ToolchainsOverviewReply.fromJson(Object? json) {
    final object = readObject(json);
    return ToolchainsOverviewReply(
      baseImages: readField(object, 'baseImages', listOf(ToolchainsBaseImage.fromJson)),
      catalog: readField(object, 'catalog', listOf(ToolchainsCatalogEntry.fromJson)),
      problem: readOptional(object, 'problem', readString),
      projectImages: readField(object, 'projectImages', readBool),
      repoFileImages: readField(object, 'repoFileImages', listOf(ToolchainsImage.fromJson)),
      repos: readField(object, 'repos', listOf(ToolchainsProject.fromJson)),
    );
  }

  /// `baseImages`.
  final List<ToolchainsBaseImage> baseImages;

  /// `catalog`.
  final List<ToolchainsCatalogEntry> catalog;

  /// `problem`.
  final String? problem;

  /// `projectImages`.
  final bool projectImages;

  /// `repoFileImages`.
  final List<ToolchainsImage> repoFileImages;

  /// `repos`.
  final List<ToolchainsProject> repos;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'baseImages': baseImages,
    'catalog': catalog,
    'problem': ?problem,
    'projectImages': projectImages,
    'repoFileImages': repoFileImages,
    'repos': repos,
  };
}

/// `ToolchainsProject`.
final class ToolchainsProject {
  /// Creates the value from its fields.
  const ToolchainsProject({
    this.baseImage,
    required this.brew,
    required this.images,
    this.pattern,
    required this.shareCache,
    required this.source,
    required this.specs,
    required this.stacks,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ToolchainsProject.fromJson(Object? json) {
    final object = readObject(json);
    return ToolchainsProject(
      baseImage: readOptional(object, 'baseImage', readString),
      brew: readField(object, 'brew', listOf(readString)),
      images: readField(object, 'images', listOf(ToolchainsImage.fromJson)),
      pattern: readOptional(object, 'pattern', readString),
      shareCache: readField(object, 'shareCache', readBool),
      source: readField(object, 'source', ToolchainsSource.fromJson),
      specs: readField(object, 'specs', listOf(readString)),
      stacks: readField(object, 'stacks', listOf(readString)),
    );
  }

  /// `baseImage`.
  final String? baseImage;

  /// `brew`.
  final List<String> brew;

  /// `images`.
  final List<ToolchainsImage> images;

  /// `pattern`.
  final String? pattern;

  /// `shareCache`.
  final bool shareCache;

  /// `source`.
  final ToolchainsSource source;

  /// `specs`.
  final List<String> specs;

  /// `stacks`.
  final List<String> stacks;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'baseImage': ?baseImage,
    'brew': brew,
    'images': images,
    'pattern': ?pattern,
    'shareCache': shareCache,
    'source': source,
    'specs': specs,
    'stacks': stacks,
  };
}

/// `ToolchainsSet`.
final class ToolchainsSet {
  /// Creates the value from its fields.
  const ToolchainsSet({
    required this.specs,
    required this.stacks,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ToolchainsSet.fromJson(Object? json) {
    final object = readObject(json);
    return ToolchainsSet(
      specs: readField(object, 'specs', listOf(readString)),
      stacks: readField(object, 'stacks', listOf(readString)),
    );
  }

  /// `specs`.
  final List<String> specs;

  /// `stacks`.
  final List<String> stacks;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'specs': specs,
    'stacks': stacks,
  };
}

/// `ToolchainsSource`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ToolchainsSource(String raw) {
  /// Reads the JSON form.
  factory ToolchainsSource.fromJson(Object? json) => ToolchainsSource(readString(json));

  /// `repoFile`.
  static const repoFile = ToolchainsSource('repoFile');
  /// `project`.
  static const project = ToolchainsSource('project');
  /// `none`.
  static const none = ToolchainsSource('none');

  /// Every value this version knows.
  static const List<ToolchainsSource> known = [repoFile, project, none];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `VMDeleteRequest`.
final class VmDeleteRequest {
  /// Creates the value from its fields.
  const VmDeleteRequest({
    required this.id,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory VmDeleteRequest.fromJson(Object? json) {
    final object = readObject(json);
    return VmDeleteRequest(
      id: readField(object, 'id', readString),
    );
  }

  /// `id`.
  final String id;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'id': id,
  };
}

/// `VMPhase`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const VmPhase(String raw) {
  /// Reads the JSON form.
  factory VmPhase.fromJson(Object? json) => VmPhase(readString(json));

  /// `cloning`.
  static const cloning = VmPhase('cloning');
  /// `booting`.
  static const booting = VmPhase('booting');
  /// `registering`.
  static const registering = VmPhase('registering');
  /// `warm`.
  static const warm = VmPhase('warm');
  /// `ready`.
  static const ready = VmPhase('ready');
  /// `busy`.
  static const busy = VmPhase('busy');
  /// `deleting`.
  static const deleting = VmPhase('deleting');
  /// `failed`.
  static const failed = VmPhase('failed');

  /// Every value this version knows.
  static const List<VmPhase> known = [cloning, booting, registering, warm, ready, busy, deleting, failed];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `VMRecord`.
final class VmRecord {
  /// Creates the value from its fields.
  const VmRecord({
    this.awaitingJob,
    this.cpus,
    required this.createdAt,
    this.error,
    required this.id,
    this.image,
    this.ip,
    this.isolation,
    this.job,
    this.memoryGb,
    this.outsideRunner,
    required this.phase,
    this.platform,
    this.pool,
    this.pooled,
    this.repos,
    this.retiring,
    this.runnerName,
    this.runnerSudo,
    this.runners,
    this.runningJobs,
    this.runtime,
    this.sandbox,
    this.softnet,
    this.unattributedReason,
    required this.updatedAt,
    this.usage,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory VmRecord.fromJson(Object? json) {
    final object = readObject(json);
    return VmRecord(
      awaitingJob: readOptional(object, 'awaitingJob', readBool),
      cpus: readOptional(object, 'cpus', readInt),
      createdAt: readField(object, 'createdAt', ReferenceDate.fromJson),
      error: readOptional(object, 'error', readString),
      id: readField(object, 'id', readString),
      image: readOptional(object, 'image', readString),
      ip: readOptional(object, 'ip', readString),
      isolation: readOptional(object, 'isolation', readString),
      job: readOptional(object, 'job', readString),
      memoryGb: readOptional(object, 'memoryGB', readInt),
      outsideRunner: readOptional(object, 'outsideRunner', readBool),
      phase: readField(object, 'phase', VmPhase.fromJson),
      platform: readOptional(object, 'platform', readString),
      pool: readOptional(object, 'pool', readString),
      pooled: readOptional(object, 'pooled', readBool),
      repos: readOptional(object, 'repos', listOf(readString)),
      retiring: readOptional(object, 'retiring', readBool),
      runnerName: readOptional(object, 'runnerName', readString),
      runnerSudo: readOptional(object, 'runnerSudo', readBool),
      runners: readOptional(object, 'runners', readInt),
      runningJobs: readOptional(object, 'runningJobs', listOf(RunningJobStamp.fromJson)),
      runtime: readOptional(object, 'runtime', readString),
      sandbox: readOptional(object, 'sandbox', readBool),
      softnet: readOptional(object, 'softnet', readBool),
      unattributedReason: readOptional(object, 'unattributedReason', readString),
      updatedAt: readField(object, 'updatedAt', ReferenceDate.fromJson),
      usage: readOptional(object, 'usage', ResourceUsage.fromJson),
    );
  }

  /// `awaitingJob`.
  final bool? awaitingJob;

  /// `cpus`.
  final int? cpus;

  /// `createdAt`.
  final ReferenceDate createdAt;

  /// `error`.
  final String? error;

  /// `id`.
  final String id;

  /// `image`.
  final String? image;

  /// `ip`.
  final String? ip;

  /// `isolation`.
  final String? isolation;

  /// `job`.
  final String? job;

  /// `memoryGB`.
  final int? memoryGb;

  /// `outsideRunner`.
  final bool? outsideRunner;

  /// `phase`.
  final VmPhase phase;

  /// `platform`.
  final String? platform;

  /// `pool`.
  final String? pool;

  /// `pooled`.
  final bool? pooled;

  /// `repos`.
  final List<String>? repos;

  /// `retiring`.
  final bool? retiring;

  /// `runnerName`.
  final String? runnerName;

  /// `runnerSudo`.
  final bool? runnerSudo;

  /// `runners`.
  final int? runners;

  /// `runningJobs`.
  final List<RunningJobStamp>? runningJobs;

  /// `runtime`.
  final String? runtime;

  /// `sandbox`.
  final bool? sandbox;

  /// `softnet`.
  final bool? softnet;

  /// `unattributedReason`.
  final String? unattributedReason;

  /// `updatedAt`.
  final ReferenceDate updatedAt;

  /// `usage`.
  final ResourceUsage? usage;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'awaitingJob': ?awaitingJob,
    'cpus': ?cpus,
    'createdAt': createdAt,
    'error': ?error,
    'id': id,
    'image': ?image,
    'ip': ?ip,
    'isolation': ?isolation,
    'job': ?job,
    'memoryGB': ?memoryGb,
    'outsideRunner': ?outsideRunner,
    'phase': phase,
    'platform': ?platform,
    'pool': ?pool,
    'pooled': ?pooled,
    'repos': ?repos,
    'retiring': ?retiring,
    'runnerName': ?runnerName,
    'runnerSudo': ?runnerSudo,
    'runners': ?runners,
    'runningJobs': ?runningJobs,
    'runtime': ?runtime,
    'sandbox': ?sandbox,
    'softnet': ?softnet,
    'unattributedReason': ?unattributedReason,
    'updatedAt': updatedAt,
    'usage': ?usage,
  };
}

/// `VideoCreateRequest`.
final class VideoCreateRequest {
  /// Creates the value from its fields.
  const VideoCreateRequest({
    required this.repository,
    required this.video,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory VideoCreateRequest.fromJson(Object? json) {
    final object = readObject(json);
    return VideoCreateRequest(
      repository: readField(object, 'repository', readString),
      video: readField(object, 'video', readString),
    );
  }

  /// `repository`.
  final String repository;

  /// `video`.
  final String video;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'repository': repository,
    'video': video,
  };
}

/// `VideoMusicAddReply`.
final class VideoMusicAddReply {
  /// Creates the value from its fields.
  const VideoMusicAddReply({
    this.credit,
    this.file,
    this.lines,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory VideoMusicAddReply.fromJson(Object? json) {
    final object = readObject(json);
    return VideoMusicAddReply(
      credit: readOptional(object, 'credit', readString),
      file: readOptional(object, 'file', readString),
      lines: readOptional(object, 'lines', readString),
    );
  }

  /// `credit`.
  final String? credit;

  /// `file`.
  final String? file;

  /// `lines`.
  final String? lines;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'credit': ?credit,
    'file': ?file,
    'lines': ?lines,
  };
}

/// `VideoMusicAddRequest`.
final class VideoMusicAddRequest {
  /// Creates the value from its fields.
  const VideoMusicAddRequest({
    this.allowAttribution,
    required this.repository,
    required this.track,
    required this.video,
    this.volume,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory VideoMusicAddRequest.fromJson(Object? json) {
    final object = readObject(json);
    return VideoMusicAddRequest(
      allowAttribution: readOptional(object, 'allowAttribution', readBool),
      repository: readField(object, 'repository', readString),
      track: readField(object, 'track', readString),
      video: readField(object, 'video', readString),
      volume: readOptional(object, 'volume', readDouble),
    );
  }

  /// `allowAttribution`.
  final bool? allowAttribution;

  /// `repository`.
  final String repository;

  /// `track`.
  final String track;

  /// `video`.
  final String video;

  /// `volume`.
  final double? volume;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'allowAttribution': ?allowAttribution,
    'repository': repository,
    'track': track,
    'video': video,
    'volume': ?volume,
  };
}

/// `VideoMusicSearchReply`.
final class VideoMusicSearchReply {
  /// Creates the value from its fields.
  const VideoMusicSearchReply({
    required this.tracks,
    this.warning,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory VideoMusicSearchReply.fromJson(Object? json) {
    final object = readObject(json);
    return VideoMusicSearchReply(
      tracks: readField(object, 'tracks', listOf(VideoMusicTrack.fromJson)),
      warning: readOptional(object, 'warning', readString),
    );
  }

  /// `tracks`.
  final List<VideoMusicTrack> tracks;

  /// `warning`.
  final String? warning;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'tracks': tracks,
    'warning': ?warning,
  };
}

/// `VideoMusicSearchRequest`.
final class VideoMusicSearchRequest {
  /// Creates the value from its fields.
  const VideoMusicSearchRequest({
    this.allowAttribution,
    required this.query,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory VideoMusicSearchRequest.fromJson(Object? json) {
    final object = readObject(json);
    return VideoMusicSearchRequest(
      allowAttribution: readOptional(object, 'allowAttribution', readBool),
      query: readField(object, 'query', readString),
    );
  }

  /// `allowAttribution`.
  final bool? allowAttribution;

  /// `query`.
  final String query;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'allowAttribution': ?allowAttribution,
    'query': query,
  };
}

/// `VideoMusicTrack`.
final class VideoMusicTrack {
  /// Creates the value from its fields.
  const VideoMusicTrack({
    required this.builtIn,
    this.creator,
    this.durationSeconds,
    required this.id,
    required this.license,
    this.page,
    required this.source,
    required this.title,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory VideoMusicTrack.fromJson(Object? json) {
    final object = readObject(json);
    return VideoMusicTrack(
      builtIn: readField(object, 'builtIn', readBool),
      creator: readOptional(object, 'creator', readString),
      durationSeconds: readOptional(object, 'durationSeconds', readDouble),
      id: readField(object, 'id', readString),
      license: readField(object, 'license', readString),
      page: readOptional(object, 'page', readString),
      source: readField(object, 'source', readString),
      title: readField(object, 'title', readString),
    );
  }

  /// `builtIn`.
  final bool builtIn;

  /// `creator`.
  final String? creator;

  /// `durationSeconds`.
  final double? durationSeconds;

  /// `id`.
  final String id;

  /// `license`.
  final String license;

  /// `page`.
  final String? page;

  /// `source`.
  final String source;

  /// `title`.
  final String title;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'builtIn': builtIn,
    'creator': ?creator,
    'durationSeconds': ?durationSeconds,
    'id': id,
    'license': license,
    'page': ?page,
    'source': source,
    'title': title,
  };
}

/// `VideoMusicUse`.
final class VideoMusicUse {
  /// Creates the value from its fields.
  const VideoMusicUse({
    required this.track,
    required this.video,
    this.volume,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory VideoMusicUse.fromJson(Object? json) {
    final object = readObject(json);
    return VideoMusicUse(
      track: readField(object, 'track', readString),
      video: readField(object, 'video', readString),
      volume: readOptional(object, 'volume', readDouble),
    );
  }

  /// `track`.
  final String track;

  /// `video`.
  final String video;

  /// `volume`.
  final double? volume;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'track': track,
    'video': video,
    'volume': ?volume,
  };
}

/// `VideoProjectsReply`.
final class VideoProjectsReply {
  /// Creates the value from its fields.
  const VideoProjectsReply({
    required this.music,
    required this.outputPath,
    required this.repository,
    required this.savedTracks,
    required this.videos,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory VideoProjectsReply.fromJson(Object? json) {
    final object = readObject(json);
    return VideoProjectsReply(
      music: readField(object, 'music', listOf(VideoMusicUse.fromJson)),
      outputPath: readField(object, 'outputPath', readString),
      repository: readField(object, 'repository', readString),
      savedTracks: readField(object, 'savedTracks', listOf(VideoSavedTrack.fromJson)),
      videos: readField(object, 'videos', listOf(readString)),
    );
  }

  /// `music`.
  final List<VideoMusicUse> music;

  /// `outputPath`.
  final String outputPath;

  /// `repository`.
  final String repository;

  /// `savedTracks`.
  final List<VideoSavedTrack> savedTracks;

  /// `videos`.
  final List<String> videos;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'music': music,
    'outputPath': outputPath,
    'repository': repository,
    'savedTracks': savedTracks,
    'videos': videos,
  };
}

/// `VideoProjectsRequest`.
final class VideoProjectsRequest {
  /// Creates the value from its fields.
  const VideoProjectsRequest({
    required this.repository,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory VideoProjectsRequest.fromJson(Object? json) {
    final object = readObject(json);
    return VideoProjectsRequest(
      repository: readField(object, 'repository', readString),
    );
  }

  /// `repository`.
  final String repository;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'repository': repository,
  };
}

/// `VideoSavedTrack`.
final class VideoSavedTrack {
  /// Creates the value from its fields.
  const VideoSavedTrack({
    this.creator,
    required this.file,
    required this.license,
    this.page,
    required this.source,
    required this.title,
    required this.usedBy,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory VideoSavedTrack.fromJson(Object? json) {
    final object = readObject(json);
    return VideoSavedTrack(
      creator: readOptional(object, 'creator', readString),
      file: readField(object, 'file', readString),
      license: readField(object, 'license', readString),
      page: readOptional(object, 'page', readString),
      source: readField(object, 'source', readString),
      title: readField(object, 'title', readString),
      usedBy: readField(object, 'usedBy', listOf(readString)),
    );
  }

  /// `creator`.
  final String? creator;

  /// `file`.
  final String file;

  /// `license`.
  final String license;

  /// `page`.
  final String? page;

  /// `source`.
  final String source;

  /// `title`.
  final String title;

  /// `usedBy`.
  final List<String> usedBy;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'creator': ?creator,
    'file': file,
    'license': license,
    'page': ?page,
    'source': source,
    'title': title,
    'usedBy': usedBy,
  };
}

/// `VolumeDeleteRequest`.
final class VolumeDeleteRequest {
  /// Creates the value from its fields.
  const VolumeDeleteRequest({
    required this.name,
    required this.runtime,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory VolumeDeleteRequest.fromJson(Object? json) {
    final object = readObject(json);
    return VolumeDeleteRequest(
      name: readField(object, 'name', readString),
      runtime: readField(object, 'runtime', RuntimeId.fromJson),
    );
  }

  /// `name`.
  final String name;

  /// `runtime`.
  final RuntimeId runtime;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'name': name,
    'runtime': runtime,
  };
}

/// `WorkflowReadJob`.
final class WorkflowReadJob {
  /// Creates the value from its fields.
  const WorkflowReadJob({
    required this.id,
    required this.name,
    required this.runsOn,
    required this.steps,
    this.unsupported,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory WorkflowReadJob.fromJson(Object? json) {
    final object = readObject(json);
    return WorkflowReadJob(
      id: readField(object, 'id', readString),
      name: readField(object, 'name', readString),
      runsOn: readField(object, 'runsOn', readString),
      steps: readField(object, 'steps', readInt),
      unsupported: readOptional(object, 'unsupported', readString),
    );
  }

  /// `id`.
  final String id;

  /// `name`.
  final String name;

  /// `runsOn`.
  final String runsOn;

  /// `steps`.
  final int steps;

  /// `unsupported`.
  final String? unsupported;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'runsOn': runsOn,
    'steps': steps,
    'unsupported': ?unsupported,
  };
}

/// `WorkflowReadReply`.
final class WorkflowReadReply {
  /// Creates the value from its fields.
  const WorkflowReadReply({
    required this.folder,
    required this.jobs,
    required this.name,
    required this.path,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory WorkflowReadReply.fromJson(Object? json) {
    final object = readObject(json);
    return WorkflowReadReply(
      folder: readField(object, 'folder', readString),
      jobs: readField(object, 'jobs', listOf(WorkflowReadJob.fromJson)),
      name: readField(object, 'name', readString),
      path: readField(object, 'path', readString),
    );
  }

  /// `folder`.
  final String folder;

  /// `jobs`.
  final List<WorkflowReadJob> jobs;

  /// `name`.
  final String name;

  /// `path`.
  final String path;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'folder': folder,
    'jobs': jobs,
    'name': name,
    'path': path,
  };
}

/// `WorkflowReadRequest`.
final class WorkflowReadRequest {
  /// Creates the value from its fields.
  const WorkflowReadRequest({
    required this.path,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory WorkflowReadRequest.fromJson(Object? json) {
    final object = readObject(json);
    return WorkflowReadRequest(
      path: readField(object, 'path', readString),
    );
  }

  /// `path`.
  final String path;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'path': path,
  };
}

/// `WorkflowTestJob`.
final class WorkflowTestJob {
  /// Creates the value from its fields.
  const WorkflowTestJob({
    this.durationSeconds,
    required this.id,
    required this.name,
    required this.state,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory WorkflowTestJob.fromJson(Object? json) {
    final object = readObject(json);
    return WorkflowTestJob(
      durationSeconds: readOptional(object, 'durationSeconds', readInt),
      id: readField(object, 'id', readString),
      name: readField(object, 'name', readString),
      state: readField(object, 'state', PipelineStepState.fromJson),
    );
  }

  /// `durationSeconds`.
  final int? durationSeconds;

  /// `id`.
  final String id;

  /// `name`.
  final String name;

  /// `state`.
  final PipelineStepState state;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'durationSeconds': ?durationSeconds,
    'id': id,
    'name': name,
    'state': state,
  };
}

/// `WorkflowTestOutcome`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const WorkflowTestOutcome(String raw) {
  /// Reads the JSON form.
  factory WorkflowTestOutcome.fromJson(Object? json) => WorkflowTestOutcome(readString(json));

  /// `succeeded`.
  static const succeeded = WorkflowTestOutcome('succeeded');
  /// `partial`.
  static const partial = WorkflowTestOutcome('partial');
  /// `failed`.
  static const failed = WorkflowTestOutcome('failed');
  /// `skipped`.
  static const skipped = WorkflowTestOutcome('skipped');

  /// Every value this version knows.
  static const List<WorkflowTestOutcome> known = [succeeded, partial, failed, skipped];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `WorkflowTestStatus`.
final class WorkflowTestStatus {
  /// Creates the value from its fields.
  const WorkflowTestStatus({
    required this.jobs,
    required this.notices,
    this.outcome,
    required this.path,
    required this.unsupportedSkips,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory WorkflowTestStatus.fromJson(Object? json) {
    final object = readObject(json);
    return WorkflowTestStatus(
      jobs: readField(object, 'jobs', listOf(WorkflowTestJob.fromJson)),
      notices: readField(object, 'notices', listOf(readString)),
      outcome: readOptional(object, 'outcome', WorkflowTestOutcome.fromJson),
      path: readField(object, 'path', readString),
      unsupportedSkips: readField(object, 'unsupportedSkips', listOf(readString)),
    );
  }

  /// `jobs`.
  final List<WorkflowTestJob> jobs;

  /// `notices`.
  final List<String> notices;

  /// `outcome`.
  final WorkflowTestOutcome? outcome;

  /// `path`.
  final String path;

  /// `unsupportedSkips`.
  final List<String> unsupportedSkips;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'jobs': jobs,
    'notices': notices,
    'outcome': ?outcome,
    'path': path,
    'unsupportedSkips': unsupportedSkips,
  };
}
