import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tavada_eats/core/l10n/l10n.dart';
import 'package:tavada_eats/core/settings/settings_cubit.dart';
import 'package:tavada_eats/core/utils/haptics.dart';
import 'package:tavada_eats/features/profile/presentation/widgets/profile_widgets.dart';
import 'package:tavada_eats/shared/widgets/widgets.dart';

/// Light mode, dark mode, or follow the phone.
class AppearancePage extends StatelessWidget {
  const AppearancePage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final current = context.select<SettingsCubit, ThemeMode>(
      (c) => c.state.themeMode,
    );
    final options = <(ThemeMode, String)>[
      (ThemeMode.system, l10n.appearanceSystem),
      (ThemeMode.light, l10n.appearanceLight),
      (ThemeMode.dark, l10n.appearanceDark),
    ];
    return AccountFormScaffold(
      title: l10n.appearanceTitle,
      subtitle: l10n.appearanceSubtitle,
      children: [
        for (final (mode, label) in options)
          AppSelectionTile(
            title: label,
            isRadio: true,
            selected: current == mode,
            padding: const EdgeInsets.symmetric(vertical: 14),
            onTap: () {
              Haptics.selection();
              context.read<SettingsCubit>().setThemeMode(mode);
            },
          ),
      ],
    );
  }
}
