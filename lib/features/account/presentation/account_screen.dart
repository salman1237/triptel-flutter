import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/i18n/language_pill_switcher.dart';
import '../../../core/money/currency_pill_switcher.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/application/auth_state.dart';
import '../../auth/data/models/auth_token.dart';
import '../../kyc/application/kyc_providers.dart';
import '../../kyc/application/kyc_status_label.dart';
import '../../onboarding/presentation/welcome_screen.dart';
import '../application/app_version_provider.dart';

/// FR-1001 / FR-R15 (screenbook p13): "My Account" -- avatar (`avatar_url`,
/// else initials), name and email from `/auth/me`, then one IconTileRow list:
/// Identity Verification (real KYC chip), Personal Information, Language,
/// Currency, Security & Password, Legal; the rested Android adapter group;
/// Sign out and the version. The wallet greeting card left for the Wallet
/// tab (FR-R12); support rows live in the Support tab (FR-R03).
class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authNotifierProvider);

    // FR-G02: signed out, the tab is the welcome's full-screen video (the
    // user's request, 2026-12-18: "make this page like" the welcome).
    final signedOut = !(auth.hasError && !auth.hasValue) &&
        auth.hasValue &&
        auth.value is! AuthAuthenticated;
    if (signedOut) return const _SignedOutAccount();

    return TriptelScaffold(
      key: const ValueKey('account-tab'),
      // An auth error (offline at launch) offers a retry, not "Sign in":
      // the stored session may be fine once the network is back.
      body: auth.hasError && !auth.hasValue
          ? Padding(
              padding: const EdgeInsets.only(top: 80),
              child: ErrorState(
                key: const ValueKey('account-auth-error'),
                message: "We couldn't reach Triptel.",
                onRetry: () => ref.invalidate(authNotifierProvider),
              ),
            )
          : switch (auth.valueOrNull) {
              AuthAuthenticated(token: final token) =>
                _AuthedBody(token: token),
              _ => const SizedBox.shrink(),
            },
    );
  }
}

/// FR-G02: the signed-out Account tab -- the welcome's full-screen
/// traveller video with the logo, the language switcher, why to sign in,
/// and Create account / Sign in.
class _SignedOutAccount extends StatelessWidget {
  const _SignedOutAccount();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      key: const ValueKey('account-tab'),
      color: AppColors.night,
      child: WelcomeVideoLayout(
        key: const ValueKey('account-video-header'),
        trailing: const LanguagePillSwitcher(),
        title: 'Your trips,\nyour eSIMs',
        subtitle: 'Sign in to manage your account, wallet, and eSIMs.',
        actions: [
          PillButton(
            label: 'Create account',
            onPressed: () => context.push('/register'),
          ),
          const SizedBox(height: 12),
          WelcomeOutlineButton(
            label: 'Sign in',
            onPressed: () => context.push('/login'),
          ),
        ],
      ),
    );
  }
}

class _AuthedBody extends ConsumerWidget {
  const _AuthedBody({required this.token});

  final AuthToken token;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).valueOrNull;
    final kycAsync = ref.watch(effectiveKycProvider);
    final versionAsync = ref.watch(appVersionProvider);
    final name = (user?.fullName?.trim().isNotEmpty ?? false)
        ? user!.fullName!.trim()
        : (user?.username ?? token.username);
    final kyc = kycAsync.valueOrNull;

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('My Account', style: AppTypography.title()),
          const SizedBox(height: 16),
          // Decorative: the name is read right below it.
          ExcludeSemantics(
            child: Center(
              child: CircleAvatar(
                key: const ValueKey('account-avatar'),
                radius: 44,
                backgroundColor: AppColors.lilac100,
                foregroundImage: user?.avatarUrl != null
                    ? NetworkImage(user!.avatarUrl!)
                    : null,
                // A broken avatar URL just leaves the initials showing.
                onForegroundImageError:
                    user?.avatarUrl != null ? (_, __) {} : null,
                // Initials when there's no avatar (there's no upload
                // endpoint, so no camera badge either).
                child: Text(accountInitials(name),
                    style: AppTypography.title(color: AppColors.primary)),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(name,
              key: const ValueKey('account-name'),
              textAlign: TextAlign.center,
              style: AppTypography.headline()),
          if (user != null)
            // One line, scaled down if long: an email must never wrap
            // mid-address ("…gmail.co / m" on a real device).
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(user.email,
                  key: const ValueKey('account-email'),
                  maxLines: 1,
                  softWrap: false,
                  textAlign: TextAlign.center,
                  style: AppTypography.body(color: AppColors.inkMuted)),
            ),
          if (token.mustChangePassword) ...[
            const SizedBox(height: 16),
            InfoBox(
              key: const ValueKey('must-change-password-prompt'),
              icon: Icons.lock_outline,
              text: "You're using a temporary password. Set your own to "
                  'buy eSIMs or move money.',
            ),
            const SizedBox(height: 12),
            PillButton(
              label: 'Set password',
              onPressed: () => context.push('/set-password'),
            ),
          ],
          const SizedBox(height: 20),
          IconTileGroup(
            children: [
              IconTileRow(
                key: const ValueKey('account-kyc-row'),
                icon: Icons.verified_user_outlined,
                title: 'Identity Verification',
                subtitle: kycAsync is AsyncError ? 'Unavailable' : null,
                trailing: kyc == null
                    ? null
                    : StatusChip(
                        key: const ValueKey('account-kyc-chip'),
                        label: kycStatusLabel(kyc).label,
                        tone: kycStatusLabel(kyc).tone),
                onTap: () => context.push('/kyc'),
              ),
              IconTileRow(
                key: const ValueKey('account-profile-row'),
                icon: Icons.person_outline,
                title: 'Personal Information',
                onTap: () => context.push('/profile'),
              ),
              IconTileRow(
                key: const ValueKey('account-language-row'),
                icon: Icons.language,
                accent: AppColors.sky,
                title: 'Language',
                showChevron: false,
                trailing: const LanguagePillSwitcher(),
              ),
              IconTileRow(
                key: const ValueKey('account-currency-row'),
                icon: Icons.attach_money,
                accent: AppColors.success,
                title: 'Currency',
                showChevron: false,
                trailing: const CurrencyPillSwitcher(),
              ),
              IconTileRow(
                key: const ValueKey('account-security-row'),
                icon: Icons.lock_outline,
                accent: AppColors.warning,
                title: 'Security & Password',
                onTap: () => context.push('/set-password'),
              ),
              IconTileRow(
                key: const ValueKey('account-legal-row'),
                icon: Icons.description_outlined,
                accent: AppColors.promo,
                title: 'Legal',
                onTap: () => context.push('/legal'),
              ),
              // FR-F11: the Support tab dropped its Contact us tile; email /
              // phone / WhatsApp stay reachable here and from the chat menu.
              IconTileRow(
                key: const ValueKey('account-contact-row'),
                icon: Icons.contact_support_outlined,
                accent: AppColors.warning,
                title: 'Contact us',
                onTap: () => context.push('/support/contact'),
              ),
              // FR-G19: Google Play requires account deletion in the app.
              IconTileRow(
                key: const ValueKey('account-delete-row'),
                icon: Icons.delete_outline,
                accent: AppColors.danger,
                title: 'Delete account',
                onTap: () => context.push('/account/delete'),
              ),
            ],
          ),
          // FR-L9xx adapter tools (rested by the user 2026-12-07, left as
          // they were). Support rows moved to the Support tab (FR-R03).
          if (Platform.isAndroid) ...[
            const SizedBox(height: 20),
            Text('eSIM adapter',
                style: AppTypography.label(color: AppColors.inkMuted)),
            const SizedBox(height: 8),
            ListGroup(
              children: [
                ListRow(
                  key: const ValueKey('account-adapter-diagnostic-row'),
                  icon: Icons.sim_card_outlined,
                  title: 'eSIM adapter diagnostic',
                  onTap: () => context.push('/adapter/omapi-probe'),
                ),
                ListRow(
                  key: const ValueKey('account-adapter-activation-input-row'),
                  icon: Icons.qr_code_scanner,
                  title: 'Add eSIM via adapter',
                  onTap: () => context.push('/adapter/activation-input'),
                ),
                ListRow(
                  key: const ValueKey('account-adapter-usb-row'),
                  icon: Icons.usb,
                  title: 'eSIM adapter (USB)',
                  onTap: () => context.push('/adapter/usb'),
                ),
              ],
            ),
          ],
          const SizedBox(height: 20),
          PillButton(
            key: const ValueKey('account-sign-out-button'),
            label: 'Sign out',
            variant: PillButtonVariant.secondary,
            onPressed: () => ref.read(authNotifierProvider.notifier).logout(),
          ),
          const SizedBox(height: 12),
          switch (versionAsync) {
            AsyncData(:final value) => Text('Version $value',
                key: const ValueKey('account-version'),
                textAlign: TextAlign.center,
                style: AppTypography.caption(color: AppColors.inkMuted)),
            _ => const SizedBox.shrink(),
          },
        ],
      ),
    );
  }
}

/// "Sharif Rahman" → "SR"; "alice" → "A".
String accountInitials(String name) {
  final parts =
      name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  final first = parts.first.characters.first;
  final last = parts.length > 1 ? parts.last.characters.first : '';
  return (first + last).toUpperCase();
}
