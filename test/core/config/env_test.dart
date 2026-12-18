import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/core/config/env.dart';

void main() {
  test('FR-G10: the app talks to production (triptel.co) by default', () {
    // `flutter test` passes no --dart-define, so this is the built-in
    // default every release build gets unless it says otherwise.
    expect(Env.apiBaseUrl, 'https://triptel.co/api/v1');
    expect(productionApiBaseUrl, Env.apiBaseUrl);
    expect(Uri.parse(Env.apiBaseUrl).scheme, 'https');
  });
}
