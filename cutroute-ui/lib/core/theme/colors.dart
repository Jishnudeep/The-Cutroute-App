import 'package:flutter/material.dart';

class AppColors {
  // Core Background
  static const Color background = Color(0xFF131313);
  static const Color surface = Color(0xFF131313);

  // Surface Hierarchy
  static const Color surfaceContainerLowest = Color(0xFF0E0E0E);
  static const Color surfaceContainerLow = Color(0xFF1C1B1B);
  static const Color surfaceContainer = Color(0xFF201F1F);
  static const Color surfaceContainerHigh = Color(0xFF2A2A2A);
  static const Color surfaceContainerHighest = Color(0xFF353534);
  static const Color surfaceBright = Color(0xFF393939);

  // Primary (Workouts)
  static const Color primary = Color(0xFFA7C8FF);
  static const Color primaryContainer = Color(0xFF3291FF);

  // Secondary (Nutrition)
  static const Color secondary = Color(0xFFADD19A);
  static const Color secondaryGradientEnd = Color(0xFF7FAA69);
  static const Color secondaryContainer = Color(0xFF304E24);

  // Tertiary (Cardio)
  static const Color tertiary = Color(0xFFFFB4A9);
  static const Color tertiaryContainer = Color(0xFFDE7062);

  // Error States
  static const Color error = Color(0xFFFFB4AB);
  static const Color errorContainer = Color(0xFF93000A);
  static const Color warning = Color(0xFFFFB74D);

  // Typography Colors
  static const Color onBackground = Color(0xFFE5E2E1);
  static const Color onSurface = Color(0xFFE5E2E1);
  static const Color onSurfaceVariant = Color(0xFFC0C6D5);
  static const Color hint = Color(
    0xFFADB5BD,
  ); // Contrast >= 4.5:1 on surfaceContainerHighest

  // Outlines and Borders
  static const Color outline = Color(0xFF8A919F);
  static const Color outlineVariant = Color(0xFF414753); // The "Ghost Border"

  // Contextual Text Colors
  static const Color onPrimary = Color(0xFF003061);
  static const Color onSecondary = Color(0xFF1A3710);
  static const Color onTertiary = Color(0xFF61120C);
  static const Color onError = Color(0xFF690005);
  static const Color onGradient = Color(0xFF131313);

  // Recovery gradient color mapping
  static Color getRecoveryColor(double pct) {
    if (pct < 50.0) {
      double t = pct / 50.0;
      return Color.lerp(const Color(0xFFDE7062), const Color(0xFFFCD09A), t)!;
    } else {
      double t = (pct - 50.0) / 50.0;
      return Color.lerp(const Color(0xFFFCD09A), const Color(0xFFADD19A), t)!;
    }
  }
}
