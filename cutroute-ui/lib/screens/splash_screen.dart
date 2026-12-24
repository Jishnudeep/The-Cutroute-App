import 'package:flutter/material.dart';
import '../core/theme/orange_theme.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: OrangeColors.accent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(
                Icons.route_outlined,
                color: OrangeColors.onAccent,
                size: 30,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'CutRoute',
              style: OrangeTypography.screenTitle.copyWith(
                fontSize: 22,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 24),
            const CircularProgressIndicator(color: OrangeColors.accent),
          ],
        ),
      ),
    );
  }
}
