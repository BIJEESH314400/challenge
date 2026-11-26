import 'package:material_ui/material_ui.dart';

/// Shared color tokens and theme configuration for MarineInspect 3D.
abstract final class AppColors {
  static const Color marineDark = Color(0xFF083E59);
  static const Color marinePrimary = Color(0xFF0A4866);
  static const Color marineTop = Color(0xFF0B4E6E);
  static const Color marineButton = Color(0xFF0A4A68);
  static const Color marineBadgeFill = Color(0xFF1F5D7A);
  static const Color marinePillFill = Color(0xFF135574);
  static const Color marinePillBorder = Color(0xFF286C8C);

  static const Color cyanAccent = Color(0xFF29B6F6);
  static const Color cyanBright = Color(0xFF38BDF8);
  static const Color splashSubtitle = Color(0xFFB3D0DF);

  static const Color surfaceWhite = Color(0xFFFFFFFF);
  static const Color surfaceInput = Color(0xFFF8FAFC);
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textLabel = Color(0xFF334155);
  static const Color textMuted = Color(0xFF64748B);
  static const Color borderSubtle = Color(0xFFE2E8F0);
  static const Color borderInput = Color(0xFFCBD5E1);

  static const Color verifiedGreen = Color(0xFF16A34A);
  static const Color verifiedGreenBorder = Color(0xFF22C55E);
  static const Color errorRed = Color(0xFFDC2626);
  static const Color supervisorBlue = Color(0xFF0284C7);
}

/// Builds the application Material theme aligned with MarineInspect 3D branding.
ThemeData buildMarineInspectTheme() {
  return ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: AppColors.surfaceWhite,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.marinePrimary,
      primary: AppColors.marineButton,
      secondary: AppColors.cyanAccent,
      surface: AppColors.surfaceWhite,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surfaceInput,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.borderSubtle),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.borderSubtle),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: AppColors.marineButton,
          width: 1.5,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.errorRed, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.errorRed, width: 1.5),
      ),
    ),
  );
}
