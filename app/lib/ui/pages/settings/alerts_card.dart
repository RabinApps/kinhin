import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/alert_settings.dart';
import '../../../rpc/rpc_failure.dart';
import '../../../schema/config_file.dart';
import '../../../schema/host_info.dart';
import '../../../state/config_controller.dart';
import '../../../state/host_controller.dart';
import '../../../state/settings_controller.dart';
import '../../components/app_card.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import '../../words/common_words.dart';
import 'app_cards.dart';
import 'webhook_sheet.dart';

/// The webhooks that hear of problems.
class AlertsCard extends StatefulWidget {
  /// Creates the card for [alerts].
  const AlertsCard(this.alerts, {super.key, required this.widthClass});

  /// The settings; null when the file does not load.
  final AlertSettings? alerts;

  /// The window's class.
  final WidthClass widthClass;

  @override
  State<AlertsCard> createState() => _AlertsCardState();
}

class _AlertsCardState extends State<AlertsCard> {
  /// What came of the last action, and whether it worked.
  (String, {bool worked})? _result;

  /// The webhook whose test is under way.
  String? _testing;

  void _say(String text, {required bool worked}) {
    if (mounted) setState(() => _result = (text, worked: worked));
  }

  Future<void> _save(List<ConfigEdit> edits, String done) async {
    final t = context.t;
    try {
      await context.read<ConfigController>().edit(edits);
      _say(done, worked: true);
    } on RpcFailure catch (failure) {
      _say(t.settings.notSaved(reason: t.failureReason(failure)), worked: false);
    }
  }

  Future<void> _test(String name) async {
    final t = context.t;
    setState(() => _testing = name);
    try {
      await context.read<SettingsController>().testAlert(name);
      _say(t.settings.alerts.tested(name: name), worked: true);
    } on RpcFailure catch (failure) {
      _say(t.settings.alerts.testFailed(name: name, reason: t.failureReason(failure)), worked: false);
    }
    if (mounted) setState(() => _testing = null);
  }

  Future<void> _edit([Webhook? webhook]) async {
    final t = context.t.settings.alerts;
    final saved = await showWebhookSheet(context, webhook);
    if (saved != null) _say(t.saved(name: saved), worked: true);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t.settings.alerts;
    final common = context.t.common;
    final colors = context.colors;
    final config = context.watch<ConfigController>();
    final onMac = context.select((HostController host) => host.value?.system == HostSystem.macos);
    final alerts = widget.alerts;
    final canEdit = config.canAct && alerts != null;
    return AppCard(
      widthClass: widget.widthClass,
      title: t.title,
      subtitle: t.subtitle,
      children: [
        AppRow(
          title: t.send,
          trailing: AppSwitch(
            label: t.send,
            value: alerts?.enabled ?? false,
            onChanged: canEdit ? (on) => _save([AlertSettings.enable(on: on)], on ? t.turnedOn : t.turnedOff) : null,
          ),
        ),
        for (final webhook in alerts?.webhooks ?? const <Webhook>[])
          AppRow(
            title: webhook.name,
            lines: [
              [
                webhook.format.raw,
                webhook.endpoint,
                // It also receives what is worse.
                '${webhook.minSeverity.raw}+',
                webhook.events?.map((event) => event.raw).join(', ') ?? t.allEvents,
              ].join(' · '),
            ],
            buttons: [
              AppButton(
                common.edit,
                semanticLabel: common.about(action: common.edit, name: webhook.name),
                small: true,
                onPressed: canEdit ? () => _edit(webhook) : null,
              ),
              AppButton(
                t.test,
                semanticLabel: common.about(action: t.test, name: webhook.name),
                small: true,
                onPressed: _testing == null && config.failure == null ? () => _test(webhook.name) : null,
              ),
              AppButton(
                common.remove,
                semanticLabel: common.about(action: common.remove, name: webhook.name),
                small: true,
                onPressed: canEdit
                    ? () => _save([AlertSettings.remove(webhook.name)], t.removed(name: webhook.name))
                    : null,
              ),
            ],
          ),
        if (alerts != null && alerts.webhooks.isEmpty) Note(t.none),
        CardButtons(
          buttons: [
            AppButton(t.add, onPressed: canEdit ? _edit : null),
            AppButton(
              common.refresh,
              semanticLabel: common.about(action: common.refresh, name: t.title),
              onPressed: config.refresh,
            ),
          ],
        ),
        if (_result case (final text, :final worked)?) Note(text, color: worked ? colors.ok : colors.error),
        Note(onMac ? t.hintMac : t.hint),
      ],
    );
  }
}
