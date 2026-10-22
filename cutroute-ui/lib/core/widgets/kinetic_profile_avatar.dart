import 'package:flutter/material.dart';
import '../theme/colors.dart';

class KineticProfileAvatar extends StatelessWidget {
  final String? imageUrl;
  final double size;
  final double borderWidth;
  final Color? borderColor;

  const KineticProfileAvatar({
    super.key,
    this.imageUrl,
    required this.size,
    this.borderWidth = 0.0,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    Widget avatarChild;
    if (imageUrl == null || imageUrl!.isEmpty) {
      avatarChild = Icon(
        Icons.person,
        size: size * 0.6,
        color: AppColors.onSurfaceVariant,
      );
    } else {
      avatarChild = Image.network(
        imageUrl!,
        fit: BoxFit.cover,
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return Center(
            child: SizedBox(
              width: size * 0.4,
              height: size * 0.4,
              child: const CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.primary,
              ),
            ),
          );
        },
        errorBuilder: (context, error, stackTrace) {
          return Icon(
            Icons.person,
            size: size * 0.6,
            color: AppColors.onSurfaceVariant,
          );
        },
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.surfaceContainerHighest,
        border: borderWidth > 0
            ? Border.all(
                color: borderColor ?? AppColors.primary.withValues(alpha: 0.2),
                width: borderWidth,
              )
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: avatarChild,
    );
  }
}
