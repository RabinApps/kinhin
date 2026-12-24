import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';
import 'open_target.dart';

/// A line of text that opens a page in the browser.
class LinkText extends StatelessWidget {
  /// Creates the link.
  const LinkText(this.label, this.address, {super.key});

  /// What the page is.
  final String label;

  /// Where it is.
  final String address;

  @override
  Widget build(BuildContext context) => Semantics(
    link: true,
    child: InkWell(
      onTap: () => openAddress(context, address),
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(label, style: Theme.of(context).textTheme.bodySmall!.copyWith(color: context.colors.accentText)),
      ),
    ),
  );
}
