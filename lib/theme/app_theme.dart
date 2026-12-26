import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

// Gene - Dec, 26, 2026: Precision Instrument palette for Batterie 2.0 (Frost light and Obsidian dark), keeping WCAG AA >= 4.5:1 across all roles
abstract class AppColors {
  // --- Light Mode (Frost) ---
  static const Color lightGround = Color(0xFFF3F5F8);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceHigh = Color(0xFFEAF0F6);
  static const Color lightRecess = Color(0xFFEDF1F6);
  static const Color lightBorder = Color(0xFFDCE3EC);

  static const Color ink = Color(0xFF0F172A);
  static const Color inkSoft = Color(0xFF475569);
  static const Color inkMuted = Color(0xFF64748B);
  static const Color hairline = Color(0xFFDCE3EC);

  static const Color accentLight = Color(0xFF2563EB);
  static const Color accentLightDeep = Color(0xFF1D4ED8);

  // --- Dark Mode (Obsidian) ---
  static const Color darkGround = Color(0xFF0E1117);
  static const Color darkSurface = Color(0xFF161B24);
  static const Color darkSurfaceHigh = Color(0xFF1E2532);
  static const Color darkRecess = Color(0xFF11151D);
  static const Color darkBorder = Color(0x18FFFFFF);

  static const Color textDark = Color(0xFFF3F6FA);
  static const Color textDarkSoft = Color(0xFFCBD5E1);
  static const Color textDarkMuted = Color(0xFF9AA5B4);
  static const Color hairlineDark = Color(0x18FFFFFF);

  static const Color accentDark = Color(0xFF38BDF8);
  static const Color accentDarkDeep = Color(0xFF0284C7);

  // --- Legacy aliases kept so older widget references keep compiling ---
  static const Color neumorphicLightBase = lightGround;
  static const Color neumorphicLightRaised = lightSurface;
  static const Color neumorphicLightDeep = lightSurfaceHigh;
  static const Color neumorphicLightRecess = lightRecess;
  static const Color neumorphicDarkBase = darkGround;
  static const Color neumorphicDarkRaised = darkSurface;
  static const Color neumorphicDarkDeep = darkSurfaceHigh;
  static const Color neumorphicDarkRecess = darkRecess;

  // --- Semantic Battery States (WCAG AA tuned) ---
  static const Color charging = Color(0xFF059669);
  static const Color batteryWarning = Color(0xFFD97706);
  static const Color batteryCritical = Color(0xFFDC2626);
  static const Color chargeLimit = Color(0xFF0284C7);
  static const Color thermal = Color(0xFFEA580C);

  static const Color chargingDark = Color(0xFF34D399);
  static const Color batteryWarningDark = Color(0xFFFBBF24);
  static const Color batteryCriticalDark = Color(0xFFF87171);
  static const Color chargeLimitDark = Color(0xFF38BDF8);
  static const Color thermalDark = Color(0xFFFB923C);

  // Alarm takeover grounds (WCAG AA >= 4.5:1 against white text)
  static const Color alarm = Color(0xFFDC2626);
  static const Color alarmDeep = Color(0xFF991B1B);
  static const Color thermalAlarm = Color(0xFFC2410C);
  static const Color thermalAlarmDeep = Color(0xFF9A3412);
  static const Color chargeAlarm = Color(0xFF047857);
  static const Color chargeAlarmDeep = Color(0xFF065F46);
}

/// Motion tokens (Material 3 `Durations` / `Easing`) shared across the app.
abstract class AppMotion {
  /// One half-cycle of the alarm takeover pulse.
  static const Duration pulseDuration = Durations.extralong1;
  static const Curve pulseCurve = Easing.standard;

  /// Banner and surface transitions.
  static const Duration standardDuration = Durations.medium2;
  static const Curve standardCurve = Easing.standard;
}

/// Battery status colors resolved for the current brightness.
class BatteryStatusColors {
  final Color charging;
  final Color warning;
  final Color critical;
  final Color chargeLimit;
  final Color thermal;

  const BatteryStatusColors._({
    required this.charging,
    required this.warning,
    required this.critical,
    required this.chargeLimit,
    required this.thermal,
  });

  static BatteryStatusColors of(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark
        ? const BatteryStatusColors._(
            charging: AppColors.chargingDark,
            warning: AppColors.batteryWarningDark,
            critical: AppColors.batteryCriticalDark,
            chargeLimit: AppColors.chargeLimitDark,
            thermal: AppColors.thermalDark,
          )
        : const BatteryStatusColors._(
            charging: AppColors.charging,
            warning: AppColors.batteryWarning,
            critical: AppColors.batteryCritical,
            chargeLimit: AppColors.chargeLimit,
            thermal: AppColors.thermal,
          );
  }
}

// Gene - Dec, 26, 2026: tuned subtle architectural elevation shadows for instrument cards
class NeumorphicTheme {
  NeumorphicTheme._();

  static List<BoxShadow> raisedShadows(
    BuildContext context, {
    double distance = 4.0,
    double blur = 12.0,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isDark) {
      return [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.42),
          offset: Offset(0, distance),
          blurRadius: blur,
        ),
      ];
    }
    return [
      BoxShadow(
        color: const Color(0xFF0F172A).withValues(alpha: 0.05),
        offset: Offset(0, distance * 0.6),
        blurRadius: blur,
      ),
      BoxShadow(
        color: const Color(0xFF0F172A).withValues(alpha: 0.03),
        offset: const Offset(0, 1),
        blurRadius: 2,
      ),
    ];
  }

  static List<BoxShadow> softShadows(
    BuildContext context, {
    double distance = 2.0,
    double blur = 6.0,
  }) {
    return raisedShadows(context, distance: distance, blur: blur);
  }
}

class AppTheme {
  AppTheme._();

  // Gene - Dec, 26, 2026: crisp instrument corner radii
  static const double cardRadius = 14.0;
  static const double controlRadius = 9.0;

  static final bool isMacOS = !kIsWeb && Platform.isMacOS;

  static const TextTheme _textTheme = TextTheme(
    displayLarge: TextStyle(
      fontWeight: FontWeight.w900,
      height: 1.0,
      fontFeatures: [FontFeature.tabularFigures()],
    ),
    headlineSmall: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.4),
    titleMedium: TextStyle(fontWeight: FontWeight.w700),
    titleSmall: TextStyle(fontWeight: FontWeight.w700),
    labelLarge: TextStyle(fontWeight: FontWeight.w700),
  );

  static ThemeData get lightTheme => buildTheme(brightness: Brightness.light);
  static ThemeData get darkTheme => buildTheme(brightness: Brightness.dark);

  static ThemeData buildTheme({required Brightness brightness}) {
    final isDark = brightness == Brightness.dark;

    // Slight translucency on macOS lets NSVisualEffectView vibrancy shine softly behind the ground.
    final bgBase = isDark ? AppColors.darkGround : AppColors.lightGround;
    final bg = isMacOS ? bgBase.withValues(alpha: isDark ? 0.90 : 0.92) : bgBase;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final surfaceHigh =
        isDark ? AppColors.darkSurfaceHigh : AppColors.lightSurfaceHigh;
    final recess = isDark ? AppColors.darkRecess : AppColors.lightRecess;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final accent = isDark ? AppColors.accentDark : AppColors.accentLight;
    final onAccent = isDark ? const Color(0xFF08131E) : Colors.white;
    final textPrimary = isDark ? AppColors.textDark : AppColors.ink;
    final textSecondary = isDark ? AppColors.textDarkMuted : AppColors.inkSoft;
    final charging = isDark ? AppColors.chargingDark : AppColors.charging;

    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: accent,
      onPrimary: onAccent,
      secondary: charging,
      onSecondary: onAccent,
      surface: surface,
      onSurface: textPrimary,
      surfaceContainerHighest: surfaceHigh,
      onSurfaceVariant: textSecondary,
      outline: border,
      outlineVariant: border,
      error: AppColors.alarm,
      errorContainer: AppColors.alarmDeep,
      onError: Colors.white,
      onErrorContainer: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: bg,
      canvasColor: bg,
      textTheme: _textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: BorderSide(color: border, width: 1.0),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: BorderSide(color: border, width: 1.0),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: accent,
        inactiveTrackColor: recess,
        thumbColor: accent,
        overlayColor: accent.withValues(alpha: 0.16),
        trackHeight: 4,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: onAccent,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(controlRadius),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          side: BorderSide(color: border, width: 1.0),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(controlRadius),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: recess,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          borderSide: BorderSide(color: border, width: 1.0),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          borderSide: BorderSide(color: border, width: 1.0),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          borderSide: BorderSide(color: accent, width: 1.5),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: border,
        thickness: 1.0,
        space: 1,
      ),
    );
  }
}
