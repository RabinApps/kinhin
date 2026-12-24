import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../components/basics.dart';
import '../../components/line_icon.dart';
import '../../components/open_target.dart';
import 'token_needs.dart';

/// "Token permissions needed": what a token must be allowed to do, and the page to create it on.
class TokenNeedsPanel extends StatefulWidget {
  /// Creates the panel for [needs].
  const TokenNeedsPanel(this.needs, {super.key, this.startsOpen = true, this.tokenRefused = false});

  /// What to list.
  final TokenNeeds needs;

  /// Whether it is open until the user folds it.
  final bool startsOpen;

  /// Opens it again when it becomes true: then the user needs the list.
  final bool tokenRefused;

  @override
  State<TokenNeedsPanel> createState() => _TokenNeedsPanelState();
}

class _TokenNeedsPanelState extends State<TokenNeedsPanel> {
  late bool _open = widget.startsOpen;

  @override
  void didUpdateWidget(TokenNeedsPanel old) {
    super.didUpdateWidget(old);
    if (widget.tokenRefused && !old.tokenRefused) _open = true;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t.accounts.needs;
    final text = Theme.of(context).textTheme;
    return RowBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            expanded: _open,
            button: true,
            child: InkWell(
              onTap: () => setState(() => _open = !_open),
              borderRadius: BorderRadius.circular(6),
              child: Container(
                constraints: const BoxConstraints(minHeight: 24),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    Flexible(child: Text(t.title, style: text.labelMedium)),
                    SizedBox.square(
                      dimension: 14,
                      child: FittedBox(child: LineIconView(_open ? LineIcon.down : LineIcon.forward)),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_open) ...[
            for (final option in widget.needs.options) ...[
              const SizedBox(height: 6),
              Text(option.kind, style: text.labelMedium),
              for (final line in option.permissions) Text('• $line', style: text.bodySmall),
              if (option.page case final page?)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Semantics(
                    label: t.createFor(kind: option.kind),
                    button: true,
                    excludeSemantics: true,
                    onTap: () => openAddress(context, '$page'),
                    child: AppButton(t.create, small: true, onPressed: () => openAddress(context, '$page')),
                  ),
                ),
            ],
            if (widget.needs.note.isNotEmpty) Note(widget.needs.note),
          ],
        ],
      ),
    );
  }
}
