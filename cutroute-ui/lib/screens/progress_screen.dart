import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/theme/orange_theme.dart';
import '../core/widgets/kinetic_bottom_nav.dart';
import '../features/workouts/workout_orange_widgets.dart';
import 'progress_food_view.dart';
import 'progress_lifts_view.dart';
import 'progress_weight_view.dart';
import 'progress_workouts_view.dart';

enum ProgressTab {
  weight('Weight'),
  food('Food'),
  workouts('Workouts'),
  lifts('Lifts');

  final String label;
  const ProgressTab(this.label);
}

class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key});

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  ProgressTab _selected = ProgressTab.weight;
  final Set<ProgressTab> _visited = {ProgressTab.weight};
  bool _openingReviews = false;

  void _selectTab(ProgressTab tab) {
    setState(() {
      _selected = tab;
      _visited.add(tab);
    });
  }

  void _openAiReviews() {
    if (_openingReviews) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    _openingReviews = true;
    router.push('/ai-reviews');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _openingReviews = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return OrangeThemeScope(
      child: Scaffold(
        backgroundColor: OrangeColors.background,
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 8, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: OrangeWordFitHeadline(
                          text: 'Progress',
                          style: OrangeTypography.screenTitle,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _openAiReviews,
                      tooltip: 'AI reviews',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      icon: const Icon(
                        Icons.auto_awesome_outlined,
                        color: OrangeColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _ProgressSegmentedBar(
                  selected: _selected,
                  onSelect: _selectTab,
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: IndexedStack(
                  index: _selected.index,
                  children: [
                    _visited.contains(ProgressTab.weight)
                        ? const ProgressWeightView()
                        : const SizedBox.shrink(),
                    _visited.contains(ProgressTab.food)
                        ? const ProgressFoodView()
                        : const SizedBox.shrink(),
                    _visited.contains(ProgressTab.workouts)
                        ? const ProgressWorkoutsView()
                        : const SizedBox.shrink(),
                    _visited.contains(ProgressTab.lifts)
                        ? const ProgressLiftsView()
                        : const SizedBox.shrink(),
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: const KineticBottomNav(
          currentIndex: 4,
          orangeStyle: true,
        ),
      ),
    );
  }
}

class _ProgressSegmentedBar extends StatelessWidget {
  final ProgressTab selected;
  final ValueChanged<ProgressTab> onSelect;

  const _ProgressSegmentedBar({required this.selected, required this.onSelect});

  double _measureLabelWidth(
    String text,
    TextStyle style,
    TextScaler textScaler,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    try {
      return painter.width;
    } finally {
      painter.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final labelStyle = GoogleFonts.inter(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
    );
    final effectiveStyle = DefaultTextStyle.of(context).style.merge(labelStyle);
    final textScaler = MediaQuery.textScalerOf(context);

    const segmentHorizontalPadding = 4.0;
    const borderAllowance = 2.0;

    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
      maximumSize: const WidgetStatePropertyAll(Size(double.infinity, 72)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(
          horizontal: segmentHorizontalPadding,
          vertical: 10,
        ),
      ),
      textStyle: WidgetStatePropertyAll(labelStyle),
      side: const WidgetStatePropertyAll(
        BorderSide(color: OrangeColors.outline, width: 1),
      ),
      shape: const WidgetStatePropertyAll(StadiumBorder()),
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return OrangeColors.raised;
        }
        return Colors.transparent;
      }),
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return OrangeColors.text;
        }
        return OrangeColors.textSecondary;
      }),
    );

    final segmented = SegmentedButton<ProgressTab>(
      showSelectedIcon: false,
      style: style,
      segments: [
        for (final tab in ProgressTab.values)
          ButtonSegment<ProgressTab>(
            value: tab,
            label: Text(tab.label, maxLines: 1, softWrap: false),
          ),
      ],
      selected: {selected},
      onSelectionChanged: (values) {
        if (values.isNotEmpty) onSelect(values.first);
      },
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        var maxLabel = 0.0;
        for (final tab in ProgressTab.values) {
          final w = _measureLabelWidth(tab.label, effectiveStyle, textScaler);
          if (w > maxLabel) maxLabel = w;
        }
        // Equal-width 4-segment bar needs space for the longest label + padding + border.
        final requiredWidth =
            (maxLabel + segmentHorizontalPadding * 2 + borderAllowance) *
            ProgressTab.values.length;
        if (requiredWidth <= constraints.maxWidth) {
          return SizedBox(width: double.infinity, child: segmented);
        }
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: segmented,
          ),
        );
      },
    );
  }
}
