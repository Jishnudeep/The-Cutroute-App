import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'colors.dart';

class AppTypography {
  // Display LG (3.5rem / 56px) - Massive, high-impact daily totals
  static TextStyle displayLarge = GoogleFonts.manrope(
    fontSize: 56,
    fontWeight: FontWeight.bold,
    letterSpacing: -1.0,
    color: AppColors.onSurface,
  );

  static TextStyle displayMedium = GoogleFonts.manrope(
    fontSize: 48,
    fontWeight: FontWeight.bold,
    letterSpacing: -1.0,
    color: AppColors.onSurface,
  );

  static TextStyle displaySmall = GoogleFonts.manrope(
    fontSize: 36,
    fontWeight: FontWeight.bold,
    letterSpacing: -0.5,
    color: AppColors.onSurface,
  );
  // Headline MD (1.75rem / 28px) - Section headers
  static TextStyle headlineMedium = GoogleFonts.manrope(
    fontSize: 28,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.5,
    color: AppColors.onSurface,
  );

  // Title MD (1.125rem / 18px) - Card titles and navigation headers
  static TextStyle titleMedium = GoogleFonts.manrope(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    color: AppColors.onSurface,
  );

  // Title Large (1.5rem / 24px) - For larger cards
  static TextStyle titleLarge = GoogleFonts.manrope(
    fontSize: 24,
    fontWeight: FontWeight.w600,
    color: AppColors.onSurface,
  );

  // Body MD (0.875rem / 14px) - Workhorse description text (1.6 line-height)
  static TextStyle bodyMedium = GoogleFonts.inter(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.6, // Premium feel
    color: AppColors.onSurfaceVariant,
  );

  // Body Large (1rem / 16px) - Standard readable text
  static TextStyle bodyLarge = GoogleFonts.inter(
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 1.5,
    color: AppColors.onSurface,
  );

  static TextStyle bodySmall = GoogleFonts.inter(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.4,
    color: AppColors.onSurfaceVariant,
  );

  // Label SM (0.75rem / 12px) - Micro-data, category tags, timestamps (min 12 sp)
  static TextStyle labelSmall = GoogleFonts.inter(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.5,
    color: AppColors.onSurfaceVariant,
  );

  // Overline (12 sp)
  static TextStyle overline = GoogleFonts.inter(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 1.0,
    color: AppColors.onSurfaceVariant,
  );

  // Metric tabular-figure styles
  static TextStyle metric = GoogleFonts.manrope(
    fontSize: 32,
    fontWeight: FontWeight.bold,
    fontFeatures: const [FontFeature.tabularFigures()],
    color: AppColors.onSurface,
  );

  static TextStyle metricSmall = GoogleFonts.manrope(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    fontFeatures: const [FontFeature.tabularFigures()],
    color: AppColors.onSurface,
  );

  // Label LG (0.875rem / 14px) - Prominent tags
  static TextStyle labelLarge = GoogleFonts.inter(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.5,
    color: AppColors.onSurfaceVariant,
  );

  // Helper method to retrieve complete text theme
  static TextTheme getTextTheme() {
    return TextTheme(
      displayLarge: displayLarge,
      displayMedium: displayMedium,
      displaySmall: displaySmall,
      headlineMedium: headlineMedium,
      titleLarge: titleLarge,
      titleMedium: titleMedium,
      bodyLarge: bodyLarge,
      bodyMedium: bodyMedium,
      bodySmall: bodySmall,
      labelLarge: labelLarge,
      labelSmall: labelSmall,
    );
  }
}
