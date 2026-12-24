import 'dart:math';

import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/log_buffer.dart';
import '../../theme/colors.dart';
import '../../theme/theme.dart';

/// The entries. While [follow] is set, the newest one comes into view when there is one; a new [query] always goes to
/// the newest match.
class LogLines extends StatefulWidget {
  /// Creates the list.
  const LogLines(
    this.entries, {
    super.key,
    required this.follow,
    required this.query,
    required this.oneLine,
    this.matches = const [],
    this.current,
  });

  /// The entries, the oldest first.
  final List<LogEntry> entries;

  /// Whether the newest entry stays in view.
  final bool follow;

  /// What the entries were searched for.
  final String query;

  /// Whether an entry has the time and the text beside each other.
  final bool oneLine;

  /// The places to mark.
  final List<LogMatch> matches;

  /// The one among them that the user is at. It comes into view, and then no newer entry pushes it out.
  final LogMatch? current;

  @override
  State<LogLines> createState() => _LogLinesState();
}

class _LogLinesState extends State<LogLines> {
  final _scroll = ScrollController();

  /// On the line of the current place, once the list has made it.
  final _currentLine = GlobalKey();

  /// The entries that the list made last.
  int? _first;
  int? _last;

  @override
  void initState() {
    super.initState();
    if (widget.follow) _showEnd();
  }

  @override
  void didUpdateWidget(LogLines old) {
    super.didUpdateWidget(old);
    if (widget.current case final current?) {
      if (current != old.current) _showCurrent();
      return;
    }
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

  /// Goes to the current place. Where a line is that the list has not made yet can only be guessed from those it has, so
  /// this gets closer with each picture.
  void _showCurrent([int tries = 20]) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || !_scroll.hasClients) return;
    if (_currentLine.currentContext case final line?) {
      Scrollable.ensureVisible(line, alignment: 0.5).ignore();
      return;
    }
    final index = widget.entries.indexWhere((entry) => identical(entry, widget.current?.entry));
    final (first, last) = (_first, _last);
    if (tries == 0 || index < 0 || first == null || last == null) return;
    final position = _scroll.position;
    final lineHeight = (position.maxScrollExtent + position.viewportDimension) / widget.entries.length;
    final distance = index < first ? index - first : index - last;
    final to = (position.pixels + distance * lineHeight).clamp(0.0, position.maxScrollExtent);
    _first = _last = null;
    _scroll.jumpTo(to);
    _showCurrent(tries - 1);
  });

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _first = _last = null;
    return Semantics(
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
              itemBuilder: (context, index) {
                _first = min(_first ?? index, index);
                _last = max(_last ?? index, index);
                final entry = widget.entries[index];
                return _Line(
                  entry,
                  key: identical(entry, widget.current?.entry) ? _currentLine : null,
                  oneLine: widget.oneLine,
                  matches: [
                    for (final match in widget.matches)
                      if (identical(match.entry, entry)) match,
                  ],
                  current: widget.current,
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.entry, {super.key, required this.oneLine, required this.matches, required this.current});

  final LogEntry entry;
  final bool oneLine;
  final List<LogMatch> matches;
  final LogMatch? current;

  /// The text with its marked places.
  TextSpan _marked(BuildContext context) {
    final text = logText(entry);
    final colors = context.colors;
    var done = 0;
    return TextSpan(
      children: [
        for (final match in matches) ...[
          TextSpan(text: text.substring(done, match.start)),
          TextSpan(
            text: text.substring(match.start, done = match.end),
            style: match == current
                ? TextStyle(backgroundColor: colors.accent, color: colors.onAccent)
                : TextStyle(backgroundColor: colors.accent.withValues(alpha: 0.25)),
          ),
        ],
        TextSpan(text: text.substring(done)),
      ],
    );
  }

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
    final body = matches.isEmpty ? Text(logText(entry), style: style) : Text.rich(_marked(context), style: style);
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
