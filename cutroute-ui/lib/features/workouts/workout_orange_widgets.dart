import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../core/theme/orange_theme.dart';

/// Computes the largest font size (down to [minFontSize]) at which every
/// string in [segments] fits on one line within [maxWidth].
double _fitFontSize({
  required List<String> segments,
  required TextStyle style,
  required TextScaler textScaler,
  required double maxWidth,
  double minFontSize = 12.0,
}) {
  final baseSize = style.fontSize ?? 14.0;
  final baseLetterSpacing = style.letterSpacing;
  if (maxWidth <= 0 || !maxWidth.isFinite || segments.isEmpty) return baseSize;

  TextStyle atSize(double size) {
    final scaledSpacing = baseLetterSpacing == null || baseSize == 0
        ? baseLetterSpacing
        : baseLetterSpacing * (size / baseSize);
    return style.copyWith(fontSize: size, letterSpacing: scaledSpacing);
  }

  bool fits(double size) {
    final candidate = atSize(size);
    for (final s in segments) {
      if (s.isEmpty) continue;
      final tp = TextPainter(
        text: TextSpan(text: s, style: candidate),
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
        maxLines: 1,
      )..layout();
      if (tp.width > maxWidth + 0.01) return false;
    }
    return true;
  }

  if (fits(baseSize)) return baseSize;
  if (baseSize <= minFontSize || !fits(minFontSize)) return minFontSize;

  var lo = minFontSize;
  var hi = baseSize;
  while (hi - lo > 0.25) {
    final mid = (lo + hi) / 2;
    if (fits(mid)) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return lo;
}

/// Renders a big hero number and its unit on one line, shrinking only as far as
/// needed so values like "12,480 kg" never split across lines at large text scales.
class OrangeHeroNumber extends StatelessWidget {
  final String text;
  final TextStyle? style;

  const OrangeHeroNumber({super.key, required this.text, this.style});

  @override
  Widget build(BuildContext context) {
    final rawStyle = style ?? OrangeTypography.heroNumber;
    final effectiveStyle = DefaultTextStyle.of(context).style.merge(rawStyle);
    final baseSize = rawStyle.fontSize ?? 44.0;
    final baseLetterSpacing = rawStyle.letterSpacing;
    final textScaler = MediaQuery.textScalerOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final fontSize = _fitFontSize(
          segments: [text],
          style: effectiveStyle,
          textScaler: textScaler,
          maxWidth: constraints.maxWidth,
        );
        final scaledSpacing = baseLetterSpacing == null || baseSize == 0
            ? baseLetterSpacing
            : baseLetterSpacing * (fontSize / baseSize);
        return Text(
          text,
          maxLines: 1,
          softWrap: false,
          style: rawStyle.copyWith(
            fontSize: fontSize,
            letterSpacing: scaledSpacing,
          ),
        );
      },
    );
  }
}

/// Renders a headline that wraps between words and never breaks inside a word:
/// shrinks only until the longest word fits on one line, and no further.
class OrangeWordFitHeadline extends StatelessWidget {
  final String text;
  final TextStyle style;
  final TextAlign? textAlign;

  const OrangeWordFitHeadline({
    super.key,
    required this.text,
    required this.style,
    this.textAlign,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = DefaultTextStyle.of(context).style.merge(style);
    final textScaler = MediaQuery.textScalerOf(context);
    final words = text
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final fontSize = _fitFontSize(
          segments: words,
          style: effectiveStyle,
          textScaler: textScaler,
          maxWidth: constraints.maxWidth,
        );
        return Text(
          text,
          textAlign: textAlign,
          style: style.copyWith(fontSize: fontSize),
        );
      },
    );
  }
}

/// Shared header row for the redesigned orange screens: 48 dp back button and
/// Bricolage Grotesque heading.
class OrangeScreenHeader extends StatelessWidget {
  final String title;
  final VoidCallback onBack;

  const OrangeScreenHeader({
    super.key,
    required this.title,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 20, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          IconButton(
            onPressed: onBack,
            tooltip: 'Back',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(
              Icons.arrow_back,
              color: OrangeColors.textSecondary,
              size: 22,
            ),
          ),
          const SizedBox(width: 2),
          Expanded(
            child: Semantics(
              header: true,
              child: OrangeWordFitHeadline(
                text: title,
                style: OrangeTypography.screenTitle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Best" badge with an orange outline, matching the sketches.
class OrangeBestBadge extends StatelessWidget {
  const OrangeBestBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: OrangeColors.accent, width: 1.5),
      ),
      child: Text('Best', style: OrangeTypography.badge),
    );
  }
}

/// Rounded dark warm card used on the redesigned screens.
class OrangeCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const OrangeCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: OrangeColors.card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: child,
    );
  }
}

/// One stat inside the solid orange hero card.
class OrangeHeroStat extends StatelessWidget {
  final String value;
  final String label;

  const OrangeHeroStat({super.key, required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value, style: OrangeTypography.heroStat),
        const SizedBox(height: 2),
        Text(label, style: OrangeTypography.heroStatLabel),
      ],
    );
  }
}

/// Lays out hero stats with content-aware widths so longer labels like
/// "effort, very hard" stay on one line at 390 wide without squeezing values
/// like "2,320 kg". Wraps cleanly at larger text scales or narrow widths.
class OrangeHeroStatsRow extends StatelessWidget {
  final List<OrangeHeroStat> stats;

  const OrangeHeroStatsRow({super.key, required this.stats});

  double _measureWidth(String text, TextStyle style, TextScaler textScaler) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    return painter.width;
  }

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    final textScale = textScaler.scale(1.0);
    return LayoutBuilder(
      builder: (context, constraints) {
        final shouldWrap = textScale > 1.25 || constraints.maxWidth < 280;
        if (shouldWrap) {
          return Wrap(spacing: 20, runSpacing: 12, children: stats);
        }

        const gap = 8.0;
        final totalGap = stats.length > 1 ? gap * (stats.length - 1) : 0.0;
        final naturalWidths = <double>[
          for (final stat in stats)
            math.max(
              _measureWidth(stat.value, OrangeTypography.heroStat, textScaler),
              _measureWidth(
                stat.label,
                OrangeTypography.heroStatLabel,
                textScaler,
              ),
            ),
        ];
        final totalNatural = naturalWidths.fold<double>(0, (a, b) => a + b);
        final available = math.max(0.0, constraints.maxWidth - totalGap);
        final extraPerStat = stats.isNotEmpty && totalNatural < available
            ? (available - totalNatural) / stats.length
            : 0.0;

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < stats.length; i++) ...[
              Expanded(
                flex: math.max(
                  1,
                  ((naturalWidths[i] + extraPerStat) * 10).round(),
                ),
                child: stats[i],
              ),
              if (i < stats.length - 1) const SizedBox(width: gap),
            ],
          ],
        );
      },
    );
  }
}

/// Placeholder block shown while loading (instead of a bare spinner on black).
class OrangeSkeletonCard extends StatelessWidget {
  final double height;

  const OrangeSkeletonCard({super.key, this.height = 120});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: height,
      decoration: BoxDecoration(
        color: OrangeColors.card,
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 120,
            height: 16,
            decoration: BoxDecoration(
              color: OrangeColors.raised,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            height: 14,
            decoration: BoxDecoration(
              color: OrangeColors.raised,
              borderRadius: BorderRadius.circular(7),
            ),
          ),
          if (height >= 120) ...[
            const SizedBox(height: 10),
            Container(
              width: 180,
              height: 14,
              decoration: BoxDecoration(
                color: OrangeColors.raised,
                borderRadius: BorderRadius.circular(7),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Shared cream-selected pill chip row with 48 dp touch targets.
class OrangeChoiceChipRow<T> extends StatelessWidget {
  final List<T> items;
  final T selected;
  final String Function(T) labelOf;
  final Key Function(T)? keyOf;
  final ValueChanged<T> onSelect;
  final double horizontalPadding;

  const OrangeChoiceChipRow({
    super.key,
    required this.items,
    required this.selected,
    required this.labelOf,
    required this.onSelect,
    this.keyOf,
    this.horizontalPadding = 16,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final item in items)
          Semantics(
            button: true,
            selected: item == selected,
            child: Material(
              key: keyOf?.call(item),
              color: item == selected ? OrangeColors.text : Colors.transparent,
              shape: StadiumBorder(
                side: BorderSide(
                  color: item == selected
                      ? OrangeColors.text
                      : OrangeColors.outline,
                  width: 1,
                ),
              ),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: () => onSelect(item),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: 48,
                    minWidth: 48,
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: horizontalPadding,
                      vertical: 10,
                    ),
                    child: Center(
                      widthFactor: 1.0,
                      child: Text(
                        labelOf(item),
                        style: OrangeTypography.chip.copyWith(
                          color: item == selected
                              ? OrangeColors.onAccent
                              : OrangeColors.textSecondary,
                          fontWeight: item == selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
