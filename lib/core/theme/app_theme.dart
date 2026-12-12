import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageTransitionsBuilder;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:tavada_eats/core/theme/app_color_scheme.dart';
import 'package:tavada_eats/core/theme/app_typography.dart';
import 'package:tavada_eats/core/theme/tokens/tokens.dart';

/// Builds the app [ThemeData] from design tokens.
abstract final class AppTheme {
  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final semantic = isDark ? AppColorScheme.dark : AppColorScheme.light;
    final type = AppTypography.scaleFor(brightness);
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.primary600,
          brightness: brightness,
        ).copyWith(
          primary: semantic.brand,
          onPrimary: semantic.onBrand,
          primaryContainer: semantic.brandSubtle,
          onPrimaryContainer: isDark
              ? AppColors.primary200
              : AppColors.primary900,
          secondary: semantic.textPrimary,
          onSecondary: semantic.textInverse,
          tertiary: semantic.accentTeal,
          surface: semantic.surface,
          onSurface: semantic.textPrimary,
          onSurfaceVariant: semantic.textSecondary,
          surfaceContainerLowest: semantic.surface,
          surfaceContainerLow: semantic.surfaceMuted,
          surfaceContainer: semantic.surfaceMuted,
          surfaceContainerHigh: semantic.border,
          outline: semantic.borderStrong,
          outlineVariant: semantic.border,
          error: semantic.error,
          onError: AppColors.white,
          scrim: AppColors.gray950,
          shadow: AppShadows.ink,
        );

    final textTheme = TextTheme(
      displayLarge: type.displayLarge,
      displayMedium: type.displayMedium,
      displaySmall: type.displaySmall,
      headlineLarge: type.headlineLarge,
      headlineMedium: type.headlineMedium,
      headlineSmall: type.headlineSmall,
      titleLarge: type.titleLarge,
      titleMedium: type.titleMedium,
      titleSmall: type.titleSmall,
      bodyLarge: type.bodyLarge,
      bodyMedium: type.bodyMedium,
      bodySmall: type.bodySmall,
      labelLarge: type.labelLarge,
      labelMedium: type.labelMedium,
      labelSmall: type.labelSmall,
    );

    const inputBorder = OutlineInputBorder(
      borderRadius: AppRadii.mdAll,
      borderSide: BorderSide(color: Colors.transparent),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      fontFamily: AppTypography.fontFamily,
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      scaffoldBackgroundColor: semantic.background,
      canvasColor: semantic.background,
      splashFactory: InkSparkle.splashFactory,
      highlightColor: Colors.transparent,
      splashColor: AppColors.primary600.withValues(alpha: 0.06),
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      extensions: [semantic],
      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        backgroundColor: semantic.surface,
        surfaceTintColor: Colors.transparent,
        foregroundColor: semantic.textPrimary,
        titleTextStyle: type.titleMedium,
        systemOverlayStyle:
            (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
                .copyWith(
                  statusBarColor: Colors.transparent,
                ),
      ),
      dividerTheme: DividerThemeData(
        color: semantic.divider,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: semantic.surfaceMuted,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md + 2,
          vertical: AppSpacing.md,
        ),
        hintStyle: type.bodyMedium.copyWith(
          color: semantic.textTertiary,
          fontWeight: FontWeight.w400,
        ),
        labelStyle: type.bodyMedium.copyWith(
          color: semantic.textSecondary,
        ),
        errorStyle: type.bodySmall.copyWith(color: semantic.error),
        border: inputBorder,
        enabledBorder: inputBorder,
        disabledBorder: inputBorder,
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadii.mdAll,
          borderSide: BorderSide(color: semantic.borderFocus),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppRadii.mdAll,
          borderSide: BorderSide(
            color: isDark ? AppColors.error700 : AppColors.error300,
          ),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: AppRadii.mdAll,
          borderSide: BorderSide(color: semantic.error),
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: semantic.brand,
        selectionColor: isDark ? AppColors.primary800 : AppColors.primary200,
        selectionHandleColor: semantic.brand,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: semantic.brand,
        linearTrackColor: semantic.surfaceMuted,
      ),
      checkboxTheme: CheckboxThemeData(
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.smAll),
        side: BorderSide(color: semantic.borderStrong, width: 1.25),
        fillColor: const WidgetStatePropertyAll(Colors.transparent),
        checkColor: WidgetStatePropertyAll(semantic.brand),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? semantic.brand
              : semantic.borderStrong,
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: semantic.textPrimary,
        inactiveTrackColor: semantic.border,
        thumbColor: semantic.surface,
        overlayColor: semantic.brand.withValues(alpha: 0.08),
        trackHeight: 6,
        valueIndicatorColor: semantic.surfaceInverse,
        valueIndicatorTextStyle: type.labelMedium.copyWith(
          color: semantic.textInverse,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalElevation: 0,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: semantic.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.xxxlAll),
        titleTextStyle: type.headlineSmall,
        contentTextStyle: type.paragraph,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: semantic.surfaceInverse,
        contentTextStyle: type.bodyMedium.copyWith(
          color: semantic.textInverse,
        ),
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.xlAll),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: semantic.surfaceInverse,
          borderRadius: AppRadii.mdAll,
        ),
        textStyle: type.bodySmall.copyWith(
          color: semantic.textInverse,
        ),
        padding: const EdgeInsets.all(AppSpacing.md),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
    );
  }

  /// Shimmer configuration shared by every skeleton in the app.
  static SkeletonizerConfigData get skeleton => skeletonFor(Brightness.light);

  /// Shimmer configuration for light or dark mode.
  static SkeletonizerConfigData skeletonFor(Brightness brightness) {
    final colors = brightness == Brightness.dark
        ? AppColorScheme.dark
        : AppColorScheme.light;
    return SkeletonizerConfigData(
      effectResolver: (_) => ShimmerEffect(
        baseColor: colors.skeletonBase,
        highlightColor: colors.skeletonHighlight,
        duration: const Duration(milliseconds: 1300),
      ),
      textBorderRadius: const TextBoneBorderRadius(AppRadii.xsAll),
      justifyMultiLineText: false,
      enableSwitchAnimation: true,
    );
  }
}
