import '../../../core/format/day_count.dart';
import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/install/install_link.dart';
import '../../../core/install/url_launcher_provider.dart';
import '../../../core/money/currency_format.dart';
import '../../../core/money/currency_providers.dart';
import '../../../core/money/money.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../adapter/application/activation_code.dart';
import '../../compatibility/application/compatibility_providers.dart';
import '../../compatibility/application/esim_verdict.dart';
import '../../wallet/application/wallet_balance.dart';
import '../../wallet/application/wallet_providers.dart';
import '../../wallet/data/models/wallet.dart';
import '../../catalog/application/catalog_providers.dart';
import '../../catalog/application/plan_shape.dart' show fixedSizeLabel;
import '../../catalog/data/models/country.dart';
import '../application/esim_card_shape.dart';
import '../application/esim_history_shape.dart';
import '../application/esim_lifecycle_shape.dart';
import '../application/esim_status_providers.dart';
import '../application/esim_usage_shape.dart';
import '../application/topup_launcher.dart';
import '../data/models/esim_status.dart';
import '../data/models/topup_option.dart';
import '../data/models/topup_shurjopay_checkout.dart';
import '../../support/presentation/report_problem_screen.dart';

/// FR-R10 (screenbook p07) layout: header card (flag matched from the
/// title like FR-R09, plan, status), usage card, validity + ICCID card,
/// "Install / View eSIM" (scrolls to the install section) and "Refill
/// Data" (scrolls to top-up, only when there are real options), with
/// receipt / share / report problem in the overflow menu.
///
/// FR-403: eSIM detail -- usage. `GET /esims/{id}/status`: usage ring/bar
/// (allowance incl. top-ups; none for unlimited), remaining, validity
/// countdown or "starts on install", status label, telemetry-stale banner,
/// manual refresh (`POST /refresh`, 30s client-side cooldown).
/// FR-404: install section -- QR reveal, 1-tap install (gated by FR-950's
/// verdict, per Rules.md's compatibility rule: detection only ever gates
/// the 1-tap button, never the QR/manual codes, which stay useful for
/// installing on a different device), manual SM-DP+/matching ID/LPA copy,
/// an "install only once" warning, and a link to the web setup guide
/// (FR-901 isn't ported into the app yet). FR-405: a lifecycle banner for
/// SUSPENDED/REVOKED/CANCELLED/EXPIRED replaces the entire install section.
/// FR-406: history/daily breakdown, VivaPe-only, shown only when present.
/// FR-407: top-up options (`GET /esims/{id}/topup-options`), hidden
/// entirely when empty (non-eSIM-Access profile, or not yet delivered) --
/// purchasing a package (FR-408) isn't built yet, so tapping one shows a
/// "coming soon" note instead of a dead end.
class EsimDetailScreen extends ConsumerStatefulWidget {
  const EsimDetailScreen({super.key, required this.esimId});

  final String esimId;

  @override
  ConsumerState<EsimDetailScreen> createState() => _EsimDetailScreenState();
}

class _EsimDetailScreenState extends ConsumerState<EsimDetailScreen> {
  final _installKey = GlobalKey();
  final _topupKey = GlobalKey();

  void _scrollTo(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx,
          duration: const Duration(milliseconds: 300), alignment: 0.05);
    }
  }

  EsimStatus? _override;
  DateTime? _lastRefreshedAt;
  bool _refreshing = false;
  Timer? _cooldownTimer;

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    super.dispose();
  }

  /// Whole seconds left before Refresh is allowed again; a one-second
  /// timer counts it down so the "wait Ns" label ticks.
  int _cooldownSeconds = 0;

  void _startCooldown() {
    _cooldownTimer?.cancel();
    final remaining =
        refreshCooldownRemaining(_lastRefreshedAt, DateTime.now());
    _cooldownSeconds = (remaining.inMilliseconds / 1000).ceil();
    if (_cooldownSeconds <= 0) return;
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _cooldownSeconds--);
      if (_cooldownSeconds <= 0) t.cancel();
    });
  }

  Future<void> _onRefresh() async {
    setState(() => _refreshing = true);
    try {
      final fresh =
          await ref.read(esimStatusApiProvider).refresh(widget.esimId);
      if (!mounted) return;
      setState(() {
        _override = fresh;
        _lastRefreshedAt = DateTime.now();
      });
      setState(_startCooldown);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _copy(String label, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$label copied.')));
  }

  Future<void> _install(String url) async {
    final launch = ref.read(urlLauncherProvider);
    final opened = await launch(Uri.parse(url));
    if (!mounted) return;
    if (!opened) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't open the install link.")));
    }
  }

  /// FR-L906: hands the activation code off to a separately-installed
  /// LPA/eSIM-manager app (EasyEUICC, 9eSIM, JMP SIM Manager, ...) via the
  /// `lpa:` deep-link scheme, for a removable eSIM adapter in the phone's
  /// own SIM tray/USB reader -- no OMAPI/ARA-M access needed from this app
  /// (`docs/OpenEUICC_Reference.md`, `DECISIONS.md` 2026-11-19).
  Future<void> _installToAdapter(EsimStatus status) async {
    final result = buildActivationCodeFromOrderData(
      lpaString: status.lpaString,
      smdpAddress: status.smdpAddress,
      matchingId: status.matchingId,
    );
    if (result is! ActivationCodeParsed) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Couldn't read this eSIM's activation code.")));
      return;
    }
    final launch = ref.read(urlLauncherProvider);
    final opened = await launch(Uri.parse(result.code.toLpaString()));
    if (!mounted) return;
    if (!opened) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('No eSIM-manager app found on this device -- '
              'install one to manage a removable eSIM adapter.')));
    }
  }

  void _openSetupGuide() => context.push('/guides/esim-setup-guide');

  void _onReportProblem(EsimStatus status) {
    context.push('/my-esims/${widget.esimId}/report-problem',
        extra: ReportProblemArgs(
          esimId: widget.esimId,
          orderNo: status.orderNo,
          planTitle: status.product.title,
        ));
  }

  String _formatMoney(Money amount) {
    final rate = ref.read(selectedCurrencyRateProvider).valueOrNull;
    final code = ref.read(currencyPreferenceProvider).valueOrNull;
    if (rate == null || code == null) return '';
    return formatMoney(amount, currencyCode: code, rateToBase: rate);
  }

  /// FR-408: same payment-method choice as FR-305's first purchase --
  /// wallet offered only when DEFAULT+REWARD covers the price, else go
  /// straight to ShurjoPay.
  Future<void> _onTopupOptionTap(TopupOption option) async {
    var wallets = const <Wallet>[];
    try {
      wallets = await ref.read(walletsApiProvider).getMyWallets();
    } on ApiException {
      wallets = const [];
    }
    if (!mounted) return;

    if (walletCoversTotal(wallets, option.retailPrice)) {
      final spendable = spendableBalance(wallets);
      final after = spendable - option.retailPrice;
      final selected = await PaymentMethodSheet.show(context, [
        PaymentMethodOption(
          id: 'wallet',
          label: 'Wallet',
          subtitle:
              'Balance ${_formatMoney(spendable)} · After: ${_formatMoney(after)}',
          icon: Icons.account_balance_wallet_outlined,
        ),
        const PaymentMethodOption(
          id: 'shurjopay',
          label: 'ShurjoPay',
          icon: Icons.credit_card,
        ),
      ]);
      if (!mounted || selected == null) return;
      if (selected == 'wallet') {
        await _topupWithWallet(option);
        return;
      }
    }
    await _topupWithShurjoPay(option);
  }

  Future<void> _topupWithWallet(TopupOption option) async {
    try {
      final result = await ref
          .read(esimStatusApiProvider)
          .topupWithWallet(widget.esimId, option.packageCode);
      if (!mounted) return;
      ref.invalidate(esimStatusProvider(widget.esimId));
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(result.failed
              ? 'Top-up failed -- refunded to your wallet.'
              : 'Top-up successful.')));
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.timedOut) {
        // FR-G09: the wallet may already be charged and the top-up still
        // going through -- never "try again" (a retry would buy twice).
        ref.invalidate(esimStatusProvider(widget.esimId));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Your top-up is still processing. Check this eSIM '
                'and your wallet again in a minute.')));
        return;
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  /// `POST /payments/shurjopay/esim-topup-initiate` is `(auth,
  /// password-changed)` (API.md section 7) -- a real 403 here routes to
  /// Set Password, same as FR-105b's checkout guard.
  Future<void> _topupWithShurjoPay(TopupOption option) async {
    TopupShurjoPayCheckout checkout;
    try {
      checkout = await ref
          .read(esimStatusApiProvider)
          .initiateTopupShurjoPay(widget.esimId, option.packageCode);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.mustChangePassword) {
        context.push('/set-password');
        return;
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (!mounted) return;

    final launch = ref.read(topupLauncherProvider);
    final failed = await launch(context, checkout.checkoutUrl, widget.esimId);
    if (!mounted || failed == null) return;

    ref.invalidate(esimStatusProvider(widget.esimId));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(failed ? 'Top-up failed.' : 'Top-up successful.')));
  }

  /// FR-409: share the real web tracking link -- null on the (unused here)
  /// public status variant, so the action is simply absent rather than a
  /// dead tap (checked by the caller before building the AppBar action).
  Future<void> _shareTrackingLink(String shareUrl) async {
    await SharePlus.instance.share(ShareParams(text: shareUrl));
  }

  @override
  Widget build(BuildContext context) {
    final statusAsync = ref.watch(esimStatusProvider(widget.esimId));
    final verdictAsync = ref.watch(esimVerdictProvider);
    final topupOptions =
        ref.watch(topupOptionsProvider(widget.esimId)).valueOrNull ??
            const <TopupOption>[];
    final shareUrl = statusAsync.valueOrNull?.shareUrl;
    final countries =
        ref.watch(allCountriesProvider).valueOrNull ?? const <Country>[];

    return TriptelScaffold(
      key: const ValueKey('esim-detail-screen'),
      appBar: AppBar(
        backgroundColor: AppColors.lilac50,
        scrolledUnderElevation: 0,
        centerTitle: true,
        title: Text('eSIM Details', style: AppTypography.headline()),
      ),
      body: switch (statusAsync) {
        AsyncData(:final value) => _Body(
            status: _override ?? value,
            refreshing: _refreshing,
            cooldownRemaining: Duration(seconds: _cooldownSeconds),
            onRefresh: _onRefresh,
            verdict: verdictAsync.valueOrNull ??
                const EsimVerdict(
                    kind: EsimVerdictKind.unknown, deviceLabel: '', reason: ''),
            onInstall: _install,
            onInstallToAdapter: () => _installToAdapter(_override ?? value),
            onCopy: _copy,
            onOpenSetupGuide: _openSetupGuide,
            topupOptions: topupOptions,
            onTopupOptionTap: _onTopupOptionTap,
            country: esimDestination(
                (_override ?? value).product.title, countries, (c) => c.nameEn),
            installKey: _installKey,
            topupKey: _topupKey,
            onViewInstall: () => _scrollTo(_installKey),
            onRefill: () => _scrollTo(_topupKey),
            onViewReceipt: () =>
                context.push('/my-esims/${widget.esimId}/print'),
            onShareTracking:
                shareUrl == null ? null : () => _shareTrackingLink(shareUrl),
            onReportProblem: () => _onReportProblem(_override ?? value),
          ),
        AsyncError() => Center(
            child: ErrorState(
              message: "We couldn't load this eSIM.",
              onRetry: () => ref.invalidate(esimStatusProvider(widget.esimId)),
            ),
          ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.status,
    required this.refreshing,
    required this.cooldownRemaining,
    required this.onRefresh,
    required this.verdict,
    required this.onInstall,
    required this.onInstallToAdapter,
    required this.onCopy,
    required this.onOpenSetupGuide,
    required this.topupOptions,
    required this.onTopupOptionTap,
    required this.installKey,
    required this.topupKey,
    required this.onViewReceipt,
    required this.onShareTracking,
    required this.onReportProblem,
    required this.onViewInstall,
    required this.onRefill,
    this.country,
  });

  final EsimStatus status;
  final bool refreshing;
  final Duration cooldownRemaining;
  final VoidCallback onRefresh;
  final EsimVerdict verdict;
  final ValueChanged<String> onInstall;
  final VoidCallback onInstallToAdapter;
  final void Function(String label, String value) onCopy;
  final VoidCallback onOpenSetupGuide;
  final List<TopupOption> topupOptions;
  final ValueChanged<TopupOption> onTopupOptionTap;
  final Key installKey;
  final Key topupKey;
  final VoidCallback onViewReceipt;
  final VoidCallback? onShareTracking;
  final VoidCallback onReportProblem;
  final VoidCallback onViewInstall;
  final VoidCallback onRefill;
  final Country? country;

  @override
  Widget build(BuildContext context) {
    final canRefresh = !refreshing && cooldownRemaining == Duration.zero;
    final c = country;
    final lifecycleMessage = lifecycleBannerMessage(status.effectiveEsimStatus);
    final canTopup = topupOptions.isNotEmpty &&
        !installAndTopupDisabled(status.effectiveEsimStatus);
    final ring = usageRingLabels(status.usage);
    final side = usageSideLabels(status.usage);
    final range = validityRangeLabel(status.validity);
    final countdown = validityCountdownLabel(status.validity, DateTime.now());
    final chip = esimDetailChip(
      esimStatus: status.effectiveEsimStatus,
      isActivated: status.status.isActivated,
      expiresAt: status.validity.expiresAt,
      now: DateTime.now(),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _DetailCard(
            key: const ValueKey('esim-header-card'),
            child: Row(
              children: [
                c == null
                    ? const TintedIcon(
                        key: ValueKey('esim-header-no-flag'),
                        icon: Icons.sim_card_outlined,
                        size: 44)
                    : FlagAvatar(
                        key: const ValueKey('esim-header-flag'),
                        flagUrl: c.flagUrl,
                        size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          c == null ? status.product.title : '${c.nameEn} eSIM',
                          key: const ValueKey('esim-header-title'),
                          style: AppTypography.headline()),
                      const SizedBox(height: 2),
                      Text(planSummaryLine(status.product),
                          key: const ValueKey('esim-header-plan'),
                          style:
                              AppTypography.caption(color: AppColors.inkMuted)),
                      const SizedBox(height: 8),
                      StatusChip(
                          key: const ValueKey('esim-header-chip'),
                          label: chip.label,
                          tone: chip.tone),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (showsTelemetryStaleBanner(status.telemetry)) ...[
            const SizedBox(height: 12),
            InfoBox(
              icon: Icons.wifi_off,
              text: status.telemetry.fetchedAt != null
                  ? 'Live usage temporarily unavailable -- last updated '
                      '${DateFormat.yMMMd().add_jm().format(status.telemetry.fetchedAt!.toLocal())}.'
                  : 'Live usage temporarily unavailable.',
            ),
          ],
          const SizedBox(height: 12),
          _DetailCard(
            key: const ValueKey('esim-usage-card'),
            child: Column(
              children: [
                Row(
                  children: [
                    UsageRing(
                      fraction: usageFraction(status.usage),
                      centerText: '${ring.centre}\n${ring.caption}',
                      size: 104,
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(side.headline,
                              key: const ValueKey('esim-usage-left'),
                              style: AppTypography.headline()),
                          if (side.detail != null)
                            Text(side.detail!,
                                key: const ValueKey('esim-usage-of'),
                                style: AppTypography.body(
                                    color: AppColors.inkMuted)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: PillButton(
                    key: const ValueKey('esim-refresh-button'),
                    label: refreshing
                        ? 'Refreshing...'
                        : cooldownRemaining > Duration.zero
                            ? 'Refresh (wait ${cooldownRemaining.inSeconds}s)'
                            : 'Refresh',
                    variant: PillButtonVariant.text,
                    fullWidth: false,
                    onPressed: canRefresh ? onRefresh : null,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          IconTileGroup(
            children: [
              IconTileRow(
                key: const ValueKey('esim-validity-row'),
                icon: Icons.event_outlined,
                title: 'Validity',
                subtitle: range == null ? countdown : '$range\n($countdown)',
                showChevron: false,
              ),
              if (status.iccid.isNotEmpty)
                IconTileRow(
                  key: const ValueKey('esim-iccid-row'),
                  icon: Icons.sim_card_outlined,
                  accent: AppColors.sky,
                  title: 'ICCID',
                  subtitle: status.iccid,
                  showChevron: false,
                  trailing: IconButton(
                    key: const ValueKey('esim-copy-ICCID'),
                    tooltip: 'Copy ICCID',
                    icon: const Icon(Icons.copy,
                        size: 20, color: AppColors.primary),
                    onPressed: () => onCopy('ICCID', status.iccid),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          _QuickActions(
            onViewReceipt: onViewReceipt,
            onShareTracking: onShareTracking,
            onReportProblem: onReportProblem,
          ),
          const SizedBox(height: 20),
          if (lifecycleMessage == null)
            PillButton(
              key: const ValueKey('esim-view-install-button'),
              label: 'Install / View eSIM',
              onPressed: onViewInstall,
            ),
          if (canTopup) ...[
            const SizedBox(height: 12),
            PillButton(
              key: const ValueKey('esim-refill-button'),
              label: 'Refill Data',
              variant: PillButtonVariant.secondary,
              onPressed: onRefill,
            ),
          ],
          const SizedBox(height: 28),
          const Divider(color: AppColors.line),
          const SizedBox(height: 20),
          KeyedSubtree(key: installKey, child: const SizedBox.shrink()),
          if (lifecycleBannerMessage(status.effectiveEsimStatus)
              case final message?)
            _LifecycleBanner(
                key: const ValueKey('esim-lifecycle-banner'), message: message)
          else ...[
            EsimQr(
              data: status.qrCodeData.isNotEmpty
                  ? status.qrCodeData
                  : status.lpaString,
              logo: const EsimAppMark(),
            ),
            const SizedBox(height: 20),
            _InstallButton(
              verdict: verdict,
              lpaString: status.lpaString,
              onInstall: onInstall,
            ),
            if (Platform.isAndroid) ...[
              const SizedBox(height: 12),
              PillButton(
                key: const ValueKey('esim-install-to-adapter-button'),
                label: 'Install to a removable eSIM adapter',
                variant: PillButtonVariant.secondary,
                onPressed: onInstallToAdapter,
              ),
            ],
            const SizedBox(height: 20),
            InfoBox(
              icon: Icons.warning_amber_outlined,
              text: 'You can only install this eSIM once. If you remove it '
                  'from your device, it cannot be reinstalled -- contact '
                  'support if that happens.',
            ),
            const SizedBox(height: 16),
            _CopyRow(
              label: 'SM-DP+ address',
              value: status.smdpAddress,
              onCopy: () => onCopy('SM-DP+ address', status.smdpAddress),
            ),
            if (status.matchingId != null)
              _CopyRow(
                label: 'Matching ID',
                value: status.matchingId!,
                onCopy: () => onCopy('Matching ID', status.matchingId!),
              ),
            _CopyRow(
              label: 'Activation code (LPA)',
              value: status.lpaString,
              onCopy: () => onCopy('Activation code', status.lpaString),
            ),
            const SizedBox(height: 16),
            PillButton(
              key: const ValueKey('esim-setup-guide-link'),
              label: 'View setup guide',
              variant: PillButtonVariant.text,
              onPressed: onOpenSetupGuide,
            ),
          ],
          if (canTopup) ...[
            const SizedBox(height: 32),
            const Divider(color: AppColors.line),
            const SizedBox(height: 16),
            KeyedSubtree(key: topupKey, child: const SizedBox.shrink()),
            Align(
              alignment: Alignment.centerLeft,
              child: Text('Top up data', style: AppTypography.headline()),
            ),
            const SizedBox(height: 4),
            Text(
              'Add more data to this eSIM. It goes on the eSIM you already '
              'installed -- no new QR code, no reinstall.',
              key: const ValueKey('topup-explainer'),
              style: AppTypography.caption(color: AppColors.inkMuted),
            ),
            const SizedBox(height: 12),
            for (final (i, option)
                in sortedTopupOptions(topupOptions).indexed) ...[
              if (i > 0) const SizedBox(height: 10),
              _TopupOptionRow(
                key: ValueKey('topup-option-${option.packageCode}'),
                option: option,
                onTap: () => onTopupOptionTap(option),
              ),
            ],
          ],
          if (hasHistorySection(status.history, status.dailyBreakdown)) ...[
            const SizedBox(height: 32),
            const Divider(color: AppColors.line),
            const SizedBox(height: 16),
            if (status.dailyBreakdown.isNotEmpty) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: Text('Daily usage', style: AppTypography.headline()),
              ),
              const SizedBox(height: 8),
              for (final entry in status.dailyBreakdown)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(formatHistoryEntry(entry),
                        style:
                            AppTypography.caption(color: AppColors.inkMuted)),
                  ),
                ),
              const SizedBox(height: 16),
            ],
            if (status.history.isNotEmpty) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: Text('Install history', style: AppTypography.headline()),
              ),
              const SizedBox(height: 8),
              for (final entry in status.history)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(formatHistoryEntry(entry),
                        style:
                            AppTypography.caption(color: AppColors.inkMuted)),
                  ),
                ),
            ],
          ],
        ],
      ),
    );
  }
}

class _DetailCard extends StatelessWidget {
  const _DetailCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          boxShadow: const [appCardShadow],
        ),
        child: child,
      );
}

class _LifecycleBanner extends StatelessWidget {
  const _LifecycleBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, size: 18, color: AppColors.danger),
          const SizedBox(width: 10),
          Expanded(
              child: Text(message,
                  style: AppTypography.caption(color: AppColors.danger))),
        ],
      ),
    );
  }
}

class _InstallButton extends StatelessWidget {
  const _InstallButton({
    required this.verdict,
    required this.lpaString,
    required this.onInstall,
  });

  final EsimVerdict verdict;
  final String lpaString;
  final ValueChanged<String> onInstall;

  @override
  Widget build(BuildContext context) {
    final installUrl = buildInstallUrl(lpaString, isIOS: Platform.isIOS);
    if (installUrl != null && verdict.kind == EsimVerdictKind.supported) {
      return PillButton(
        key: const ValueKey('esim-one-tap-install-button'),
        label: 'Install eSIM',
        onPressed: () => onInstall(installUrl),
      );
    }
    final explanation = verdict.kind == EsimVerdictKind.notSupported
        ? "Your device isn't eSIM-compatible -- use the codes below to "
            'install on a compatible device instead.'
        : "We couldn't confirm 1-tap install on this device -- use the "
            'codes below instead.';
    return Text(
      explanation,
      key: const ValueKey('esim-install-explanation'),
      textAlign: TextAlign.center,
      style: AppTypography.caption(color: AppColors.inkMuted),
    );
  }
}

class _CopyRow extends StatelessWidget {
  const _CopyRow({
    required this.label,
    required this.value,
    required this.onCopy,
  });

  final String label;
  final String value;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: AppTypography.caption(color: AppColors.inkMuted)),
                Text(value,
                    style: AppTypography.body(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          IconButton(
            key: ValueKey('esim-copy-$label'),
            icon: const Icon(Icons.copy, size: 18, color: AppColors.primary),
            onPressed: onCopy,
          ),
        ],
      ),
    );
  }
}

/// The cheapest first, so the list reads like the plans screen; ties keep
/// the supplier's order.
List<TopupOption> sortedTopupOptions(List<TopupOption> options) {
  final indexed = options.indexed.toList()
    ..sort((a, b) {
      final byPrice =
          a.$2.retailPrice.eurCents.compareTo(b.$2.retailPrice.eurCents);
      return byPrice != 0 ? byPrice : a.$1.compareTo(b.$1);
    });
  return [for (final e in indexed) e.$2];
}

/// "5 GB", "500 MB": the top-up's data, in the plans screen's words.
String topupDataLabel(TopupOption option) =>
    fixedSizeLabel(option.dataAmountGb);

/// The receipt / share / report actions as labelled icons, always visible
/// (they used to hide behind the app bar's three-dot menu).
class _QuickActions extends StatelessWidget {
  const _QuickActions({
    required this.onViewReceipt,
    required this.onShareTracking,
    required this.onReportProblem,
  });

  final VoidCallback onViewReceipt;
  final VoidCallback? onShareTracking;
  final VoidCallback onReportProblem;

  @override
  Widget build(BuildContext context) {
    return _DetailCard(
      key: const ValueKey('esim-quick-actions'),
      child: Row(
        children: [
          Expanded(
            child: _QuickAction(
              key: const ValueKey('esim-view-receipt'),
              icon: Icons.receipt_long_outlined,
              label: 'Receipt',
              onTap: onViewReceipt,
            ),
          ),
          if (onShareTracking != null)
            Expanded(
              child: _QuickAction(
                key: const ValueKey('esim-share-tracking-link'),
                icon: Icons.share_outlined,
                accent: AppColors.sky,
                label: 'Share',
                onTap: onShareTracking!,
              ),
            ),
          Expanded(
            child: _QuickAction(
              key: const ValueKey('esim-report-problem-button'),
              icon: Icons.report_problem_outlined,
              accent: AppColors.danger,
              label: 'Report',
              onTap: onReportProblem,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.accent = AppColors.primary,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color accent;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TintedIcon(icon: icon, accent: accent, size: 44),
                const SizedBox(height: 6),
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.caption(color: AppColors.ink)),
              ],
            ),
          ),
        ),
      );
}

/// A top-up as a plan card, like the plans screen: "5 GB · 30 days" big,
/// the price in brand purple with its per-GB hint, and a "Top up" chip.
class _TopupOptionRow extends StatelessWidget {
  const _TopupOptionRow({super.key, required this.option, required this.onTap});

  final TopupOption option;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Consumer(builder: (context, ref, _) {
      final rateAsync = ref.watch(selectedCurrencyRateProvider);
      final currencyAsync = ref.watch(currencyPreferenceProvider);
      String money(Money m) => switch ((rateAsync, currencyAsync)) {
            (AsyncData(value: final rate), AsyncData(value: final code)) =>
              formatMoney(m, currencyCode: code, rateToBase: rate),
            _ => '',
          };
      final priceText = money(option.retailPrice);
      final perGb = option.dataAmountGb > 1
          ? money(Money(
              (option.retailPrice.eurCents / option.dataAmountGb).round()))
          : '';
      final radius = BorderRadius.circular(AppRadius.card);
      final data = topupDataLabel(option);
      final days = dayCountLabel(option.validityDays);
      return Semantics(
        button: true,
        label: 'Top up $data for $days, $priceText',
        excludeSemantics: true,
        child: Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: const BorderSide(color: AppColors.line),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 14, 14),
              child: Row(
                children: [
                  const TintedIcon(icon: Icons.add_chart_rounded, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(TextSpan(children: [
                          TextSpan(text: data, style: AppTypography.headline()),
                          TextSpan(
                              text:
                                  '  ·\u00A0${days.replaceAll(' ', '\u00A0')}',
                              style: AppTypography.body(
                                  color: AppColors.inkMuted)),
                        ])),
                        Text(option.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.caption(
                                color: AppColors.inkMuted)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 120),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(priceText,
                              maxLines: 1,
                              style: AppTypography.headline(
                                  color: AppColors.primary)),
                        ),
                        if (perGb.isNotEmpty)
                          Text('$perGb/GB',
                              maxLines: 1,
                              style: AppTypography.caption(
                                  color: AppColors.inkMuted)),
                        const SizedBox(height: 4),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: AppColors.lilac100,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 3),
                            child: Text('Top up',
                                style: AppTypography.caption(
                                    color: AppColors.primary)),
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
      );
    });
  }
}
