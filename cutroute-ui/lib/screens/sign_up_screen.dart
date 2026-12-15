import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/kinetic_button.dart';
import '../core/widgets/kinetic_input.dart';
import '../features/auth/auth_controller.dart';
import '../features/auth/auth_validation.dart';
import '../features/auth/auth_repository.dart';

class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _isLoading = false;
  bool _checked = false;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  String? get _emailError =>
      _checked ? AuthValidation.email(_emailController.text) : null;

  String? get _passwordError =>
      _checked ? AuthValidation.newPassword(_passwordController.text) : null;

  String? get _confirmError => _checked
      ? AuthValidation.confirmPassword(
          _passwordController.text,
          _confirmPasswordController.text,
        )
      : null;

  Future<void> _handleSignUp() async {
    if (_isLoading) return;
    ref.read(authControllerProvider.notifier).clearSessionExpiredMessage();
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    // Checks run here first; from now on the messages follow what is typed.
    setState(() => _checked = true);
    if (_emailError != null ||
        _passwordError != null ||
        _confirmError != null) {
      setState(() => _errorMessage = null);
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final result = await ref
          .read(authControllerProvider.notifier)
          .signUp(email, password);
      if (mounted) {
        if (result is ConfirmationRequired) {
          // The address travels in `extra`, not the URL.
          context.go('/confirm-email', extra: result.email);
        } else {
          context.go('/onboarding');
        }
      }
    } catch (e) {
      debugPrint('Sign up failed: $e');
      if (mounted) {
        setState(() {
          if (e is ApiException &&
              e.statusCode == 401 &&
              e.kind == ApiErrorKind.unauthorized) {
            _errorMessage =
                'Could not create your account. Please check your details and try again.';
          } else {
            _errorMessage = userMessageFor(e);
          }
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back',
          onPressed: () {
            ref
                .read(authControllerProvider.notifier)
                .clearSessionExpiredMessage();
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/');
            }
          },
        ),
        title: Text(
          'CutRoute',
          style: AppTypography.titleLarge.copyWith(
            fontWeight: FontWeight.w900,
            color: AppColors.primary,
          ),
        ),
        centerTitle: true,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Create your account',
                    style: AppTypography.headlineMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Sign up with your email to save your workouts.',
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 32),
                  if (_errorMessage != null) ...[
                    ErrorBanner(_errorMessage!),
                    const SizedBox(height: 16),
                  ],
                  KineticInput(
                    label: 'Email',
                    hintText: 'you@example.com',
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [
                      AutofillHints.username,
                      AutofillHints.email,
                    ],
                    textInputAction: TextInputAction.next,
                    errorText: _emailError,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 24),
                  KineticInput(
                    label: 'Password',
                    hintText: '••••••••',
                    controller: _passwordController,
                    obscureText: true,
                    autofillHints: const [AutofillHints.newPassword],
                    textInputAction: TextInputAction.next,
                    errorText: _passwordError,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 24),
                  KineticInput(
                    label: 'Confirm Password',
                    hintText: '••••••••',
                    controller: _confirmPasswordController,
                    obscureText: true,
                    autofillHints: const [AutofillHints.newPassword],
                    textInputAction: TextInputAction.done,
                    errorText: _confirmError,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _handleSignUp(),
                  ),
                  const SizedBox(height: 40),
                  KineticButton(
                    text: _isLoading ? 'Signing Up...' : 'Sign Up',
                    isLoading: _isLoading,
                    onPressed: _handleSignUp,
                  ),
                  const SizedBox(height: 32),
                  Center(
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Already have an account? ',
                          style: AppTypography.bodyMedium,
                        ),
                        TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 12,
                            ),
                          ),
                          onPressed: () {
                            ref
                                .read(authControllerProvider.notifier)
                                .clearSessionExpiredMessage();
                            context.pushReplacement('/signin');
                          },
                          child: Text(
                            'Sign In',
                            style: AppTypography.bodyMedium.copyWith(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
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
