import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../theme/width_class.dart';

/// The setup wizard, which is the whole window until setup is done. Not built yet.
class SetupWizard extends StatelessWidget {
  /// Creates the wizard.
  const SetupWizard({super.key, required this.widthClass});

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Padding(
      padding: EdgeInsets.all(widthClass.pagePadding),
      child: Text(context.t.shell.pageNotBuilt, style: Theme.of(context).textTheme.bodyMedium),
    ),
  );
}
