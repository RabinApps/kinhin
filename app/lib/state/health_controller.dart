import 'package:kinhin_schema/kinhin_schema.dart';

import '../client/diagnostics_client.dart';
import '../rpc/rpc_failure.dart';
import '../schema/doctor_report.dart';
import 'live_controller.dart';

/// The checks of the machine, for the Health and Isolation panes. They take seconds, so nothing polls them: the page asks
/// with [check] when it opens and when the user wants to.
final class HealthController extends LiveController<DoctorReport> {
  /// Creates the controller. [_withoutDaemon] checks the machine when the daemon cannot, and [_now] is the clock.
  HealthController(this._client, {this._withoutDaemon, this._now = DateTime.now});

  final DiagnosticsClient _client;
  final Future<DoctorReport> Function()? _withoutDaemon;
  final DateTime Function() _now;
  DateTime? _checkedAt;
  bool _isChecking = false;
  bool _isRepairing = false;
  CredentialRepairReply? _repair;

  /// When the last answer came.
  DateTime? get checkedAt => _checkedAt;

  /// Whether the checks run.
  bool get isChecking => _isChecking;

  /// Whether the Keychain is being asked.
  bool get isRepairing => _isRepairing;

  /// What came of the last [repairCredentials].
  CredentialRepairReply? get repair => _repair;

  @override
  Future<DoctorReport> fetch() async {
    try {
      return await _client.doctor();
    } on RpcFailure catch (failure) {
      final check = switch (failure) {
        DaemonNotRunning() || DaemonTimedOut() || DaemonTooOld() => _withoutDaemon,
        _ => null,
      };
      if (check == null) rethrow;
      try {
        return await check();
      } on DaemonRefused {
        rethrow;
      } on RpcFailure {
        // It could not look either. What is wrong with the daemon says more.
        throw failure;
      }
    }
  }

  @override
  void onAnswer(DoctorReport value) => _checkedAt = _now();

  /// Runs the checks. It does nothing while they run.
  Future<void> check() async {
    if (_isChecking) return;
    _isChecking = true;
    notify();
    await refresh();
    _isChecking = false;
    notify();
  }

  /// Lets the user give this build access to the stored tokens again. Throws an [RpcFailure].
  Future<void> repairCredentials() async {
    if (_isRepairing) return;
    _isRepairing = true;
    _repair = null;
    notify();
    try {
      _repair = await _client.repairCredentials();
    } finally {
      _isRepairing = false;
      notify();
    }
  }
}
