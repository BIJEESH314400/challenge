import 'package:flutter/material.dart';

/// Colour tokens for Inspectra Marine.
abstract final class AppColors {
  // Brand
  static const Color marinePrimary = Color(0xFF0A4866);
  static const Color marineDark = Color(0xFF083E59);
  static const Color cyanAccent = Color(0xFF29B6F6);
  static const Color cyanBright = Color(0xFF38BDF8);

  // Splash gradient
  static const Color splashTop = Color(0xFF1D5C86);
  static const Color splashMiddle = Color(0xFF0E4A6A);
  static const Color splashBottom = Color(0xFF083A52);
  static const Color splashGlow = Color(0xFF2B6FA0);
  static const Color splashSubtitle = Color(0xFFCFE3EE);
  static const Color splashTrack = Color(0xFF0A3046);
  static const Color pillFill = Color(0x33163F5C);
  static const Color pillBorder = Color(0x5538BDF8);
  static const Color logoFill = Color(0xFF0F4F70);
  static const Color logoBorder = Color(0x8038BDF8);

  // Neutrals (light)
  static const Color surfaceWhite = Color(0xFFFFFFFF);
  static const Color surfaceInput = Color(0xFFF8FAFC);
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textMuted = Color(0xFF64748B);
  static const Color borderSubtle = Color(0xFFE2E8F0);

  static const Color textLabel = Color(0xFF1E293B);
  static const Color roleChipLight = Color(0xFFE3F0F9);
  static const Color navIndicatorLight = Color(0xFFDCEEFB);

  // Neutrals (dark)
  static const Color darkBackground = Color(0xFF0B1620);
  static const Color darkSurface = Color(0xFF12202B);
  static const Color darkBorder = Color(0xFF23384A);
  static const Color darkTextMuted = Color(0xFF8396A8);

  // Error banner
  static const Color errorBgLight = Color(0xFFFEE2E2);
  static const Color errorBorderLight = Color(0xFFFCA5A5);
  static const Color errorBgDark = Color(0xFF1F1518);
  static const Color errorBorderDark = Color(0xFFB42318);

  // Status (always used with an icon)
  static const Color pass = Color(0xFF16A34A);
  static const Color fail = Color(0xFFDC2626);
  static const Color attention = Color(0xFFF59E0B);
}
