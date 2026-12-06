import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../application/catalog_providers.dart';
import '../application/continents.dart';
import '../application/country_grouping.dart';
import '../data/models/country.dart';
import 'coverage_sheet.dart';

/// Browse tabs, in screenbook order (p03).
enum BrowseTab {
  countries('Countries'),
  regional('Regional'),
  global('Global');

  const BrowseTab(this.label);
  final String label;

  static BrowseTab fromQuery(String? value) => BrowseTab.values.firstWhere(
        (t) => t.name == value,
        orElse: () => BrowseTab.countries,
      );
}

/// FR-R06 (screenbook p03): full-screen package browser at
/// `/browse?tab=countries|regional|global`. Tabs, a search field
/// (`GET /catalog/countries?search=`, across every tab), and continent
/// chips on the Countries tab from a static ISO 3166 table. Search
/// results are narrowed to the selected tab. No "From"
/// price per row -- `CountryResponse` has none (DECISIONS.md 2026-12-07).
class BrowseScreen extends ConsumerStatefulWidget {
  const BrowseScreen({super.key, this.initialTab = BrowseTab.countries});

  final BrowseTab initialTab;

  @override
  ConsumerState<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends ConsumerState<BrowseScreen> {
  final _searchController = TextEditingController();
  Timer? _debounce;
  late BrowseTab _tab = widget.initialTab;
  Continent? _continent;
  String _query = '';
  List<Country>? _searchResults;
  bool _searching = false;
  bool _searchFailed = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    // Drop the previous query's results/error at once, so the list never
    // shows rows (or an error) that don't match what's in the field.
    setState(() {
      _query = value;
      _searchResults = null;
      _searchFailed = false;
    });
    if (value.trim().isEmpty) return;
    _debounce = Timer(const Duration(milliseconds: 400), () => _search(value));
  }

  Future<void> _search(String value) async {
    setState(() {
      _searching = true;
      _searchFailed = false;
    });
    List<Country>? results;
    var failed = false;
    try {
      results = await ref.read(catalogApiProvider).getCountries(search: value);
    } catch (_) {
      failed = true;
    }
    // A slower, older request must not overwrite a newer query's results.
    if (!mounted || value != _query) return;
    setState(() {
      _searchResults = results;
      _searchFailed = failed;
      _searching = false;
    });
  }

  /// The selected tab's slice of [all]. Search results go through the
  /// same split, so the highlighted tab always matches what's listed (the
  /// continent filter is hidden while searching, so it doesn't apply).
  List<Country> _entriesFor(List<Country> all, {bool searching = false}) =>
      switch (_tab) {
        BrowseTab.countries =>
          inContinent(countryTabEntries(all), searching ? null : _continent),
        BrowseTab.regional => regionalNonGlobalEntries(all),
        BrowseTab.global => globalTabEntries(all),
      };

  @override
  Widget build(BuildContext context) {
    final allAsync = ref.watch(allCountriesProvider);
    final searching = _query.trim().isNotEmpty;

    return Scaffold(
      key: const ValueKey('browse-screen'),
      backgroundColor: AppColors.lilac50,
      appBar: AppBar(
        backgroundColor: AppColors.lilac50,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
              child: Text('Browse Packages', style: AppTypography.title()),
            ),
            const SizedBox(height: 16),
            FilterChips(
              key: const ValueKey('browse-tabs'),
              padding:
                  const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
              options: [for (final t in BrowseTab.values) t.label],
              selectedIndex: _tab.index,
              onChanged: (i) => setState(() {
                _tab = BrowseTab.values[i];
                _continent = null;
              }),
            ),
            const SizedBox(height: 14),
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
              child: TextField(
                key: const ValueKey('browse-search-field'),
                controller: _searchController,
                onChanged: _onSearchChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search country (e.g. Japan)',
                  prefixIcon:
                      const Icon(Icons.search, color: AppColors.inkMuted),
                  filled: true,
                  fillColor: AppColors.surface,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.input),
                    borderSide: const BorderSide(color: AppColors.line),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.input),
                    borderSide: const BorderSide(color: AppColors.line),
                  ),
                ),
              ),
            ),
            if (_tab == BrowseTab.countries && !searching) ...[
              const SizedBox(height: 12),
              FilterChips(
                key: const ValueKey('browse-continents'),
                padding:
                    const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
                options: [
                  'All',
                  for (final c in Continent.values) c.label,
                ],
                selectedIndex: _continent == null ? 0 : _continent!.index + 1,
                onChanged: (i) => setState(
                    () => _continent = i == 0 ? null : Continent.values[i - 1]),
              ),
            ],
            const SizedBox(height: 14),
            Expanded(
              child: searching
                  ? (_searchFailed
                      ? Center(
                          child: ErrorState(
                            message: "We couldn't search destinations.",
                            onRetry: () => _search(_query),
                          ),
                        )
                      : _searching || _searchResults == null
                          ? const Center(child: CircularProgressIndicator())
                          : _CountryList(
                              countries: _entriesFor(_searchResults!,
                                  searching: true)))
                  : switch (allAsync) {
                      AsyncData(:final value) =>
                        _CountryList(countries: _entriesFor(value)),
                      AsyncError() => Center(
                          child: ErrorState(
                            message: "We couldn't load destinations.",
                            onRetry: () => ref.invalidate(allCountriesProvider),
                          ),
                        ),
                      _ => const Center(child: CircularProgressIndicator()),
                    },
            ),
          ],
        ),
      ),
    );
  }
}

class _CountryList extends StatelessWidget {
  const _CountryList({required this.countries});

  final List<Country> countries;

  @override
  Widget build(BuildContext context) {
    if (countries.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.gutter),
        child: EmptyState(
          icon: Icons.travel_explore,
          message: 'No destinations match.',
        ),
      );
    }
    final sorted = [
      ...countries
    ]..sort((a, b) => a.nameEn.toLowerCase().compareTo(b.nameEn.toLowerCase()));
    return ListView.separated(
      key: const ValueKey('browse-list'),
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.gutter, 0, AppSpacing.gutter, AppSpacing.gutter),
      itemCount: sorted.length,
      separatorBuilder: (_, __) =>
          const Divider(height: 1, color: AppColors.line),
      itemBuilder: (context, i) {
        final country = sorted[i];
        void open() => context.push('/explore/${country.slug}');
        return Container(
          color: AppColors.surface,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: country.isRegional
              ? _RegionalRow(
                  key: ValueKey('browse-row-${country.slug}'),
                  country: country,
                  onTap: open,
                )
              : CountryRow(
                  key: ValueKey('browse-row-${country.slug}'),
                  name: country.nameEn,
                  flagUrl: country.flagUrl,
                  onTap: open,
                ),
        );
      },
    );
  }
}

/// A regional pseudo-country: globe, name, and FR-203's real "N countries"
/// link (only once the coverage list has loaded -- never parsed out of the
/// display name). The row opens the plans screen; the link opens coverage.
class _RegionalRow extends ConsumerWidget {
  const _RegionalRow({super.key, required this.country, required this.onTap});

  final Country country;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final coverageAsync = ref.watch(coverageCountriesProvider(country.iso2));
    final subtitle = switch (coverageAsync) {
      AsyncData(:final value) when value.isNotEmpty =>
        '${value.length} countries',
      _ => null,
    };
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            const FlagAvatar(),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(country.nameEn, style: AppTypography.body()),
                  if (subtitle != null)
                    InkWell(
                      key: ValueKey('browse-coverage-${country.iso2}'),
                      onTap: () => showCoverageSheet(context,
                          iso2: country.iso2, name: country.nameEn),
                      child: Text(subtitle,
                          style:
                              AppTypography.caption(color: AppColors.primary)),
                    ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.inkMuted),
          ],
        ),
      ),
    );
  }
}
