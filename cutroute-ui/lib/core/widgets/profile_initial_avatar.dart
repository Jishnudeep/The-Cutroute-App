import 'package:flutter/material.dart';
import '../theme/orange_theme.dart';

/// Circular header avatar showing the user's [initial] (or a person icon when
/// unavailable). Exposes a standalone 48 dp Profile button for screen readers.
class ProfileInitialAvatar extends StatelessWidget {
  final String? initial;
  final VoidCallback onTap;

  const ProfileInitialAvatar({
    super.key,
    required this.initial,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: 'Profile',
      excludeSemantics: true,
      onTap: onTap,
      child: Tooltip(
        message: 'Profile',
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: OrangeColors.card,
                  shape: BoxShape.circle,
                  border: Border.all(color: OrangeColors.outline, width: 1),
                ),
                alignment: Alignment.center,
                child: initial != null
                    ? Text(
                        initial!,
                        style: OrangeTypography.cardTitle.copyWith(
                          fontFamily: OrangeTypography.screenTitle.fontFamily,
                          fontWeight: FontWeight.w700,
                          color: OrangeColors.text,
                        ),
                      )
                    : const Icon(
                        Icons.person_outline,
                        size: 20,
                        color: OrangeColors.textSecondary,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
