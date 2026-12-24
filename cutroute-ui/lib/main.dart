import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/theme/orange_theme.dart';
import 'core/router/app_router.dart';
import 'features/auth/auth_controller.dart';
import 'features/nutrition/lost_meal_photo_recovery.dart';

void main() {
  runApp(const ProviderScope(child: CutRouteApp()));
}

class CutRouteApp extends ConsumerStatefulWidget {
  const CutRouteApp({super.key});

  @override
  ConsumerState<CutRouteApp> createState() => _CutRouteAppState();
}

class _CutRouteAppState extends ConsumerState<CutRouteApp> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      await ref.read(authControllerProvider.notifier).restore();
      if (!mounted) return;
      await ref.read(lostMealPhotoRecoveryProvider).recoverOnStartup();
    });
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'CutRoute',
      theme: OrangeTheme.data,
      routerConfig: router,
      debugShowCheckedModeBanner: false,
      // Text-scale policy: never clamp body text below 200%; clamp at the app
      // root to 2.0x so layouts remain usable at extreme system font scales.
      builder: (context, child) {
        final scaler = MediaQuery.textScalerOf(
          context,
        ).clamp(maxScaleFactor: 2.0);
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: scaler),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
