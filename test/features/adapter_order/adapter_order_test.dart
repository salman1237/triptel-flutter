import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/core/install/url_launcher_provider.dart';
import 'package:triptel/core/network/api_exception.dart';
import 'package:triptel/features/adapter_order/application/adapter_order_form.dart';
import 'package:triptel/features/adapter_order/data/adapter_order_api.dart';
import 'package:triptel/features/adapter_order/presentation/adapter_order_screen.dart';
import 'package:triptel/features/auth/application/auth_providers.dart';
import 'package:triptel/features/auth/application/auth_state.dart';
import 'package:triptel/features/bootstrap/application/bootstrap_providers.dart';
import 'package:triptel/features/bootstrap/data/models/bootstrap_data.dart';
import 'package:triptel/features/bootstrap/data/models/public_settings.dart';

class _FakeApi implements AdapterOrderApi {
  final sent = <AdapterOrderRequest>[];
  ApiException? fail;

  @override
  Future<String> placeOrder(AdapterOrderRequest request) async {
    if (fail != null) throw fail!;
    sent.add(request);
    return 'ADP-1A2B3C';
  }
}

class _SignedOut extends AuthNotifier {
  @override
  Future<AuthState> build() async => const AuthUnauthenticated();
}

Future<(_FakeApi, List<Uri>)> _pump(WidgetTester tester) async {
  final api = _FakeApi();
  final launched = <Uri>[];
  await tester.pumpWidget(ProviderScope(
    overrides: [
      adapterOrderApiProvider.overrideWithValue(api),
      authNotifierProvider.overrideWith(_SignedOut.new),
      urlLauncherProvider.overrideWithValue((u) async {
        launched.add(u);
        return true;
      }),
      bootstrapProvider.overrideWith((ref) async => const BootstrapData(
            settings: PublicSettings(
              platformName: 'Triptel',
              maintenanceMode: false,
              defaultCurrency: 'EUR',
              supportWhatsapp: '+8801979891996',
              supportPhone: '+8801979891996',
              supportEmail: 'support@triptel.co',
            ),
            rates: [],
            languages: [],
            fromCache: false,
          )),
    ],
    child: const MaterialApp(home: AdapterOrderScreen()),
  ));
  await tester.pumpAndSettle();
  return (api, launched);
}

Future<void> _tap(WidgetTester tester, String key) async {
  final f = find.byKey(ValueKey(key));
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _fill(WidgetTester tester) async {
  await tester.enterText(
      find.byKey(const ValueKey('adapter-order-name')), 'Rahim Uddin');
  await tester.enterText(
      find.byKey(const ValueKey('adapter-order-phone')), '+8801712345678');
  await tester.enterText(find.byKey(const ValueKey('adapter-order-address')),
      'House 12, Road 5, Dhanmondi, Dhaka');
}

void main() {
  group('FR-G07 form rules', () {
    test('a complete order has no errors; each bad field is named', () {
      expect(
          validateAdapterOrder(
              fullName: 'Rahim',
              phone: '+880 1712-345678',
              email: '',
              address: 'House 12, Dhaka',
              quantity: 1),
          isEmpty);
      final e = validateAdapterOrder(
          fullName: ' ',
          phone: 'call me',
          email: 'not-an-email',
          address: 'Dhaka',
          quantity: 11);
      expect(e.keys.toSet(), {'name', 'phone', 'email', 'address', 'quantity'});
    });

    test('the website order page is on the API host, at /adapter', () {
      expect(websiteAdapterUrl('https://beta.triptel.co/api/v1').toString(),
          'https://beta.triptel.co/adapter');
      expect(websiteAdapterUrl('https://triptel.co/api/v1').toString(),
          'https://triptel.co/adapter');
    });
  });

  testWidgets('FR-G07: an in-app order is sent and its number shown',
      (tester) async {
    final (api, _) = await _pump(tester);
    await _fill(tester);
    await _tap(tester, 'adapter-order-qty-plus');
    await _tap(tester, 'adapter-order-submit');

    expect(api.sent, hasLength(1));
    final r = api.sent.single;
    expect(r.fullName, 'Rahim Uddin');
    expect(r.phone, '+8801712345678');
    expect(r.quantity, 2);
    expect(r.email, isNull);
    expect(r.toJson()['source'], 'APP');
    expect(find.byKey(const ValueKey('adapter-order-placed')), findsOneWidget);
    expect(find.text('ADP-1A2B3C'), findsOneWidget);
    // No price anywhere: the team confirms it by phone.
    expect(find.textContaining('৳'), findsNothing);
    expect(find.textContaining('€'), findsNothing);
  });

  testWidgets('FR-G07: a bad form is caught before anything is sent',
      (tester) async {
    final (api, _) = await _pump(tester);
    await _tap(tester, 'adapter-order-submit');
    expect(api.sent, isEmpty);
    expect(find.text('Enter your name.'), findsOneWidget);
    expect(find.text('Enter the full delivery address.'), findsOneWidget);
  });

  testWidgets('FR-G07: a server error is shown and the form stays',
      (tester) async {
    final (api, _) = await _pump(tester);
    api.fail = ApiException(
        statusCode: 429, message: 'Too many adapter orders from this device.');
    await _fill(tester);
    await _tap(tester, 'adapter-order-submit');
    expect(
        find.text('Too many adapter orders from this device.'), findsOneWidget);
    expect(find.byKey(const ValueKey('adapter-order-form')), findsOneWidget);
  });

  testWidgets(
      'FR-G07: order on the website, or by WhatsApp / call / email with the '
      'message prefilled', (tester) async {
    final (_, launched) = await _pump(tester);
    await _tap(tester, 'adapter-order-website');
    await _tap(tester, 'contact-button-whatsapp');
    await _tap(tester, 'contact-button-call');
    await _tap(tester, 'contact-button-email');
    expect(launched.map((u) => '${u.scheme}:${u.host}${u.path}'), [
      'https:beta.triptel.co/adapter',
      'https:wa.me/8801979891996',
      'tel:+8801979891996',
      'mailto:support@triptel.co',
    ]);
    expect(launched[1].queryParameters['text'], adapterOrderMessage);
    expect(launched[3].query, contains('subject=eSIM%20adapter%20order'));
  });
}
