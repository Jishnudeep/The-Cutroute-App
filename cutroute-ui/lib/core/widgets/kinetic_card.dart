import 'package:flutter/material.dart';
import '../theme/colors.dart';

class KineticCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool isInteractive;
  final VoidCallback? onTap;
  final bool isFloating;
  final EdgeInsetsGeometry? margin;
  final BoxDecoration? decoration;

  const KineticCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.isInteractive = false,
    this.onTap,
    this.isFloating = false, // If floating, we show ambient shadows
    this.margin,
    this.decoration,
  });

  @override
  Widget build(BuildContext context) {
    // "Ambient shadows: Only for floating elements. Use on_surface at 4% opacity with 40px blur, 10px Y offset"
    final List<BoxShadow>? shadows = isFloating
        ? [
            BoxShadow(
              color: AppColors.onSurface.withValues(alpha: 0.04),
              blurRadius: 40,
              offset: const Offset(0, 10),
            )
          ]
        : null;

    final Widget cardContent = Container(
      margin: margin,
      decoration: decoration ?? BoxDecoration(
        color: AppColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16), // lg / 16px corner radii
        boxShadow: shadows,
      ),
      child: Material(
        color: Colors.transparent,
        child: isInteractive
            ? InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: padding,
                  child: child,
                ),
              )
            : Padding(
                padding: padding,
                child: child,
              ),
      ),
    );

    return cardContent;
  }
}
