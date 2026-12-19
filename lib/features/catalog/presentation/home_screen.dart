import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/money/currency_format.dart';
import '../../../core/money/currency_pill_switcher.dart';
import '../../../core/money/currency_providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/application/auth_state.dart';
import '../../esims/application/esim_status_providers.dart';
import '../../esims/application/my_esims_providers.dart';
import '../application/catalog_providers.dart';
import '../application/home_usage_card_shape.dart';
import '../application/home_v2.dart';
import '../data/models/country.dart';
import 'home_esim_support_card.dart';
import 'home_usage_card.dart';

/// FR-R05 Home v2 (screenbook p02): logo + currency pill, greeting from
/// `/auth/me`, search pill → Browse, the featured banner from
/// `GET /catalog/featured`, Countries/Regional/Global tiles → Browse on that
/// tab, and popular destinations with a real "From" price. A signed-in
/// user with a genuinely active eSIM (FR-201b) also gets the compact usage
/// card under the greeting. Every block fails soft: anything still loading
/// or failed is left out rather than shown with made-up content. "Chat with
/// Support" lives on the Support tab (FR-R03); FR-G06 brought this phone's
/// eSIM support back to Home (the user's request, 2026-12-18).
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // valueOrNull: an auth error (network down at launch) reads as signed
    // out, never a crash (AuthNotifier's own contract).
    final signedIn =
        ref.watch(authNotifierProvider).valueOrNull is AuthAuthenticated;

    return Scaffold(
      key: const ValueKey('home-tab'),
      backgroundColor: AppColors.lilac50,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(bottom: AppSpacing.gutter),
          children: [
            _Pad(child: _TopBar(signedIn: signedIn)),
            const SizedBox(height: 18),
            _Pad(child: _Greeting(signedIn: signedIn)),
            const SizedBox(height: 16),
            _Pad(
              child: GestureDetector(
                key: const ValueKey('home-search-entry'),
                onTap: () => context.push('/browse'),
                child: const AbsorbPointer(
                  child: SearchPill(hintText: 'Search destination or package'),
                ),
              ),
            ),
            // FR-G06: does this phone support eSIM? Right on the first page.
            const _Pad(child: HomeEsimSupportCard()),
            if (signedIn) const _UsageCardSlot(),
            const _FeaturedBanner(),
            const SizedBox(height: 20),
            const _Pad(child: _CategoryTiles()),
            const SizedBox(height: 24),
            _Pad(
              child: SectionHeader(
                title: 'Popular Destinations',
                actionLabel: 'See All',
                onAction: () => context.push('/browse'),
              ),
            ),
            const SizedBox(height: 12),
            const _PopularDestinations(),
          ],
        ),
      ),
    );
  }
}

class _Pad extends StatelessWidget {
  const _Pad({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
        child: child,
      );
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.signedIn});

  final bool signedIn;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          Image.asset(
            'assets/branding/logo_light.png',
            key: const ValueKey('home-logo'),
            height: 30,
            semanticLabel: 'Triptel',
          ),
          const Spacer(),
          // FR-G18: p02's bell, now backed by the push inbox. Signed-in
          // customers only (guests get no notifications).
          if (signedIn)
            IconButton(
              key: const ValueKey('home-notifications-bell'),
              tooltip: 'Notifications',
              icon: const Icon(Icons.notifications_none_rounded,
                  color: AppColors.ink),
              onPressed: () => context.push('/notifications'),
            ),
          const CurrencyPillSwitcher(),
        ],
      ),
    );
  }
}

class _Greeting extends ConsumerWidget {
  const _Greeting({required this.signedIn});

  final bool signedIn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = signedIn
        ? greetingName(ref.watch(currentUserProvider).valueOrNull)
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name == null ? 'Hi there 👋' : 'Hi, $name 👋',
          key: const ValueKey('home-greeting'),
          style: AppTypography.title(),
        ),
        const SizedBox(height: 4),
        Text('Where are you traveling next?',
            style: AppTypography.body(color: AppColors.inkMuted)),
      ],
    );
  }
}

/// FR-201b: resolves the signed-in user's real eSIMs, then their real
/// usage; shows nothing at all while loading, on error, or without a
/// genuinely activated eSIM -- a bonus, never a reason to block Home.
class _UsageCardSlot extends ConsumerWidget {
  const _UsageCardSlot();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final esims = ref.watch(myEsimsProvider).valueOrNull;
    if (esims == null) return const SizedBox.shrink();
    final activeEsim = activeEsimForHomeCard(esims, DateTime.now());
    if (activeEsim == null) return const SizedBox.shrink();
    final status = ref.watch(esimStatusProvider(activeEsim.id)).valueOrNull;
    if (status == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.gutter, 16, AppSpacing.gutter, 0),
      child: HomeUsageCard(
        esim: activeEsim,
        status: status,
        onViewEsim: () => context.push('/my-esims/${activeEsim.id}'),
        onBuyMore: () => context.push('/browse'),
      ),
    );
  }
}

/// p02's banner, from the admin-picked `GET /catalog/featured` package
/// (FR-202b's data): "Global eSIMs for {country_count}+ countries". Hidden
/// when there's none, or no real coverage count to quote.
class _FeaturedBanner extends ConsumerWidget {
  const _FeaturedBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final packages = ref.watch(featuredPackagesProvider).valueOrNull;
    final package = packages == null ? null : bannerPackage(packages);
    if (package == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.gutter, 18, AppSpacing.gutter, 0),
      child: GradientBanner(
        key: const ValueKey('home-featured-banner'),
        title: 'Global eSIMs for ${package.countryCount}+ countries',
        subtitle: 'Instant activation · Great prices',
        onTap: () => context.push('/explore/${package.countrySlug}'),
      ),
    );
  }
}

class _CategoryTiles extends StatelessWidget {
  const _CategoryTiles();

  @override
  Widget build(BuildContext context) {
    Widget tile(String tab, String label, IconData icon, Color accent) =>
        Expanded(
          child: CategoryTile(
            key: ValueKey('home-category-$tab'),
            icon: icon,
            label: label,
            accent: accent,
            onTap: () => context.push('/browse?tab=$tab'),
          ),
        );
    return Row(
      children: [
        tile('countries', 'Countries', Icons.public_rounded, AppColors.primary),
        const SizedBox(width: 12),
        tile('regional', 'Regional', Icons.map_rounded, AppColors.promo),
        const SizedBox(width: 12),
        tile('global', 'Global', Icons.language_rounded, AppColors.sky),
      ],
    );
  }
}

class _PopularDestinations extends ConsumerWidget {
  const _PopularDestinations();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return switch (ref.watch(popularCountriesProvider)) {
      AsyncData(:final value) when value.isEmpty => const _Pad(
          child: EmptyState(
            icon: Icons.explore_outlined,
            message: 'No popular destinations right now.',
          ),
        ),
      AsyncData(:final value) => SizedBox(
          height: 150,
          child: ListView.separated(
            key: const ValueKey('home-popular-list'),
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
            itemCount: value.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            // Top-aligned so each card keeps its own height, not the row's.
            itemBuilder: (context, i) => Align(
              alignment: Alignment.topCenter,
              child: _PopularCard(country: value[i]),
            ),
          ),
        ),
      AsyncError() => _Pad(
          child: ErrorState(
            message: "We couldn't load popular destinations.",
            onRetry: () => ref.invalidate(popularCountriesProvider),
          ),
        ),
      _ => const Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: Center(child: CircularProgressIndicator()),
        ),
    };
  }
}

/// One popular destination. "From {price}" is the lowest real product
/// price in the selected display currency; left off while loading or if
/// that destination's products fail to load.
class _PopularCard extends ConsumerWidget {
  const _PopularCard({required this.country});

  final Country country;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final from =
        ref.watch(destinationFromPriceProvider(country.slug)).valueOrNull;
    final rate = ref.watch(selectedCurrencyRateProvider).valueOrNull;
    final code = ref.watch(currencyPreferenceProvider).valueOrNull;
    final fromPrice = (from == null || rate == null || code == null)
        ? null
        : formatMoney(from, currencyCode: code, rateToBase: rate);
    return DestinationCard(
      key: ValueKey('home-destination-${country.slug}'),
      name: country.nameEn,
      flagUrl: country.flagUrl,
      fromPrice: fromPrice,
      onTap: () => context.push('/explore/${country.slug}'),
    );
  }
}
