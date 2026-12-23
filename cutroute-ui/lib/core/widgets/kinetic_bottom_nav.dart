import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/orange_theme.dart';

class KineticBottomNav extends StatefulWidget {
  final int currentIndex;

  const KineticBottomNav({super.key, required this.currentIndex});

  @override
  State<KineticBottomNav> createState() => _KineticBottomNavState();
}

class _KineticBottomNavState extends State<KineticBottomNav> {
  static const List<String> _labels = [
    'Today',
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
        context.go('/today');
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
    final selectedLabelStyle = GoogleFonts.inter(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
    );
    final unselectedLabelStyle = GoogleFonts.inter(
      fontSize: 12,
      fontWeight: FontWeight.w400,
      letterSpacing: 0,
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
            selectedItemColor: OrangeColors.text,
            unselectedItemColor: OrangeColors.textSecondary,
            selectedLabelStyle: selectedLabelStyle,
            unselectedLabelStyle: unselectedLabelStyle,
            currentIndex: widget.currentIndex,
            onTap: (index) => _onTap(context, index),
            items: [
              _buildNavItem(Icons.today, 'Today', 0),
              _buildNavItem(Icons.fitness_center, 'Workouts', 1),
              _buildNavItem(Icons.restaurant, 'Nutrition', 2),
              _buildNavItem(Icons.speed, 'Cardio', 3),
              _buildNavItem(Icons.bar_chart, 'Progress', 4),
            ],
          ),
        );
      },
    );

    return Container(
      decoration: const BoxDecoration(
        color: OrangeColors.navBar,
        border: Border(top: BorderSide(color: OrangeColors.raised, width: 1)),
      ),
      child: navContent,
    );
  }

  BottomNavigationBarItem _buildNavItem(
    IconData icon,
    String label,
    int index,
  ) {
    final isSelected = widget.currentIndex == index;
    return BottomNavigationBarItem(
      icon: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected ? OrangeColors.raised : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Icon(icon, color: isSelected ? OrangeColors.accent : null),
      ),
      label: label,
      tooltip: label,
    );
  }
}
