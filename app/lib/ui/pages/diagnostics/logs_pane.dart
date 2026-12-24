import 'dart:math';

import 'package:flutter/services.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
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
import '../../theme/theme.dart';
import '../../words/common_words.dart';
import 'pane_frame.dart';

/// What the daemon wrote: one card that fills the page, with its own scrolling.
class LogsPane extends StatelessWidget {
  /// Creates the pane.
  const LogsPane(this.frame, {super.key});

  /// The page around it.
  final PaneFrame frame;

  /// The card's width from which the filter and each entry take one line (`flutter-design.md`, "Responsive rules").
  static const _roomForOneLine = 700.0;

  /// The lowest the card gets. In less room the card scrolls as a whole.
  static const _leastHeight = 340.0;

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
  Widget build(BuildContext context) {
    final t = context.t;
    final logs = context.watch<LogsController>();
    final scaler = MediaQuery.textScalerOf(context);
    final visible = logs.visible;
    return frame.filled(
      context,
      banners: connectionBanners(context, [logs], widthClass: frame.widthClass),
      body: LayoutBuilder(
        builder: (context, room) {
          // Larger text needs more room for the same words.
          final oneLine = room.maxWidth >= scaler.scale(_roomForOneLine);
          final count = Text(
            t.diagnostics.logs.lines(n: logs.value?.length ?? 0),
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
                          : _Lines(visible, follow: logs.follow, query: logs.filter.query, oneLine: oneLine),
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

/// The entries. While [follow] is set, the newest one comes into view when there is one; a new [query] always goes to
/// the newest match.
class _Lines extends StatefulWidget {
  const _Lines(this.entries, {required this.follow, required this.query, required this.oneLine});

  final List<LogEntry> entries;
  final bool follow;
  final String query;
  final bool oneLine;

  @override
  State<_Lines> createState() => _LinesState();
}

class _LinesState extends State<_Lines> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    if (widget.follow) _showEnd();
  }

  @override
  void didUpdateWidget(_Lines old) {
    super.didUpdateWidget(old);
    final isNew = !identical(widget.entries.lastOrNull, old.entries.lastOrNull);
    if (widget.query != old.query || (widget.follow && (isNew || !old.follow))) _showEnd();
  }

  /// The list guesses the height of what it has not laid out, so the end may move while going there.
  void _showEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || !_scroll.hasClients) return;
    final position = _scroll.position;
    if (position.pixels >= position.maxScrollExtent) return;
    _scroll.jumpTo(position.maxScrollExtent);
    _showEnd();
  });

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: context.t.diagnostics.logs.output,
    // The log is English, whatever the language of the app.
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: SelectionArea(
        child: Scrollbar(
          controller: _scroll,
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.all(10),
            itemCount: widget.entries.length,
            itemBuilder: (context, index) => _Line(widget.entries[index], oneLine: widget.oneLine),
          ),
        ),
      ),
    ),
  );
}

class _Line extends StatelessWidget {
  const _Line(this.entry, {required this.oneLine});

  final LogEntry entry;
  final bool oneLine;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final style = monoStyle(context);
    final time = entry.timestamp.toDateTime().toLocal().toIso8601String().substring(11, 19);
    final head = Text(
      '$time ${entry.level.toUpperCase()}',
      style: style.copyWith(
        color: switch (entry.level) {
          'error' => colors.error,
          'warn' => colors.warn,
          _ => colors.textMuted,
        },
      ),
    );
    final body = Text('${entry.component}: ${entry.message}', style: style);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: oneLine
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: MediaQuery.textScalerOf(context).scale(130), child: head),
                Expanded(child: body),
              ],
            )
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [head, body]),
    );
  }
}
