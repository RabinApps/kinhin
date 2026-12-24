import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/config_values.dart';
import '../../../models/telemetry_overview.dart';
import '../../../rpc/rpc_failure.dart';
import '../../../schema/config_file.dart';
import '../../../state/config_controller.dart';
import '../../../state/telemetry_controller.dart';
import '../../components/app_card.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/fields.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import '../../words/common_words.dart';
import 'app_cards.dart';

/// The export of metrics and traces: the switch, where they go, and whether it works.
class TelemetryCard extends StatefulWidget {
  /// Creates the card.
  const TelemetryCard({super.key, required this.widthClass, required this.now});

  /// The window's class.
  final WidthClass widthClass;

  /// The clock that the age of a problem counts to.
  final DateTime Function() now;

  @override
  State<TelemetryCard> createState() => _TelemetryCardState();
}

class _TelemetryCardState extends State<TelemetryCard> {
  /// What came of the last change, and whether it was made.
  (String, {bool saved})? _result;

  Future<void> _save(List<Object> path, Object? value, String done) async {
    final t = context.t;
    final telemetry = context.read<TelemetryController>();
    String? problem;
    try {
      await context.read<ConfigController>().edit([value == null ? RemoveValue(path) : SetValue(path, value)]);
      // A refused address stays in the field, to be corrected.
      if (path.last == 'prometheus_listen') telemetry.addressDraft = null;
    } on RpcFailure catch (failure) {
      problem = t.settings.notSaved(reason: t.failureReason(failure));
    }
    if (mounted) setState(() => _result = (problem ?? done, saved: problem == null));
    if (problem == null) await telemetry.settle();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t.settings.telemetry;
    final common = context.t.common;
    final colors = context.colors;
    final config = context.watch<ConfigController>();
    final telemetry = context.watch<TelemetryController>();
    final file = config.value?.config?.telemetry;
    final configured = isOn(file?.enabled);
    final failure = telemetry.failure;
    final overview = TelemetryOverview(
      failure == null ? telemetry.value : null,
      configured: configured,
      now: widget.now(),
    );
    final canEdit = config.canAct && config.value?.config != null && !telemetry.settling;
    final savedAddress = file?.prometheusListen?.value.toString() ?? '';
    final address = telemetry.addressDraft ?? savedAddress;

    void saveAddress([String? _]) {
      // Asked again: Enter may come before the page was built with the last letter.
      final typed = (telemetry.addressDraft ?? savedAddress).trim();
      if (!canEdit || typed == savedAddress) return;
      _save(
        const ['telemetry', 'prometheus_listen'],
        typed.isEmpty ? null : typed,
        typed.isEmpty ? t.addressRemoved : t.addressSaved,
      ).ignore();
    }

    // While a change settles, or before the first answer, there is nothing to say yet.
    final known = !telemetry.settling && (telemetry.value != null || failure != null);
    final (headline, warn) = switch (overview.state) {
      _ when !known => ('', false),
      _ when failure != null && failure is! DaemonNotRunning => (
        t.unreachable(reason: context.t.failureReason(failure)),
        true,
      ),
      TelemetryState.on => (t.on(signals: overview.destinations.keys.join(', ')), false),
      TelemetryState.notRunning => (t.notRunning, true),
      TelemetryState.waiting => (t.waiting, false),
      TelemetryState.off => (t.off, false),
    };
    final asRows = widget.widthClass == WidthClass.regular;
    AppRow link(String name, String url) =>
        asRows ? AppRow(title: name, value: url) : AppRow(title: name, lines: [url]);
    final field = AppTextField(
      label: t.prometheusAddress,
      value: address,
      hint: '127.0.0.1:9464',
      onChanged: canEdit ? (value) => telemetry.addressDraft = value : null,
      onSubmitted: saveAddress,
    );
    final buttons = [
      AppButton(common.save, onPressed: canEdit ? saveAddress : null),
      AppButton(
        common.refresh,
        semanticLabel: common.about(action: common.refresh, name: t.title),
        onPressed: () {
          telemetry
            ..addressDraft = null
            ..refresh().ignore();
          config.refresh().ignore();
        },
      ),
    ];
    return AppCard(
      widthClass: widget.widthClass,
      title: t.title,
      subtitle: t.subtitle,
      children: [
        AppRow(
          title: t.send,
          lines: [if (!warn) headline],
          trailing: AppSwitch(
            label: t.send,
            value: configured,
            onChanged: canEdit
                ? (on) => _save(const ['telemetry', 'enabled'], on, on ? t.turnedOn : t.turnedOff)
                : null,
          ),
        ),
        if (warn) Note(headline, color: colors.warn),
        if (overview.state == TelemetryState.on) AppRow(title: t.exportedBy),
        for (final MapEntry(key: signal, value: endpoint) in overview.destinations.entries) link(signal, endpoint),
        if (overview.prometheusUrl case final url?) link(t.prometheusUrl, url),
        const SizedBox(height: 12),
        if (asRows)
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: 8,
            children: [
              Flexible(child: SizedBox(width: 260, child: field)),
              ...buttons,
            ],
          )
        else ...[
          field,
          CardButtons(buttons: buttons),
        ],
        if (overview.state == TelemetryState.on)
          switch (overview.problem) {
            null => Note(t.noProblems),
            ExportProblem(:final message, :final age, :final count, :final isRecent) => Note(
              (isRecent ? t.recentProblem : t.lastProblem)(
                when: t.ago(time: context.t.shortTime(age)),
                count: count,
                message: message,
              ),
              color: isRecent ? colors.error : colors.warn,
            ),
          },
        if (_result case (final text, :final saved)?) Note(text, color: saved ? colors.ok : colors.error),
        Note(t.hint),
      ],
    );
  }
}
