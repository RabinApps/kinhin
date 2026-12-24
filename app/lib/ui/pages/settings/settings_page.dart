import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../components/page_layout.dart';
import '../../theme/width_class.dart';

/// The Settings page. Not built yet.
class SettingsPage extends StatelessWidget {
  /// Creates the page.
  const SettingsPage({super.key, required this.widthClass});

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) => PageLayout(
    widthClass: widthClass,
    title: context.t.sections.settings,
    banners: [Text(context.t.shell.pageNotBuilt, style: Theme.of(context).textTheme.bodyMedium)],
  );
}
