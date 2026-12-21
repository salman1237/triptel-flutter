import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/widgets/widgets.dart';
import '../../bootstrap/application/bootstrap_providers.dart';
import '../application/auth_providers.dart';
import '../application/post_auth_navigation.dart';

/// True once the server has a Google client id -- without it neither the
/// button nor its "or" divider is shown.
bool googleSignInAvailable(WidgetRef ref) =>
    ref.watch(bootstrapProvider).valueOrNull?.settings.googleClientId != null;

/// "Continue with Google" (sign in) / "Sign up with Google" (create
/// account). Same flow for both: `POST /auth/google` links an existing
/// account or creates a new one, then the usual post-auth navigation.
/// Errors go to [onError] so each screen shows them where its own are.
class GoogleAuthButton extends ConsumerStatefulWidget {
  const GoogleAuthButton({
    super.key,
    required this.label,
    required this.onError,
  });

  final String label;
  final ValueChanged<String?> onError;

  @override
  ConsumerState<GoogleAuthButton> createState() => _GoogleAuthButtonState();
}

class _GoogleAuthButtonState extends ConsumerState<GoogleAuthButton> {
  bool _submitting = false;

  Future<void> _signIn() async {
    final serverClientId =
        ref.read(bootstrapProvider).valueOrNull?.settings.googleClientId;
    if (serverClientId == null) {
      widget.onError('Google sign-in is not configured yet.');
      return;
    }
    setState(() => _submitting = true);
    widget.onError(null);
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
        widget.onError('Google sign-in failed: ${e.description ?? e.code}');
      }
    } on ApiException catch (e) {
      if (mounted) widget.onError(e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => PillButton(
        label: _submitting ? 'Signing in…' : widget.label,
        variant: PillButtonVariant.secondary,
        leading: const GoogleLogo(),
        onPressed: _submitting ? null : _signIn,
      );
}
