import 'package:flutter/material.dart';
import '../theme/colors.dart';
import '../theme/typography.dart';

enum KineticButtonVariant { primary, secondary, cardio, nutrition }

class KineticButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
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
    final isDisabled = onPressed == null;
    final isEnabled = !isLoading && !isDisabled;
    final labelColor = _getTextColor();
    final content = isLoading
        ? Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(labelColor),
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  text,
                  style: AppTypography.titleMedium.copyWith(color: labelColor),
                ),
              ),
            ],
          )
        : Text(
            text,
            style: AppTypography.titleMedium.copyWith(color: labelColor),
          );

    return Semantics(
      button: true,
      enabled: isEnabled,
      label: text,
      onTap: isEnabled ? onPressed : null,
      excludeSemantics: true,
      child: Opacity(
        opacity: isDisabled ? 0.45 : 1.0,
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 48),
          decoration: _getDecoration(),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: isEnabled ? onPressed : null,
              borderRadius: BorderRadius.circular(24), // xl roundedness
              splashColor: labelColor.withValues(alpha: 0.1),
              highlightColor: labelColor.withValues(alpha: 0.05),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
                child: Center(child: content),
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
      case KineticButtonVariant.nutrition:
        return BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            colors: [AppColors.secondary, AppColors.secondaryGradientEnd],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        );
      case KineticButtonVariant.secondary:
        return BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          color: Colors.transparent,
          border: Border.all(color: AppColors.outline, width: 1),
        );
    }
  }

  Color _getTextColor() {
    switch (variant) {
      case KineticButtonVariant.primary:
      case KineticButtonVariant.cardio:
      case KineticButtonVariant.nutrition:
        return AppColors.onGradient;
      case KineticButtonVariant.secondary:
        return AppColors.onSurface;
    }
  }
}
