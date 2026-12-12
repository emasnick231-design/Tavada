import 'dart:ui' show Brightness;

import 'package:flutter/painting.dart';
import 'package:tavada_eats/core/theme/app_color_scheme.dart';
import 'package:tavada_eats/core/theme/tokens/app_colors.dart';

/// Typography scale extracted from the Figma file.
///
/// * UI copy uses **Plus Jakarta Sans** (Regular → ExtraBold).
/// * Brand display moments ("ALWAYS AFRICAN ANYWHERE") use **Protest Strike**.
///
/// Line heights are expressed as `height = lineHeight / fontSize` so they
/// match the Figma specs exactly (e.g. 14/20, 12/18).
///
/// Text colours follow light / dark mode: the app sets [brightness] from its
/// resolved theme (see `TavadaApp`), and every style below then uses that
/// mode's primary or secondary text colour.
abstract final class AppTypography {
  static const String fontFamily = 'PlusJakartaSans';
  static const String displayFontFamily = 'ProtestStrike';

  /// The mode text styles are currently resolved for; the app switches it
  /// when light / dark mode changes.
  static Brightness brightness = Brightness.light;

  static final _light = TypeScale._(
    primary: AppColorScheme.light.textPrimary,
    secondary: AppColorScheme.light.textSecondary,
  );
  static final _dark = TypeScale._(
    primary: AppColorScheme.dark.textPrimary,
    secondary: AppColorScheme.dark.textSecondary,
  );

  static TypeScale get _s => brightness == Brightness.dark ? _dark : _light;

  /// Styles for [brightness] regardless of the current mode (theme
  /// building).
  static TypeScale scaleFor(Brightness brightness) =>
      brightness == Brightness.dark ? _dark : _light;

  // ── Brand display ─────────────────────────────────────────────────────────
  /// "ALWAYS AFRICAN ANYWHERE" — Protest Strike 46/44, -6%.
  static TextStyle get brandHero => _s.brandHero;

  /// Smaller Protest Strike accent (wordmark, promo headlines) — 24/32.
  static TextStyle get brandTitle => _s.brandTitle;

  /// "Howfa naw!" — Plus Jakarta Sans ExtraBold Italic, -2%.
  static TextStyle get brandShout => _s.brandShout;

  // ── Display (large numerics: wallet, ETA, ratings) ────────────────────────
  static TextStyle get displayLarge => _s.displayLarge;
  static TextStyle get displayMedium => _s.displayMedium;
  static TextStyle get displaySmall => _s.displaySmall;

  // ── Headlines ─────────────────────────────────────────────────────────────
  static TextStyle get headlineLarge => _s.headlineLarge;
  static TextStyle get headlineMedium => _s.headlineMedium;
  static TextStyle get headlineSmall => _s.headlineSmall;

  // ── Titles ────────────────────────────────────────────────────────────────
  static TextStyle get titleLarge => _s.titleLarge;
  static TextStyle get titleMedium => _s.titleMedium;
  static TextStyle get titleSmall => _s.titleSmall;

  // ── Body ──────────────────────────────────────────────────────────────────
  static TextStyle get bodyLarge => _s.bodyLarge;
  static TextStyle get bodyMedium => _s.bodyMedium;
  static TextStyle get bodySmall => _s.bodySmall;

  // ── Labels ────────────────────────────────────────────────────────────────
  static TextStyle get labelLarge => _s.labelLarge;
  static TextStyle get labelMedium => _s.labelMedium;
  static TextStyle get labelSmall => _s.labelSmall;

  // ── Extras ────────────────────────────────────────────────────────────────
  /// Regular 14/20 secondary copy (descriptions, helper text).
  static TextStyle get paragraph => _s.paragraph;

  /// Regular 12/18 captions.
  static TextStyle get caption => _s.caption;

  /// Badges & pills ("Over 40% off") — SemiBold 11/18.
  static TextStyle get badge => _s.badge;

  /// Button label (SemiBold 14/20 — every CTA in Figma).
  static TextStyle get button => _s.button;
}

/// The full type scale in one mode's text colours.
final class TypeScale {
  TypeScale._({required this.primary, required this.secondary});

  final Color primary;
  final Color secondary;

  TextStyle _style(
    double size,
    double lineHeight,
    FontWeight weight, {
    double letterSpacingPercent = 0,
    Color? color,
    FontStyle style = FontStyle.normal,
    String family = AppTypography.fontFamily,
  }) => TextStyle(
    fontFamily: family,
    fontSize: size,
    height: lineHeight / size,
    fontWeight: weight,
    fontStyle: style,
    letterSpacing: size * letterSpacingPercent / 100,
    color: color ?? primary,
    leadingDistribution: TextLeadingDistribution.even,
  );

  // ── Brand display ─────────────────────────────────────────────────────────
  /// "ALWAYS AFRICAN ANYWHERE" — Protest Strike 46/44, -6%.
  late final TextStyle brandHero = _style(
    46,
    44,
    FontWeight.w400,
    letterSpacingPercent: -6,
    color: AppColors.white,
    family: AppTypography.displayFontFamily,
  );

  /// Smaller Protest Strike accent (wordmark, promo headlines) — 24/32.
  late final TextStyle brandTitle = _style(
    24,
    32,
    FontWeight.w400,
    family: AppTypography.displayFontFamily,
  );

  /// "Howfa naw!" — Plus Jakarta Sans ExtraBold Italic, -2%.
  late final TextStyle brandShout = _style(
    56,
    60,
    FontWeight.w800,
    letterSpacingPercent: -2,
    style: FontStyle.italic,
    color: AppColors.primary700,
  );

  // ── Display (large numerics: wallet, ETA, ratings) ────────────────────────
  late final TextStyle displayLarge = _style(
    48,
    60,
    FontWeight.w700,
    letterSpacingPercent: -2,
  );
  late final TextStyle displayMedium = _style(
    36,
    44,
    FontWeight.w700,
    letterSpacingPercent: -2,
  );
  late final TextStyle displaySmall = _style(30, 38, FontWeight.w800);

  // ── Headlines ─────────────────────────────────────────────────────────────
  late final TextStyle headlineLarge = _style(24, 32, FontWeight.w700);
  late final TextStyle headlineMedium = _style(20, 30, FontWeight.w700);
  late final TextStyle headlineSmall = _style(18, 28, FontWeight.w700);

  // ── Titles ────────────────────────────────────────────────────────────────
  late final TextStyle titleLarge = _style(16, 24, FontWeight.w700);
  late final TextStyle titleMedium = _style(16, 24, FontWeight.w600);
  late final TextStyle titleSmall = _style(14, 20, FontWeight.w700);

  // ── Body ──────────────────────────────────────────────────────────────────
  late final TextStyle bodyLarge = _style(16, 24, FontWeight.w400);
  late final TextStyle bodyMedium = _style(14, 20, FontWeight.w500);
  late final TextStyle bodySmall = _style(
    12,
    18,
    FontWeight.w500,
    color: secondary,
  );

  // ── Labels ────────────────────────────────────────────────────────────────
  late final TextStyle labelLarge = _style(14, 20, FontWeight.w600);
  late final TextStyle labelMedium = _style(12, 18, FontWeight.w600);
  late final TextStyle labelSmall = _style(10, 18, FontWeight.w600);

  // ── Extras ────────────────────────────────────────────────────────────────
  /// Regular 14/20 secondary copy (descriptions, helper text).
  late final TextStyle paragraph = _style(
    14,
    20,
    FontWeight.w400,
    color: secondary,
  );

  /// Regular 12/18 captions.
  late final TextStyle caption = _style(
    12,
    18,
    FontWeight.w400,
    color: secondary,
  );

  /// Badges & pills ("Over 40% off") — SemiBold 11/18.
  late final TextStyle badge = _style(11, 18, FontWeight.w600);

  /// Button label (SemiBold 14/20 — every CTA in Figma).
  late final TextStyle button = _style(14, 20, FontWeight.w600);
}
