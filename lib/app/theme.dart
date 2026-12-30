import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Palette chosen by the owner (2026-12-23): neon lime on near-black.
abstract final class AppColors {
  static const primary = Color(0xFFCCFF00);
  static const onPrimary = Color(0xFF0A0A0A);

  /// Second chart step, for secondary accents.
  static const primaryDim = Color(0xFFA3CC00);

  /// Screen background.
  static const surface = Color(0xFF0F1115);

  /// Cards and sheets, one layer above the background.
  static const surfaceAlt = Color(0xFF181B21);

  /// Inputs, tracks, inactive chips.
  static const surfaceMuted = Color(0xFF2A2F38);
  static const onSurface = Color(0xFFF0F2F5);
  static const onSurfaceVariant = Color(0xFF9CA3AF);
  static const border = Color(0xFF22262E);
  static const error = Color(0xFFFF3B30);

  /// Charts, strongest first.
  static const chart = [
    Color(0xFFCCFF00),
    Color(0xFFA3CC00),
    Color(0xFF7A9900),
    Color(0xFF526600),
    Color(0xFF293300),
  ];
}

/// Where the workout time went. Told apart also with colour blindness on
/// [AppColors.surfaceAlt]; always shown with a label.
abstract final class TimeColors {
  static const training = Color(0xFF7A9900);
  static const cardio = Color(0xFF3987E5);
  static const rest = Color(0xFFC98500);
  static const overRest = Color(0xFFD55181);
  static const pause = Color(0xFF6B7280);
}

/// Scale from "just trained" to "rested" on the body map; always shown with
/// a label, never as the only sign.
abstract final class RecoveryColors {
  static const tired = Color(0xFFFF6B3D);
  static const recovering = Color(0xFFE8B33D);
  static const fresh = Color(0xFF7A9900);

  static Color of(double recovery) => recovery < 0.5
      ? Color.lerp(tired, recovering, recovery * 2)!
      : Color.lerp(recovering, fresh, recovery * 2 - 1)!;
}

/// Motion tokens: quick and slightly sharp; springs only answer a touch.
abstract final class Motion {
  static const fast = Duration(milliseconds: 150);
  static const normal = Duration(milliseconds: 220);
  static const slow = Duration(milliseconds: 420);

  /// Delay between items of a staggered list.
  static const stagger = Duration(milliseconds: 55);

  static const curve = Curves.easeOutCubic;
  static const emphasized = Curves.easeInOutCubicEmphasized;

  /// Endless animations (moving pictures, pulses). Tests turn them off.
  static bool ambient = true;

  /// Whether endless animations may run here.
  static bool loops(BuildContext context) => ambient && !reduced(context);

  /// Follows a finger or settles after it, with a small overshoot.
  static final spring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 420,
    ratio: 0.72,
  );

  /// The same feel as a curve: runs a little past the end, then settles.
  static const springy = SpringyCurve();

  /// `true` when the system asks for reduced motion (spec 8.1).
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}

/// Damped spring from 0 to 1, about 5% overshoot.
class SpringyCurve extends Curve {
  const SpringyCurve();

  @override
  double transformInternal(double t) {
    const damping = 6.0, wave = 6.3;
    return 1 -
        math.exp(-damping * t) *
            (math.cos(wave * t) + damping / wave * math.sin(wave * t));
  }
}

abstract final class AppRadii {
  static const card = 20.0;
  static const input = 14.0;
  static const chip = 12.0;
}

ThemeData buildDarkTheme() {
  const scheme = ColorScheme.dark(
    primary: AppColors.primary,
    onPrimary: AppColors.onPrimary,
    secondary: AppColors.primaryDim,
    onSecondary: AppColors.onPrimary,
    surface: AppColors.surface,
    onSurface: AppColors.onSurface,
    onSurfaceVariant: AppColors.onSurfaceVariant,
    surfaceContainerLowest: AppColors.surface,
    surfaceContainerLow: AppColors.surfaceAlt,
    surfaceContainer: AppColors.surfaceAlt,
    surfaceContainerHigh: AppColors.surfaceMuted,
    surfaceContainerHighest: AppColors.surfaceMuted,
    outline: AppColors.surfaceMuted,
    outlineVariant: AppColors.border,
    error: AppColors.error,
    onError: AppColors.onSurface,
  );

  // Wide, heavy numerals like a scoreboard.
  TextStyle? sporty(TextStyle? s, double weight) => s?.copyWith(
    fontFamily: 'Archivo',
    fontWeight: FontWeight.w800,
    fontVariations: [
      FontVariation('wght', weight),
      const FontVariation('wdth', 112),
    ],
  );
  final base = ThemeData(colorScheme: scheme, brightness: Brightness.dark);
  final text = base.textTheme.apply(
    bodyColor: AppColors.onSurface,
    displayColor: AppColors.onSurface,
  );
  const pill = StadiumBorder();

  return base.copyWith(
    scaffoldBackgroundColor: AppColors.surface,
    splashFactory: InkSparkle.splashFactory,
    textTheme: text.copyWith(
      displayLarge: sporty(text.displayLarge, 850),
      displayMedium: sporty(text.displayMedium, 850),
      displaySmall: sporty(text.displaySmall, 800)?.copyWith(letterSpacing: -1),
      headlineMedium: sporty(
        text.headlineMedium,
        800,
      )?.copyWith(letterSpacing: -0.5),
      headlineSmall: sporty(
        text.headlineSmall,
        750,
      )?.copyWith(letterSpacing: -0.4),
      titleLarge: sporty(text.titleLarge, 700)?.copyWith(letterSpacing: -0.2),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      labelLarge: text.labelLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: 0.2,
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    cardTheme: const CardThemeData(
      color: AppColors.surfaceAlt,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadii.card)),
        side: BorderSide(color: AppColors.border),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.onPrimary,
        disabledBackgroundColor: AppColors.surfaceMuted,
        minimumSize: const Size(64, 54),
        shape: pill,
        textStyle: text.labelLarge?.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.w800,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.onSurface,
        minimumSize: const Size(64, 54),
        shape: pill,
        side: const BorderSide(color: AppColors.surfaceMuted),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.primary,
        shape: pill,
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surfaceAlt,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadii.input)),
        borderSide: BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadii.input)),
        borderSide: BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadii.input)),
        borderSide: BorderSide(color: AppColors.primary, width: 1.5),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.surfaceMuted,
      side: BorderSide.none,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadii.chip)),
      ),
      selectedColor: AppColors.primary,
      checkmarkColor: AppColors.onPrimary,
      // Dark text on the lime selected chip, light text otherwise.
      labelStyle: text.labelMedium?.copyWith(
        color: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.onPrimary
              : AppColors.onSurface,
        ),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surfaceAlt,
      indicatorColor: AppColors.primary,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 72,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? AppColors.onPrimary
              : AppColors.onSurfaceVariant,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => text.labelMedium?.copyWith(
          color: states.contains(WidgetState.selected)
              ? AppColors.onSurface
              : AppColors.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.surfaceMuted,
      contentTextStyle: TextStyle(color: AppColors.onSurface),
      actionTextColor: AppColors.primary,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: FadeForwardsPageTransitionsBuilder()},
    ),
  );
}
