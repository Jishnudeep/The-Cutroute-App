import 'package:flutter/material.dart';
import '../theme/colors.dart';
import '../theme/typography.dart';

enum KineticButtonVariant { primary, secondary, cardio }

class KineticButton extends StatelessWidget {
  final String text;
  final VoidCallback onPressed;
  final KineticButtonVariant variant;
  final bool isLoading;

  const KineticButton({
    super.key,
    required this.text,
    required this.onPressed,
    this.variant = KineticButtonVariant.primary,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: _getDecoration(),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: isLoading ? null : onPressed,
          borderRadius: BorderRadius.circular(24), // xl roundedness
          splashColor: Colors.white.withValues(alpha: 0.1),
          highlightColor: Colors.white.withValues(alpha: 0.05),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: isLoading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : Text(
                      text,
                      style: AppTypography.titleMedium.copyWith(
                        color: _getTextColor(),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  BoxDecoration _getDecoration() {
    switch (variant) {
      case KineticButtonVariant.primary:
        return BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            colors: [AppColors.primary, AppColors.primaryContainer],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        );
      case KineticButtonVariant.cardio:
        return BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            colors: [AppColors.tertiary, AppColors.tertiaryContainer],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        );
      case KineticButtonVariant.secondary:
        return BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          color: Colors.transparent,
          border: Border.all(
            color: AppColors.outlineVariant.withValues(
              alpha: 0.15,
            ), // Ghost border
            width: 1,
          ),
        );
    }
  }

  Color _getTextColor() {
    switch (variant) {
      case KineticButtonVariant.primary:
      case KineticButtonVariant.cardio:
        return Colors.white; // Max contrast
      case KineticButtonVariant.secondary:
        return AppColors.onSurface;
    }
  }
}
