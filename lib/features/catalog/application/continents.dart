import '../data/models/country.dart';

/// FR-R06: Browse's continent chips. `CountryResponse.region` is null for
/// real countries (API.md §3), so the continent comes from a static ISO
/// 3166-1 alpha-2 table (UN geoscheme regions; geography, not invented
/// data) -- except Cyprus, listed under Europe where an EU traveller looks
/// for it (M49 puts it in Western Asia). Regional pseudo-countries (`AUKUS-3`, `GL-139`...) aren't in it.
enum Continent {
  asia('Asia'),
  europe('Europe'),
  americas('Americas'),
  africa('Africa'),
  oceania('Oceania');

  const Continent(this.label);
  final String label;
}

const _codes = <Continent, String>{
  Continent.africa: 'DZ AO BJ BW BF BI CM CV CF TD KM CG CD CI DJ EG GQ ER SZ '
      'ET GA GM GH GN GW KE LS LR LY MG MW ML MR MU YT MA MZ NA NE NG RE RW SH '
      'ST SN SC SL SO ZA SS SD TZ TG TN UG EH ZM ZW',
  Continent.asia: 'AF AM AZ BH BD BT BN KH CN GE HK IN ID IR IQ IL JP JO KZ '
      'KW KG LA LB MO MY MV MN MM NP KP OM PK PS PH QA SA SG KR LK SY TW TJ TH '
      'TL TR TM AE UZ VN YE',
  Continent.europe: 'AL AD AT BY BE BA BG HR CY CZ DK EE FO FI FR DE GI GR GG HU '
      'IS IE IM IT JE XK LV LI LT LU MT MD MC ME NL MK NO PL PT RO RU SM RS SK '
      'SI ES SJ SE CH UA GB VA AX',
  Continent.americas: 'AI AG AR AW BS BB BZ BM BO BQ BR VG CA KY CL CO CR CU '
      'CW DM DO EC SV FK GF GL GD GP GT GY HT HN JM MQ MX MS NI PA PY PE PR BL '
      'KN LC MF PM VC SX SR TT TC US UY VI VE',
  Continent.oceania: 'AS AU CK FJ PF GU KI MH FM NR NC NZ NU NF MP PW PG PN WS '
      'SB TK TO TV VU WF',
};

final Map<String, Continent> _byIso2 = {
  for (final entry in _codes.entries)
    for (final code in entry.value.split(' '))
      if (code.isNotEmpty) code: entry.key,
};

/// The continent of [iso2] (case-insensitive), or null for unknown codes
/// and regional pseudo-countries.
Continent? continentOf(String iso2) => _byIso2[iso2.toUpperCase()];

/// [countries] on [continent]; a null [continent] means "All".
List<Country> inContinent(List<Country> countries, Continent? continent) =>
    continent == null
        ? countries
        : countries.where((c) => continentOf(c.iso2) == continent).toList();
