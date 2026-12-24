import '../client/diagnostics_client.dart';
import '../rpc/rpc_failure.dart';
import '../schema/doctor_report.dart';
import 'live_controller.dart';

/// The checks of the machine, for the Health and Isolation panes. They take seconds, so nothing polls them: the page asks
/// with [check] when it opens and when the user wants to.
final class HealthController extends LiveController<DoctorReport> {
  /// Creates the controller. [_now] is the clock.
  HealthController(this._client, {this._now = DateTime.now});

  final DiagnosticsClient _client;
  final DateTime Function() _now;
  DateTime? _checkedAt;
  bool _isChecking = false;
  bool _isRepairing = false;
  CredentialRepair? _repair;

  /// When the last answer came.
  DateTime? get checkedAt => _checkedAt;

  /// Whether the checks run.
  bool get isChecking => _isChecking;

  /// Whether the Keychain is being asked.
  bool get isRepairing => _isRepairing;

  /// What came of the last [repairCredentials].
  CredentialRepair? get repair => _repair;

  @override
  Future<DoctorReport> fetch() => _client.doctor();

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
