import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../bootstrap/application/bootstrap_providers.dart';
import '../application/auth_providers.dart';
import '../application/post_auth_navigation.dart';
import 'auth_widgets.dart';

/// FR-102: email-or-username + password. `must_change_password` is
/// persisted by `AuthNotifier.login()` (API.md §2 — only `Token` responses
/// carry it; `GET /auth/me` never does). FR-F07: hero + card layout,
/// field icons, show/hide password.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _emailOrUsernameController = TextEditingController();
  final _passwordController = TextEditingController();

  String? _error;
  bool _submitting = false;
  bool _googleSubmitting = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailOrUsernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signInWithGoogle() async {
    final bootstrap = ref.read(bootstrapProvider).valueOrNull;
    final serverClientId = bootstrap?.settings.googleClientId;
    if (serverClientId == null) {
      setState(() => _error = 'Google sign-in is not configured yet.');
      return;
    }

    setState(() {
      _googleSubmitting = true;
      _error = null;
    });

    try {
      final idToken = await ref
          .read(googleAuthServiceProvider)
          .signIn(serverClientId: serverClientId);
      if (idToken == null) return; // user cancelled
      await ref
          .read(authNotifierProvider.notifier)
          .loginWithGoogle(credential: idToken);
      if (mounted) {
        await navigateAfterAuth(
            context, ref, ref.read(authNotifierProvider).value!);
      }
    } on GoogleSignInException catch (e) {
      if (mounted) {
        setState(
            () => _error = 'Google sign-in failed: ${e.description ?? e.code}');
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _googleSubmitting = false);
    }
  }

  Future<void> _submit() async {
    if (_emailOrUsernameController.text.trim().isEmpty ||
        _passwordController.text.isEmpty) {
      setState(() => _error = 'Enter your email/username and password');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await ref.read(authNotifierProvider.notifier).login(
            emailOrUsername: _emailOrUsernameController.text.trim(),
            password: _passwordController.text,
          );
      if (mounted) {
        await navigateAfterAuth(
            context, ref, ref.read(authNotifierProvider).value!);
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasGoogleClientId =
        ref.watch(bootstrapProvider).valueOrNull?.settings.googleClientId !=
            null;

    return AuthLayout(
      key: const ValueKey('login-screen'),
      hero: const AuthHero(
        headline: 'Welcome back,\ntraveller',
        subline: 'Sign in to buy eSIMs, top up and track your data.',
      ),
      footer: AuthSwitchPrompt(
        key: const ValueKey('login-create-account'),
        prompt: 'New to Triptel?',
        action: 'Create an account',
        onTap: () => context.pushReplacement('/register'),
      ),
      children: [
        Text('Sign in', style: AppTypography.title()),
        const SizedBox(height: 20),
        TextField(
          key: const ValueKey('login-email-or-username'),
          controller: _emailOrUsernameController,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          decoration: authFieldDecoration(
              label: 'Email or username', icon: Icons.alternate_email_rounded),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('login-password'),
          controller: _passwordController,
          obscureText: _obscurePassword,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submitting ? null : _submit(),
          decoration: authFieldDecoration(
            label: 'Password',
            icon: Icons.lock_outline_rounded,
            suffix: PasswordVisibilityToggle(
              key: const ValueKey('login-password-visibility'),
              obscured: _obscurePassword,
              onToggle: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
            ),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: AppTypography.caption(color: AppColors.danger)),
        ],
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: PillButton(
            key: const ValueKey('login-forgot-password'),
            label: 'Forgot password?',
            variant: PillButtonVariant.text,
            fullWidth: false,
            onPressed: () => context.push('/forgot-password'),
          ),
        ),
        const SizedBox(height: 4),
        PillButton(
          key: const ValueKey('login-submit'),
          label: _submitting ? 'Signing in…' : 'Sign in',
          onPressed: _submitting ? null : _submit,
        ),
        if (hasGoogleClientId) ...[
          const SizedBox(height: 16),
          const AuthOrDivider(),
          const SizedBox(height: 16),
          PillButton(
            key: const ValueKey('login-google'),
            label: _googleSubmitting ? 'Signing in…' : 'Continue with Google',
            variant: PillButtonVariant.secondary,
            leading: const GoogleLogo(),
            onPressed: _googleSubmitting ? null : _signInWithGoogle,
          ),
        ],
      ],
    );
  }
}
