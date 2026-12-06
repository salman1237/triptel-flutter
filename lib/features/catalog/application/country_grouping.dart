import '../data/models/country.dart';

/// FR-202's Country/Regional split and A-Z sectioning, kept pure/testable
/// (Architecture.md: business rules in plain Dart). Country tab = `region !=
/// "Regional"`; Regional tab = `region == "Regional"` (API.md §3 -- maps 1:1
/// to Eskimo's Country/Regional toggle).
List<Country> countryTabEntries(List<Country> all) =>
    all.where((c) => !c.isRegional).toList();

List<Country> regionalTabEntries(List<Country> all) =>
    all.where((c) => c.isRegional).toList();

/// Groups [countries] by the first letter of `nameEn`, A-Z, each group
/// itself sorted alphabetically.
Map<String, List<Country>> groupByFirstLetter(List<Country> countries) {
  final sorted = [...countries]
    ..sort((a, b) => a.nameEn.toLowerCase().compareTo(b.nameEn.toLowerCase()));
  final groups = <String, List<Country>>{};
  for (final country in sorted) {
    final letter =
        country.nameEn.isNotEmpty ? country.nameEn[0].toUpperCase() : '#';
    (groups[letter] ??= []).add(country);
  }
  return groups;
}

/// FR-R06 Browse "Global" tab: regional pseudo-countries whose name starts
/// with "Global" (case-insensitive; beta on 2026-12-07 lists "Global139"
/// and "Global (120+ areas)").
bool isGlobalEntry(Country c) =>
    c.isRegional && c.nameEn.toLowerCase().startsWith('global');

List<Country> globalTabEntries(List<Country> all) =>
    all.where(isGlobalEntry).toList();

/// FR-R06 Browse "Regional" tab: the other regional pseudo-countries.
List<Country> regionalNonGlobalEntries(List<Country> all) =>
    all.where((c) => c.isRegional && !isGlobalEntry(c)).toList();
