import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/colors.dart';
import '../theme/orange_theme.dart';
import '../theme/typography.dart';

class KineticBottomNav extends StatefulWidget {
  final int currentIndex;
  final bool orangeStyle;

  const KineticBottomNav({
    super.key,
    required this.currentIndex,
    this.orangeStyle = false,
  });

  @override
  State<KineticBottomNav> createState() => _KineticBottomNavState();
}

class _KineticBottomNavState extends State<KineticBottomNav> {
  static const List<String> _labels = [
    'Home',
    'Workouts',
    'Nutrition',
    'Cardio',
    'Progress',
  ];

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_onSystemFontsChanged);
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_onSystemFontsChanged);
    super.dispose();
  }

  void _onSystemFontsChanged() {
    if (mounted) setState(() {});
  }

  void _onTap(BuildContext context, int index) {
    if (index == widget.currentIndex) return;

    switch (index) {
      case 0:
        context.go('/dashboard');
        break;
      case 1:
        context.go('/workouts');
        break;
      case 2:
        context.go('/nutrition');
        break;
      case 3:
        context.go('/cardio');
        break;
      case 4:
        context.go('/progress');
        break;
    }
  }

  double _measureWidth(String text, TextStyle style, Locale? locale) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
      locale: locale,
      maxLines: 1,
    )..layout();
    try {
      return painter.width;
    } finally {
      painter.dispose();
    }
  }

  double _computeMaxScaleFactor({
    required double totalWidth,
    required TextStyle style,
    required Locale? locale,
    required bool boldText,
  }) {
    if (!totalWidth.isFinite || totalWidth <= 0) return 1.0;
    final perTabAvailable = math.max(1.0, (totalWidth / _labels.length) - 8.0);
    final effective = boldText
        ? style.copyWith(fontWeight: FontWeight.w700)
        : style;
    var widest = 0.0;
    for (final label in _labels) {
      final w = _measureWidth(label, effective, locale);
      if (w > widest) widest = w;
    }
    if (widest <= 0) return 1.0;
    return math.min(2.0, math.max(0.75, perTabAvailable / widest));
  }

  @override
  Widget build(BuildContext context) {
    final isOrange = widget.orangeStyle;
    final selectedLabelStyle = isOrange
        ? GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
          )
        : AppTypography.labelLarge.copyWith(
            fontSize: 12,
            letterSpacing: 0,
            fontWeight: FontWeight.w700,
          );
    final unselectedLabelStyle = isOrange
        ? GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.w400,
            letterSpacing: 0,
          )
        : AppTypography.labelLarge.copyWith(
            fontSize: 12,
            letterSpacing: 0,
            fontWeight: FontWeight.w400,
          );

    final mediaQuery = MediaQuery.of(context);
    final baseStyle = DefaultTextStyle.of(
      context,
    ).style.merge(selectedLabelStyle.copyWith(inherit: false));

    final navContent = LayoutBuilder(
      builder: (context, constraints) {
        final maxFitScale = _computeMaxScaleFactor(
          totalWidth: constraints.maxWidth,
          style: baseStyle,
          locale: Localizations.maybeLocaleOf(context),
          boldText: mediaQuery.boldText,
        );
        final clampedScaler = mediaQuery.textScaler.clamp(
          maxScaleFactor: maxFitScale,
        );
        return MediaQuery(
          data: mediaQuery.copyWith(textScaler: clampedScaler),
          child: BottomNavigationBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            type: BottomNavigationBarType.fixed,
            showSelectedLabels: true,
            showUnselectedLabels: true,
            selectedItemColor: isOrange ? OrangeColors.text : AppColors.primary,
            unselectedItemColor: isOrange
                ? OrangeColors.textSecondary
                : AppColors.onSurfaceVariant,
            selectedLabelStyle: selectedLabelStyle,
            unselectedLabelStyle: unselectedLabelStyle,
            currentIndex: widget.currentIndex,
            onTap: (index) => _onTap(context, index),
            items: [
              _buildNavItem(Icons.home, 'Home', 0),
              _buildNavItem(Icons.fitness_center, 'Workouts', 1),
              _buildNavItem(Icons.restaurant, 'Nutrition', 2),
              _buildNavItem(Icons.speed, 'Cardio', 3),
              _buildNavItem(Icons.bar_chart, 'Progress', 4),
            ],
          ),
        );
      },
    );

    if (isOrange) {
      return Container(
        decoration: const BoxDecoration(
          color: OrangeColors.navBar,
          border: Border(top: BorderSide(color: OrangeColors.raised, width: 1)),
        ),
        child: navContent,
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerHigh.withValues(alpha: 0.8),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 40,
            offset: const Offset(0, -10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: navContent,
        ),
      ),
    );
  }

  BottomNavigationBarItem _buildNavItem(
    IconData icon,
    String label,
    int index,
  ) {
    final isSelected = widget.currentIndex == index;
    final isOrange = widget.orangeStyle;
    return BottomNavigationBarItem(
      icon: Container(
        padding: EdgeInsets.symmetric(
          horizontal: isOrange ? 18 : 16,
          vertical: 4,
        ),
        decoration: BoxDecoration(
          color: isSelected
              ? (isOrange
                    ? OrangeColors.raised
                    : AppColors.primaryContainer.withValues(alpha: 0.1))
              : Colors.transparent,
          borderRadius: BorderRadius.circular(isOrange ? 16 : 12),
        ),
        child: Icon(
          icon,
          color: isSelected
              ? (isOrange ? OrangeColors.accent : AppColors.primary)
              : null,
        ),
      ),
      label: label,
      tooltip: label,
    );
  }
}
