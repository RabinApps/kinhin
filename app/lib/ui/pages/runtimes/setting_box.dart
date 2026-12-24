import 'package:material_ui/material_ui.dart';

import '../../components/basics.dart';

/// A grey box in a card for one thing with several controls: its name, its buttons, and the controls under them.
class SettingBox extends StatelessWidget {
  /// Creates the box.
  const SettingBox({
    super.key,
    required this.title,
    this.badges = const [],
    this.buttons = const [],
    this.children = const [],
  });

  /// The name.
  final String title;

  /// After the name.
  final List<Widget> badges;

  /// Beside the name, or under it where there is no room.
  final List<Widget> buttons;

  /// The controls, from top to bottom.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => RowBox(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 6,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(title, style: Theme.of(context).textTheme.labelLarge),
                ...badges,
              ],
            ),
            if (buttons.isNotEmpty) Wrap(spacing: 8, runSpacing: 6, children: buttons),
          ],
        ),
        ...children,
      ],
    ),
  );
}
