import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../desktop/app_intents.dart';
import '../../i18n/translations.g.dart';
import '../../rpc/rpc_failure.dart';
import '../../state/config_controller.dart';
import '../../state/fleet_controller.dart';
import '../../state/fleet_intents.dart';
import '../../state/health_controller.dart';
import '../../state/setup_controller.dart';
import '../words/intents_text.dart';

/// Carries out the actions of Shortcuts, Siri and Spotlight, for as long as the app runs.
///
/// It opens no window. A hidden window draws no frames, so the words are those of the language at that moment.
class IntentsHost extends StatefulWidget {
  /// Creates the host.
  const IntentsHost(this.intents, {super.key, required this.child});

  /// Where the requests come from.
  final AppIntents intents;

  /// What is in the window.
  final Widget child;

  @override
  State<IntentsHost> createState() => _IntentsHostState();
}

class _IntentsHostState extends State<IntentsHost> {
  @override
  void initState() {
    super.initState();
    widget.intents.connect(
      SpokenIntents(
        FleetIntents(
          fleet: context.read<FleetController>(),
          setup: context.read<SetupController>(),
          config: context.read<ConfigController>(),
          health: context.read<HealthController>(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// [FleetIntents] in words.
final class SpokenIntents implements IntentActions {
  /// Creates the actions.
  const SpokenIntents(this._intents);

  final FleetIntents _intents;

  @override
  Future<String> status() => _spoken(() async => t.fleetSummary(await _intents.status()));

  @override
  Future<String> start() => _setRunning(running: true);

  @override
  Future<String> stop() => _setRunning(running: false);

  Future<String> _setRunning({required bool running}) =>
      _spoken(() async => t.startStopResult(await _intents.setRunning(running: running), running: running));

  @override
  Future<String> pause() => _setPaused(paused: true);

  @override
  Future<String> resume() => _setPaused(paused: false);

  Future<String> _setPaused({required bool paused}) =>
      _spoken(() async => t.pauseResult(await _intents.setPaused(paused: paused), paused: paused));

  @override
  Future<String> doctor() => _spoken(() async => t.doctorSummary(await _intents.doctor()));

  @override
  Future<String> deleteInstance(String? id, {required bool pauseFirst}) => _spoken(
    () async =>
        id == null ? t.intents.vm.notChosen : t.deleteResult(id, await _intents.delete(id, pauseFirst: pauseFirst)),
  );

  @override
  Future<String> diagnoseInstance(String? id) => _spoken(() async {
    if (id == null) return t.intents.vm.notChosen;
    final status = await _intents.status();
    return t.diagnosis(id, status.records.where((record) => record.id == id).firstOrNull);
  });

  @override
  Future<String> setAutoResume({required bool on}) => _spoken(
    () async => t.autoResumeResult(
      on: on,
      changed: await _intents.setAutoResume(on: on),
    ),
  );

  @override
  Future<Map<String, String>> instances() =>
      _spoken(() async => {for (final record in (await _intents.status()).records) record.id: record.phase.raw});

  static Future<T> _spoken<T>(Future<T> Function() work) async {
    try {
      return await work();
    } on IntentRefusal catch (refusal) {
      throw IntentFailed(t.intentRefused(refusal));
    } on DeleteFailedPaused catch (failure) {
      throw IntentFailed('${t.intentFailure(failure.reason)} ${t.intents.vm.stillPaused}');
    } on RpcFailure catch (failure) {
      throw IntentFailed(t.intentFailure(failure));
    }
  }
}
