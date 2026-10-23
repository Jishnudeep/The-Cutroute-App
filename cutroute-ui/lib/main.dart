import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/theme/theme.dart';
import 'core/router/app_router.dart';
import 'features/auth/auth_controller.dart';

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
    Future.microtask(() {
      ref.read(authControllerProvider.notifier).restore();
    });
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'CutRoute',
      theme: AppTheme.darkTheme,
      routerConfig: router,
      debugShowCheckedModeBanner: false,
    );
  }
}
