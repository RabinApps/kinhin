import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../components/app_sheet.dart';
import '../../components/basics.dart';
import '../../components/link_text.dart';
import '../../words/common_words.dart';

/// What a sandboxed task can still reach: on a Mac as the tests against hostile jobs found it, on Linux by the rules of
/// its sandbox.
class ReachSheet extends StatelessWidget {
  /// Creates the sheet.
  const ReachSheet({super.key, required this.onMac});

  /// Whether the daemon runs on a Mac.
  final bool onMac;

  @override
  Widget build(BuildContext context) {
    final t = context.t.isolation.reach;
    final text = Theme.of(context).textTheme;
    return AppSheet(
      title: t.title,
      maxWidth: 440,
      actions: [AppButton(context.t.common.close, isDefault: true, onPressed: () => Navigator.pop(context))],
      children: [
        for (final (title, detail) in [
          if (onMac) ...[
            (t.ownUser, t.ownUserText),
            (t.xcode, t.xcodeText),
            (t.sandboxUser, t.sandboxUserText),
          ] else ...[
            (t.ownUser, t.ownUserTextLinux),
            (t.kernel, t.kernelText),
          ],
          (t.network, t.networkText),
          (t.closed, onMac ? t.closedText : t.closedTextLinux),
        ])
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Text(title.withoutTicks, style: text.labelLarge),
              Text(detail.withoutTicks, style: text.bodySmall),
            ],
          ),
        LinkText(t.guide, 'https://github.com/RabinApps/kinhin/blob/main/docs/isolation.md'),
      ],
    );
  }
}
