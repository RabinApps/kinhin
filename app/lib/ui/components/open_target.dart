import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../desktop/desktop.dart';
import '../../i18n/translations.g.dart';
import 'app_dialog.dart';

/// Opens [address] in the browser, and says so when nothing could.
Future<void> openAddress(BuildContext context, String address) =>
    _open(context, address, context.read<Desktop>().openLink(Uri.parse(address)));

/// Opens the file or folder at [path], and says so when nothing could.
Future<void> openFileAt(BuildContext context, String path) =>
    _open(context, path, context.read<Desktop>().openPath(path));

Future<void> _open(BuildContext context, String target, Future<bool> opening) async {
  if (await opening || !context.mounted) return;
  final t = context.t.settings;
  await showFailure(
    context,
    title: t.cannotOpen(target: target),
    message: target,
  );
}
