import 'package:kinhin_schema/kinhin_schema.dart';

import '../schema/config_file.dart';
import 'config_controller.dart';

/// Makes the edits that [edits] finds, once no other change to the file is under way: the [ConfigController] does one at
/// a time and ignores the rest. True when there was something to change. Throws an `RpcFailure` like
/// [ConfigController.edit].
///
/// Only with [creates] does it make a file where there is none: the setup does that. Elsewhere a file that is gone is a
/// surprise, and a new one with the usual settings would be another fleet.
Future<bool> editWhenIdle(
  ConfigController controller,
  List<ConfigEdit> Function(Config config) edits, {
  bool creates = false,
}) async {
  while (controller.pending != null) {
    await controller.nextChange();
  }
  final config = creates ? controller.value?.draft : controller.value?.config;
  final list = config == null ? const <ConfigEdit>[] : edits(config);
  if (list.isNotEmpty) await controller.edit(list);
  return list.isNotEmpty;
}
