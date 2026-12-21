import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/deeplink/deep_link_providers.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../referrals/application/referrals_providers.dart';
import '../../referrals/data/models/referral_summary.dart';
import '../application/auth_providers.dart';
import '../application/post_auth_navigation.dart';
import '../application/register_validation.dart';
import 'auth_widgets.dart';
import 'google_auth_button.dart';

/// FR-101/FR-803: email/username/password (+ optional phone/full name/
/// referral code, pre-filled from a `?ref=` link via FR-007, live-
/// validated against `GET /referrals/validate` to show "Invited by
/// @user, you get X" or a real invalid-code message) → signed in.
/// FR-F07: hero + card layout, field icons, show/hide password.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _emailController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _phoneController = TextEditingController();
  final _fullNameController = TextEditingController();
  final _referralController = TextEditingController();

  String? _error;
  // Shown under the Google button, which sits above the long form.
  String? _googleError;
  bool _submitting = false;
  bool _prefilledReferral = false;
  bool _obscurePassword = true;

  Timer? _validateDebounce;
  ReferralValidation? _referralValidation;
  bool _validatingReferral = false;

  @override
  void initState() {
    super.initState();
    _referralController.addListener(_onReferralChanged);
  }

  @override
  void dispose() {
    _validateDebounce?.cancel();
    _referralController.removeListener(_onReferralChanged);
    _emailController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _phoneController.dispose();
    _fullNameController.dispose();
    _referralController.dispose();
    super.dispose();
  }

  void _onReferralChanged() {
    final code = _referralController.text.trim();
    _validateDebounce?.cancel();
    if (code.isEmpty) {
      setState(() {
        _referralValidation = null;
        _validatingReferral = false;
      });
      return;
    }
    setState(() => _validatingReferral = true);
    _validateDebounce = Timer(const Duration(milliseconds: 400), () async {
      final result = await ref.read(referralsApiProvider).validate(code);
      if (!mounted || _referralController.text.trim() != code) return;
      setState(() {
        _referralValidation = result;
        _validatingReferral = false;
      });
    });
  }

  Future<void> _submit() async {
    final emailError = validateEmail(_emailController.text);
    final usernameError = validateUsername(_usernameController.text);
    final passwordError = validateRegisterPassword(_passwordController.text);
    final firstError = emailError ?? usernameError ?? passwordError;
    if (firstError != null) {
      setState(() => _error = firstError);
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await ref.read(authNotifierProvider.notifier).register(
            email: _emailController.text.trim(),
            username: _usernameController.text.trim(),
            password: _passwordController.text,
            phone: _phoneController.text.trim().isEmpty
                ? null
                : _phoneController.text.trim(),
            fullName: _fullNameController.text.trim().isEmpty
                ? null
                : _fullNameController.text.trim(),
            referralCode: _referralController.text.trim().isEmpty
                ? null
                : _referralController.text.trim(),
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
    final pendingReferral = ref.watch(pendingReferralProvider);
    pendingReferral.whenData((code) {
      if (code != null &&
          !_prefilledReferral &&
          _referralController.text.isEmpty) {
        _referralController.text = code;
        _prefilledReferral = true;
      }
    });

    return AuthLayout(
      key: const ValueKey('register-screen'),
      hero: const AuthHero(
        headline: 'Travel connected,\nwherever you land',
        subline: 'Create your Triptel account to buy, install and manage '
            'your eSIMs.',
      ),
      footer: AuthSwitchPrompt(
        key: const ValueKey('register-sign-in'),
        prompt: 'Already have an account?',
        action: 'Sign in',
        onTap: () => context.pushReplacement('/login'),
      ),
      children: [
        Text('Create your account', style: AppTypography.title()),
        const SizedBox(height: 20),
        // Quickest way in: one tap, no password to make up.
        if (googleSignInAvailable(ref)) ...[
          GoogleAuthButton(
            key: const ValueKey('register-google'),
            label: 'Sign up with Google',
            onError: (e) => setState(() => _googleError = e),
          ),
          if (_googleError != null) ...[
            const SizedBox(height: 8),
            Text(_googleError!,
                key: const ValueKey('register-google-error'),
                style: AppTypography.caption(color: AppColors.danger)),
          ],
          const SizedBox(height: 16),
          const AuthOrDivider(),
          const SizedBox(height: 16),
        ],
        TextField(
          key: const ValueKey('register-email'),
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          decoration: authFieldDecoration(
              label: 'Email', icon: Icons.mail_outline_rounded),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('register-username'),
          controller: _usernameController,
          textInputAction: TextInputAction.next,
          decoration: authFieldDecoration(
              label: 'Username', icon: Icons.person_outline_rounded),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('register-password'),
          controller: _passwordController,
          obscureText: _obscurePassword,
          textInputAction: TextInputAction.next,
          decoration: authFieldDecoration(
            label: 'Password',
            helper: 'At least 8 characters',
            icon: Icons.lock_outline_rounded,
            suffix: PasswordVisibilityToggle(
              key: const ValueKey('register-password-visibility'),
              obscured: _obscurePassword,
              onToggle: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('register-phone'),
          controller: _phoneController,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          decoration: authFieldDecoration(
              label: 'Phone (optional)', icon: Icons.phone_outlined),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('register-full-name'),
          controller: _fullNameController,
          textInputAction: TextInputAction.next,
          decoration: authFieldDecoration(
              label: 'Full name (optional)', icon: Icons.badge_outlined),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('register-referral'),
          controller: _referralController,
          textInputAction: TextInputAction.done,
          decoration: authFieldDecoration(
              label: 'Referral code (optional)',
              icon: Icons.card_giftcard_rounded),
        ),
        if (_validatingReferral) ...[
          const SizedBox(height: 4),
          Text('Checking code…',
              key: const ValueKey('register-referral-checking'),
              style: AppTypography.caption(color: AppColors.inkMuted)),
        ] else if (_referralValidation != null) ...[
          const SizedBox(height: 4),
          Text(
            _referralValidation!.valid
                ? 'Invited by @${_referralValidation!.referrerUsername}, '
                    'you get €${_referralValidation!.joiningReward!.eurValue.toStringAsFixed(2)}'
                : 'This referral code is not valid.',
            key: const ValueKey('register-referral-result'),
            style: AppTypography.caption(
              color: _referralValidation!.valid
                  ? AppColors.success
                  : AppColors.danger,
            ),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 16),
          Text(_error!, style: AppTypography.caption(color: AppColors.danger)),
        ],
        const SizedBox(height: 24),
        PillButton(
          key: const ValueKey('register-submit'),
          label: _submitting ? 'Creating account…' : 'Create account',
          onPressed: _submitting ? null : _submit,
        ),
      ],
    );
  }
}
