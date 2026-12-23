import 'package:material_ui/material_ui.dart';

/// Colors shared with the illustrations (see tools/illustrations/geom.mjs).
abstract final class AppColors {
  static const background = Color(0xFF1A1D23);
  static const surface = Color(0xFF262A31);
  static const lime = Color(0xFFC6E23A);
  static const accent = Color(0xFFFF6B3D);
  static const muted = Color(0xFF8A9099);
}

ThemeData buildDarkTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: AppColors.lime,
        brightness: Brightness.dark,
      ).copyWith(
        primary: AppColors.lime,
        onPrimary: AppColors.background,
        secondary: AppColors.accent,
        surface: AppColors.background,
      );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
  );
}
