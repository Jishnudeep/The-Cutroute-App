import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/orange_theme.dart';

enum KineticButtonVariant { primary, secondary }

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
    final labelColor = variant == KineticButtonVariant.primary
        ? OrangeColors.onAccent
        : OrangeColors.text;
    final labelStyle = GoogleFonts.inter(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
      color: labelColor,
    );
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
              Flexible(child: Text(text, style: labelStyle)),
            ],
          )
        : Text(text, style: labelStyle);

    final ShapeBorder shape = variant == KineticButtonVariant.primary
        ? const StadiumBorder()
        : const StadiumBorder(
            side: BorderSide(color: OrangeColors.outline, width: 1),
          );

    return Semantics(
      button: true,
      enabled: isEnabled,
      label: text,
      onTap: isEnabled ? onPressed : null,
      excludeSemantics: true,
      child: Opacity(
        opacity: isDisabled ? 0.45 : 1.0,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: double.infinity,
            minHeight: 48,
          ),
          child: Material(
            color: variant == KineticButtonVariant.primary
                ? OrangeColors.accent
                : Colors.transparent,
            shape: shape,
            child: InkWell(
              onTap: isEnabled ? onPressed : null,
              customBorder: const StadiumBorder(),
              splashColor: labelColor.withValues(alpha: 0.1),
              highlightColor: labelColor.withValues(alpha: 0.05),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Center(child: content),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
