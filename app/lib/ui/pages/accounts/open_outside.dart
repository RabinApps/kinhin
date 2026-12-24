import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../desktop/desktop.dart';
import '../../../i18n/translations.g.dart';
import '../../../state/config_controller.dart';
import '../../components/app_banner.dart';
import '../../components/app_dialog.dart';
import '../../components/basics.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';

/// Opens [page] in the browser, and tells the user its address when that does not work.
Future<void> openPage(BuildContext context, Uri page) => _open(context, '$page', (desktop) => desktop.openLink(page));

/// Opens `config.yaml` with its usual app, and tells the user where it is when that does not work.
Future<void> openConfigFile(BuildContext context) async {
  final path = context.read<ConfigController>().value?.path;
  if (path != null) await _open(context, path, (desktop) => desktop.openPath(path));
}

Future<void> _open(BuildContext context, String what, Future<bool> Function(Desktop desktop) open) async {
  final opened = await open(context.read<Desktop>());
  if (opened || !context.mounted) return;
  await showFailure(context, title: context.t.accounts.openFailed, message: what);
}

/// Says that `config.yaml` does not load, and opens it. Nothing when it does.
List<Widget> configProblemBanner(BuildContext context, {required WidthClass widthClass}) => [
  if (context.watch<ConfigController>().value?.problem case final problem?)
    AppBanner(
      context.t.accounts.configProblem(reason: problem),
      widthClass: widthClass,
      color: context.colors.error,
      action: AppButton(context.t.accounts.openConfig, small: true, onPressed: () => openConfigFile(context)),
    ),
];
