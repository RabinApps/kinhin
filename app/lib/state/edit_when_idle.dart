import 'dart:async';

import 'package:kinhin_schema/kinhin_schema.dart';

import '../schema/config_file.dart';
import 'config_controller.dart';

/// Makes the edits that [edits] finds, once no other change to the file is under way: the [ConfigController] does one at
/// a time and ignores the rest. True when there was something to change. Throws an `RpcFailure` like
/// [ConfigController.edit].
Future<bool> editWhenIdle(ConfigController controller, List<ConfigEdit> Function(Config config) edits) async {
  while (controller.pending != null) {
    final changed = Completer<void>();
    void onChange() => changed.isCompleted ? null : changed.complete();
    controller.addListener(onChange);
    await changed.future;
    controller.removeListener(onChange);
  }
  final config = controller.value?.config;
  final list = config == null ? const <ConfigEdit>[] : edits(config);
  if (list.isNotEmpty) await controller.edit(list);
  return list.isNotEmpty;
}
