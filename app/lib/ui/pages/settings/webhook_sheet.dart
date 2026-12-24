import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/alert_settings.dart';
import '../../../rpc/rpc_failure.dart';
import '../../../schema/host_info.dart';
import '../../../state/config_controller.dart';
import '../../../state/host_controller.dart';
import '../../../state/settings_controller.dart';
import '../../components/app_dialog.dart';
import '../../components/app_sheet.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/fields.dart';
import '../../theme/colors.dart';
import '../../words/common_words.dart';

/// Opens the form for a new webhook, or for [webhook]. The answer is the name of the one that was saved, or null.
Future<String?> showWebhookSheet(BuildContext context, [Webhook? webhook]) =>
    showSheet<String>(context, (context) => _WebhookSheet(webhook));

class _WebhookSheet extends StatefulWidget {
  const _WebhookSheet(this.webhook);

  final Webhook? webhook;

  @override
  State<_WebhookSheet> createState() => _WebhookSheetState();
}

class _WebhookSheetState extends State<_WebhookSheet> {
  late final _draft = WebhookDraft(widget.webhook);
  bool _saving = false;

  /// Why it could not be saved.
  String? _problem;

  Future<void> _save() async {
    final t = context.t;
    final config = context.read<ConfigController>();
    final settings = context.read<SettingsController>();
    // The file as it is now, which may have changed since the sheet was opened.
    final file = config.value?.config;
    if (_draft.lacksEvents || config.pending != null || file == null) {
      setState(() => _problem = _draft.lacksEvents ? t.settings.webhook.noEvents : t.settings.stillSaving);
      return;
    }
    setState(() {
      _saving = true;
      _problem = null;
    });
    final (edits, :account) = AlertSettings(file).save(_draft);
    try {
      await config.edit(edits);
    } on RpcFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _problem = t.failureReason(failure);
      });
      return;
    }
    String? tokenProblem;
    if (account != null) {
      try {
        await settings.storeAlertToken(account, _draft.token.trim());
      } on RpcFailure catch (failure) {
        tokenProblem = t.settings.webhook.tokenNotStored(reason: t.failureReason(failure));
      }
    }
    if (!mounted) return;
    if (tokenProblem != null) await showFailure(context, title: _draft.name.trim(), message: tokenProblem);
    if (mounted) Navigator.pop(context, _draft.name.trim());
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t.settings.webhook;
    final common = context.t.common;
    final editing = widget.webhook != null;
    final onMac = context.select((HostController host) => host.value?.system == HostSystem.macos);
    ValueChanged<T> change<T>(void Function(T value) set) =>
        (value) => setState(() => set(value));
    return AppSheet(
      title: editing ? t.editTitle : t.addTitle,
      maxWidth: 520,
      actions: [
        AppButton(common.cancel, onPressed: () => Navigator.pop(context)),
        AppButton(editing ? common.save : common.add, kind: ButtonKind.primary, onPressed: _saving ? null : _save),
      ],
      children: [
        FieldGrid(
          children: [
            AppTextField(label: t.name, value: _draft.name, onChanged: change((name) => _draft.name = name)),
            AppSelect<ConfigAlertsWebhookFormat>(
              label: t.format,
              value: _draft.format,
              options: {for (final format in ConfigAlertsWebhookFormat.known) format: format.raw},
              onChanged: change((format) => _draft.format = format),
            ),
          ],
        ),
        AppTextField(
          label: t.url,
          value: _draft.url,
          hint: editing ? t.urlKept : t.urlHint,
          secret: true,
          onChanged: change((url) => _draft.url = url),
        ),
        AppTextField(
          label: t.token,
          value: _draft.token,
          hint: onMac ? t.tokenHintMac : t.tokenHint,
          secret: true,
          onChanged: change((token) => _draft.token = token),
        ),
        FieldGrid(
          children: [
            AppSelect<ConfigAlertsMinSeverity?>(
              label: t.minSeverity,
              value: _draft.minSeverity,
              hint: t.defaultSeverity,
              options: {
                null: t.defaultSeverity,
                for (final severity in ConfigAlertsMinSeverity.known) severity: severity.raw,
              },
              onChanged: change((severity) => _draft.minSeverity = severity),
            ),
            const SizedBox.shrink(),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Text(t.events, style: Theme.of(context).textTheme.labelMedium!.copyWith(color: context.colors.textMuted)),
            AppCheckbox(t.allEvents, value: _draft.allEvents, onChanged: change((all) => _draft.allEvents = all)),
            if (!_draft.allEvents)
              FieldGrid(
                minWidth: 130,
                children: [
                  for (final event in {...ConfigAlertsWebhookEvent.known, ..._draft.events})
                    AppCheckbox(
                      event.raw,
                      value: _draft.events.contains(event),
                      onChanged: change((on) => on ? _draft.events.add(event) : _draft.events.remove(event)),
                    ),
                ],
              ),
          ],
        ),
        if (_problem case final problem?)
          Semantics(liveRegion: true, child: Note(problem, color: context.colors.error)),
      ],
    );
  }
}
