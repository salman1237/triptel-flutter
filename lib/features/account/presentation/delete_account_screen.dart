import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/update/app_update.dart' show appScaffoldMessengerKey;
import '../../../core/widgets/widgets.dart';
import '../../auth/application/auth_providers.dart';
import '../data/account_deletion_api.dart';

/// FR-G19: Account -> Delete account. Says plainly what is deleted and what
/// is kept, shows anything that blocks deletion, and asks for the
/// confirmation word (plus the password, for password accounts) before
/// deleting. Same rules as triptel.co/account/delete.
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() =>
      _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final _confirm = TextEditingController();
  final _password = TextEditingController();
  DeletionCheck? _check;
  Object? _loadError;
  String? _error;
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    _load();
    _confirm.addListener(_rebuild);
    _password.addListener(_rebuild);
  }

  void _rebuild() => setState(() {});

  @override
  void dispose() {
    _confirm.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final check = await ref.read(accountDeletionApiProvider).check();
      if (mounted) setState(() => _check = check);
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  bool get _ready {
    final check = _check;
    if (check == null || !check.canDelete || _deleting) return false;
    final wordOk =
        _confirm.text.trim().toUpperCase() == check.confirmWord.toUpperCase();
    return wordOk && (!check.requiresPassword || _password.text.isNotEmpty);
  }

  Future<void> _delete() async {
    final check = _check!;
    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      await ref.read(accountDeletionApiProvider).delete(
            confirm: _confirm.text.trim(),
            password: check.requiresPassword ? _password.text : null,
          );
      await _finish();
    } on ApiException catch (e) {
      if (e.statusCode == 409) {
        await _load();
      } else if (e.timedOut && await _alreadyDeleted()) {
        await _finish();
        return;
      } else {
        setState(() => _error = e.timedOut
            ? "We couldn't confirm the deletion. Check your connection "
                'and open this page again.'
            : e.message);
      }
    } catch (_) {
      setState(() => _error = 'Something went wrong. Please try again.');
    }
    if (mounted) setState(() => _deleting = false);
  }

  /// After a timeout the server may have finished: a deleted account's
  /// token no longer works.
  Future<bool> _alreadyDeleted() async {
    try {
      await ref.read(accountDeletionApiProvider).check();
      return false;
    } on ApiException catch (e) {
      return e.isUnauthorized;
    } catch (_) {
      return false;
    }
  }

  Future<void> _finish() async {
    await ref.read(authNotifierProvider.notifier).logout();
    appScaffoldMessengerKey.currentState?.showSnackBar(const SnackBar(
        content: Text('Your Triptel account has been deleted.')));
    if (mounted) context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final check = _check;
    return TriptelScaffold(
      key: const ValueKey('delete-account-screen'),
      appBar: AppBar(
        centerTitle: true,
        title: Text('Delete account', style: AppTypography.headline()),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Text('What happens', style: AppTypography.title()),
          const SizedBox(height: 8),
          const _Point(
              title: 'Deleted straight away',
              text: 'Your name, email, phone, username, profile picture and '
                  'Google sign-in link; identity documents; saved payout '
                  'accounts; support chats; notifications; your password.'),
          const _Point(
              title: 'Kept, without your contact details',
              text: 'Records of orders, payments and withdrawals, which we '
                  'must keep for accounting and legal reasons.'),
          const _Point(
              title: 'eSIMs on your phone',
              text: 'Keep working until their plan ends, but you can no '
                  'longer see, top up or get support for them in Triptel. '
                  'Unused promo credit is lost.'),
          const SizedBox(height: 16),
          if (_loadError != null)
            ErrorState(
              message: "We couldn't check your account.",
              onRetry: _load,
            )
          else if (check == null)
            const Center(child: CircularProgressIndicator())
          else if (!check.canDelete) ...[
            Text("Your account can't be deleted yet",
                key: const ValueKey('delete-account-blocked'),
                style: AppTypography.title()),
            const SizedBox(height: 8),
            for (final b in check.blockers)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InfoBox(
                    key: ValueKey('delete-blocker-${b.code}'),
                    text: b.message,
                    icon: Icons.block),
              ),
          ] else ...[
            const InfoBox(
                text: "Deleting your account can't be undone.",
                icon: Icons.warning_amber_rounded),
            const SizedBox(height: 16),
            if (check.requiresPassword) ...[
              TextField(
                key: const ValueKey('delete-account-password'),
                controller: _password,
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                decoration: const InputDecoration(labelText: 'Your password'),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              key: const ValueKey('delete-account-confirm'),
              controller: _confirm,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                  labelText: 'Type ${check.confirmWord} to confirm'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!,
                  key: const ValueKey('delete-account-error'),
                  style: AppTypography.body(color: AppColors.dangerInk)),
            ],
            const SizedBox(height: 20),
            PillButton(
              key: const ValueKey('delete-account-button'),
              label: _deleting ? 'Deleting…' : 'Delete my account',
              onPressed: _ready ? _delete : null,
            ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppTypography.label()),
          const SizedBox(height: 2),
          Text(text, style: AppTypography.body(color: AppColors.inkMuted)),
        ],
      ),
    );
  }
}
