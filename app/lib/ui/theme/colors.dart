import 'package:material_ui/material_ui.dart';

import '../../models/fleet_overview.dart';

/// The colours of the design (`THEMES` in `design/src/flutter/lib.js`), one set for light and one for dark.
final class KinhinColors extends ThemeExtension<KinhinColors> {
  const KinhinColors._({
    required this.background,
    required this.surface,
    required this.surfaceMuted,
    required this.ink,
    required this.text,
    required this.textMuted,
    required this.accent,
    required this.onAccent,
    required this.accentText,
    required this.ok,
    required this.warn,
    required this.error,
    required this.teal,
    required this.scrim,
  });

  /// The light set.
  static const light = KinhinColors._(
    background: Color(0xFFF4F5F8),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFEEF0F4),
    ink: Color(0xFF0F172A),
    text: Color(0xFF0F172A),
    textMuted: Color(0xFF475569),
    accent: Color(0xFF2455E6),
    onAccent: Color(0xFFFFFFFF),
    accentText: Color(0xFF1D4ED8),
    ok: Color(0xFF166534),
    warn: Color(0xFF8A4506),
    error: Color(0xFFA61B1B),
    teal: Color(0xFF0E7490),
    scrim: Color(0x59000000),
  );

  /// The dark set.
  static const dark = KinhinColors._(
    background: Color(0xFF0D0F14),
    surface: Color(0xFF161922),
    surfaceMuted: Color(0xFF1E222D),
    ink: Color(0xFFFFFFFF),
    text: Color(0xFFE8EBF2),
    textMuted: Color(0xFFA3ACBD),
    accent: Color(0xFF3B66EE),
    onAccent: Color(0xFFFFFFFF),
    accentText: Color(0xFF8BA9FF),
    ok: Color(0xFF4ADE80),
    warn: Color(0xFFFBBF24),
    error: Color(0xFFF87171),
    teal: Color(0xFF22D3EE),
    scrim: Color(0x99000000),
  );

  /// Behind the page.
  final Color background;

  /// Cards and dialogs.
  final Color surface;

  /// Sidebar, header and the rows in a card.
  final Color surfaceMuted;

  /// Tints and lines are this colour, mostly transparent.
  final Color ink;

  /// Text to read.
  final Color text;

  /// Text beside it.
  final Color textMuted;

  /// Filled buttons.
  final Color accent;

  /// Text on [accent].
  final Color onAccent;

  /// The accent as text or an icon.
  final Color accentText;

  /// Good.
  final Color ok;

  /// Needs a look.
  final Color warn;

  /// Wrong.
  final Color error;

  /// Docker's tile.
  final Color teal;

  /// Over the page while a dialog is open.
  final Color scrim;

  /// Card borders and dividers.
  Color get line => ink.withValues(alpha: 0.1);

  /// The colour that stands for [health]; the words beside it say the same.
  Color ofHealth(InstanceHealth health) => switch (health) {
    InstanceHealth.working => ok,
    InstanceHealth.waiting => warn,
    InstanceHealth.starting => accentText,
    InstanceHealth.failed => error,
    InstanceHealth.other => textMuted,
  };

  @override
  KinhinColors copyWith() => this;

  /// The app switches between the two sets without a fade, so there is nothing in between.
  @override
  KinhinColors lerp(KinhinColors? other, double t) => other == null || t < 0.5 ? this : other;
}

/// The colours of the current theme.
extension KinhinColorsOfContext on BuildContext {
  /// The colours of the current theme.
  KinhinColors get colors => Theme.of(this).extension<KinhinColors>()!;
}
