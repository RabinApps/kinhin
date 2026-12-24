import 'package:material_ui/material_ui.dart';

import '../../i18n/translations.g.dart';
import '../../rpc/rpc_failure.dart';
import '../words/common_words.dart';
import 'app_dialog.dart';

/// Does [action], and shows [failureTitle] with the reason when the daemon does not. True when it was done.
Future<bool> runAction(BuildContext context, Future<void> Function() action, {required String failureTitle}) async {
  try {
    await action();
    return true;
  } on RpcFailure catch (failure) {
    if (context.mounted) {
      await showFailure(context, title: failureTitle, message: context.t.failureReason(failure));
    }
    return false;
  }
}
