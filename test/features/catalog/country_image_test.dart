import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/features/catalog/data/models/country.dart';

/// FR-F03 / API.md section 3: `image_url` is a full https URL or null.
void main() {
  Map<String, dynamic> row(Object? imageUrl) => {
        'id': 18,
        'iso2': 'BD',
        'iso3': null,
        'name_en': 'Bangladesh',
        'name_bn': null,
        'flag_url': 'https://flagcdn.com/w80/bd.png',
        'image_url': imageUrl,
        'region': null,
        'is_popular': true,
        'popular_order': 0,
        'is_active': true,
        'slug': 'bangladesh',
      };

  test("beta's real row today: image_url null stays null", () {
    expect(Country.fromJson(row(null)).imageUrl, isNull);
  });

  test('an uploaded photo URL is kept', () {
    const url =
        'https://beta.triptel.co/api/v1/uploads/destinations/bd-1f.webp';
    expect(Country.fromJson(row(url)).imageUrl, url);
  });

  test('anything but a full https URL is dropped, never guessed', () {
    for (final bad in [
      'http://example.com/a.jpg',
      '/api/v1/uploads/destinations/bd.webp',
      '',
      'not a url',
      42,
    ]) {
      expect(Country.fromJson(row(bad)).imageUrl, isNull, reason: '$bad');
    }
  });

  test('older rows without the field still parse', () {
    final r = row(null)..remove('image_url');
    expect(Country.fromJson(r).imageUrl, isNull);
  });
}
