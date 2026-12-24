import 'package:material_ui/material_ui.dart';

import 'colors.dart';

/// The app's text styles, by role: `Theme.of(context).textTheme`.
///
/// | Role | Use |
/// |---|---|
/// | `headlineSmall` | Page title, 22 |
/// | `titleLarge` | Title in the Narrow header and in a dialog, 17 |
/// | `titleMedium` | Card title, 15 |
/// | `bodyMedium` | Text, 13 |
/// | `labelLarge` | Names and buttons, 13 medium |
/// | `bodySmall` | Details, 12 muted |
/// | `labelMedium` | Badges, 12 medium |
TextTheme _textTheme(KinhinColors colors) {
  TextStyle style(double size, FontWeight weight, {Color? color}) => TextStyle(
    fontFamily: 'Inter',
    fontSize: size,
    fontWeight: weight,
    height: 1.35,
    letterSpacing: 0,
    color: color ?? colors.text,
  );
  return TextTheme(
    headlineSmall: style(22, FontWeight.w600),
    titleLarge: style(17, FontWeight.w600),
    titleMedium: style(15, FontWeight.w600),
    bodyMedium: style(13, FontWeight.w400),
    labelLarge: style(13, FontWeight.w500),
    bodySmall: style(12, FontWeight.w400, color: colors.textMuted),
    labelMedium: style(12, FontWeight.w500),
  );
}

/// The theme for [brightness], made from the design's colours.
ThemeData kinhinTheme(Brightness brightness) {
  final colors = brightness == Brightness.light ? KinhinColors.light : KinhinColors.dark;
  return ThemeData(
    brightness: brightness,
    colorScheme: ColorScheme.fromSeed(
      seedColor: colors.accent,
      brightness: brightness,
      primary: colors.accent,
      onPrimary: colors.onAccent,
      surface: colors.surface,
      onSurface: colors.text,
      error: colors.error,
    ),
    scaffoldBackgroundColor: colors.background,
    fontFamily: 'Inter',
    textTheme: _textTheme(colors),
    splashFactory: NoSplash.splashFactory,
    // Flutter packs controls tighter on a desktop than the design does.
    visualDensity: VisualDensity.standard,
    extensions: [colors],
  );
}

/// Commands, paths and output: the design's fixed-width font.
TextStyle monoStyle(BuildContext context, {double size = 12}) =>
    Theme.of(context).textTheme.bodyMedium!.copyWith(fontFamily: 'Roboto Mono', fontSize: size, height: 1.5);
