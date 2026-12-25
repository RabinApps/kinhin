import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../desktop/desktop.dart';
import '../../../i18n/translations.g.dart';
import '../../../models/log_buffer.dart';
import '../../../rpc/rpc_failure.dart';
import '../../../state/logs_controller.dart';
import '../../components/app_card.dart';
import '../../components/app_dialog.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/fields.dart';
import '../../components/live.dart';
import '../../theme/colors.dart';
import '../../words/common_words.dart';
import 'log_find.dart';
import 'log_lines.dart';
import 'pane_frame.dart';

/// What the daemon wrote: one card that fills the page, with its own scrolling.
class LogsPane extends StatefulWidget {
  /// Creates the pane.
  const LogsPane(this.frame, {super.key});

  /// The page around it.
  final PaneFrame frame;

  @override
  State<LogsPane> createState() => _LogsPaneState();
}

class _LogsPaneState extends State<LogsPane> {
  /// The card's width from which the filter and each entry take one line (`flutter-design.md`, "Responsive rules").
  static const _roomForOneLine = 700.0;

  /// The lowest the card gets. In less room the card scrolls as a whole.
  static const _leastHeight = 340.0;

  final _find = LogFind();

  @override
  void dispose() {
    _find.dispose();
    super.dispose();
  }

  Future<void> _openFolder(BuildContext context) async {
    final t = context.t;
    final desktop = context.read<Desktop>();
    String? problem;
    try {
      final folder = await context.read<LogsController>().folder();
      if (!await desktop.openPath(folder)) problem = t.diagnostics.logs.notOpened(path: folder);
    } on RpcFailure catch (failure) {
      problem = t.failureReason(failure);
    }
    if (problem == null || !context.mounted) return;
    await showFailure(context, title: t.diagnostics.logs.openFailed, message: problem);
  }

  @override
  Widget build(BuildContext context) => LogFindKeys(
    _find,
    child: ListenableBuilder(listenable: _find, builder: (context, _) => _page(context)),
  );

  Widget _page(BuildContext context) {
    final t = context.t;
    final frame = widget.frame;
    final logs = context.watch<LogsController>();
    final scaler = MediaQuery.textScalerOf(context);
    final visible = logs.visible;
    _find.lookAt(visible);
    return frame.filled(
      context,
      banners: connectionBanners(context, [logs], widthClass: frame.widthClass),
      body: LayoutBuilder(
        builder: (context, room) {
          // Larger text needs more room for the same words.
          final oneLine = room.maxWidth >= scaler.scale(_roomForOneLine);
          final count = Text(
            logs.filter.isActive
                ? t.diagnostics.logs.matching(n: visible.length, total: logs.value?.length ?? 0)
                : t.diagnostics.logs.lines(n: logs.value?.length ?? 0),
            style: Theme.of(context).textTheme.bodySmall,
          );
          return SingleChildScrollView(
            primary: false,
            child: SizedBox(
              height: max(room.maxHeight, scaler.scale(_leastHeight)),
              child: AppCard(
                widthClass: frame.widthClass,
                title: t.diagnostics.logs.title,
                children: [
                  const SizedBox(height: 8),
                  _Filter(oneLine: oneLine, count: count),
                  const SizedBox(height: 10),
                  if (_find.isOpen) LogFindBar(_find, oneLine: oneLine),
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: context.colors.surfaceMuted,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: visible.isEmpty && logs.value != null
                          ? Padding(
                              padding: const EdgeInsets.all(10),
                              child: Text(
                                logs.value!.isEmpty ? t.diagnostics.logs.empty : t.diagnostics.logs.noMatch,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            )
                          : LogLines(
                              visible,
                              follow: logs.follow,
                              query: logs.filter.query,
                              oneLine: oneLine,
                              matches: _find.matches,
                              current: _find.current,
                            ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      AppButton(t.diagnostics.logs.openFolder, onPressed: () => _openFolder(context)),
                      AppButton(
                        t.common.copy,
                        onPressed: visible.isEmpty
                            ? null
                            : () => Clipboard.setData(ClipboardData(text: visible.map(logLine).join('\n'))),
                      ),
                      if (!oneLine) count,
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The search, the level and Follow.
class _Filter extends StatelessWidget {
  const _Filter({required this.oneLine, required this.count});

  final bool oneLine;
  final Widget count;

  @override
  Widget build(BuildContext context) {
    final t = context.t.diagnostics.logs;
    final logs = context.watch<LogsController>();
    final LogFilter(:query, :minLevel) = logs.filter;
    void setLevel(LogLevel level) => logs.filter = LogFilter(query: query, minLevel: level);
    final levels = {LogLevel.debug: t.all, LogLevel.info: t.info, LogLevel.warn: t.warnings, LogLevel.error: t.errors};
    final search = AppTextField(
      label: '',
      semanticLabel: t.searchShort,
      hint: oneLine ? t.search : t.searchShort,
      value: query,
      onChanged: (query) => logs.filter = LogFilter(query: query, minLevel: minLevel),
    );
    final follow = AppCheckbox(t.follow, value: logs.follow, onChanged: (follow) => logs.follow = follow);
    if (!oneLine) {
      return Column(
        spacing: 10,
        children: [
          search,
          Row(
            spacing: 16,
            children: [
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 220),
                  child: AppSelect(
                    label: '',
                    semanticLabel: t.level,
                    value: minLevel,
                    options: levels,
                    onChanged: setLevel,
                  ),
                ),
              ),
              Flexible(child: follow),
            ],
          ),
        ],
      );
    }
    return Row(
      spacing: 14,
      children: [
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 380), child: search),
          ),
        ),
        Semantics(
          container: true,
          label: t.level,
          child: AppSegments(value: minLevel, options: levels, onChanged: setLevel),
        ),
        // A checkbox takes all the room there is, which a row does not limit.
        IntrinsicWidth(child: follow),
        count,
      ],
    );
  }
}
