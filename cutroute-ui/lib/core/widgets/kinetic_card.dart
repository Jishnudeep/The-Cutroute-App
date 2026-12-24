import 'package:flutter/material.dart';
import '../theme/orange_theme.dart';

class KineticCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool isInteractive;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? margin;
  final BoxDecoration? decoration;

  const KineticCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.isInteractive = false,
    this.onTap,
    this.margin,
    this.decoration,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      decoration:
          decoration ??
          BoxDecoration(
            color: OrangeColors.card,
            borderRadius: BorderRadius.circular(16),
          ),
      child: Material(
        color: Colors.transparent,
        child: isInteractive
            ? InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(16),
                child: Padding(padding: padding, child: child),
              )
            : Padding(padding: padding, child: child),
      ),
    );
  }
}
