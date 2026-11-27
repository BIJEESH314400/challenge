import 'package:flutter/material.dart';

import '../core/utils/appColor/appColor.dart';

/// Material 3 light and dark themes.
class AppTheme {
  AppTheme._();

  static const String fontFamily = 'Poppins';

  static ThemeData get lightTheme => _build(Brightness.light);

  static ThemeData get darkTheme => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final bool isDark = brightness == Brightness.dark;

    final ColorScheme scheme = ColorScheme.fromSeed(
      seedColor: AppColors.marinePrimary,
      brightness: brightness,
      // Light: deep marine buttons with white text.
      // Dark: bright cyan buttons with dark text (as in the design).
      primary: isDark ? AppColors.cyanBright : AppColors.marinePrimary,
      onPrimary: isDark ? AppColors.darkBackground : Colors.white,
      secondary: AppColors.cyanAccent,
      surface: isDark ? AppColors.darkSurface : AppColors.surfaceWhite,
      onSurface: isDark ? Colors.white : AppColors.textPrimary,
      onSurfaceVariant: isDark ? AppColors.darkTextMuted : AppColors.textMuted,
      outline: isDark ? AppColors.darkBorder : AppColors.borderSubtle,
      error: AppColors.fail,
    );

    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: fontFamily,
      scaffoldBackgroundColor:
          isDark ? AppColors.darkBackground : AppColors.surfaceWhite,
      // 48 dp minimum touch targets
      materialTapTargetSize: MaterialTapTargetSize.padded,
      // Bottom navigation bar (Home / Inspector / History / Profile)
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        indicatorColor:
            isDark ? AppColors.marinePrimary : AppColors.navIndicatorLight,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? (isDark ? AppColors.cyanBright : AppColors.marinePrimary)
                : scheme.onSurfaceVariant,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: fontFamily,
            fontSize: 12,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w400,
            color: states.contains(WidgetState.selected)
                ? (isDark ? AppColors.cyanBright : AppColors.marinePrimary)
                : scheme.onSurfaceVariant,
          ),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor:
            isDark ? AppColors.darkBackground : AppColors.surfaceWhite,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? AppColors.darkSurface : AppColors.surfaceInput,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        hintStyle: TextStyle(color: scheme.onSurfaceVariant),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
        border: border(scheme.outline),
        enabledBorder: border(scheme.outline),
        disabledBorder: border(scheme.outline.withValues(alpha: 0.5)),
        focusedBorder: border(scheme.primary, 1.5),
        errorBorder: border(AppColors.fail, 1.2),
        focusedErrorBorder: border(AppColors.fail, 1.5),
      ),
    );
  }
}
