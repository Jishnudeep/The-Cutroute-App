import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/theme/orange_theme.dart';
import '../core/widgets/kinetic_button.dart';
import '../core/widgets/kinetic_card.dart';

class ConfirmEmailScreen extends StatelessWidget {
  final String? email;

  const ConfirmEmailScreen({super.key, this.email});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'CutRoute',
          style: OrangeTypography.screenTitle.copyWith(
            fontSize: 22,
            color: OrangeColors.accent,
          ),
        ),
        centerTitle: true,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: KineticCard(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: OrangeColors.raised,
                    ),
                    child: const Icon(
                      Icons.mark_email_read_outlined,
                      color: OrangeColors.accent,
                      size: 36,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Check your email',
                    style: OrangeTypography.screenTitle,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    email != null && email!.isNotEmpty
                        ? 'We sent a confirmation link to $email. Open the link in that email, then come back and sign in.'
                        : 'We sent a confirmation link to your email address. Open the link in that email, then come back and sign in.',
                    style: OrangeTypography.bodyMuted,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 32),
                  KineticButton(
                    text: 'Back to sign in',
                    onPressed: () => context.go('/signin'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
