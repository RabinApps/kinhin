import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../desktop/desktop.dart';
import '../../i18n/translations.g.dart';
import '../theme/colors.dart';
import 'app_dialog.dart';

/// A line of text that opens a page in the browser.
class LinkText extends StatelessWidget {
  /// Creates the link.
  const LinkText(this.label, this.address, {super.key});

  /// What the page is.
  final String label;

  /// Where it is.
  final String address;

  Future<void> _open(BuildContext context) async {
    final opened = await context.read<Desktop>().openLink(Uri.parse(address));
    if (opened || !context.mounted) return;
    await showFailure(context, title: context.t.common.linkFailed, message: address);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    link: true,
    child: InkWell(
      onTap: () => _open(context),
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(label, style: Theme.of(context).textTheme.bodySmall!.copyWith(color: context.colors.accentText)),
      ),
    ),
  );
}
