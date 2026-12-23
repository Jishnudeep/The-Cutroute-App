import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/nutrition/nutrition_models.dart';
import '../../features/profile/profile_models.dart';
import '../../features/reviews/review_models.dart';
import '../../features/workouts/workout_models.dart';
import '../../screens/active_workout_screen.dart';
import '../../screens/ai_reviews_hub_screen.dart';
import '../../screens/app_purpose_screen.dart';
import '../../screens/cardio_session_form_screen.dart';
import '../../screens/cardio_tracking_screen.dart';
import '../../screens/confirm_email_screen.dart';
import '../../screens/daily_targets_screen.dart';
import '../../screens/dashboard_screen.dart';
import '../../screens/goal_details_screen.dart';
import '../../screens/lift_detail_screen.dart';
import '../../screens/meal_form_screen.dart';
import '../../screens/muscle_recovery_screen.dart';
import '../../screens/nutrition_tracking_screen.dart';
import '../../screens/onboarding_screen.dart';
import '../../screens/past_workout_screen.dart';
import '../../screens/profile_screen.dart';
import '../../screens/progress_screen.dart';
import '../../screens/review_detail_screen.dart';
import '../../screens/routine_editor_screen.dart';
import '../../screens/sign_in_screen.dart';
import '../../screens/sign_up_screen.dart';
import '../../screens/splash_screen.dart';
import '../../screens/today_screen.dart';
import '../../screens/welcome_screen.dart';
import '../../screens/workout_feedback_screen.dart';
import '../../screens/workouts_routines_screen.dart';
import '../../screens/your_details_screen.dart';

String? computeRedirect(
  AuthState authState,
  String currentPath, {
  bool sessionExpired = false,
}) {
  final isPublic =
      currentPath == '/' ||
      currentPath == '/signin' ||
      currentPath == '/signup' ||
      currentPath == '/confirm-email';

  if (authState == AuthState.signedOut) {
    if (!isPublic) {
      return sessionExpired ? '/signin' : '/';
    }
    return null;
  }

  if (authState == AuthState.signedIn) {
    if (isPublic) {
      return '/workouts';
    }
    return null;
  }

  return null;
}

class _RootAuthGate extends ConsumerWidget {
  const _RootAuthGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    if (authState == AuthState.unknown) {
      return const SplashScreen();
    }
    return const WelcomeScreen();
  }
}

List<RouteBase> get appRoutes => [
  GoRoute(path: '/', builder: (context, state) => const _RootAuthGate()),
  GoRoute(path: '/welcome', builder: (context, state) => const WelcomeScreen()),
  GoRoute(path: '/signin', builder: (context, state) => const SignInScreen()),
  GoRoute(path: '/signup', builder: (context, state) => const SignUpScreen()),
  GoRoute(
    path: '/confirm-email',
    // The address comes in `extra` (never the URL); without it the screen
    // falls back to wording that needs no address.
    builder: (context, state) => ConfirmEmailScreen(
      email: state.extra is String ? state.extra as String : null,
    ),
  ),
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
    path: '/daily-targets',
    builder: (context, state) => DailyTargetsScreen(
      initialProfile: state.extra is Profile ? state.extra as Profile : null,
    ),
  ),
  GoRoute(path: '/today', builder: (context, state) => const TodayScreen()),
  GoRoute(
    path: '/dashboard',
    builder: (context, state) => const DashboardScreen(),
  ),
  GoRoute(
    path: '/workouts',
    builder: (context, state) => const WorkoutsRoutinesScreen(),
  ),
  GoRoute(
    path: '/routine/new',
    builder: (context, state) => const RoutineEditorScreen(),
  ),
  GoRoute(
    path: '/routine/:id',
    builder: (context, state) =>
        RoutineEditorScreen(routineId: state.pathParameters['id']),
  ),
  GoRoute(
    path: '/active-workout',
    builder: (context, state) => const ActiveWorkoutScreen(),
  ),
  GoRoute(
    path: '/lifts/:exerciseId',
    redirect: (context, state) {
      final name = state.extra;
      if (name is! String || name.trim().isEmpty) {
        return '/workouts';
      }
      return null;
    },
    builder: (context, state) => LiftDetailScreen(
      exerciseId: state.pathParameters['exerciseId']!,
      exerciseName: (state.extra as String).trim(),
    ),
  ),
  GoRoute(
    path: '/workout/:id',
    builder: (context, state) =>
        PastWorkoutScreen(workoutId: state.pathParameters['id']!),
  ),
  GoRoute(
    path: '/workout-feedback',
    redirect: (context, state) {
      if (state.extra is! FinishResult) {
        return '/workouts';
      }
      return null;
    },
    builder: (context, state) {
      final finishResult = state.extra as FinishResult;
      return WorkoutFeedbackScreen(finishResult: finishResult);
    },
  ),
  GoRoute(path: '/profile', builder: (context, state) => const ProfileScreen()),
  GoRoute(
    path: '/profile/details',
    builder: (context, state) => const YourDetailsScreen(),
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
    path: '/nutrition/meal',
    redirect: (context, state) {
      if (state.extra is! MealFormArgs) {
        return '/nutrition';
      }
      return null;
    },
    builder: (context, state) =>
        MealFormScreen(args: state.extra as MealFormArgs),
  ),
  GoRoute(
    path: '/cardio',
    builder: (context, state) => const CardioTrackingScreen(),
  ),
  GoRoute(
    path: '/cardio/session',
    builder: (context, state) => CardioSessionFormScreen(
      initialDate: state.extra is DateTime ? state.extra as DateTime : null,
    ),
  ),
  GoRoute(
    path: '/ai-reviews',
    builder: (context, state) => const AiReviewsHubScreen(),
  ),
  GoRoute(
    path: '/ai-reviews/review',
    redirect: (context, state) {
      if (state.extra is! Review) {
        return '/ai-reviews';
      }
      return null;
    },
    builder: (context, state) =>
        ReviewDetailScreen(review: state.extra as Review),
  ),
  GoRoute(
    path: '/progress',
    builder: (context, state) => const ProgressScreen(),
  ),
];

class AuthRouterListenable extends ChangeNotifier {
  AuthState _state;
  AuthRouterListenable(this._state);

  void update(AuthState newState) {
    if (_state != newState) {
      _state = newState;
      notifyListeners();
    }
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final initialAuthState = ref.read(authControllerProvider);
  final listenable = AuthRouterListenable(initialAuthState);

  ref.listen<AuthState>(authControllerProvider, (_, next) {
    listenable.update(next);
  });
  ref.onDispose(listenable.dispose);

  return GoRouter(
    initialLocation: '/',
    refreshListenable: listenable,
    redirect: (context, state) {
      final currentAuthState = ref.read(authControllerProvider);
      final sessionExpired = ref.read(sessionExpiredMessageProvider) != null;
      return computeRedirect(
        currentAuthState,
        state.uri.path,
        sessionExpired: sessionExpired,
      );
    },
    routes: appRoutes,
  );
});

// Fallback GoRouter instance for tests or unprovided contexts
final GoRouter appRouter = GoRouter(initialLocation: '/', routes: appRoutes);
