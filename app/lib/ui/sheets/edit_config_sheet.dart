import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../i18n/translations.g.dart';
import '../../rpc/rpc_failure.dart';
import '../../schema/config_file.dart';
import '../../state/config_controller.dart';
import '../components/app_dialog.dart';
import '../components/app_sheet.dart';
import '../components/basics.dart';
import '../components/fields.dart';
import '../components/open_target.dart';
import '../theme/colors.dart';
import '../words/common_words.dart';

/// Opens `config.yaml` as text, also when it does not load. The daemon keeps the old file unless the new one loads. With
/// a daemon that cannot change the file, it opens in the user's own editor instead.
Future<void> showEditConfig(BuildContext context) async {
  final config = context.read<ConfigController>();
  // The text as it is now, not as the last look found it.
  await config.refresh();
  if (!context.mounted) return;
  switch ((config.failure, config.value)) {
    case (null, final file?) when !file.editable:
      await openFileAt(context, file.path);
    case (null, final file?):
      await showSheet<void>(context, (_) => _EditConfigSheet(file));
    case (final failure, _):
      await showFailure(
        context,
        title: context.t.runtimesPage.editConfig.openFailed,
        message: context.t.failureReason(failure!),
      );
  }
}

class _EditConfigSheet extends StatefulWidget {
  const _EditConfigSheet(this.opened);

  final ConfigFile opened;

  @override
  State<_EditConfigSheet> createState() => _EditConfigSheetState();
}

class _EditConfigSheetState extends State<_EditConfigSheet> {
  late String _text = widget.opened.text;
  late String _revision = widget.opened.revision;
  String? _problem;

  Future<void> _save() async {
    if (_text == widget.opened.text) return Navigator.pop(context);
    final t = context.t;
    final config = context.read<ConfigController>();
    try {
      await config.replace(_revision, _text);
      if (mounted) Navigator.pop(context);
    } on RpcFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        // Someone else saved. The text stays; saving it again is the user's decision to overwrite.
        _problem = failure is ConfigChanged ? t.runtimesPage.editConfig.changed : t.failureReason(failure);
        if (failure is ConfigChanged) _revision = config.value!.revision;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final words = t.runtimesPage.editConfig;
    final saving = context.select((ConfigController config) => config.pending != null);
    return AppSheet(
      title: words.title,
      maxWidth: 520,
      actions: [
        AppButton(t.common.cancel, onPressed: () => Navigator.pop(context)),
        AppButton(t.common.save, kind: ButtonKind.primary, onPressed: saving ? null : _save),
      ],
      children: [
        AppTextField(
          label: '',
          semanticLabel: words.editor,
          mono: true,
          lines: 16,
          value: _text,
          onChanged: (text) => setState(() {
            _text = text;
            _problem = null;
          }),
        ),
        if (_problem case final problem?) Note(problem, color: context.colors.error),
        Note([words.help, if (_text.contains(ConfigFile.mask)) words.masked(mask: ConfigFile.mask)].join(' ')),
      ],
    );
  }
}
