import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../components/basics.dart';
import '../../components/code_box.dart';
import '../../components/open_target.dart';
import '../../words/common_words.dart';
import '../accounts/accounts_words.dart';

/// "Every repo needs its own toolchains", with the three files to copy.
class ToolchainsGuide extends StatefulWidget {
  /// Creates the guide.
  const ToolchainsGuide({super.key});

  /// The guide in the docs.
  static final docs = Uri.parse(
    'https://github.com/RabinApps/kinhin/blob/main/docs/toolchains.md#per-project-toolchains',
  );

  @override
  State<ToolchainsGuide> createState() => _ToolchainsGuideState();
}

class _ToolchainsGuideState extends State<ToolchainsGuide> {
  String? _copied;

  @override
  Widget build(BuildContext context) {
    final t = context.t.setup.tune;
    final text = Theme.of(context).textTheme;
    final examples = [
      (t.repoTitle, t.repoNote, 'toolchains:\n  specs: [go@1.22.5, node@20]'),
      (
        t.honorTitle,
        context.onMac ? t.honorNote.mac : t.honorNote.computer,
        'projects:\n  - pattern: "acme/api"\n    repo_file: true',
      ),
      (
        t.directTitle,
        t.directNote,
        'projects:\n  - pattern: "acme/api"\n    toolchains:\n      specs: [go@1.22.5, node@20]',
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text(t.toolchains, style: text.labelLarge)),
        const SizedBox(height: 2),
        Text(t.intro, style: text.bodySmall),
        for (final (title, note, yaml) in examples) ...[
          const SizedBox(height: 12),
          Row(
            spacing: 8,
            children: [
              Expanded(child: Text(title, style: text.labelMedium)),
              AppButton(
                _copied == yaml ? context.t.setup.install.copied : context.t.common.copy,
                small: true,
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: yaml)).ignore();
                  setState(() => _copied = yaml);
                },
              ),
            ],
          ),
          Text(note, style: text.bodySmall),
          CodeBox(yaml),
        ],
        Note(t.none.withoutTicks),
        const SizedBox(height: 8),
        AppButton(t.docs, small: true, onPressed: () => openAddress(context, '${ToolchainsGuide.docs}')),
      ],
    );
  }
}
