import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/checkout/pending_purchase_provider.dart';
import '../../../core/storage/secure_store_provider.dart';
import '../../catalog/application/catalog_providers.dart';
import '../../catalog/application/day_pass_providers.dart';
import '../../checkout/presentation/checkout_review_screen.dart';
import '../../support/application/support_providers.dart';
import 'auth_state.dart';

/// FR-106: after a real sign-in (login/register/Google), land on
/// [postAuthRoute] as usual -- unless a guest was sent here mid-purchase
/// (a pending purchase is on file), in which case resume checkout instead
/// of landing on Home. Only overrides the '/home' case: Set Password /
/// Suspended still take priority over resuming a purchase, same as
/// FR-105b's own gating.
Future<void> navigateAfterAuth(
  BuildContext context,
  WidgetRef ref,
  AuthState state,
) async {
  _claimGuestChat(ref);
  final route = postAuthRoute(state);
  if (route == '/home') {
    final pending = await ref.read(pendingPurchaseProvider.future);
    if (pending != null) {
      await ref.read(pendingPurchaseProvider.notifier).clear();
      try {
        final product =
            await ref.read(catalogApiProvider).getProduct(pending.productId);
        // FR-F06b: a custom-days Day Pass is priced again now -- never a
        // stored price; if it can't be quoted, fall through to Home.
        final days = pending.dayPassDays;
        final dayPass = days == null
            ? null
            : await ref.read(dayPassApiProvider).quote(product.id, days);
        if (context.mounted) {
          context.go('/checkout/review',
              extra: CheckoutReviewArgs(
                product: product,
                countryName: pending.countryName,
                initialDiscountCode: pending.discountCode,
                dayPass: dayPass,
              ));
        }
        return;
      } catch (_) {
        // The product may have gone inactive/been removed since -- fall
        // through to Home rather than leaving the user stuck.
      }
    }
  }
  if (context.mounted) context.go(route);
}

/// FR-C909: a guest's chat ticket(s) move onto the signed-in account via
/// `POST /support/guest/claim` -- fire-and-forget (never awaited by
/// [navigateAfterAuth], never blocks or fails sign-in on it). The stored
/// guest token/ticket id are cleared either way: a failed claim isn't
/// retried, and the guest ticket still exists server-side either way, just
/// not linked to this account.
void _claimGuestChat(WidgetRef ref) {
  unawaited(() async {
    final secureStore = ref.read(secureStoreProvider);
    final token = await secureStore.readGuestToken();
    if (token == null) return;
    try {
      await ref.read(supportApiProvider).claimGuestTickets(token);
    } catch (_) {
      // Swallow -- never block/fail sign-in on this.
    } finally {
      await secureStore.clearGuest();
    }
  }());
}
