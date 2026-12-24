import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';

/// The icons of the design, drawn as lines on a 20 px grid. One set on every system (`icon` in
/// `design/src/flutter/lib.js`; the coordinates are the same).
enum LineIcon {
  /// Two servers.
  fleet(
    'M4 3 L16 3 Q18 3 18 5 L18 6 Q18 8 16 8 L4 8 Q2 8 2 6 L2 5 Q2 3 4 3 Z '
    'M4 12 L16 12 Q18 12 18 14 L18 15 Q18 17 16 17 L4 17 Q2 17 2 15 L2 14 Q2 12 4 12 Z M5.5 5.5 L6.5 5.5 M5.5 14.5 L6.5 14.5',
  ),

  /// A checklist.
  tasks(
    'M6 2 L14 2 Q17 2 17 5 L17 15 Q17 18 14 18 L6 18 Q3 18 3 15 L3 5 Q3 2 6 2 Z M6.5 7 L8 8.5 L11 5.5 M6.5 13 L13.5 13',
  ),

  /// A processor.
  runtimes(
    'M7 4 L13 4 Q16 4 16 7 L16 13 Q16 16 13 16 L7 16 Q4 16 4 13 L4 7 Q4 4 7 4 Z M8 8 L12 8 L12 12 L8 12 Z '
    'M8 1 L8 4 M12 1 L12 4 M8 16 L8 19 M12 16 L12 19 M1 8 L4 8 M1 12 L4 12 M16 8 L19 8 M16 12 L19 12',
  ),

  /// A person.
  accounts(
    'M14 6 C14 8.2 12.2 10 10 10 C7.8 10 6 8.2 6 6 C6 3.8 7.8 2 10 2 C12.2 2 14 3.8 14 6 Z M3 18 C3 13 17 13 17 18',
  ),

  /// A wrench.
  toolchains('M4 16 L11 9 M12 3 C15 2 18 5 17 8 L14 8 L12 6 Z M4 16 L5 17'),

  /// A shield.
  isolation('M10 2 L17 5 L17 10 C17 14 14 17 10 18 C6 17 3 14 3 10 L3 5 Z'),

  /// A pulse.
  diagnostics('M2 10 L6 10 L8 4 L12 16 L14 10 L18 10'),

  /// A dial.
  settings(
    'M13 10 C13 11.7 11.7 13 10 13 C8.3 13 7 11.7 7 10 C7 8.3 8.3 7 10 7 C11.7 7 13 8.3 13 10 Z M10 2 L10 4.5 M10 15.5 L10 18 '
    'M2 10 L4.5 10 M15.5 10 L18 10 M4.3 4.3 L6 6 M14 14 L15.7 15.7 M4.3 15.7 L6 14 M14 6 L15.7 4.3',
  ),

  /// Three lines: opens the navigation.
  menu('M3 5 L17 5 M3 10 L17 10 M3 15 L17 15'),

  /// A window with its sidebar: folds the sidebar, or opens it.
  sidebar('M5 3 L15 3 Q18 3 18 6 L18 14 Q18 17 15 17 L5 17 Q2 17 2 14 L2 6 Q2 3 5 3 Z M7.5 3 L7.5 17'),

  /// A warning triangle.
  alert('M10 3 L18 17 L2 17 Z M10 8 L10 12 M10 14.5 L10 14.6'),

  /// Adds something.
  plus('M10 4 L10 16 M4 10 L16 10'),

  /// A magnifying glass.
  search(
    'M14 8.5 C14 11.5 11.5 14 8.5 14 C5.5 14 3 11.5 3 8.5 C3 5.5 5.5 3 8.5 3 C11.5 3 14 5.5 14 8.5 Z M12.5 12.5 L17 17',
  ),

  /// Chosen, or done.
  check('M4 10.5 L8.5 15 L16.5 5.5'),

  /// Closes something.
  close('M5 5 L15 15 M15 5 L5 15'),

  /// Goes back.
  back('M13 4 L7 10 L13 16'),

  /// Leads on.
  forward('M7 4 L13 10 L7 16'),

  /// Opens a list.
  down('M4 7 L10 13 L16 7'),

  /// Goes to the one before.
  up('M4 13 L10 7 L16 13'),

  /// Support.
  star('M10 2 L12.4 7.4 L18 8 L13.8 11.8 L15 17.5 L10 14.6 L5 17.5 L6.2 11.8 L2 8 L7.6 7.4 Z'),

  /// Looks again.
  refresh('M16 7 C14.5 3.5 9 2 5.5 5 M4 3 L4 7 L8 7 M4 13 C5.5 16.5 11 18 14.5 15 M16 17 L16 13 L12 13'),

  /// A newer version to get.
  update(
    'M18 10 C18 14.4 14.4 18 10 18 C5.6 18 2 14.4 2 10 C2 5.6 5.6 2 10 2 C14.4 2 18 5.6 18 10 Z M10 6 L10 14 M6.5 10.5 L10 14 L13.5 10.5',
  ),

  /// Shows a hidden value.
  eye(
    'M2 10 C5 5 15 5 18 10 C15 15 5 15 2 10 Z M12 10 C12 11.1 11.1 12 10 12 C8.9 12 8 11.1 8 10 C8 8.9 8.9 8 10 8 C11.1 8 12 8.9 12 10 Z',
  ),

  /// Time.
  clock(
    'M18 10 C18 14.4 14.4 18 10 18 C5.6 18 2 14.4 2 10 C2 5.6 5.6 2 10 2 C14.4 2 18 5.6 18 10 Z M10 5.5 L10 10 L13 12',
  ),

  /// More about this.
  info(
    'M18 10 C18 14.4 14.4 18 10 18 C5.6 18 2 14.4 2 10 C2 5.6 5.6 2 10 2 C14.4 2 18 5.6 18 10 Z M10 9 L10 14 M10 6.4 L10 6.6',
  ),

  /// Fast.
  bolt('M11 2 L4 11 L10 11 L9 18 L16 9 L10 9 Z'),

  /// A video.
  film(
    'M5 3 L15 3 Q17 3 17 5 L17 15 Q17 17 15 17 L5 17 Q3 17 3 15 L3 5 Q3 3 5 3 Z M7 3 L7 17 M13 3 L13 17 M3 8 L7 8 M3 12 L7 12 M13 8 L17 8 M13 12 L17 12',
  ),

  /// A container.
  box('M10 2 L17 6 L17 14 L10 18 L3 14 L3 6 Z M3 6 L10 10 L17 6 M10 10 L10 18');

  const LineIcon(this.path);

  /// The drawing, as SVG path data with absolute `M`, `L`, `Q`, `C` and `Z`.
  final String path;
}

/// Draws a [LineIcon]. It is decoration: the words beside it, or its button's label, say what it means.
class LineIconView extends StatelessWidget {
  /// Creates the icon in [color], or in the muted text colour.
  const LineIconView(this.icon, {super.key, this.color});

  /// What to draw.
  final LineIcon icon;

  /// The colour of the lines.
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size.square(20), painter: _LinePainter(icon, color ?? context.colors.textMuted));
}

class _LinePainter extends CustomPainter {
  const _LinePainter(this.icon, this.color);

  final LineIcon icon;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      parsePath(icon.path),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.icon != icon || old.color != color;
}

/// Reads path data made of absolute `M`, `L`, `Q`, `C` and `Z`.
Path parsePath(String data) {
  final path = Path();
  for (final command in RegExp(r'([MLQCZ])([^MLQCZ]*)').allMatches(data)) {
    final n = [for (final number in RegExp(r'-?\d+(?:\.\d+)?').allMatches(command[2]!)) double.parse(number[0]!)];
    switch (command[1]) {
      case 'M':
        path.moveTo(n[0], n[1]);
      case 'L':
        path.lineTo(n[0], n[1]);
      case 'Q':
        path.quadraticBezierTo(n[0], n[1], n[2], n[3]);
      case 'C':
        path.cubicTo(n[0], n[1], n[2], n[3], n[4], n[5]);
      default:
        path.close();
    }
  }
  return path;
}
