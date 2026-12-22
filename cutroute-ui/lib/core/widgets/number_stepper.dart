import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/colors.dart';
import '../theme/orange_theme.dart';
import '../theme/typography.dart';
import '../utils/number_parsing.dart';

class NumberStepper extends StatelessWidget {
  final String label;
  final num value;
  final String unit;
  final num step;
  final num min;
  final num max;
  final ValueChanged<num> onChanged;
  final Key? minusKey;
  final Key? plusKey;
  final String? semanticsLabel;

  /// How the unit is spoken by a screen reader, for example "kilograms" for
  /// "kg". Defaults to [unit].
  final String? spokenUnit;

  /// When true, renders the dark-on-orange panel style used by the redesigned
  /// workout logging screen. Defaults to false so other screens stay unchanged.
  final bool onOrangePanel;

  /// Tighter vertical padding for short screens while keeping >= 48 dp targets.
  final bool compact;

  /// When true, renders the standard stepper layout using orange-look dark
  /// warm tokens (e.g. inside sheets opened from Progress).
  final bool orangeCard;

  const NumberStepper({
    super.key,
    required this.label,
    required this.value,
    this.unit = '',
    this.step = 1,
    this.min = 0,
    this.max = 1000,
    required this.onChanged,
    this.minusKey,
    this.plusKey,
    this.semanticsLabel,
    this.spokenUnit,
    this.onOrangePanel = false,
    this.compact = false,
    this.orangeCard = false,
  });

  bool get _isDecimal => value is double || step is double;

  String _format(num v) {
    if (_isDecimal) {
      if (onOrangePanel) {
        final d = v.toDouble();
        if (d == d.roundToDouble()) return d.round().toString();
        var text = d.toStringAsFixed(2);
        while (text.endsWith('0')) {
          text = text.substring(0, text.length - 1);
        }
        return text;
      }
      return v.toStringAsFixed(1);
    }
    return v.toString();
  }

  String get _displayValue => _format(value);

  String _spoken(num v) {
    final unitWords = spokenUnit ?? unit;
    return unitWords.isEmpty ? _format(v) : '${_format(v)} $unitWords';
  }

  void _showEditDialog(BuildContext context) {
    if (onOrangePanel || orangeCard) {
      showOrangeDialog<void>(
        context: context,
        builder: (ctx) => _EditNumberDialog(
          label: label,
          unit: unit,
          initialText: _displayValue,
          isDecimal: _isDecimal,
          min: min,
          max: max,
          onSave: onChanged,
          orangeTheme: true,
        ),
      );
      return;
    }
    showDialog<void>(
      context: context,
      builder: (ctx) => _EditNumberDialog(
        label: label,
        unit: unit,
        initialText: _displayValue,
        isDecimal: _isDecimal,
        min: min,
        max: max,
        onSave: onChanged,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canIncrease = value < max;
    final canDecrease = value > min;

    // One adjustable control for a screen reader: swipe up or down to change
    // the value, double tap to type one. The visible label, value and the + and
    // - buttons are excluded below so nothing is read twice; the buttons stay
    // for fingers (and keep their tooltips).
    return Semantics(
      container: true,
      label: semanticsLabel ?? label,
      value: _spoken(value),
      increasedValue: canIncrease
          ? _spoken((value + step).clamp(min, max))
          : null,
      decreasedValue: canDecrease
          ? _spoken((value - step).clamp(min, max))
          : null,
      onIncrease: canIncrease
          ? () => onChanged((value + step).clamp(min, max))
          : null,
      onDecrease: canDecrease
          ? () => onChanged((value - step).clamp(min, max))
          : null,
      onTap: () => _showEditDialog(context),
      excludeSemantics: true,
      child: onOrangePanel
          ? _buildOrangePanel(context, canDecrease, canIncrease)
          : _buildStandard(context),
    );
  }

  double _measureWidth({
    required String text,
    required TextStyle style,
    required TextScaler textScaler,
    required TextDirection textDirection,
    required Locale? locale,
  }) {
    if (text.isEmpty) return 0;
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: textDirection,
      textScaler: textScaler,
      locale: locale,
      maxLines: 1,
    )..layout();
    try {
      return tp.width;
    } finally {
      tp.dispose();
    }
  }

  double _fitNumberFontSize({
    required String text,
    required TextStyle style,
    required TextScaler textScaler,
    required TextDirection textDirection,
    required Locale? locale,
    required double maxWidth,
    double minFontSize = 12.0,
  }) {
    final baseSize = style.fontSize ?? 46.0;
    final baseLetterSpacing = style.letterSpacing;
    if (maxWidth <= 0 || !maxWidth.isFinite || text.isEmpty) return baseSize;

    TextStyle atSize(double size) {
      final scaledSpacing = baseLetterSpacing == null || baseSize == 0
          ? baseLetterSpacing
          : baseLetterSpacing * (size / baseSize);
      return style.copyWith(fontSize: size, letterSpacing: scaledSpacing);
    }

    bool fits(double size) {
      final width = _measureWidth(
        text: text,
        style: atSize(size),
        textScaler: textScaler,
        textDirection: textDirection,
        locale: locale,
      );
      return width <= maxWidth;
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

  Widget _buildOrangePanel(
    BuildContext context,
    bool canDecrease,
    bool canIncrease,
  ) {
    final buttonHeight = compact ? 48.0 : 56.0;
    final verticalPad = compact ? 2.0 : 8.0;
    final numberFontSize = compact ? 32.0 : 46.0;
    final textScaler = MediaQuery.textScalerOf(context);
    final textDirection = Directionality.of(context);
    final locale = Localizations.maybeLocaleOf(context);
    final boldText = MediaQuery.boldTextOf(context);

    final rawNumberStyle = GoogleFonts.bricolageGrotesque(
      fontSize: numberFontSize,
      fontWeight: FontWeight.w800,
      height: 1.0,
      letterSpacing: -0.92,
      color: OrangeColors.onAccent,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final rawUnitStyle = GoogleFonts.inter(
      fontSize: 16,
      fontWeight: FontWeight.w500,
      color: OrangeColors.onAccent,
    );
    final defaultStyle = DefaultTextStyle.of(context).style;
    final effectiveNumberStyle = defaultStyle.merge(rawNumberStyle);
    final effectiveUnitStyle = defaultStyle.merge(rawUnitStyle);
    final measuredNumberStyle = boldText
        ? effectiveNumberStyle.copyWith(fontWeight: FontWeight.bold)
        : effectiveNumberStyle;
    final measuredUnitStyle = boldText
        ? effectiveUnitStyle.copyWith(fontWeight: FontWeight.bold)
        : effectiveUnitStyle;

    const unitGap = 4.0;

    return Padding(
      padding: EdgeInsets.symmetric(vertical: verticalPad),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _OrangePanelStepButton(
            key: minusKey,
            icon: Icons.remove,
            tooltip: 'Decrease $label',
            height: buttonHeight,
            onPressed: canDecrease
                ? () => onChanged((value - step).clamp(min, max))
                : null,
          ),
          Expanded(
            child: InkWell(
              onTap: () => _showEditDialog(context),
              borderRadius: BorderRadius.circular(12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final maxWidth = constraints.maxWidth;
                      final numberWidth = _measureWidth(
                        text: _displayValue,
                        style: measuredNumberStyle,
                        textScaler: textScaler,
                        textDirection: textDirection,
                        locale: locale,
                      );
                      final unitWidth = unit.isEmpty
                          ? 0.0
                          : _measureWidth(
                              text: unit,
                              style: measuredUnitStyle,
                              textScaler: textScaler,
                              textDirection: textDirection,
                              locale: locale,
                            );
                      final fitsSideBySide =
                          unit.isNotEmpty &&
                          numberWidth + unitGap + unitWidth <= maxWidth;
                      final fittedNumberSize =
                          fitsSideBySide || numberWidth <= maxWidth
                          ? numberFontSize
                          : _fitNumberFontSize(
                              text: _displayValue,
                              style: measuredNumberStyle,
                              textScaler: textScaler,
                              textDirection: textDirection,
                              locale: locale,
                              maxWidth: maxWidth,
                            );
                      final baseLetterSpacing = rawNumberStyle.letterSpacing;
                      final scaledSpacing =
                          baseLetterSpacing == null || numberFontSize == 0
                          ? baseLetterSpacing
                          : baseLetterSpacing *
                                (fittedNumberSize / numberFontSize);

                      final numberText = Text(
                        _displayValue,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        softWrap: false,
                        style: rawNumberStyle.copyWith(
                          fontSize: fittedNumberSize,
                          letterSpacing: scaledSpacing,
                        ),
                      );

                      final unitText = Text(
                        unit,
                        textAlign: TextAlign.center,
                        maxLines: fitsSideBySide ? 1 : null,
                        softWrap: !fitsSideBySide,
                        style: rawUnitStyle,
                      );

                      return Center(
                        child: unit.isEmpty
                            ? numberText
                            : fitsSideBySide
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  numberText,
                                  const SizedBox(width: unitGap),
                                  unitText,
                                ],
                              )
                            : Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [numberText, unitText],
                              ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          _OrangePanelStepButton(
            key: plusKey,
            icon: Icons.add,
            tooltip: 'Increase $label',
            height: buttonHeight,
            onPressed: canIncrease
                ? () => onChanged((value + step).clamp(min, max))
                : null,
          ),
        ],
      ),
    );
  }

  Widget _buildStandard(BuildContext context) {
    final bgColor = orangeCard
        ? OrangeColors.raised
        : AppColors.surfaceContainerHigh;
    final borderColor = orangeCard
        ? OrangeColors.outline
        : AppColors.outlineVariant.withValues(alpha: 0.5);
    final labelColor = orangeCard
        ? OrangeColors.textSecondary
        : AppColors.onSurfaceVariant;
    final fgColor = orangeCard ? OrangeColors.text : AppColors.onSurface;
    final valueStyle = orangeCard
        ? OrangeTypography.screenTitle.copyWith(
            fontSize: 28,
            color: OrangeColors.text,
            fontFeatures: const [FontFeature.tabularFigures()],
          )
        : AppTypography.metric.copyWith(
            fontSize: 26,
            fontWeight: FontWeight.bold,
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (!orangeCard) ...[
          Text(
            label.toUpperCase(),
            style: AppTypography.overline.copyWith(
              color: labelColor,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 6),
        ],
        Container(
          constraints: const BoxConstraints(maxWidth: 320),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Minus button (min 48dp)
              SizedBox(
                width: 48,
                height: 48,
                child: IconButton(
                  key: minusKey,
                  icon: const Icon(Icons.remove, size: 22),
                  color: fgColor,
                  tooltip: 'Decrease $label',
                  onPressed: value > min
                      ? () => onChanged((value - step).clamp(min, max))
                      : null,
                ),
              ),
              // Tappable value
              Expanded(
                child: InkWell(
                  onTap: () => _showEditDialog(context),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _displayValue,
                          style: valueStyle,
                          textAlign: TextAlign.center,
                        ),
                        if (unit.isNotEmpty)
                          Text(
                            unit,
                            style: orangeCard
                                ? OrangeTypography.cardSubtitle
                                : AppTypography.labelSmall.copyWith(
                                    color: labelColor,
                                    fontSize: 12,
                                  ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              // Plus button (min 48dp)
              SizedBox(
                width: 48,
                height: 48,
                child: IconButton(
                  key: plusKey,
                  icon: const Icon(Icons.add, size: 22),
                  color: fgColor,
                  tooltip: 'Increase $label',
                  onPressed: value < max
                      ? () => onChanged((value + step).clamp(min, max))
                      : null,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _OrangePanelStepButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final double height;
  final VoidCallback? onPressed;

  const _OrangePanelStepButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.height,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final fg = enabled
        ? OrangeColors.onAccent
        : OrangeColors.onAccent.withValues(alpha: 0.4);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        shape: StadiumBorder(side: BorderSide(color: fg, width: 2)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 72,
            height: height,
            child: Center(child: Icon(icon, size: 28, color: fg)),
          ),
        ),
      ),
    );
  }
}

class _EditNumberDialog extends StatefulWidget {
  final String label;
  final String unit;
  final String initialText;
  final bool isDecimal;
  final num min;
  final num max;
  final ValueChanged<num> onSave;
  final bool orangeTheme;

  const _EditNumberDialog({
    required this.label,
    required this.unit,
    required this.initialText,
    required this.isDecimal,
    required this.min,
    required this.max,
    required this.onSave,
    this.orangeTheme = false,
  });

  @override
  State<_EditNumberDialog> createState() => _EditNumberDialogState();
}

class _EditNumberDialogState extends State<_EditNumberDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialText,
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _formatLimit(num v) =>
      v == v.truncate() ? v.toInt().toString() : v.toString();

  void _submit() {
    final parsed = widget.isDecimal
        ? parseDecimal(_controller.text)
        : parseWholeNumber(_controller.text);
    if (parsed == null || parsed < widget.min || parsed > widget.max) {
      setState(() {
        _error =
            'Enter a number between ${_formatLimit(widget.min)} and '
            '${_formatLimit(widget.max)}.';
      });
      return;
    }
    widget.onSave(parsed);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isOrange = widget.orangeTheme;
    return AlertDialog(
      backgroundColor: isOrange
          ? OrangeColors.card
          : AppColors.surfaceContainer,
      scrollable: true,
      title: Text(
        'Edit ${widget.label}',
        style: isOrange
            ? OrangeTypography.cardTitle.copyWith(fontSize: 18)
            : AppTypography.titleMedium,
      ),
      content: Semantics(
        label: widget.label,
        child: TextField(
          controller: _controller,
          keyboardType: widget.isDecimal
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.number,
          autofocus: true,
          style: isOrange
              ? OrangeTypography.screenTitle
              : AppTypography.headlineMedium,
          onChanged: (_) {
            if (_error != null) {
              setState(() => _error = null);
            }
          },
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: widget.label,
            labelStyle: isOrange ? OrangeTypography.bodyMuted : null,
            suffixText: widget.unit.isNotEmpty ? widget.unit : null,
            suffixStyle: isOrange
                ? OrangeTypography.bodyMuted
                : AppTypography.titleMedium.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
            enabledBorder: isOrange
                ? OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: OrangeColors.outline),
                  )
                : null,
            focusedBorder: isOrange
                ? OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: OrangeColors.accent,
                      width: 2,
                    ),
                  )
                : null,
            error: _error == null
                ? null
                : Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: isOrange
                          ? OrangeTypography.cardSubtitle.copyWith(
                              color: OrangeColors.error,
                            )
                          : Theme.of(context).inputDecorationTheme.errorStyle,
                    ),
                  ),
          ),
        ),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 48),
            foregroundColor: isOrange ? OrangeColors.textSecondary : null,
          ),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(48, 48),
            backgroundColor: isOrange ? OrangeColors.accent : null,
            foregroundColor: isOrange ? OrangeColors.onAccent : null,
          ),
          onPressed: _submit,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
