import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../components/app_sheet.dart';
import '../../components/basics.dart';
import '../../components/link_text.dart';
import '../../words/common_words.dart';

/// What a sandboxed task can still reach, as the tests against hostile jobs found it.
class ReachSheet extends StatelessWidget {
  /// Creates the sheet. [onMac] is whether the daemon runs on a Mac, which has more to say.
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
          (t.ownUser, t.ownUserText),
          if (onMac) ...[(t.xcode, t.xcodeText), (t.sandboxUser, t.sandboxUserText)],
          (t.network, t.networkText),
          (t.closed, t.closedText),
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
