import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../state/config_controller.dart';
import '../../components/app_banner.dart';
import '../../components/basics.dart';
import '../../components/open_target.dart';
import '../../sheets/edit_config_sheet.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';

/// Opens `config.yaml` with its usual app, and tells the user where it is when that does not work.
Future<void> openConfigFile(BuildContext context) async {
  final path = context.read<ConfigController>().value?.path;
  if (path != null) await openFileAt(context, path);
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

/// Says that `config.yaml` does not load where the page has its editor, which the button opens. Nothing when it does.
List<Widget> configEditorBanner(BuildContext context, {required WidthClass widthClass}) => [
  if (context.watch<ConfigController>().value?.problem case final problem?)
    AppBanner(
      context.t.runtimesPage.configProblem.banner(reason: problem),
      widthClass: widthClass,
      color: context.colors.error,
      action: AppButton(context.t.runtimesPage.editYaml, small: true, onPressed: () => showEditConfig(context)),
    ),
];
