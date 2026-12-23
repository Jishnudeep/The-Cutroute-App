import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'colors.dart';

/// Colour tokens for the orange look (used only by the four redesigned screens
/// and dialogs/sheets opened from them).
class OrangeColors {
  static const Color background = Color(0xFF15130F);
  static const Color navBar = Color(0xFF1D1A15);
  static const Color card = Color(0xFF2C2821);
  static const Color raised = Color(0xFF3A342B);
  static const Color text = Color(0xFFF4EFE6);
  static const Color textSecondary = Color(0xFFC9C0B2);
  static const Color accent = Color(0xFFFF9240);
  static const Color onAccent = Color(0xFF1F1003);
  static const Color outline = Color(0xFF8F8575);
  static const Color divider = Color(0xFF4A4238);
  static const Color dividerOnAccent = Color(0xFFB5601F);

  static const Color recoveryReady = Color(0xFFFF9240);
  static const Color recoveryAlmost = Color(0xFFC26E30);
  static const Color recoveryResting = Color(0xFF8A5229);
  static const Color recoveryNone = Color(0xFF3D372E);

  /// Reuses the shared error token (verified >= 4.5:1 on both background and card).
  static const Color error = AppColors.error;
}

class OrangeTypography {
  static TextStyle screenTitle = GoogleFonts.bricolageGrotesque(
    fontSize: 24,
    fontWeight: FontWeight.w700,
    color: OrangeColors.text,
    height: 1.15,
    letterSpacing: 0,
  );

  static TextStyle heroNumber = GoogleFonts.bricolageGrotesque(
    fontSize: 44,
    fontWeight: FontWeight.w800,
    height: 1.0,
    letterSpacing: -0.88,
    color: OrangeColors.onAccent,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  static TextStyle heroStat = GoogleFonts.bricolageGrotesque(
    fontSize: 18,
    fontWeight: FontWeight.w700,
    color: OrangeColors.onAccent,
    letterSpacing: 0,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  static TextStyle heroBody = GoogleFonts.inter(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    color: OrangeColors.onAccent,
    height: 1.35,
    letterSpacing: 0,
  );

  static TextStyle heroStatLabel = GoogleFonts.inter(
    fontSize: 13,
    fontWeight: FontWeight.w400,
    color: OrangeColors.onAccent,
    height: 1.3,
    letterSpacing: 0,
  );

  static TextStyle cardTitle = GoogleFonts.inter(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    color: OrangeColors.text,
    height: 1.3,
    letterSpacing: 0,
  );

  static TextStyle cardSubtitle = GoogleFonts.inter(
    fontSize: 13,
    fontWeight: FontWeight.w400,
    color: OrangeColors.textSecondary,
    height: 1.35,
    letterSpacing: 0,
  );

  static TextStyle rowTitle = GoogleFonts.inter(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: OrangeColors.text,
    height: 1.35,
    letterSpacing: 0,
  );

  static TextStyle rowSubtitle = GoogleFonts.inter(
    fontSize: 13,
    fontWeight: FontWeight.w400,
    color: OrangeColors.textSecondary,
    height: 1.35,
    letterSpacing: 0,
  );

  static TextStyle rowValue = GoogleFonts.inter(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: OrangeColors.text,
    letterSpacing: 0,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  static TextStyle body = GoogleFonts.inter(
    fontSize: 15,
    fontWeight: FontWeight.w400,
    color: OrangeColors.text,
    height: 1.45,
    letterSpacing: 0,
  );

  static TextStyle bodyMuted = GoogleFonts.inter(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    color: OrangeColors.textSecondary,
    height: 1.4,
    letterSpacing: 0,
  );

  static TextStyle chip = GoogleFonts.inter(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    color: OrangeColors.textSecondary,
    letterSpacing: 0,
  );

  static TextStyle badge = GoogleFonts.inter(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    color: OrangeColors.text,
    height: 1.1,
    letterSpacing: 0,
  );

  static TextStyle chartAxis = GoogleFonts.inter(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    color: OrangeColors.textSecondary,
    letterSpacing: 0,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  static TextStyle chartLatest = GoogleFonts.inter(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    color: OrangeColors.text,
    letterSpacing: 0,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  static TextTheme getTextTheme() {
    return TextTheme(
      displayLarge: heroNumber,
      displayMedium: screenTitle.copyWith(fontSize: 32),
      displaySmall: screenTitle.copyWith(fontSize: 28),
      headlineLarge: screenTitle.copyWith(fontSize: 28),
      headlineMedium: screenTitle,
      headlineSmall: screenTitle.copyWith(fontSize: 20),
      titleLarge: screenTitle,
      titleMedium: cardTitle,
      titleSmall: rowTitle,
      bodyLarge: body,
      bodyMedium: bodyMuted,
      bodySmall: cardSubtitle,
      labelLarge: chip,
      labelMedium: cardSubtitle,
      labelSmall: chartAxis,
    );
  }
}

class OrangeTheme {
  static ThemeData get data {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: OrangeColors.background,
      colorScheme: const ColorScheme.dark(
        primary: OrangeColors.accent,
        primaryContainer: OrangeColors.accent,
        onPrimary: OrangeColors.onAccent,
        secondary: OrangeColors.accent,
        onSecondary: OrangeColors.onAccent,
        surface: OrangeColors.background,
        surfaceContainerHigh: OrangeColors.card,
        surfaceContainerHighest: OrangeColors.raised,
        onSurface: OrangeColors.text,
        onSurfaceVariant: OrangeColors.textSecondary,
        outline: OrangeColors.outline,
        outlineVariant: OrangeColors.divider,
        error: OrangeColors.error,
        onError: AppColors.onError,
        errorContainer: AppColors.errorContainer,
      ),
      textTheme: OrangeTypography.getTextTheme(),
      shadowColor: Colors.transparent,
      cardTheme: CardThemeData(
        color: OrangeColors.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: OrangeColors.card,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: OrangeColors.card,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: OrangeTypography.screenTitle,
        iconTheme: const IconThemeData(color: OrangeColors.textSecondary),
      ),
      dividerTheme: const DividerThemeData(
        color: OrangeColors.divider,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: OrangeColors.raised,
        contentTextStyle: OrangeTypography.body,
        actionTextColor: OrangeColors.accent,
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: OrangeColors.accent,
          minimumSize: const Size(48, 48),
          foregroundBuilder: _textButtonVerticalLabelPadding,
          textStyle: GoogleFonts.inter(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          foregroundBuilder: _buttonVerticalLabelPadding,
          textStyle: GoogleFonts.inter(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundBuilder: _buttonVerticalLabelPadding,
          textStyle: GoogleFonts.inter(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: OrangeColors.accent,
          foregroundColor: OrangeColors.onAccent,
          minimumSize: const Size(48, 48),
          foregroundBuilder: _buttonVerticalLabelPadding,
          shape: const StadiumBorder(),
          textStyle: GoogleFonts.inter(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
          ),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: OrangeColors.raised,
        foregroundColor: OrangeColors.text,
        elevation: 0,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: OrangeColors.card,
        surfaceTintColor: Colors.transparent,
        textStyle: OrangeTypography.body,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: OrangeColors.accent,
        linearTrackColor: OrangeColors.raised,
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: OrangeColors.card,
        headerBackgroundColor: OrangeColors.card,
        headerForegroundColor: OrangeColors.text,
        surfaceTintColor: Colors.transparent,
        dividerColor: OrangeColors.divider,
        todayBorder: const BorderSide(color: OrangeColors.accent),
        dayStyle: OrangeTypography.bodyMuted,
        yearStyle: OrangeTypography.body,
        cancelButtonStyle: TextButton.styleFrom(
          foregroundColor: OrangeColors.textSecondary,
          minimumSize: const Size(48, 48),
        ),
        confirmButtonStyle: TextButton.styleFrom(
          foregroundColor: OrangeColors.accent,
          minimumSize: const Size(48, 48),
        ),
      ),
      chipTheme: ChipThemeData(
        labelStyle: OrangeTypography.chip,
        secondaryLabelStyle: OrangeTypography.chip.copyWith(
          color: OrangeColors.onAccent,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: OrangeColors.raised,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        labelStyle: OrangeTypography.bodyMuted,
        floatingLabelStyle: OrangeTypography.cardSubtitle.copyWith(
          color: OrangeColors.accent,
        ),
        hintStyle: OrangeTypography.bodyMuted,
        helperStyle: OrangeTypography.cardSubtitle,
        errorStyle: OrangeTypography.cardSubtitle.copyWith(
          color: OrangeColors.error,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: OrangeColors.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: OrangeColors.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: OrangeColors.accent, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: OrangeColors.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: OrangeColors.error, width: 2),
        ),
      ),
    );
  }
}

/// Wraps one of the redesigned screens in the orange theme.
class OrangeThemeScope extends StatelessWidget {
  final Widget child;

  const OrangeThemeScope({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Theme(data: OrangeTheme.data, child: child);
  }
}

/// Opens a modal bottom sheet themed with [OrangeTheme.data].
Future<T?> showOrangeModalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = true,
  bool enableDrag = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
    enableDrag: enableDrag,
    backgroundColor: OrangeColors.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => OrangeThemeScope(child: builder(sheetContext)),
  );
}

/// Opens a dialog themed with [OrangeTheme.data].
Future<T?> showOrangeDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: (dialogContext) => OrangeThemeScope(child: builder(dialogContext)),
  );
}

Widget _buttonVerticalLabelPadding(
  BuildContext context,
  Set<WidgetState> states,
  Widget? child,
) {
  if (child == null) return const SizedBox.shrink();
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: child,
  );
}

Widget _textButtonVerticalLabelPadding(
  BuildContext context,
  Set<WidgetState> states,
  Widget? child,
) {
  if (child == null) return const SizedBox.shrink();
  // TextButton's default padding already has 8 dp vertical at 1x and lerps
  // to 0 at 2x; add only the missing portion so 1x height is unchanged.
  final double effectiveTextScale =
      MediaQuery.textScalerOf(context).scale(14.0) / 14.0;
  final double extraVertical = 8.0 * (effectiveTextScale - 1.0).clamp(0.0, 1.0);
  return extraVertical > 0
      ? Padding(
          padding: EdgeInsets.symmetric(vertical: extraVertical),
          child: child,
        )
      : child;
}
