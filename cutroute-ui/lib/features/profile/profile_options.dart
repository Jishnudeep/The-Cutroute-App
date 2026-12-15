import 'package:flutter/material.dart';
import 'profile_models.dart';

class GoalOption {
  final ProfileGoal goal;
  final String label;
  final IconData icon;
  const GoalOption(this.goal, this.label, this.icon);
}

class ActivityOption {
  final ProfileActivityLevel level;
  final String label;
  final String description;
  const ActivityOption(this.level, this.label, this.description);
}

const List<GoalOption> goalOptions = [
  GoalOption(ProfileGoal.loseFat, 'Lose fat', Icons.local_fire_department),
  GoalOption(ProfileGoal.loseWeight, 'Lose weight', Icons.trending_down),
  GoalOption(ProfileGoal.hypertrophy, 'Build muscle', Icons.fitness_center),
  GoalOption(ProfileGoal.maintenance, 'Stay where I am', Icons.sync_alt),
];

const List<ActivityOption> activityOptions = [
  ActivityOption(
    ProfileActivityLevel.sedentary,
    'Not very active',
    'Little or no exercise',
  ),
  ActivityOption(
    ProfileActivityLevel.lightlyActive,
    'Lightly active',
    'Light exercise 1 to 3 days a week',
  ),
  ActivityOption(
    ProfileActivityLevel.moderatelyActive,
    'Moderately active',
    'Exercise 3 to 5 days a week',
  ),
  ActivityOption(
    ProfileActivityLevel.veryActive,
    'Very active',
    'Hard exercise 6 to 7 days a week',
  ),
  ActivityOption(
    ProfileActivityLevel.athlete,
    'Athlete',
    'Training hard every day, or a physical job',
  ),
];
