import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/checkout/pending_purchase.dart';
import '../../../core/checkout/pending_purchase_provider.dart';
import '../../../core/money/currency_format.dart';
import '../../../core/money/currency_pill_switcher.dart';
import '../../../core/money/currency_providers.dart';
import '../../../core/money/money.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/application/auth_state.dart';
import '../../catalog/application/plan_shape.dart';
import '../../catalog/data/models/day_pass_quote.dart';
import '../../catalog/data/models/product.dart';
import '../../wallet/application/wallet_balance.dart';
import '../../wallet/application/wallet_providers.dart';
import '../../wallet/data/models/wallet.dart';
import '../application/checkout_breakdown.dart';
import '../application/discounts_providers.dart';
import '../application/order_status_launcher.dart';
import '../application/orders_providers.dart';
import '../application/shurjopay_launcher.dart';
import '../data/models/discount_check_result.dart';
import '../data/models/order.dart';
import '../data/models/shurjopay_checkout.dart';
import 'purchase_success_screen.dart';

/// Arguments for `/checkout/review` -- go_router's `extra`, since a [Product]
/// isn't URL-encodable (Architecture.md's routing table has no query params
/// for this route).
class CheckoutReviewArgs {
  const CheckoutReviewArgs({
    required this.product,
    required this.countryName,
    this.initialDiscountCode,
    this.flagUrl,
    this.dayPass,
  });

  final Product product;
  final String countryName;

  /// FR-F06b: a Day Pass bought for a custom number of days -- the
  /// server's quote for [product] (price, total GB). Checkout sends its
  /// `days`; the server re-prices to the same figure. Null = the row as
  /// listed.
  final DayPassQuote? dayPass;

  /// FR-R08's product card flag; null (globe) on a resumed purchase, which
  /// only persists the product id.
  final String? flagUrl;

  /// FR-106: a discount code persisted alongside a resumed guest purchase --
  /// re-checked on open (best-effort; silently dropped if it's since
  /// expired/invalid) rather than applied blindly.
  final String? initialDiscountCode;
}

/// FR-R08 (screenbook p05) restyle: product card, order summary, voucher,
/// an inline "Pay with" list of the real methods (FR-305's rule unchanged:
/// Wallet is selectable only when DEFAULT+REWARD covers the total), a
/// "Pay {total}" CTA and a secure-payment footer.
///
/// FR-302/FR-303/FR-304: checkout review screen (Design_System.md §57).
/// Voucher row (opens code entry, wired to FR-303's real
/// `POST /discounts/check` guest estimate -- a scoped code says "exact
/// savings confirmed when you sign in" rather than applying silently), a
/// reward-credit toggle row (display-only per Design_System.md's own note:
/// the backend decides whether REWARD balance is spent, not the user), and
/// a sticky "Pay" bar that runs FR-106 (guest → login), FR-304's
/// authoritative `/discounts/preview` re-check, then the chosen method.
class CheckoutReviewScreen extends ConsumerStatefulWidget {
  const CheckoutReviewScreen({super.key, required this.args});

  final CheckoutReviewArgs args;

  @override
  ConsumerState<CheckoutReviewScreen> createState() =>
      _CheckoutReviewScreenState();
}

enum _PayMethod { wallet, shurjoPay }

class _CheckoutReviewScreenState extends ConsumerState<CheckoutReviewScreen> {
  DiscountCheckResult? _discount;

  /// The user's pick in "Pay with"; null = the default (Wallet when it
  /// covers the total, else ShurjoPay).
  _PayMethod? _method;

  /// What "Pay with" currently shows as selected -- the method "Pay" uses,
  /// so the app never pays a way the screen didn't show.
  _PayMethod _shownMethod = _PayMethod.shurjoPay;
  bool _confirmingDiscount = false;
  bool _placingOrder = false;

  /// Set synchronously on the first Pay tap and cleared when that payment
  /// attempt ends -- a second tap can never start a second payment.
  bool _paying = false;

  @override
  void initState() {
    super.initState();
    final code = widget.args.initialDiscountCode;
    if (code != null) _restoreDiscountCode(code);
    // "Pay with" shows the live balance: [myWalletsProvider] is cached for
    // the session, so refresh it whenever checkout opens.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.invalidate(myWalletsProvider);
    });
  }

  /// FR-106: best-effort restore of a discount code persisted before a
  /// guest was sent to login -- a silent no-op if it's since become
  /// invalid/expired rather than blocking the resumed checkout on it.
  Future<void> _restoreDiscountCode(String code) async {
    try {
      final result = await ref.read(discountsApiProvider).check(code);
      if (!mounted) return;
      if (result.valid) setState(() => _discount = result);
    } on ApiException {
      // Best-effort only.
    }
  }

  CheckoutBreakdown get _breakdown {
    final discount = _discount;
    final subtotal =
        widget.args.dayPass?.retailPrice ?? widget.args.product.retailPrice;
    return CheckoutBreakdown(
      subtotal: subtotal,
      discount: discount != null
          ? estimateDiscount(discount, subtotal)
          : const Money(0),
    );
  }

  /// Safely resolves the current auth state. `authNotifierProvider.future`
  /// rethrows if `AuthNotifier.build()` itself errored (e.g. a transient
  /// network failure refreshing the session) -- an uncaught throw here
  /// would silently abort the whole continue-to-payment action with no
  /// feedback to the user. Treat a resolution failure the same as a
  /// guest: safe (every downstream branch already handles "not
  /// authenticated"), and never worse than what a real guest already
  /// gets.
  Future<AuthState> _resolveAuthState() async {
    try {
      return await ref.read(authNotifierProvider.future);
    } catch (_) {
      return const AuthUnauthenticated();
    }
  }

  /// FR-106: both real checkout endpoints (`POST /orders/checkout`,
  /// `POST /payments/shurjopay/order-initiate`) are `(auth)` -- a guest
  /// would only ever hit a real 401 if we let them try. Persist
  /// `{productId, discountCode, countryName}` and send them to login
  /// *before* any payment attempt, instead of after a failed one.
  /// Consumed once by [navigateAfterAuth] on the other side.
  Future<void> _sendGuestToLogin() async {
    await ref.read(pendingPurchaseProvider.notifier).save(PendingPurchase(
          productId: widget.args.product.id,
          countryName: widget.args.countryName,
          discountCode: _discount?.code,
          dayPassDays: widget.args.dayPass?.days,
        ));
    if (!mounted) return;
    context.push('/login');
  }

  /// The Pay button. Locks out further taps *before* any await, and
  /// captures the method shown as selected at tap time -- the payment
  /// always uses that one, even if "Pay with" re-renders meanwhile.
  Future<void> _onContinueToPayment() async {
    if (_paying) return;
    final method = _shownMethod;
    setState(() => _paying = true);
    try {
      await _pay(method);
    } finally {
      if (mounted) setState(() => _paying = false);
    }
  }

  /// FR-304: before charging, authoritatively re-confirm an applied
  /// discount via
  /// `POST /discounts/preview` -- codes can expire or become invalid
  /// between FR-303's guest estimate and now. Invalid -> show the reason
  /// and keep the user on review (never proceeds). A guest is sent to
  /// login first (FR-106) rather than attempting anything auth-gated.
  /// Once the discount (if any) is confirmed, FR-305's payment method
  /// choice runs next.
  Future<void> _pay(_PayMethod method) async {
    final authState = await _resolveAuthState();
    if (!mounted) return;
    if (authState is! AuthAuthenticated) {
      await _sendGuestToLogin();
      return;
    }

    final discount = _discount;
    if (discount == null || !discount.valid || discount.code == null) {
      await _choosePaymentMethod(method);
      return;
    }

    setState(() => _confirmingDiscount = true);
    try {
      final preview = await ref
          .read(discountsApiProvider)
          .preview(discount.code!, widget.args.product.id);
      if (!mounted) return;
      if (!preview.valid) {
        setState(() {
          _discount = null;
          _confirmingDiscount = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(preview.reason ?? "That code is no longer valid.")));
        return;
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _confirmingDiscount = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (!mounted) return;
    setState(() => _confirmingDiscount = false);
    await _choosePaymentMethod(method);
  }

  /// FR-305 (inline since FR-R08): [method] is what "Pay with" showed at
  /// tap time. Wallet is paid only when DEFAULT+REWARD still fully covers
  /// the total on a fresh `GET /wallets/me` (the balance shown may be
  /// stale); if it doesn't -- or the balance can't be read -- nothing is
  /// charged and the user chooses again. Only reached once authenticated
  /// (FR-106 sends a guest to login first). Wallet runs FR-306's real
  /// checkout; ShurjoPay runs FR-307's.
  Future<void> _choosePaymentMethod(_PayMethod method) async {
    if (method == _PayMethod.shurjoPay) {
      await _checkoutWithShurjoPay();
      return;
    }

    List<Wallet> wallets;
    try {
      wallets = await ref.read(walletsApiProvider).getMyWallets();
    } on ApiException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("We couldn't check your wallet balance -- "
              'please try again.')));
      return;
    }
    if (!mounted) return;

    if (!walletCoversTotal(wallets, _breakdown.total)) {
      ref.invalidate(myWalletsProvider);
      setState(() => _method = _PayMethod.shurjoPay);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Your wallet balance doesn't cover this order "
              'any more -- choose another way to pay.')));
      return;
    }
    await _checkoutWithWallet();
  }

  /// FR-309: anything other than `COMPLETED`/`FAILED` once the poll window
  /// (API.md section 6, ~170s) runs out is "still preparing", never an
  /// error (Rules.md) -- the backend keeps provisioning in the background
  /// and emails the eSIM when ready.
  /// FR-310: a completed order goes to the real purchase-success screen
  /// (QR, 1-tap install, copy code, "Go to My eSIMs") instead of a snack.
  /// FR-311: failure is reported only on the explicit `FAILED` status
  /// (`order.isFailed`, never inferred from `CANCELLED`/anything else --
  /// API.md section 6's poll only ever stops early on `COMPLETED`/`FAILED`),
  /// and always states the refund to the wallet.
  void _showOrderResult(Order order) {
    if (order.isCompleted) {
      Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => PurchaseSuccessScreen(order: order)));
      return;
    }
    final message = order.isFailed
        ? 'Order ${order.orderNo}: failed -- refunded to your wallet.'
        : "We're still setting up your eSIM -- it will appear in My "
            'eSIMs and arrive by email.';
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  /// FR-105b: `POST /orders/checkout`/`.../order-initiate` are both
  /// `(auth, password-changed)` (API.md §0.1/§6/§9) -- the real 403 this
  /// guards against, routed to Set Password instead of a dead-end snack.
  /// Returns true if it handled the error (caller should stop there).
  bool _routeIfMustChangePassword(ApiException e) {
    if (!e.mustChangePassword) return false;
    context.push('/set-password');
    return true;
  }

  /// FR-306: `POST /orders/checkout` (wallet only) then poll
  /// `GET /orders/{id}` until `COMPLETED`/`FAILED` or the schedule runs
  /// out -- anything else, including a timeout, is "still processing",
  /// never a failure (Rules.md, API.md §6).
  Future<void> _checkoutWithWallet() async {
    final discount = _discount;
    setState(() => _placingOrder = true);
    try {
      final api = ref.read(ordersApiProvider);
      final order = await api.checkout(
        productId: widget.args.product.id,
        discountCode: discount != null && discount.valid ? discount.code : null,
        days: widget.args.dayPass?.days,
      );
      if (!mounted) return;
      // The wallet was just charged: the cached balance is stale now.
      ref.invalidate(myWalletsProvider);
      final launchStatus = ref.read(orderStatusLauncherProvider);
      final finalOrder = await launchStatus(context, api, order.id);
      if (!mounted) return;
      setState(() => _placingOrder = false);
      _showOrderResult(finalOrder);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _placingOrder = false);
      if (_routeIfMustChangePassword(e)) return;
      if (e.timedOut) {
        // FR-G09 / Rules: a timeout is never a failure -- the wallet may be
        // charged and the order still provisioning. No "try again" (a retry
        // would buy twice); point to where the order will appear.
        ref.invalidate(myWalletsProvider);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Your order is still processing. It will appear '
                'in My eSIMs shortly -- please don\'t buy it again.')));
        return;
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  /// FR-307: `POST /payments/shurjopay/order-initiate` (mobile: true), open
  /// the real `checkout_url` in an in-app WebView, and wait for it to pop
  /// with the parsed terminal redirect. The redirect is a hint, not proof
  /// (API.md §9) -- either way, once the WebView closes with a redirect,
  /// re-poll the real order via FR-306's `pollOrderUntilDone`. Backing out
  /// of the WebView without a terminal redirect (`callback == null`) just
  /// returns to review with no order to poll.
  Future<void> _checkoutWithShurjoPay() async {
    final discount = _discount;
    setState(() => _placingOrder = true);
    ShurjoPayCheckout checkout;
    try {
      checkout = await ref.read(ordersApiProvider).initiateShurjoPay(
            productId: widget.args.product.id,
            discountCode:
                discount != null && discount.valid ? discount.code : null,
            days: widget.args.dayPass?.days,
          );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _placingOrder = false);
      if (_routeIfMustChangePassword(e)) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (!mounted) return;
    setState(() => _placingOrder = false);

    final launch = ref.read(shurjoPayLauncherProvider);
    final callback = await launch(context, checkout.checkoutUrl);
    if (!mounted || callback == null) return;

    setState(() => _placingOrder = true);
    try {
      final api = ref.read(ordersApiProvider);
      final launchStatus = ref.read(orderStatusLauncherProvider);
      final finalOrder = await launchStatus(context, api, checkout.orderId);
      if (!mounted) return;
      setState(() => _placingOrder = false);
      _showOrderResult(finalOrder);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _placingOrder = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.args.product;
    final rateAsync = ref.watch(selectedCurrencyRateProvider);
    final currencyAsync = ref.watch(currencyPreferenceProvider);
    final signedIn =
        ref.watch(authNotifierProvider).valueOrNull is AuthAuthenticated;

    final discount = _discount;
    final breakdown = _breakdown;

    String money(Money amount) => switch ((rateAsync, currencyAsync)) {
          (AsyncData(value: final rate), AsyncData(value: final code)) =>
            formatMoney(amount, currencyCode: code, rateToBase: rate),
          _ => "",
        };

    // "Pay with": the wallet row only for a signed-in user (a guest goes to
    // login first, FR-106), payable only when it covers the total (FR-305).
    final walletsAsync = signedIn ? ref.watch(myWalletsProvider) : null;
    final wallets = walletsAsync?.valueOrNull;
    final walletCovers =
        wallets != null && walletCoversTotal(wallets, breakdown.total);
    // Frozen while a payment is in flight: "Pay with" keeps showing the
    // method actually being paid, whatever a balance refresh says.
    if (!_paying) {
      _shownMethod = (_method == _PayMethod.wallet && walletCovers) ||
              (_method == null && walletCovers)
          ? _PayMethod.wallet
          : _PayMethod.shurjoPay;
    }
    final busy = _paying || _confirmingDiscount || _placingOrder;
    // Pay waits for a signed-in user's balance, so the method shown can't
    // flip from ShurjoPay to Wallet underneath a tap.
    // An explicit ShurjoPay pick doesn't need the balance, so it never
    // waits on a slow `GET /wallets/me`.
    final walletsLoading = _method != _PayMethod.shurjoPay &&
        walletsAsync != null &&
        walletsAsync.isLoading &&
        !walletsAsync.hasValue &&
        !walletsAsync.hasError;

    return Scaffold(
      key: const ValueKey("checkout-review-screen"),
      backgroundColor: AppColors.lilac50,
      appBar: AppBar(
        backgroundColor: AppColors.lilac50,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        title: Text("Checkout", style: AppTypography.headline()),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: AppSpacing.gutter),
            child: CurrencyPillSwitcher(),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.gutter),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Card(
                      key: const ValueKey("checkout-product-card"),
                      child: Row(
                        children: [
                          FlagAvatar(flagUrl: widget.args.flagUrl, size: 44),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // FR-F06b: the listed row's own title
                                // ("... 7Days") would contradict a custom
                                // day count.
                                Text(
                                    key: const ValueKey('checkout-plan-title'),
                                    widget.args.dayPass == null
                                        ? product.titleEn
                                        : '${widget.args.countryName} Day Pass',
                                    style: AppTypography.label()),
                                const SizedBox(height: 2),
                                Text(
                                  key: const ValueKey('checkout-plan-line'),
                                  // FR-F06b: a custom-days Day Pass shows what
                                  // is actually bought (the quote's totals).
                                  switch (widget.args.dayPass) {
                                    final q? =>
                                      "${dayPassTotalGbLabelOf(q.totalDataGb)} · "
                                          "${dayCountLabel(q.days)} · "
                                          "${planCoverageLabel(product)}",
                                    null => "${planDataLabel(product)} · "
                                        "${dayCountLabel(product.validityDays)} · "
                                        "${planCoverageLabel(product)}",
                                  },
                                  style: AppTypography.caption(
                                      color: AppColors.inkMuted),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text("Order summary", style: AppTypography.label()),
                    const SizedBox(height: 8),
                    _Card(
                      child: Column(
                        children: [
                          _BreakdownRow(
                            label: "Package price",
                            value: money(breakdown.subtotal),
                          ),
                          if (breakdown.hasDiscount)
                            _BreakdownRow(
                              key: const ValueKey("discount-row"),
                              label: "Discount",
                              value: "- ${money(breakdown.discount)}",
                              valueColor: AppColors.success,
                            ),
                          const Divider(height: 24, color: AppColors.line),
                          _BreakdownRow(
                            label: switch (currencyAsync) {
                              AsyncData(value: final code) => "Total ($code)",
                              _ => "Total",
                            },
                            value: money(breakdown.total),
                            bold: true,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    ListGroup(
                      children: [
                        ListRow(
                          key: const ValueKey("voucher-row"),
                          icon: Icons.local_offer_outlined,
                          title: discount != null && discount.valid
                              ? "Voucher applied"
                              : "Add a voucher code",
                          subtitle: discount != null && discount.valid
                              ? discount.code
                              : null,
                          onTap: () => _showVoucherSheet(context),
                        ),
                      ],
                    ),
                    if (discount != null && discount.valid && discount.scoped)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: InfoBox(
                          text: "Exact savings confirmed when you sign in.",
                        ),
                      ),
                    const SizedBox(height: 12),
                    _Card(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 4),
                      child: Row(
                        children: [
                          const Icon(Icons.auto_awesome,
                              color: AppColors.primary, size: 22),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text("Use reward credit",
                                style: AppTypography.body()),
                          ),
                          Switch(
                            key: const ValueKey("reward-credit-toggle"),
                            value: false,
                            onChanged: null,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text("Pay with", style: AppTypography.label()),
                    const SizedBox(height: 8),
                    IconTileGroup(
                      children: [
                        if (signedIn)
                          _MethodRow(
                            key: const ValueKey("pay-method-wallet"),
                            icon: Icons.account_balance_wallet_outlined,
                            title: "Triptel Wallet",
                            subtitle: switch (walletsAsync) {
                              AsyncData(:final value) => walletCovers
                                  // FR-305: balance & balance after.
                                  ? "Balance: ${money(spendableBalance(value))}"
                                      " · After: ${money(spendableBalance(value) - breakdown.total)}"
                                  : "Balance: ${money(spendableBalance(value))}"
                                      " · not enough for this order",
                              AsyncError() => "Balance unavailable",
                              _ => "Checking balance…",
                            },
                            selected: _shownMethod == _PayMethod.wallet,
                            enabled: walletCovers && !busy,
                            onTap: () =>
                                setState(() => _method = _PayMethod.wallet),
                          ),
                        _MethodRow(
                          key: const ValueKey("pay-method-shurjopay"),
                          icon: Icons.credit_card,
                          accent: AppColors.warning,
                          title: "ShurjoPay",
                          subtitle: "Cards & mobile banking",
                          selected: _shownMethod == _PayMethod.shurjoPay,
                          enabled: !busy,
                          onTap: () =>
                              setState(() => _method = _PayMethod.shurjoPay),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.verified_user_outlined,
                            size: 18, color: AppColors.success),
                        const SizedBox(width: 6),
                        Text("Secure payment by Triptel",
                            style: AppTypography.caption(
                                color: AppColors.inkMuted)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            StickyTotalBar(
              ctaKey: const ValueKey("checkout-pay-button"),
              totalText: money(breakdown.total),
              savingsText: breakdown.hasDiscount
                  ? "You've saved ${money(breakdown.discount)}"
                  : null,
              ctaLabel: _placingOrder
                  ? "Placing order…"
                  : _confirmingDiscount || _paying
                      ? "Checking…"
                      : "Pay ${money(breakdown.total)}",
              onPressed: busy || walletsLoading ? null : _onContinueToPayment,
            ),
          ],
        ),
      ),
    );
  }

  void _showVoucherSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _VoucherSheet(
        onApplied: (result) {
          Navigator.of(context).maybePop();
          setState(() => _discount = result);
        },
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding ?? const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          boxShadow: const [appCardShadow],
        ),
        child: child,
      );
}

/// One "Pay with" option: an [IconTileRow] with a radio-style trailing
/// mark. A disabled row (wallet that doesn't cover the total) is dimmed
/// and can't be picked.
class _MethodRow extends StatelessWidget {
  const _MethodRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.enabled,
    required this.onTap,
    this.accent = AppColors.primary,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      enabled: enabled,
      child: Opacity(
        opacity: enabled || selected ? 1 : 0.5,
        // Ink (not an opaque box) so IconTileRow's ripple still shows.
        child: Ink(
          // Design_System §3: a selected option reads as lilac-filled.
          color: selected ? AppColors.lilac100 : AppColors.surface,
          child: IconTileRow(
            icon: icon,
            accent: accent,
            title: title,
            subtitle: subtitle,
            showChevron: false,
            trailing: Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              color: selected ? AppColors.primary : AppColors.inkMuted,
            ),
            onTap: enabled ? onTap : null,
          ),
        ),
      ),
    );
  }
}

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({
    super.key,
    required this.label,
    required this.value,
    this.valueColor,
    this.bold = false,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = bold
        ? AppTypography.body().copyWith(fontWeight: FontWeight.bold)
        : AppTypography.body(color: AppColors.inkMuted);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text(value, style: style.copyWith(color: valueColor)),
        ],
      ),
    );
  }
}

class _VoucherSheet extends ConsumerStatefulWidget {
  const _VoucherSheet({required this.onApplied});

  final ValueChanged<DiscountCheckResult> onApplied;

  @override
  ConsumerState<_VoucherSheet> createState() => _VoucherSheetState();
}

class _VoucherSheetState extends ConsumerState<_VoucherSheet> {
  final _controller = TextEditingController();
  bool _checking = false;
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _apply() async {
    final code = _controller.text.trim();
    if (code.isEmpty) return;
    setState(() {
      _checking = true;
      _errorText = null;
    });
    try {
      final result = await ref.read(discountsApiProvider).check(code);
      if (!mounted) return;
      if (result.valid) {
        widget.onApplied(result);
      } else {
        setState(() {
          _checking = false;
          _errorText = result.reason ?? "That code is not valid.";
        });
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _checking = false;
        _errorText = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(AppSpacing.gutter, 20, AppSpacing.gutter,
          20 + MediaQuery.of(context).viewInsets.bottom),
      decoration: const BoxDecoration(
        color: AppColors.lilac50,
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text("Voucher code", style: AppTypography.headline()),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey("voucher-code-field"),
            controller: _controller,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              hintText: "Enter code",
              filled: true,
              fillColor: AppColors.surface,
              errorText: _errorText,
            ),
          ),
          const SizedBox(height: 16),
          PillButton(
            key: const ValueKey("voucher-apply-button"),
            label: _checking ? "Checking…" : "Apply",
            onPressed: _checking ? null : _apply,
          ),
        ],
      ),
    );
  }
}
