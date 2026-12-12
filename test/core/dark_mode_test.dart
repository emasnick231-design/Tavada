import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tavada_eats/core/settings/settings_cubit.dart';
import 'package:tavada_eats/core/theme/theme.dart';

import '../helpers/helpers.dart';

void main() {
  tearDown(() => AppTypography.brightness = Brightness.light);

  test('the app follows the phone until the customer picks a mode', () {
    buildTestHydratedStorage();
    final settings = SettingsCubit();
    addTearDown(settings.close);
    expect(settings.state.themeMode, ThemeMode.system);

    settings.setThemeMode(ThemeMode.dark);
    expect(settings.state.themeMode, ThemeMode.dark);

    final restored = settings.fromJson(settings.toJson(settings.state)!)!;
    expect(restored.themeMode, ThemeMode.dark);
  });

  test('dark theme uses dark surfaces and light text', () {
    final dark = AppTheme.dark;
    final colors = dark.extension<AppColorScheme>()!;
    expect(dark.brightness, Brightness.dark);
    expect(colors.background.computeLuminance(), lessThan(0.05));
    expect(colors.textPrimary.computeLuminance(), greaterThan(0.8));
    expect(dark.textTheme.bodyMedium!.color, colors.textPrimary);
  });

  test('light theme is unchanged', () {
    final colors = AppTheme.light.extension<AppColorScheme>()!;
    expect(colors.background, AppColors.white);
    expect(colors.textPrimary, AppColors.gray950);
  });

  test('text styles switch colours with the mode', () {
    AppTypography.brightness = Brightness.light;
    expect(AppTypography.bodyMedium.color, AppColorScheme.light.textPrimary);
    expect(AppTypography.caption.color, AppColorScheme.light.textSecondary);

    AppTypography.brightness = Brightness.dark;
    expect(AppTypography.bodyMedium.color, AppColorScheme.dark.textPrimary);
    expect(AppTypography.caption.color, AppColorScheme.dark.textSecondary);
  });
}
