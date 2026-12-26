import 'package:flutter/material.dart';

/// Surfaces of the desktop window: glass panels over a room lit by the cover
/// that plays. The accent comes from that cover too, violet by default.
class DesktopColors extends ThemeExtension<DesktopColors> {
  const DesktopColors._({
    required this.desk,
    required this.panel,
    required this.glass,
    required this.raised,
    required this.fill,
    required this.hover,
    required this.selected,
    required this.text,
    required this.muted,
    required this.accent,
    required this.onAccent,
  });

  static const _dark = DesktopColors._(
    desk: Color(0xFF08060C),
    panel: Color(0xFF16131C),
    glass: Color(0xC40F0D14),
    raised: Color(0xFF26222F),
    fill: Color(0x1FFFFFFF),
    hover: Color(0x14FFFFFF),
    selected: Color(0x29FFFFFF),
    text: Color(0xFFF8F6FB),
    muted: Color(0xFFB9B4C4),
    accent: Color(0xFFAB90FF),
    onAccent: Color(0xFF140A2E),
  );

  static const _light = DesktopColors._(
    desk: Color(0xFFF3F0F8),
    panel: Color(0xFFFDFCFE),
    glass: Color(0xD1FFFFFF),
    raised: Color(0xFFF1EEF6),
    fill: Color(0x14170F24),
    hover: Color(0x0F170F24),
    selected: Color(0x1F170F24),
    text: Color(0xFF17131F),
    muted: Color(0xFF565062),
    accent: Color(0xFF6A3DF0),
    onAccent: Color(0xFFFFFFFF),
  );

  static DesktopColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<DesktopColors>() ??
        (theme.brightness == Brightness.dark ? _dark : _light);
  }

  /// Dims the cover's light behind the panels so text on it stays readable.
  Color get scrim => desk.withValues(alpha: .6);

  final Color desk;

  /// Opaque, for what covers something else.
  final Color panel;

  /// Lets the light of the room through.
  final Color glass;
  final Color raised;
  final Color fill;
  final Color hover;
  final Color selected;
  final Color text;
  final Color muted;
  final Color accent;
  final Color onAccent;

  DesktopColors _lit(ColorScheme? cover) => cover == null
      ? this
      : DesktopColors._(
          desk: desk,
          panel: panel,
          glass: glass,
          raised: raised,
          fill: fill,
          hover: hover,
          selected: selected,
          text: text,
          muted: muted,
          accent: cover.primary,
          onAccent: cover.onPrimary,
        );

  @override
  DesktopColors copyWith() => this;

  @override
  DesktopColors lerp(DesktopColors? other, double t) =>
      t < .5 ? this : other ?? this;
}

/// Titles, in the one typeface that is not the system's.
TextStyle displayStyle(double size, {Color? color}) => TextStyle(
      fontFamily: 'Bricolage Grotesque',
      fontSize: size,
      height: 1.08,
      letterSpacing: -size * .025,
      fontWeight: FontWeight.w800,
      color: color,
    );

/// The app theme with the desktop surfaces and denser controls, lit by the
/// colors of [cover].
ThemeData desktopTheme(BuildContext context, {ColorScheme? cover}) {
  final base = Theme.of(context);
  final colors = DesktopColors.of(context)._lit(cover);
  final scheme = base.colorScheme.copyWith(
    primary: colors.accent,
    onPrimary: colors.onAccent,
    surface: colors.panel,
    onSurface: colors.text,
    onSurfaceVariant: colors.muted,
  );
  return base.copyWith(
    colorScheme: scheme,
    extensions: [...base.extensions.values, colors],
    // The room shows through the pages.
    scaffoldBackgroundColor: Colors.transparent,
    splashFactory: NoSplash.splashFactory,
    textTheme: base.textTheme.apply(
      bodyColor: colors.text,
      displayColor: colors.text,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: colors.raised,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
