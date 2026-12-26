import 'package:flutter/material.dart';

/// Surfaces of the desktop window: panels laid on a darker desk, separated
/// by tone alone. The violet stays reserved for playback and what is active.
class DesktopColors {
  const DesktopColors._({
    required this.desk,
    required this.panel,
    required this.raised,
    required this.hover,
    required this.selected,
    required this.text,
    required this.muted,
    required this.accent,
    required this.onAccent,
  });

  static const _dark = DesktopColors._(
    desk: Color(0xFF050408),
    panel: Color(0xFF121017),
    raised: Color(0xFF211E29),
    hover: Color(0x14FFFFFF),
    selected: Color(0x29FFFFFF),
    text: Color(0xFFF6F4FA),
    muted: Color(0xFFABA6B8),
    accent: Color(0xFFAB90FF),
    onAccent: Color(0xFF140A2E),
  );

  static const _light = DesktopColors._(
    desk: Color(0xFFE4E0EC),
    panel: Color(0xFFFCFBFE),
    raised: Color(0xFFEDEAF4),
    hover: Color(0x0F1B1030),
    selected: Color(0x211B1030),
    text: Color(0xFF17131F),
    muted: Color(0xFF615B6E),
    accent: Color(0xFF6A3DF0),
    onAccent: Color(0xFFFFFFFF),
  );

  static DesktopColors of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? _dark : _light;

  final Color desk;
  final Color panel;
  final Color raised;
  final Color hover;
  final Color selected;
  final Color text;
  final Color muted;
  final Color accent;
  final Color onAccent;
}

/// The app theme with the desktop surfaces and denser controls.
ThemeData desktopTheme(BuildContext context) {
  final base = Theme.of(context);
  final colors = DesktopColors.of(context);
  final scheme = base.colorScheme.copyWith(
    primary: colors.accent,
    onPrimary: colors.onAccent,
    surface: colors.panel,
    onSurface: colors.text,
    onSurfaceVariant: colors.muted,
  );
  return base.copyWith(
    colorScheme: scheme,
    scaffoldBackgroundColor: colors.desk,
    splashFactory: NoSplash.splashFactory,
    textTheme: base.textTheme.apply(
      bodyColor: colors.text,
      displayColor: colors.text,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: colors.raised,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 500),
      decoration: BoxDecoration(
        color: colors.raised,
        borderRadius: BorderRadius.circular(4),
      ),
      textStyle: TextStyle(color: colors.text, fontSize: 12),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      width: 440,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
  );
}
