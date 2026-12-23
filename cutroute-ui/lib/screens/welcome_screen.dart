import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/theme/orange_theme.dart';
import '../core/widgets/kinetic_button.dart';
import '../features/auth/auth_controller.dart';

class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 32.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Branding Header
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: OrangeColors.accent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.route_outlined,
                      color: OrangeColors.onAccent,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      'CutRoute',
                      style: OrangeTypography.screenTitle.copyWith(
                        fontSize: 22,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 64),

              LayoutBuilder(
                builder: (context, constraints) {
                  final baseStyle = OrangeTypography.screenTitle.copyWith(
                    fontSize: 48,
                    fontWeight: FontWeight.w800,
                    height: 1.05,
                    letterSpacing: -0.88,
                  );
                  final fittedSize = _maxHeadlineFontSize(
                    words: const ['Track', 'your', 'workouts'],
                    baseStyle: baseStyle,
                    textScaler: MediaQuery.textScalerOf(context),
                    maxWidth: constraints.maxWidth,
                    textDirection: Directionality.of(context),
                  );
                  final headlineStyle = baseStyle.copyWith(
                    fontSize: fittedSize,
                  );
                  return Text('Track your workouts', style: headlineStyle);
                },
              ),

              const SizedBox(height: 24),

              Text(
                'Log your sets and see how well you recover between sessions.',
                style: OrangeTypography.body.copyWith(
                  color: OrangeColors.textSecondary,
                ),
              ),

              const SizedBox(height: 48),

              // Actions
              KineticButton(
                text: 'Get started',
                onPressed: () {
                  ref
                      .read(authControllerProvider.notifier)
                      .clearSessionExpiredMessage();
                  context.push('/signup');
                },
              ),

              const SizedBox(height: 16),

              Center(
                child: TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: OrangeColors.text,
                  ),
                  onPressed: () {
                    ref
                        .read(authControllerProvider.notifier)
                        .clearSessionExpiredMessage();
                    context.push('/signin');
                  },
                  child: Text(
                    'Sign in',
                    style: OrangeTypography.cardTitle.copyWith(
                      color: OrangeColors.text,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static double _maxHeadlineFontSize({
    required List<String> words,
    required TextStyle baseStyle,
    required TextScaler textScaler,
    required double maxWidth,
    required TextDirection textDirection,
  }) {
    final baseSize = baseStyle.fontSize ?? 48.0;
    if (maxWidth <= 0) return baseSize;
    double widestWord = 0;
    for (final word in words) {
      final painter = TextPainter(
        text: TextSpan(text: word, style: baseStyle),
        textScaler: textScaler,
        textDirection: textDirection,
        maxLines: 1,
      )..layout();
      if (painter.width > widestWord) {
        widestWord = painter.width;
      }
    }
    if (widestWord <= maxWidth) return baseSize;
    return (baseSize * (maxWidth / widestWord) * 0.95).clamp(12.0, baseSize);
  }
}
