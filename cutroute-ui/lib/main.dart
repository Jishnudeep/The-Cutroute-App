import 'package:flutter/material.dart';
import 'core/theme/theme.dart';
import 'core/router/app_router.dart';

void main() {
  runApp(const CutRouteApp());
}

class CutRouteApp extends StatelessWidget {
  const CutRouteApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'CutRoute',
      theme: AppTheme.darkTheme,
      routerConfig: appRouter,
      debugShowCheckedModeBanner: false,
    );
  }
}
