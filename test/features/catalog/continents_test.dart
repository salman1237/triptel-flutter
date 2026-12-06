import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/features/catalog/application/continents.dart';
import 'package:triptel/features/catalog/application/country_grouping.dart';
import 'package:triptel/features/catalog/data/models/country.dart';

Country _c(String iso2, String name, {String? region}) => Country(
      id: iso2.hashCode,
      iso2: iso2,
      nameEn: name,
      isActive: true,
      slug: name.toLowerCase(),
      region: region,
    );

void main() {
  test('FR-R06: continentOf maps ISO2 codes, case-insensitively', () {
    expect(continentOf('JP'), Continent.asia);
    expect(continentOf('bd'), Continent.asia);
    expect(continentOf('FR'), Continent.europe);
    expect(continentOf('US'), Continent.americas);
    expect(continentOf('BR'), Continent.americas);
    expect(continentOf('KE'), Continent.africa);
    expect(continentOf('AU'), Continent.oceania);
    // Listed where an EU traveller looks for it (M49 says Western Asia).
    expect(continentOf('CY'), Continent.europe);
  });

  test('FR-R06: regional pseudo-countries and unknown codes have none', () {
    expect(continentOf('AUKUS-3'), isNull);
    expect(continentOf('GL-139'), isNull);
    expect(continentOf('ZZ'), isNull);
  });

  test('FR-R06: inContinent filters; null means All', () {
    final list = [_c('JP', 'Japan'), _c('FR', 'France'), _c('US', 'USA')];
    expect(inContinent(list, null), list);
    expect(inContinent(list, Continent.europe).map((c) => c.iso2), ['FR']);
    expect(inContinent(list, Continent.africa), isEmpty);
  });

  test('FR-R06: Global tab = regional entries named Global*, Regional = rest',
      () {
    final list = [
      _c('JP', 'Japan'),
      _c('GL', 'Global', region: 'Regional'),
      _c('GL-139', 'Global139', region: 'Regional'),
      _c('AUKUS-3', 'AUKUS(3 countries)', region: 'Regional'),
    ];
    expect(globalTabEntries(list).map((c) => c.iso2), ['GL', 'GL-139']);
    expect(regionalNonGlobalEntries(list).map((c) => c.iso2), ['AUKUS-3']);
  });
}
