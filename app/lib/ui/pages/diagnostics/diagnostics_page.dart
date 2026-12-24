import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../components/page_layout.dart';
import '../../theme/width_class.dart';

/// The Diagnostics page. Not built yet.
class DiagnosticsPage extends StatelessWidget {
  /// Creates the page.
  const DiagnosticsPage({super.key, required this.widthClass});

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) => PageLayout(
    widthClass: widthClass,
    title: context.t.sections.diagnostics,
    banners: [Text(context.t.shell.pageNotBuilt, style: Theme.of(context).textTheme.bodyMedium)],
  );
}
