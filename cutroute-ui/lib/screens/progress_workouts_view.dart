import 'package:flutter/material.dart';
import '../core/theme/orange_theme.dart';
import '../features/workouts/workout_orange_widgets.dart';

class ProgressWorkoutsView extends StatelessWidget {
  const ProgressWorkoutsView({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: [
        OrangeCard(
          child: Text('Coming next.', style: OrangeTypography.bodyMuted),
        ),
      ],
    );
  }
}
