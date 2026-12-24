import 'package:kinhin_schema/kinhin_schema.dart';

import '../models/auth_failure.dart';
import '../rpc/rpc_failure.dart';

/// Something worth interrupting the user for.
sealed class FleetAlert {
  const FleetAlert();
}

/// The fleet reports an error that it did not report before.
final class FleetNeedsAttention extends FleetAlert {
  /// Creates the alert.
  const FleetNeedsAttention(this.error);

  /// The error, in the daemon's words.
  final String error;

  /// Whether only a new token fixes it.
  bool get isRejectedToken => looksLikeAuthFailure(error);
}

/// A fleet that answered stopped answering.
final class FleetNotResponding extends FleetAlert {
  /// Creates the alert.
  const FleetNotResponding(this.failure);

  /// Why it does not answer.
  final RpcFailure failure;
}

/// The fleet repaired something by itself.
final class FleetFixedProblem extends FleetAlert {
  /// Creates the alert.
  const FleetFixedProblem(this.detail);

  /// What it did, in the daemon's words.
  final String detail;
}

/// Finds what is new in each answer of the fleet, so that every change is told once. It behaves like `FleetAlerts` in
/// the Swift app. Seeing the same answer again finds nothing.
final class FleetAlerts {
  String? _lastError;
  bool _wasReachable = false;

  /// The repairs known to have succeeded. Null until the first answer that has any news of repairs: those are history.
  Set<String>? _knownRepairs;

  /// What is new now that the fleet answered with [status], or did not answer because of [failure]. Without either
  /// nothing is known yet.
  List<FleetAlert> observe({FleetStatus? status, RpcFailure? failure}) {
    if (failure != null) {
      final stopped = _wasReachable;
      _wasReachable = false;
      return [if (stopped) FleetNotResponding(failure)];
    }
    if (status == null) return const [];
    _wasReachable = true;
    final error = status.lastError;
    final isNew = error != null && error != _lastError;
    _lastError = error;
    return [if (isNew) FleetNeedsAttention(error), ..._newRepairs(status.healing)];
  }

  List<FleetAlert> _newRepairs(HealingSnapshot? healing) {
    // An older daemon has no healing.
    if (healing == null) return const [];
    final succeeded = [
      for (final event in healing.events)
        if (event.outcome == HealingEventOutcome.succeeded) event,
    ];
    final known = _knownRepairs;
    // Only what is still in the journal: an id that left it never comes back.
    _knownRepairs = {for (final event in succeeded) event.id};
    return [
      if (known != null)
        // The journal has the newest first.
        for (final event in succeeded.reversed)
          if (!known.contains(event.id)) FleetFixedProblem(event.detail),
    ];
  }
}
