import 'package:material_ui/material_ui.dart';

/// RatMap design tokens sourced from `docs/ratmap-design-tokens.md`
/// and Figma (`stHKipuWiwojaZxSSNoZKL`, node `1:44`).
/// Light theme only. Never hardcode hex colors in widgets.
abstract final class RatMapColors {
  // Brand
  static const Color brandOlive = Color(0xFFA3B565);
  static const Color brandOliveDeep = Color(0xFF56662A);
  static const Color brandOliveTint = Color(0xFFF1F4E4);
  static const Color onBrand = Color(0xFF1F2416);

  // Surfaces
  static const Color bgElevated = Color(0xFFFFFFFF);
  static const Color bgSurface = Color(0xFFF7F7F3);
  static const Color bgWarningTint = Color(0xFFFFFBEB);
  static const Color bgDangerTint = Color(0xFFFEF2F2);

  // Text
  static const Color textPrimary = Color(0xFF1F2416);
  static const Color textSecondary = Color(0xFF4A4F41);
  static const Color textMuted = Color(0xFF6B6F63);
  static const Color textWarning = Color(0xFF78350F);
  static const Color textDanger = Color(0xFFB53B39);

  // Borders
  static const Color borderSubtle = Color(0xFFE6E7DF);
  static const Color borderStrong = Color(0xFFD0D2C6);
  static const Color borderWarning = Color(0xFFFDE68A);
  static const Color borderDanger = Color(0xFFFECACA);

  // Map
  static const Color mapPath = Color(0xFF56662A);
  static const Color mapPathCasing = Color(0xFFFFFFFF);
  static const Color mapDot = Color(0xFFA3B565);
  static const Color mapDotRing = Color(0xFF1F2416);
  static const Color mapAccuracy = Color(0x33A3B565); // #A3B565 at 20%
}

abstract final class RatMapSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
}

abstract final class RatMapRadii {
  static const double none = 0;
  static const double sm = 6;
  static const double md = 8;
  static const double full = 999;
}

abstract final class RatMapSizes {
  static const double touchMin = 48;
  static const double buttonHeight = 56;
  static const double buttonWidth = 200;
  static const double pathWidth = 4;
  static const double pathCasingWidth = 6;
  static const double dotSize = 16;
}

abstract final class RatMapTypography {
  static const String sansFamily = 'Inter';
  static const String monoFamily = 'Geist Mono';

  static const TextStyle splashWordmark = TextStyle(
    fontFamily: sansFamily,
    fontSize: 32,
    height: 26 / 32,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.64,
    color: RatMapColors.onBrand,
  );

  static const TextStyle splashTagline = TextStyle(
    fontFamily: sansFamily,
    fontSize: 12,
    height: 21 / 12,
    fontWeight: FontWeight.w300,
    color: RatMapColors.textSecondary,
  );

  static const TextStyle headingPage = TextStyle(
    fontFamily: sansFamily,
    fontSize: 20,
    height: 26 / 20,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.4,
    color: RatMapColors.textPrimary,
  );

  static const TextStyle headingSection = TextStyle(
    fontFamily: sansFamily,
    fontSize: 16,
    height: 22 / 16,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.24,
    color: RatMapColors.textPrimary,
  );

  static const TextStyle bodyBase = TextStyle(
    fontFamily: sansFamily,
    fontSize: 14,
    height: 21 / 14,
    fontWeight: FontWeight.w400,
    color: RatMapColors.textPrimary,
  );

  static const TextStyle labelButton = TextStyle(
    fontFamily: sansFamily,
    fontSize: 14,
    height: 18 / 14,
    fontWeight: FontWeight.w600,
    color: RatMapColors.onBrand,
  );

  static const TextStyle captionStatus = TextStyle(
    fontFamily: sansFamily,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w500,
    color: RatMapColors.textPrimary,
  );

  static const TextStyle monoData = TextStyle(
    fontFamily: monoFamily,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w500,
    color: RatMapColors.textSecondary,
  );
}

enum StatusChipTone { recording, stillOffline, paused, syncFailed }

class StatusChipStyle {
  const StatusChipStyle({
    required this.background,
    required this.border,
    required this.foreground,
  });

  final Color background;
  final Color border;
  final Color foreground;

  static StatusChipStyle forTone(StatusChipTone tone) {
    switch (tone) {
      case StatusChipTone.recording:
        return const StatusChipStyle(
          background: RatMapColors.brandOliveTint,
          border: RatMapColors.brandOlive,
          foreground: RatMapColors.brandOliveDeep,
        );
      case StatusChipTone.stillOffline:
        return const StatusChipStyle(
          background: RatMapColors.bgSurface,
          border: RatMapColors.borderStrong,
          foreground: RatMapColors.textSecondary,
        );
      case StatusChipTone.paused:
        return const StatusChipStyle(
          background: RatMapColors.bgWarningTint,
          border: RatMapColors.borderWarning,
          foreground: RatMapColors.textWarning,
        );
      case StatusChipTone.syncFailed:
        return const StatusChipStyle(
          background: RatMapColors.bgDangerTint,
          border: RatMapColors.borderDanger,
          foreground: RatMapColors.textDanger,
        );
    }
  }
}

abstract final class RatMapTheme {
  static ThemeData light() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: RatMapColors.bgSurface,
      fontFamily: RatMapTypography.sansFamily,
      colorScheme: const ColorScheme.light(
        primary: RatMapColors.brandOlive,
        onPrimary: RatMapColors.onBrand,
        surface: RatMapColors.bgElevated,
        onSurface: RatMapColors.textPrimary,
        error: RatMapColors.textDanger,
        onError: RatMapColors.bgElevated,
        outline: RatMapColors.borderSubtle,
      ),
    );
  }
}
