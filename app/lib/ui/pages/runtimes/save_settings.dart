import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/runtimes/runtime_settings.dart';
import '../../../schema/config_file.dart';
import '../../../state/config_controller.dart';
import '../../components/run_action.dart';

/// Makes the changes that [edits] returns for the settings, and says so when that fails. True when it was done.
///
/// A change that comes while another one is being written waits for it, and then [edits] sees the settings as they are:
/// a list may have moved.
Future<bool> saveSettings(BuildContext context, List<ConfigEdit> Function(RuntimeSettings now) edits) {
  final config = context.read<ConfigController>();
  return runAction(context, () async {
    while (config.pending != null) {
      await _nextChange(config);
    }
    if (config.value?.config case final now?) await config.edit(edits(RuntimeSettings(now)));
  }, failureTitle: context.t.runtimesPage.updateFailed);
}

Future<void> _nextChange(Listenable listenable) {
  final changed = Completer<void>();
  void listener() {
    listenable.removeListener(listener);
    changed.complete();
  }

  listenable.addListener(listener);
  return changed.future;
}
