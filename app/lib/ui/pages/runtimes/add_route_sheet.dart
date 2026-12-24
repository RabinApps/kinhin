import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/runtimes/runtime_edits.dart';
import '../../../models/runtimes/runtime_settings.dart';
import '../../../schema/host_info.dart';
import '../../../state/config_controller.dart';
import '../../../state/host_controller.dart';
import '../../components/app_sheet.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/fields.dart';
import '../../theme/colors.dart';
import '../../words/common_words.dart';
import '../../words/runtimes_text.dart';
import 'save_settings.dart';

/// Sends a repository, or one of its workflows, to a runtime.
class AddRouteSheet extends StatefulWidget {
  /// Creates the sheet.
  const AddRouteSheet({super.key});

  @override
  State<AddRouteSheet> createState() => _AddRouteSheetState();
}

class _AddRouteSheetState extends State<AddRouteSheet> {
  String _pattern = '';
  RuntimeId? _runtime;
  bool _consent = false;

  /// From the press until the sheet is gone. The new route is in the settings before that, and is no second one.
  bool _adding = false;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final words = t.runtimesPage.addRoute;
    final config = context.watch<ConfigController>().value?.config;
    final host = context.watch<HostController>().value;
    final onMac = host?.system == HostSystem.macos;
    final settings = config == null ? null : RuntimeSettings(config);
    final routes = settings?.routes ?? const <JobRoute>[];
    final runtimes = settings == null || host == null ? const <RuntimeId>[] : routableRuntimes(settings, host.runtimes);
    // Never one that the daemon does not name, so no consent is asked for a host that it would refuse.
    final runtime = _runtime ?? runtimes.firstOrNull;
    final problem = _adding ? null : routeProblem(_pattern, runtime: runtime, consent: _consent, existing: routes);
    final untouched = _pattern.trim().isEmpty && !_consent;

    Future<void> add() async {
      setState(() => _adding = true);
      final added = await saveSettings(context, (_) => [addRouteEdit(_pattern, runtime!)]);
      if (!context.mounted) return;
      added ? Navigator.pop(context) : setState(() => _adding = false);
    }

    return AppSheet(
      title: words.title,
      subtitle: words.subtitle,
      maxWidth: 460,
      actions: [
        AppButton(t.common.cancel, onPressed: () => Navigator.pop(context)),
        AppButton(t.common.add, kind: ButtonKind.primary, onPressed: problem == null && !_adding ? add : null),
      ],
      children: [
        AppTextField(
          label: words.pattern,
          hint: words.patternHint,
          mono: true,
          value: _pattern,
          onChanged: (text) => setState(() => _pattern = text),
          onSubmitted: (_) => problem == null && !_adding ? add().ignore() : null,
        ),
        AppSelect<RuntimeId>(
          label: words.runtime,
          value: runtime,
          options: {for (final runtime in runtimes) runtime: t.runtimeName(runtime)},
          onChanged: runtimes.isEmpty ? null : (runtime) => setState(() => _runtime = runtime),
        ),
        if (runtime == RuntimeId.host)
          AppCheckbox(
            onMac ? words.consentMac : words.consentOther,
            value: _consent,
            onChanged: (on) => setState(() => _consent = on),
          ),
        if (problem != null && !untouched)
          Note(t.routeProblemText(problem, _pattern, onMac: onMac), color: context.colors.error),
      ],
    );
  }
}
