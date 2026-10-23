import 'package:go_router/go_router.dart';
import '../../screens/welcome_screen.dart';
import '../../screens/sign_up_screen.dart';
import '../../screens/onboarding_screen.dart';
import '../../screens/app_purpose_screen.dart';
import '../../screens/goal_details_screen.dart';
import '../../screens/dashboard_screen.dart';
import '../../screens/workouts_routines_screen.dart';
import '../../screens/nutrition_tracking_screen.dart';
import '../../screens/cardio_tracking_screen.dart';
import '../../screens/ai_reviews_hub_screen.dart';
import '../../screens/active_workout_screen.dart';
import '../../screens/workout_feedback_screen.dart';
import '../../screens/muscle_recovery_screen.dart';

final GoRouter appRouter = GoRouter(
  initialLocation: '/', // Start at Welcome Screen
  routes: [
    GoRoute(path: '/', builder: (context, state) => const WelcomeScreen()),
    GoRoute(path: '/signup', builder: (context, state) => const SignUpScreen()),
    GoRoute(
      path: '/onboarding',
      builder: (context, state) => const OnboardingScreen(),
    ),
    GoRoute(
      path: '/app-purpose',
      builder: (context, state) => const AppPurposeScreen(),
    ),
    GoRoute(
      path: '/goal-details',
      builder: (context, state) => const GoalDetailsScreen(),
    ),
    GoRoute(
      path: '/dashboard',
      builder: (context, state) => const DashboardScreen(),
    ),
    GoRoute(
      path: '/workouts',
      builder: (context, state) => const WorkoutsRoutinesScreen(),
    ),
    GoRoute(
      path: '/active-workout',
      builder: (context, state) => const ActiveWorkoutScreen(),
    ),
    GoRoute(
      path: '/workout-feedback',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return WorkoutFeedbackScreen(
          durationMinutes: extra?['durationMinutes'] as int? ?? 48,
          totalVolumeKg:
              (extra?['totalVolumeKg'] as num?)?.toDouble() ?? 7420.0,
          setsCompleted: extra?['setsCompleted'] as int? ?? 18,
          setsTotal: extra?['setsTotal'] as int? ?? 18,
          affectedMuscleGroups: List<String>.from(
            extra?['affectedMuscleGroups'] as List? ??
                const ['Abs', 'Obliques', 'Lower Back'],
          ),
        );
      },
    ),
    GoRoute(
      path: '/muscle-recovery',
      builder: (context, state) => const MuscleRecoveryScreen(),
    ),
    GoRoute(
      path: '/nutrition',
      builder: (context, state) => const NutritionTrackingScreen(),
    ),
    GoRoute(
      path: '/cardio',
      builder: (context, state) => const CardioTrackingScreen(),
    ),
    GoRoute(
      path: '/ai-reviews',
      builder: (context, state) => const AiReviewsHubScreen(),
    ),
  ],
);
