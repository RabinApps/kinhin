import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../theme/colors.dart';
import '../../theme/theme.dart';

/// The entries. While [follow] is set, the newest one comes into view when there is one; a new [query] always goes to
/// the newest match.
class LogLines extends StatefulWidget {
  /// Creates the list.
  const LogLines(this.entries, {super.key, required this.follow, required this.query, required this.oneLine});

  /// The entries, the oldest first.
  final List<LogEntry> entries;

  /// Whether the newest entry stays in view.
  final bool follow;

  /// What the entries were searched for.
  final String query;

  /// Whether an entry has the time and the text beside each other.
  final bool oneLine;

  @override
  State<LogLines> createState() => _LogLinesState();
}

class _LogLinesState extends State<LogLines> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    if (widget.follow) _showEnd();
  }

  @override
  void didUpdateWidget(LogLines old) {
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
