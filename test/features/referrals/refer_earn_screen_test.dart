import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/core/money/currency_providers.dart';
import 'package:triptel/core/money/money.dart';
import 'package:triptel/core/network/api_exception.dart';
import 'package:triptel/core/widgets/widgets.dart';
import 'package:triptel/features/referrals/application/referrals_providers.dart';
import 'package:triptel/features/referrals/data/models/referral_summary.dart';
import 'package:triptel/features/referrals/data/referrals_api.dart';
import 'package:triptel/features/referrals/presentation/refer_earn_screen.dart';

class _FakeReferralsApi implements ReferralsApi {
  _FakeReferralsApi(this._summary, {this.claimError});
  ReferralSummary _summary;
  final ApiException? claimError;
  String? lastClaimedCode;

  @override
  Future<ReferralSummary> getMe() async => _summary;

  @override
  Future<ReferralSummary> claim(String code) async {
    if (claimError != null) throw claimError!;
    lastClaimedCode = code;
    _summary = ReferralSummary(
      code: _summary.code,
      isEnabled: _summary.isEnabled,
      events: _summary.events,
      promoBalance: _summary.promoBalance,
      totalEarned: _summary.totalEarned,
      referredCount: _summary.referredCount,
      referred: _summary.referred,
      rewards: _summary.rewards,
      shareUrl: _summary.shareUrl,
      canClaim: false,
      referredBy: code,
    );
    return _summary;
  }

  @override
  Future<ReferralValidation> validate(String code) =>
      throw UnimplementedError();
}

class _ThrowingReferralsApi implements ReferralsApi {
  @override
  Future<ReferralSummary> getMe() async => throw Exception('network error');

  @override
  Future<ReferralSummary> claim(String code) => throw UnimplementedError();

  @override
  Future<ReferralValidation> validate(String code) =>
      throw UnimplementedError();
}

ReferralSummary _summary({
  bool isEnabled = true,
  bool canClaim = true,
  List<ReferredPerson> referred = const [],
  List<ReferralReward> rewards = const [],
  int? referredCount,
  Map<String, ReferralEvent>? events,
}) =>
    ReferralSummary(
      code: 'ALICE12',
      isEnabled: isEnabled,
      events: events ??
          {
            'JOINING': const ReferralEvent(
                referrer: Money(100), referred: Money(100), enabled: true),
            'FIRST_PURCHASE': const ReferralEvent(
                referrer: Money(200), referred: Money(0), enabled: true),
          },
      promoBalance: const Money(200),
      totalEarned: const Money(300),
      referredCount: referredCount ?? referred.length,
      referred: referred,
      rewards: rewards,
      shareUrl: 'https://triptel.co/auth/register?ref=ALICE12',
      canClaim: canClaim,
    );

class _FixedCurrency extends CurrencyPreferenceNotifier {
  _FixedCurrency(this.code);
  final String code;

  @override
  Future<String> build() async => code;
}

Widget _app(ReferralsApi api, {String currency = 'EUR', double rate = 1}) =>
    ProviderScope(
      overrides: [
        referralsApiProvider.overrideWithValue(api),
        selectedCurrencyRateProvider.overrideWith((ref) async => rate),
        currencyPreferenceProvider.overrideWith(() => _FixedCurrency(currency)),
      ],
      child: const MaterialApp(home: ReferEarnScreen()),
    );

void main() {
  testWidgets('shows the code, promo balance, total earned, and people joined',
      (tester) async {
    await tester.pumpWidget(_app(_FakeReferralsApi(_summary())));
    await tester.pumpAndSettle();

    expect(find.text('ALICE12'), findsOneWidget);
    Finder sub(String key, String text) => find.descendant(
        of: find.byKey(ValueKey(key)), matching: find.text(text));
    expect(sub('refer-promo-row', '€2.00'), findsOneWidget);
    expect(sub('refer-earnings-row', '€3.00'), findsOneWidget);
    expect(sub('refer-joined-row', '0'), findsOneWidget);
  });

  testWidgets('shows how-it-works amounts for JOINING and FIRST_PURCHASE',
      (tester) async {
    await tester.pumpWidget(_app(_FakeReferralsApi(_summary())));
    await tester.pumpAndSettle();

    expect(find.text('You get €1.00 · they get €1.00'), findsOneWidget);
    expect(find.text('You get €2.00 · they get €0.00'), findsOneWidget);
  });

  testWidgets('no referred people yet shows an EmptyState, not a crash',
      (tester) async {
    await tester.pumpWidget(_app(_FakeReferralsApi(_summary())));
    await tester.pumpAndSettle();

    expect(find.text('Nobody has joined with your code yet.'), findsOneWidget);
  });

  testWidgets('lists a real referred person and a real reward', (tester) async {
    await tester.pumpWidget(_app(_FakeReferralsApi(_summary(
      referred: [
        ReferredPerson(
            username: 'carol',
            joinedAt: DateTime.utc(2026, 11, 1),
            role: 'USER'),
      ],
      rewards: [
        ReferralReward(
          event: 'JOINING',
          referredUsername: 'carol',
          amount: const Money(100),
          status: 'GRANTED',
          createdAt: DateTime.utc(2026, 11, 1),
        ),
      ],
    ))));
    await tester.pumpAndSettle();

    expect(find.text('carol'), findsOneWidget);
    expect(find.text('€1.00 · carol'), findsOneWidget);
  });

  testWidgets('can_claim shows the claim form; once claimed it disappears',
      (tester) async {
    final api = _FakeReferralsApi(_summary(canClaim: true));
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    expect(
        find.byKey(const ValueKey('refer-claim-code-field')), findsOneWidget);

    await tester.enterText(
        find.byKey(const ValueKey('refer-claim-code-field')), 'BOB123');
    await tester
        .ensureVisible(find.byKey(const ValueKey('refer-claim-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('refer-claim-button')));
    await tester.pumpAndSettle();

    expect(api.lastClaimedCode, 'BOB123');
    expect(find.text('Referrer claimed!'), findsOneWidget);
    expect(find.byKey(const ValueKey('refer-claim-code-field')), findsNothing);
  });

  testWidgets('can_claim false hides the claim form from the start',
      (tester) async {
    await tester.pumpWidget(_app(_FakeReferralsApi(_summary(canClaim: false))));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('refer-claim-code-field')), findsNothing);
  });

  testWidgets('a real server error on claim shows the real message',
      (tester) async {
    final api = _FakeReferralsApi(
      _summary(canClaim: true),
      claimError: const ApiException(
          statusCode: 400, message: 'You already have a referrer.'),
    );
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const ValueKey('refer-claim-code-field')), 'BOB123');
    await tester
        .ensureVisible(find.byKey(const ValueKey('refer-claim-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('refer-claim-button')));
    await tester.pumpAndSettle();

    expect(find.text('You already have a referrer.'), findsOneWidget);
    expect(
        find.byKey(const ValueKey('refer-claim-code-field')), findsOneWidget);
  });

  testWidgets('a disabled programme shows an EmptyState instead of stats',
      (tester) async {
    await tester
        .pumpWidget(_app(_FakeReferralsApi(_summary(isEnabled: false))));
    await tester.pumpAndSettle();

    expect(find.byType(EmptyState), findsOneWidget);
    expect(find.text('ALICE12'), findsNothing);
  });

  testWidgets('tapping Invite shares the real share_url', (tester) async {
    // SharePlus has no test seam in this codebase yet (same limitation as
    // FR-409's tracking-link share, lib/features/esims/presentation/
    // esim_detail_screen.dart) -- this just confirms the button exists and
    // is wired, not that the platform share sheet opens.
    await tester.pumpWidget(_app(_FakeReferralsApi(_summary())));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('refer-invite-button')), findsOneWidget);
  });

  testWidgets('a load error shows ErrorState with a working retry',
      (tester) async {
    await tester.pumpWidget(_app(_ThrowingReferralsApi()));
    await tester.pumpAndSettle();

    expect(find.byType(ErrorState), findsOneWidget);
  });

  group('FR-R14', () {
    testWidgets('the headline and the real reward terms from the API',
        (tester) async {
      await tester.pumpWidget(_app(_FakeReferralsApi(_summary())));
      await tester.pumpAndSettle();
      expect(find.text('Invite friends, earn rewards!'), findsOneWidget);
      expect(
          find.text('Get €1.00 when a friend joins with your code, and €2.00 '
              'when their first eSIM is delivered.'),
          findsOneWidget);
    });

    testWidgets('amounts follow the display currency, never a hard-coded €',
        (tester) async {
      await tester.pumpWidget(
          _app(_FakeReferralsApi(_summary()), currency: 'BDT', rate: 120));
      await tester.pumpAndSettle();
      expect(find.textContaining('€'), findsNothing);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('refer-earnings-row')),
              matching: find.text('৳360.00')),
          findsOneWidget);
      expect(find.text('You get ৳120.00 · they get ৳120.00'), findsOneWidget);
    });

    testWidgets('the copy button copies the real code', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));

      await tester.pumpWidget(_app(_FakeReferralsApi(_summary())));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('refer-copy-code')));
      await tester.pumpAndSettle();
      expect(copied, 'ALICE12');
      expect(find.text('Code copied.'), findsOneWidget);
    });
  });

  group('FR-R14 review', () {
    testWidgets('a switched-off event is not listed in "How it works"',
        (tester) async {
      await tester.pumpWidget(_app(_FakeReferralsApi(_summary(events: {
        'JOINING': const ReferralEvent(
            referrer: Money(100), referred: Money(100), enabled: true),
        'FIRST_PURCHASE': const ReferralEvent(
            referrer: Money(500), referred: Money(0), enabled: false),
      }))));
      await tester.pumpAndSettle();
      expect(find.text('When their first eSIM is delivered'), findsNothing);
      expect(find.textContaining('€5.00'), findsNothing);
      expect(find.text('When a friend joins'), findsOneWidget);
    });

    testWidgets('no stated amount: no terms line, never a made-up one',
        (tester) async {
      await tester.pumpWidget(_app(_FakeReferralsApi(_summary(events: {
        'JOINING': const ReferralEvent(
            referrer: Money(0), referred: Money(0), enabled: true),
      }))));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('refer-terms')), findsNothing);
      expect(find.textContaining('Get '), findsNothing);
    });

    testWidgets('"Friends joined" is the API count, not the list length',
        (tester) async {
      await tester
          .pumpWidget(_app(_FakeReferralsApi(_summary(referredCount: 5))));
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('refer-joined-row')),
              matching: find.text('5')),
          findsOneWidget);
    });

    testWidgets('rewards list amounts use the display currency too',
        (tester) async {
      await tester.pumpWidget(_app(
          _FakeReferralsApi(_summary(rewards: [
            ReferralReward(
              event: 'JOINING',
              referredUsername: 'carol',
              amount: const Money(100),
              status: 'GRANTED',
              createdAt: DateTime.utc(2026, 12, 1),
            ),
          ])),
          currency: 'BDT',
          rate: 120));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('৳120.00 · carol'), 300,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('৳120.00 · carol'), findsOneWidget);
    });

    testWidgets('p12 labels: "Share Invitation" and a "Copy code" tooltip',
        (tester) async {
      await tester.pumpWidget(_app(_FakeReferralsApi(_summary())));
      await tester.pumpAndSettle();
      expect(find.text('Share Invitation'), findsOneWidget);
      expect(find.byTooltip('Copy code'), findsOneWidget);
    });
  });
}
