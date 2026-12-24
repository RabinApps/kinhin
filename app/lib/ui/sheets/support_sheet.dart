import 'package:material_ui/material_ui.dart';

import '../../i18n/translations.g.dart';
import '../components/app_row.dart';
import '../components/app_sheet.dart';
import '../components/basics.dart';
import '../components/line_icon.dart';
import '../components/open_target.dart';
import '../theme/colors.dart';

/// Opens the sheet with the ways to support kinhin. Each opens in the browser.
Future<void> showSupport(BuildContext context) => showSheet<void>(context, (context) => const _SupportSheet());

class _SupportSheet extends StatelessWidget {
  const _SupportSheet();

  @override
  Widget build(BuildContext context) {
    final t = context.t.settings.support;
    final text = Theme.of(context).textTheme;
    // The same as `SupportLinks` in Sources/KinhinKit/Core/SupportLinks.swift.
    Widget channel(LineIcon icon, String name, String detail, String address) => AppRow(
      leading: LineIconView(icon, color: context.colors.accentText),
      title: name,
      lines: [detail],
      trailing: const LineIconView(LineIcon.forward),
      onTap: () => openAddress(context, address),
    );
    return AppSheet(
      title: t.title,
      subtitle: t.message,
      maxWidth: 380,
      actions: [AppButton(context.t.common.close, kind: ButtonKind.primary, onPressed: () => Navigator.pop(context))],
      children: [
        Column(
          children: [
            channel(LineIcon.accounts, 'GitHub Sponsors', t.gitHub, 'https://github.com/sponsors/RabinApps'),
            channel(LineIcon.bolt, 'PayPal', t.payPal, 'https://www.paypal.com/donate/?hosted_button_id=YEJ37WF4Q3HPC'),
            channel(LineIcon.star, 'Buy Me a Coffee', t.coffee, 'https://buymeacoffee.com/rabinapps'),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(t.wantLogo, style: text.bodySmall),
            AppButton(
              t.becomeSponsor,
              small: true,
              onPressed: () => openAddress(context, 'mailto:support@rabinapps.com?subject=kinhin%20sponsorship'),
            ),
          ],
        ),
      ],
    );
  }
}
