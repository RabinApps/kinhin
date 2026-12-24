import 'package:kinhin_schema/kinhin_schema.dart';

import '../schema/config_file.dart';
import 'config_controller.dart';
import 'edit_when_idle.dart';

/// Makes the edits that [edits] finds while the setup goes on. It makes the first file when there is none. True when
/// [edits] found any.
///
/// The daemon starts its fleet as soon as the file and the tokens are complete, unless the file says `autostart: false`.
/// So that is in the file from the first edit until the user presses "Start fleet", which writes their choice.
Future<bool> editInSetup(ConfigController config, List<ConfigEdit> Function(Config config) edits) async {
  var hasEdits = false;
  await editWhenIdle(config, creates: true, (config) {
    final list = edits(config);
    hasEdits = list.isNotEmpty;
    return [
      if (hasEdits && config.autostart?.value != false) const SetValues({'autostart': false}),
      ...list,
    ];
  });
  return hasEdits;
}
