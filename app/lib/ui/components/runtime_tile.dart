import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';
import 'line_icon.dart';

/// A tinted tile with the drawing of a runtime: a laptop for macOS, a penguin for Linux, containers for Docker, a screen
/// for the host. Our own drawings, not vendor logos (`runtimeGlyph` in `design/src/flutter/lib.js`).
///
/// It always stands beside the runtime's name, so a screen reader skips it.
class RuntimeTile extends StatelessWidget {
  /// Creates the tile, 36 px for a card's title or 28 px for a row.
  const RuntimeTile(this.runtime, {super.key, this.small = false});

  /// Which runtime. One that this version does not know gets a screen, like the host.
  final RuntimeId runtime;

  /// Whether the tile is for a row.
  final bool small;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final color = switch (runtime) {
      RuntimeId.tart => colors.accentText,
      RuntimeId.appleContainer => colors.warn,
      RuntimeId.docker => colors.teal,
      _ => colors.textMuted,
    };
    final size = small ? 28.0 : 36.0;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(small ? 7 : 9),
      ),
      child: CustomPaint(size: Size.square(small ? 18 : 24), painter: _GlyphPainter(runtime, color, colors.surface)),
    );
  }
}

/// Draws on a 24 px grid: solid shapes in [color], with details cut out in [cut].
class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.runtime, this.color, this.cut);

  final RuntimeId runtime;
  final Color color;
  final Color cut;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final solid = Paint()..color = color;
    final hole = Paint()..color = cut;
    void box(double x, double y, double w, double h, double radius, Paint paint) =>
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(radius)), paint);
    void oval(double x, double y, double w, double h, Paint paint) => canvas.drawOval(Rect.fromLTWH(x, y, w, h), paint);
    switch (runtime) {
      case RuntimeId.tart:
        box(4, 4, 16, 12.5, 2.5, solid);
        box(6, 6, 12, 8.5, 1, hole);
        box(10, 6, 4, 1.6, 0.8, solid);
        box(1.5, 17.5, 21, 2.6, 1.3, solid);
      case RuntimeId.appleContainer:
        canvas.drawPath(
          parsePath(
            'M12 1.5 C8.6 1.5 7.4 4 7.4 6.8 C7.4 10 3.6 12.4 3.6 17 C3.6 20 6.6 21.5 12 21.5 '
            'C17.4 21.5 20.4 20 20.4 17 C20.4 12.4 16.6 10 16.6 6.8 C16.6 4 15.4 1.5 12 1.5 Z',
          ),
          solid,
        );
        oval(7.4, 10.6, 9.2, 10.2, hole);
        oval(9, 4.6, 2.4, 2.8, hole);
        oval(12.6, 4.6, 2.4, 2.8, hole);
        canvas.drawPath(parsePath('M10.2 8 L13.8 8 L12 10.2 Z'), hole);
        box(4.6, 20.4, 6, 2.6, 1.3, solid);
        box(13.4, 20.4, 6, 2.6, 1.3, solid);
      case RuntimeId.docker:
        for (final (x, y) in const [(7.0, 3.0), (1.5, 12.5), (12.5, 12.5)]) {
          box(x, y, 10, 8.5, 1.4, solid);
          box(x + 2.3, y + 2, 1.6, 4.5, 0.6, hole);
          box(x + 6.1, y + 2, 1.6, 4.5, 0.6, hole);
        }
      default:
        box(2, 3.5, 20, 13.5, 2.4, solid);
        box(4.2, 5.7, 15.6, 9.1, 1, hole);
        box(10, 17, 4, 2.4, 0, solid);
        box(7, 19.2, 10, 2.2, 1.1, solid);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.runtime != runtime || old.color != color || old.cut != cut;
}
