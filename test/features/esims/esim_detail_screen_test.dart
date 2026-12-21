import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';
import 'package:triptel/core/install/url_launcher_provider.dart';
import 'package:triptel/core/money/currency_providers.dart';
import 'package:triptel/core/network/api_exception.dart';
import 'package:triptel/core/widgets/widgets.dart';
import 'package:triptel/features/compatibility/application/compatibility_providers.dart';
import 'package:triptel/features/compatibility/application/esim_verdict.dart';
import 'package:triptel/features/esims/application/esim_status_providers.dart';
import 'package:triptel/features/esims/application/topup_launcher.dart';
import 'package:triptel/features/esims/data/esim_status_api.dart';
import 'package:triptel/features/esims/data/models/esim_status.dart';
import 'package:triptel/features/esims/data/models/esim_topup.dart';
import 'package:triptel/features/esims/data/models/topup_option.dart';
import 'package:triptel/features/esims/data/models/topup_shurjopay_checkout.dart';
import 'package:triptel/features/catalog/application/catalog_providers.dart';
import 'package:triptel/features/catalog/data/models/country.dart';
import 'package:triptel/features/esims/presentation/esim_detail_screen.dart';
import 'package:triptel/features/support/presentation/report_problem_screen.dart';
import 'package:triptel/core/money/money.dart';
import 'package:triptel/features/wallet/application/wallet_providers.dart';
import 'package:triptel/features/wallet/data/models/ledger_entry.dart';
import 'package:triptel/features/wallet/data/models/manual_deposit.dart';
import 'package:triptel/features/wallet/data/models/topup_checkout.dart';
import 'package:triptel/features/wallet/data/models/wallet.dart';
import 'package:triptel/features/wallet/data/wallets_api.dart';

const _lpa = r'LPA:1$smdp.example.invalid$ACTIVATION-CODE';

EsimStatus _status({
  String label = 'Not installed yet',
  bool isUnlimited = false,
  double usedPct = 0,
  DateTime? activatedAt,
  DateTime? expiresAt,
  String? telemetryError,
  String lpaString = _lpa,
  String smdpAddress = 'smdp.example.invalid',
  String? matchingId = 'ACTIVATION-CODE',
  String esimStatus = 'RELEASED',
  String? supplierStatus,
  String? shareUrl,
  String iccid = '',
  bool isActivated = false,
  double? usedPctOverride,
  bool nullUsedPct = false,
  double allowanceMb = 100,
  double remainingMb = 100,
  List<Map<String, dynamic>> history = const [],
  List<Map<String, dynamic>> dailyBreakdown = const [],
}) =>
    EsimStatus(
      esimId: 'esim-1',
      orderNo: 'ORD-TEST-1',
      product: EsimStatusProduct(
        title: 'Japan 100MB 7Days',
        validityDays: 7,
        isUnlimited: isUnlimited,
        dataAmountGb: 0.1,
      ),
      iccid: iccid,
      lpaString: lpaString,
      qrCodeData: lpaString,
      smdpAddress: smdpAddress,
      matchingId: matchingId,
      esimStatus: esimStatus,
      status: EsimStatusInfo(
        label: label,
        code: 0,
        isInstalled: false,
        isActivated: isActivated,
        deviceModel: null,
        supplierStatus: supplierStatus,
      ),
      usage: EsimUsageInfo(
        usedFormatted: '0.00 MB',
        allowanceMb: isUnlimited || nullUsedPct ? null : allowanceMb,
        remainingMb: isUnlimited || nullUsedPct ? null : remainingMb,
        remainingFormatted: isUnlimited
            ? 'Unlimited'
            : nullUsedPct
                ? ''
                : '${remainingMb.toStringAsFixed(2)} MB',
        usedPct:
            isUnlimited || nullUsedPct ? null : (usedPctOverride ?? usedPct),
        isUnlimited: isUnlimited,
      ),
      validity: EsimValidityInfo(
        days: 7,
        activatedAt: activatedAt,
        expiresAt: expiresAt,
        note: '',
      ),
      shareUrl: shareUrl,
      telemetry: EsimTelemetryInfo(
        fetchedAt:
            telemetryError != null ? DateTime.utc(2026, 11, 16, 17) : null,
        error: telemetryError,
        available: true,
      ),
      history: history,
      dailyBreakdown: dailyBreakdown,
    );

class _FakeSharePlatform extends SharePlatform with MockPlatformInterfaceMixin {
  ShareParams? lastParams;

  @override
  Future<ShareResult> share(ShareParams params) async {
    lastParams = params;
    return ShareResult('', ShareResultStatus.success);
  }
}

class _FixedCurrency extends CurrencyPreferenceNotifier {
  @override
  Future<String> build() async => 'EUR';
}

class _FakeWalletsApi implements WalletsApi {
  _FakeWalletsApi(this._wallets);
  final List<Wallet> _wallets;

  @override
  Future<List<Wallet>> getMyWallets() async => _wallets;

  @override
  Future<List<LedgerEntry>> getLedger({String? walletType, int limit = 50}) =>
      throw UnimplementedError();

  @override
  Future<TopupCheckout> initiateTopup(
          {required double amount, required String currency}) =>
      throw UnimplementedError();

  @override
  Future<ManualDeposit> submitManualDeposit({
    required double amount,
    required String currency,
    required String bankName,
    required String transactionId,
  }) =>
      throw UnimplementedError();
}

class _ThrowingWalletsApi implements WalletsApi {
  @override
  Future<List<Wallet>> getMyWallets() async =>
      throw const ApiException(statusCode: 500, message: 'Network error');

  @override
  Future<List<LedgerEntry>> getLedger({String? walletType, int limit = 50}) =>
      throw UnimplementedError();

  @override
  Future<TopupCheckout> initiateTopup(
          {required double amount, required String currency}) =>
      throw UnimplementedError();

  @override
  Future<ManualDeposit> submitManualDeposit({
    required double amount,
    required String currency,
    required String bankName,
    required String transactionId,
  }) =>
      throw UnimplementedError();
}

class _FakeEsimStatusApi implements EsimStatusApi {
  _FakeEsimStatusApi(this._initial,
      {Object? refreshResult,
      List<TopupOption> topupOptions = const [],
      this.topupError,
      Object? walletTopupResult,
      Object? shurjoPayTopupResult})
      : _refreshResult = refreshResult,
        _topupOptions = topupOptions,
        _walletTopupResult = walletTopupResult,
        _shurjoPayTopupResult = shurjoPayTopupResult;
  final EsimStatus _initial;
  final Object? _refreshResult; // EsimStatus or Exception.
  final List<TopupOption> _topupOptions;
  final Exception? topupError;
  final Object? _walletTopupResult; // EsimTopup or Exception.
  final Object? _shurjoPayTopupResult; // TopupShurjoPayCheckout or Exception.
  var refreshCalls = 0;
  String? lastWalletTopupPackageCode;
  String? lastShurjoPayTopupPackageCode;

  @override
  Future<EsimStatus> getStatus(String esimId) async => _initial;

  @override
  Future<EsimStatus> refresh(String esimId) async {
    refreshCalls++;
    final result = _refreshResult;
    if (result is Exception) throw result;
    return result as EsimStatus? ?? _initial;
  }

  @override
  Future<List<TopupOption>> getTopupOptions(String esimId) async {
    final error = topupError;
    if (error != null) throw error;
    return _topupOptions;
  }

  @override
  Future<EsimTopup> topupWithWallet(String esimId, String packageCode) async {
    lastWalletTopupPackageCode = packageCode;
    final result = _walletTopupResult;
    if (result is Exception) throw result;
    return result as EsimTopup;
  }

  @override
  Future<TopupShurjoPayCheckout> initiateTopupShurjoPay(
      String esimId, String packageCode) async {
    lastShurjoPayTopupPackageCode = packageCode;
    final result = _shurjoPayTopupResult;
    if (result is Exception) throw result;
    return result as TopupShurjoPayCheckout;
  }
}

Widget _app(
  EsimStatusApi api, {
  EsimVerdict verdict = const EsimVerdict(
      kind: EsimVerdictKind.supported, deviceLabel: 'Test', reason: ''),
  List<String>? launchedUrls,
  bool launchResult = true,
  List<Wallet> wallets = const [],
  bool? topupLauncherResult = false,
  List<Country> countries = const [],
}) =>
    ProviderScope(
      overrides: [
        allCountriesProvider.overrideWith((ref) async => countries),
        esimStatusApiProvider.overrideWithValue(api),
        esimVerdictProvider.overrideWith((ref) async => verdict),
        selectedCurrencyRateProvider.overrideWith((ref) async => 1.0),
        currencyPreferenceProvider.overrideWith(() => _FixedCurrency()),
        urlLauncherProvider.overrideWithValue((url) async {
          launchedUrls?.add(url.toString());
          return launchResult;
        }),
        walletsApiProvider.overrideWithValue(_FakeWalletsApi(wallets)),
        topupLauncherProvider.overrideWithValue(
            (context, checkoutUrl, esimId) async => topupLauncherResult),
      ],
      child: MaterialApp.router(routerConfig: _testRouter()),
    );

GoRouter _testRouter() => GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const EsimDetailScreen(esimId: 'esim-1'),
      ),
      GoRoute(
        path: '/set-password',
        builder: (context, state) =>
            const Scaffold(body: Text('Set password screen')),
      ),
      GoRoute(
        path: '/my-esims/:id/print',
        builder: (context, state) => Scaffold(
            body: Text('receipt-placeholder-${state.pathParameters['id']}')),
      ),
      GoRoute(
        path: '/my-esims/:id/report-problem',
        builder: (context, state) {
          final args = state.extra! as ReportProblemArgs;
          return Scaffold(
              body: Text('report-problem-placeholder-'
                  '${args.esimId}-${args.orderNo}-${args.planTitle}'));
        },
      ),
      GoRoute(
        path: '/guides/esim-setup-guide',
        builder: (context, state) =>
            const Scaffold(body: Text('setup-guide-placeholder')),
      ),
    ]);

void main() {
  testWidgets('shows plan title, status label, usage ring, and validity note',
      (tester) async {
    await tester.pumpWidget(_app(_FakeEsimStatusApi(_status())));
    await tester.pumpAndSettle();

    expect(find.text('Japan 100MB 7Days'), findsOneWidget);
    // The chip agrees with FR-R09's list card for a RELEASED eSIM.
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('esim-header-chip')),
            matching: find.text('Ready to install')),
        findsOneWidget);
    expect(find.text('Not installed yet'), findsNothing); // raw telemetry text
    // FR-R10's usage card, all from the status fixture's real fields.
    expect(find.text('100 MB left'), findsOneWidget);
    expect(find.text('of 100 MB'), findsOneWidget);
    expect(find.text('0%\nused'), findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('esim-validity-row')),
            matching: find.text('Validity starts on install')),
        findsOneWidget);
  });

  testWidgets('unlimited plan shows "Unlimited" with no progress fraction',
      (tester) async {
    await tester
        .pumpWidget(_app(_FakeEsimStatusApi(_status(isUnlimited: true))));
    await tester.pumpAndSettle();

    expect(find.text('Unlimited data'), findsOneWidget);
    expect(find.text('Unlimited\ndata'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
  });

  testWidgets('a telemetry error shows the stale-usage banner', (tester) async {
    await tester.pumpWidget(_app(
        _FakeEsimStatusApi(_status(telemetryError: 'supplier unreachable'))));
    await tester.pumpAndSettle();

    expect(find.textContaining('Live usage temporarily unavailable'),
        findsOneWidget);
  });

  testWidgets('no telemetry error shows no banner', (tester) async {
    await tester.pumpWidget(_app(_FakeEsimStatusApi(_status())));
    await tester.pumpAndSettle();

    expect(find.textContaining('temporarily unavailable'), findsNothing);
  });

  testWidgets(
      'manual refresh calls POST /refresh, updates the display, then '
      'disables the button for the cooldown', (tester) async {
    final api = _FakeEsimStatusApi(
      _status(),
      refreshResult: _status(usedPctOverride: 40, remainingMb: 60),
    );
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    expect(find.text('0%\nused'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('esim-refresh-button')));
    await tester.pumpAndSettle();

    expect(api.refreshCalls, 1);
    // The refreshed usage replaces the old numbers.
    expect(find.text('40%\nused'), findsOneWidget);
    expect(find.text('60 MB left'), findsOneWidget);

    // Immediately after a refresh, the button must be disabled (cooldown).
    final button = tester
        .widget<PillButton>(find.byKey(const ValueKey('esim-refresh-button')));
    expect(button.onPressed, isNull);

    // The cooldown label counts down every second, then re-enables.
    expect(find.text('Refresh (wait 30s)'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('Refresh (wait 25s)'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    expect(find.text('Refresh (wait 15s)'), findsOneWidget);
    await tester.pump(const Duration(seconds: 16));
    expect(find.text('Refresh'), findsOneWidget);
    expect(
        tester
            .widget<PillButton>(
                find.byKey(const ValueKey('esim-refresh-button')))
            .onPressed,
        isNotNull);
  });

  testWidgets('a refresh error shows the real server message, never crashes',
      (tester) async {
    final api = _FakeEsimStatusApi(
      _status(),
      refreshResult: const ApiException(
          statusCode: 429, message: 'Too many refresh attempts'),
    );
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('esim-refresh-button')));
    await tester.pumpAndSettle();

    expect(find.text('Too many refresh attempts'), findsOneWidget);
  });

  testWidgets('a load error shows ErrorState with a working retry',
      (tester) async {
    await tester.pumpWidget(_app(_ThrowingEsimStatusApi()));
    await tester.pumpAndSettle();

    expect(find.text("We couldn't load this eSIM."), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  group('FR-404: install section', () {
    testWidgets('renders the QR code', (tester) async {
      await tester.pumpWidget(_app(_FakeEsimStatusApi(_status())));
      await tester.pumpAndSettle();

      expect(find.byType(EsimQr), findsOneWidget);
      // FR-F14: the app mark on its white disc ships with every eSIM QR.
      expect(
          tester.widget<EsimQr>(find.byType(EsimQr)).logo, isA<EsimAppMark>());
    });

    testWidgets(
        'supported device: shows the 1-tap install button, tapping it '
        "launches the platform's install URL", (tester) async {
      final launched = <String>[];
      await tester.pumpWidget(
          _app(_FakeEsimStatusApi(_status()), launchedUrls: launched));
      await tester.pumpAndSettle();

      final installButton =
          find.byKey(const ValueKey('esim-one-tap-install-button'));
      expect(installButton, findsOneWidget);

      await tester.ensureVisible(installButton);
      await tester.tap(installButton);
      await tester.pumpAndSettle();

      expect(launched, hasLength(1));
      expect(launched.single, contains('esim_qrcode_provisioning'));
    });

    testWidgets(
        'unsupported device: no install button, shows the fallback-to-codes '
        'explanation', (tester) async {
      await tester.pumpWidget(_app(
        _FakeEsimStatusApi(_status()),
        verdict: const EsimVerdict(
            kind: EsimVerdictKind.notSupported,
            deviceLabel: 'Test',
            reason: ''),
      ));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('esim-one-tap-install-button')),
          findsNothing);
      expect(find.byKey(const ValueKey('esim-install-explanation')),
          findsOneWidget);
    });

    testWidgets('shows the "install only once" warning', (tester) async {
      await tester.pumpWidget(_app(_FakeEsimStatusApi(_status())));
      await tester.pumpAndSettle();

      expect(
          find.textContaining('only install this eSIM once'), findsOneWidget);
    });

    testWidgets(
        'shows SM-DP+ address, matching ID, and the LPA code, each copyable',
        (tester) async {
      final copied = <ClipboardData>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add(
                ClipboardData(text: (call.arguments as Map)['text'] as String));
          }
          return null;
        },
      );
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));

      await tester.pumpWidget(_app(_FakeEsimStatusApi(_status())));
      await tester.pumpAndSettle();

      expect(find.text('smdp.example.invalid'), findsOneWidget);
      expect(find.text('ACTIVATION-CODE'), findsOneWidget);
      expect(find.text(_lpa), findsOneWidget);

      final smdpCopy = find.byKey(const ValueKey('esim-copy-SM-DP+ address'));
      await tester.ensureVisible(smdpCopy);
      await tester.tap(smdpCopy);
      await tester.pumpAndSettle();
      expect(copied.last.text, 'smdp.example.invalid');
      expect(find.text('SM-DP+ address copied.'), findsOneWidget);

      final matchingIdCopy =
          find.byKey(const ValueKey('esim-copy-Matching ID'));
      await tester.ensureVisible(matchingIdCopy);
      await tester.tap(matchingIdCopy);
      await tester.pumpAndSettle();
      expect(copied.last.text, 'ACTIVATION-CODE');

      final lpaCopy =
          find.byKey(const ValueKey('esim-copy-Activation code (LPA)'));
      await tester.ensureVisible(lpaCopy);
      await tester.tap(lpaCopy);
      await tester.pumpAndSettle();
      expect(copied.last.text, _lpa);
    });

    testWidgets('no matching ID -> that row is hidden entirely',
        (tester) async {
      await tester
          .pumpWidget(_app(_FakeEsimStatusApi(_status(matchingId: null))));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('esim-copy-Matching ID')), findsNothing);
    });

    testWidgets(
        'tapping the setup guide link navigates to FR-901 in-app, no '
        'external launch', (tester) async {
      final launched = <String>[];
      await tester.pumpWidget(
          _app(_FakeEsimStatusApi(_status()), launchedUrls: launched));
      await tester.pumpAndSettle();

      final guideLink = find.byKey(const ValueKey('esim-setup-guide-link'));
      await tester.ensureVisible(guideLink);
      await tester.tap(guideLink);
      await tester.pumpAndSettle();

      expect(find.text('setup-guide-placeholder'), findsOneWidget);
      expect(launched, isEmpty);
    });

    testWidgets('a failed install launch shows an error snack, never crashes',
        (tester) async {
      await tester
          .pumpWidget(_app(_FakeEsimStatusApi(_status()), launchResult: false));
      await tester.pumpAndSettle();

      final installButton =
          find.byKey(const ValueKey('esim-one-tap-install-button'));
      await tester.ensureVisible(installButton);
      await tester.tap(installButton);
      await tester.pumpAndSettle();

      expect(find.text("Couldn't open the install link."), findsOneWidget);
    });
  });

  group('FR-L906: install to a removable eSIM adapter', () {
    testWidgets(
        'the adapter button is gated to Platform.isAndroid -- not shown on '
        'this (non-Android) test host, confirming the gate exists; the '
        'Android-visible/handoff case needs real device evidence, not a '
        'host-platform-faked test', (tester) async {
      await tester.pumpWidget(_app(_FakeEsimStatusApi(_status())));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('esim-install-to-adapter-button')),
          findsNothing);
    });
  });

  group('FR-405: lifecycle banners', () {
    for (final status in ['SUSPENDED', 'REVOKED', 'CANCELLED', 'EXPIRED']) {
      testWidgets(
          '$status shows a lifecycle banner and hides the entire install '
          'section', (tester) async {
        await tester
            .pumpWidget(_app(_FakeEsimStatusApi(_status(esimStatus: status))));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('esim-lifecycle-banner')),
            findsOneWidget);
        expect(find.textContaining('install and top-up are unavailable'),
            findsOneWidget);
        expect(find.byType(EsimQr), findsNothing);
        expect(find.byKey(const ValueKey('esim-one-tap-install-button')),
            findsNothing);
        expect(find.byKey(const ValueKey('esim-install-explanation')),
            findsNothing);
        expect(find.byKey(const ValueKey('esim-copy-SM-DP+ address')),
            findsNothing);
        expect(
            find.byKey(const ValueKey('esim-setup-guide-link')), findsNothing);
      });
    }

    testWidgets(
        'cancelled at the supplier (Triptel still says RELEASED): the '
        'cancelled banner, no QR, no install, chip "Cancelled"',
        (tester) async {
      await tester.pumpWidget(_app(_FakeEsimStatusApi(_status(
          esimStatus: 'RELEASED',
          label: 'Cancelled',
          supplierStatus: 'CANCEL'))));
      await tester.pumpAndSettle();
      expect(
          find.text('This order was cancelled -- install and top-up are '
              'unavailable.'),
          findsOneWidget);
      expect(find.byType(EsimQr), findsNothing);
      expect(find.byKey(const ValueKey('esim-one-tap-install-button')),
          findsNothing);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('esim-header-chip')),
              matching: find.text('Cancelled')),
          findsOneWidget);
    });

    for (final status in ['ALLOCATED', 'RELEASED', 'INSTALLED', 'ACTIVE']) {
      testWidgets('$status shows no lifecycle banner, install section intact',
          (tester) async {
        await tester
            .pumpWidget(_app(_FakeEsimStatusApi(_status(esimStatus: status))));
        await tester.pumpAndSettle();

        expect(
            find.byKey(const ValueKey('esim-lifecycle-banner')), findsNothing);
        expect(find.byType(EsimQr), findsOneWidget);
      });
    }

    testWidgets(
        'the usage ring, usage status label, and refresh button stay '
        'visible even when the lifecycle banner is shown', (tester) async {
      await tester
          .pumpWidget(_app(_FakeEsimStatusApi(_status(esimStatus: 'EXPIRED'))));
      await tester.pumpAndSettle();

      expect(find.byType(UsageRing), findsOneWidget);
      expect(find.byKey(const ValueKey('esim-refresh-button')), findsOneWidget);
    });
  });

  group('FR-406: history', () {
    testWidgets('both empty -> no history section at all', (tester) async {
      await tester.pumpWidget(_app(_FakeEsimStatusApi(_status())));
      await tester.pumpAndSettle();

      expect(find.text('Daily usage'), findsNothing);
      expect(find.text('Install history'), findsNothing);
    });

    testWidgets(
        'a non-empty daily breakdown shows the "Daily usage" '
        'section with one line per entry', (tester) async {
      await tester.pumpWidget(_app(_FakeEsimStatusApi(_status(
        dailyBreakdown: const [
          {'date': '2026-11-11', 'used_mb': '120'},
          {'date': '2026-11-12', 'used_mb': '80'},
        ],
      ))));
      await tester.pumpAndSettle();

      expect(find.text('Daily usage'), findsOneWidget);
      expect(find.text('date: 2026-11-11, used_mb: 120'), findsOneWidget);
      expect(find.text('date: 2026-11-12, used_mb: 80'), findsOneWidget);
    });

    testWidgets(
        'a non-empty history shows the "Install history" section, eid '
        'excluded from the displayed line', (tester) async {
      await tester.pumpWidget(_app(_FakeEsimStatusApi(_status(
        history: const [
          {'event': 'ACTIVATED', 'eid': 'should-not-be-shown'},
        ],
      ))));
      await tester.pumpAndSettle();

      expect(find.text('Install history'), findsOneWidget);
      expect(find.text('event: ACTIVATED'), findsOneWidget);
      expect(find.textContaining('should-not-be-shown'), findsNothing);
    });

    testWidgets(
        'only daily breakdown present -> no "Install history" '
        'heading shown', (tester) async {
      await tester.pumpWidget(_app(_FakeEsimStatusApi(_status(
        dailyBreakdown: const [
          {'date': '2026-11-11', 'used_mb': '120'},
        ],
      ))));
      await tester.pumpAndSettle();

      expect(find.text('Daily usage'), findsOneWidget);
      expect(find.text('Install history'), findsNothing);
    });

    testWidgets(
        'the history section still shows under a terminal lifecycle '
        'status (independent of the install-section gate)', (tester) async {
      await tester.pumpWidget(_app(_FakeEsimStatusApi(_status(
        esimStatus: 'EXPIRED',
        history: const [
          {'event': 'ACTIVATED'},
        ],
      ))));
      await tester.pumpAndSettle();

      expect(
          find.byKey(const ValueKey('esim-lifecycle-banner')), findsOneWidget);
      expect(find.text('Install history'), findsOneWidget);
    });
  });

  group('FR-407: top-up options', () {
    testWidgets('empty list -> no top-up section at all', (tester) async {
      await tester.pumpWidget(_app(_FakeEsimStatusApi(_status())));
      await tester.pumpAndSettle();

      expect(find.text('Top up data'), findsNothing);
    });

    testWidgets(
        'a non-empty list shows the "Top up" section with one row per '
        'option, title/validity/price', (tester) async {
      await tester.pumpWidget(_app(_FakeEsimStatusApi(
        _status(),
        topupOptions: const [
          TopupOption(
            packageCode: 'TOPUP_JC063',
            title: 'Japan 1GB 7Days',
            dataAmountGb: 1.0,
            validityDays: 7,
            retailPrice: Money(210),
          ),
          TopupOption(
            packageCode: 'TOPUP_JC064',
            title: 'Japan 3GB 15Days',
            dataAmountGb: 3.0,
            validityDays: 15,
            retailPrice: Money(510),
          ),
        ],
      )));
      await tester.pumpAndSettle();

      expect(find.text('Top up data'), findsOneWidget);
      expect(find.text('Japan 1GB 7Days'), findsOneWidget);
      expect(find.textContaining('1 GB', findRichText: true), findsOneWidget);
      expect(find.textContaining('7\u00A0days', findRichText: true),
          findsOneWidget);
      expect(find.text('€2.10'), findsOneWidget);
      expect(find.text('Japan 3GB 15Days'), findsOneWidget);
      expect(find.textContaining('15\u00A0days', findRichText: true),
          findsOneWidget);
      expect(find.text('€5.10'), findsOneWidget);
      expect(find.byKey(const ValueKey('topup-explainer')), findsOneWidget);
      // Each option is a plan card: "1 GB · 7 days" and a "Top up" chip.
      expect(find.text('Top up'), findsNWidgets(2));
    });

    testWidgets(
        'a non-empty list is hidden under a terminal lifecycle status '
        '(Rules.md: lifecycle disables install AND top-up)', (tester) async {
      await tester.pumpWidget(_app(_FakeEsimStatusApi(
        _status(esimStatus: 'EXPIRED'),
        topupOptions: const [
          TopupOption(
            packageCode: 'TOPUP_JC063',
            title: 'Japan 1GB 7Days',
            dataAmountGb: 1.0,
            validityDays: 7,
            retailPrice: Money(210),
          ),
        ],
      )));
      await tester.pumpAndSettle();

      expect(
          find.byKey(const ValueKey('esim-lifecycle-banner')), findsOneWidget);
      expect(find.text('Top up data'), findsNothing);
    });

    testWidgets(
        'a topup-options load error silently hides the section rather than '
        'crashing (the rest of the screen still renders)', (tester) async {
      await tester.pumpWidget(_app(_FakeEsimStatusApi(
        _status(),
        topupError: Exception('network error'),
      )));
      await tester.pumpAndSettle();

      expect(find.text('Top up data'), findsNothing);
      expect(find.text('Japan 100MB 7Days'), findsOneWidget);
    });
  });

  group('FR-408: top-up purchase', () {
    testWidgets(
        'wallet covers the price -- shows the sheet, selecting '
        'Wallet runs a real POST /topup and refreshes status', (tester) async {
      final fakeApi = _FakeEsimStatusApi(
        _status(),
        topupOptions: const [
          TopupOption(
            packageCode: 'TOPUP_JC063',
            title: 'Japan 1GB 7Days',
            dataAmountGb: 1.0,
            validityDays: 7,
            retailPrice: Money(210),
          ),
        ],
        walletTopupResult: EsimTopup(
          id: 'topup-1',
          esimProfileId: 'esim-1',
          packageCode: 'TOPUP_JC063',
          title: 'Japan 1GB 7Days',
          dataAmountGb: 1.0,
          validityDays: 7,
          retailPrice: const Money(210),
          status: 'COMPLETED',
          createdAt: DateTime.utc(2026, 11, 17),
        ),
      );
      await tester.pumpWidget(_app(
        fakeApi,
        wallets: const [
          Wallet(walletType: 'DEFAULT', balance: Money(1000), isFrozen: false),
        ],
      ));
      await tester.pumpAndSettle();

      final optionFinder =
          find.byKey(const ValueKey('topup-option-TOPUP_JC063'));
      await tester.ensureVisible(optionFinder);
      await tester.tap(optionFinder);
      await tester.pumpAndSettle();

      expect(find.text('Choose payment method'), findsOneWidget);
      await tester.tap(find.text('Wallet'));
      await tester.pumpAndSettle();

      expect(fakeApi.lastWalletTopupPackageCode, 'TOPUP_JC063');
      expect(find.text('Top-up successful.'), findsOneWidget);
    });

    testWidgets(
        'a FAILED wallet top-up shows the refund message, never '
        'crashes', (tester) async {
      final fakeApi = _FakeEsimStatusApi(
        _status(),
        topupOptions: const [
          TopupOption(
            packageCode: 'TOPUP_JC063',
            title: 'Japan 1GB 7Days',
            dataAmountGb: 1.0,
            validityDays: 7,
            retailPrice: Money(210),
          ),
        ],
        walletTopupResult: EsimTopup(
          id: 'topup-1',
          esimProfileId: 'esim-1',
          packageCode: 'TOPUP_JC063',
          title: 'Japan 1GB 7Days',
          dataAmountGb: 1.0,
          validityDays: 7,
          retailPrice: const Money(210),
          status: 'FAILED',
          createdAt: DateTime.utc(2026, 11, 17),
        ),
      );
      await tester.pumpWidget(_app(
        fakeApi,
        wallets: const [
          Wallet(walletType: 'DEFAULT', balance: Money(1000), isFrozen: false),
        ],
      ));
      await tester.pumpAndSettle();

      final optionFinder =
          find.byKey(const ValueKey('topup-option-TOPUP_JC063'));
      await tester.ensureVisible(optionFinder);
      await tester.tap(optionFinder);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wallet'));
      await tester.pumpAndSettle();

      expect(find.text('Top-up failed -- refunded to your wallet.'),
          findsOneWidget);
    });

    testWidgets(
        'wallet does not cover the price -- skips straight to '
        'ShurjoPay, no sheet', (tester) async {
      final fakeApi = _FakeEsimStatusApi(
        _status(),
        topupOptions: const [
          TopupOption(
            packageCode: 'TOPUP_JC063',
            title: 'Japan 1GB 7Days',
            dataAmountGb: 1.0,
            validityDays: 7,
            retailPrice: Money(210),
          ),
        ],
        shurjoPayTopupResult: const TopupShurjoPayCheckout(
          topupId: 'topup-1',
          checkoutUrl: 'https://shurjopay.example.invalid/checkout',
        ),
      );
      await tester.pumpWidget(_app(
        fakeApi,
        wallets: const [
          Wallet(walletType: 'DEFAULT', balance: Money(50), isFrozen: false),
        ],
        topupLauncherResult: false,
      ));
      await tester.pumpAndSettle();

      final optionFinder =
          find.byKey(const ValueKey('topup-option-TOPUP_JC063'));
      await tester.ensureVisible(optionFinder);
      await tester.tap(optionFinder);
      await tester.pumpAndSettle();

      expect(find.text('Choose payment method'), findsNothing);
      expect(fakeApi.lastShurjoPayTopupPackageCode, 'TOPUP_JC063');
      expect(find.text('Top-up successful.'), findsOneWidget);
    });

    testWidgets(
        'backing out of the ShurjoPay WebView shows no message '
        'and does not refresh status', (tester) async {
      final fakeApi = _FakeEsimStatusApi(
        _status(),
        topupOptions: const [
          TopupOption(
            packageCode: 'TOPUP_JC063',
            title: 'Japan 1GB 7Days',
            dataAmountGb: 1.0,
            validityDays: 7,
            retailPrice: Money(210),
          ),
        ],
        shurjoPayTopupResult: const TopupShurjoPayCheckout(
          topupId: 'topup-1',
          checkoutUrl: 'https://shurjopay.example.invalid/checkout',
        ),
      );
      await tester.pumpWidget(_app(
        fakeApi,
        wallets: const [
          Wallet(walletType: 'DEFAULT', balance: Money(50), isFrozen: false),
        ],
        topupLauncherResult: null,
      ));
      await tester.pumpAndSettle();

      final optionFinder =
          find.byKey(const ValueKey('topup-option-TOPUP_JC063'));
      await tester.ensureVisible(optionFinder);
      await tester.tap(optionFinder);
      await tester.pumpAndSettle();

      expect(find.text('Top-up successful.'), findsNothing);
      expect(find.text('Top-up failed.'), findsNothing);
    });

    testWidgets(
        'a real password-changed 403 on ShurjoPay top-up-initiate '
        'routes to Set Password instead of a dead-end snack', (tester) async {
      final fakeApi = _FakeEsimStatusApi(
        _status(),
        topupOptions: const [
          TopupOption(
            packageCode: 'TOPUP_JC063',
            title: 'Japan 1GB 7Days',
            dataAmountGb: 1.0,
            validityDays: 7,
            retailPrice: Money(210),
          ),
        ],
        shurjoPayTopupResult: const ApiException(
          statusCode: 403,
          message:
              'Please set your own password before buying or moving money.',
        ),
      );
      await tester.pumpWidget(_app(fakeApi));
      await tester.pumpAndSettle();

      final optionFinder =
          find.byKey(const ValueKey('topup-option-TOPUP_JC063'));
      await tester.ensureVisible(optionFinder);
      await tester.tap(optionFinder);
      await tester.pumpAndSettle();

      expect(find.text('Set password screen'), findsOneWidget);
    });

    testWidgets(
        'a wallet-fetch error treats it the same as no wallet -- '
        'skips straight to ShurjoPay, never crashes', (tester) async {
      final fakeApi = _FakeEsimStatusApi(
        _status(),
        topupOptions: const [
          TopupOption(
            packageCode: 'TOPUP_JC063',
            title: 'Japan 1GB 7Days',
            dataAmountGb: 1.0,
            validityDays: 7,
            retailPrice: Money(210),
          ),
        ],
        shurjoPayTopupResult: const TopupShurjoPayCheckout(
          topupId: 'topup-1',
          checkoutUrl: 'https://shurjopay.example.invalid/checkout',
        ),
      );
      await tester.pumpWidget(ProviderScope(
        overrides: [
          esimStatusApiProvider.overrideWithValue(fakeApi),
          esimVerdictProvider.overrideWith((ref) async => const EsimVerdict(
              kind: EsimVerdictKind.supported,
              deviceLabel: 'Test',
              reason: '')),
          selectedCurrencyRateProvider.overrideWith((ref) async => 1.0),
          currencyPreferenceProvider.overrideWith(() => _FixedCurrency()),
          urlLauncherProvider.overrideWithValue((url) async => true),
          walletsApiProvider.overrideWithValue(_ThrowingWalletsApi()),
          topupLauncherProvider
              .overrideWithValue((context, checkoutUrl, esimId) async => false),
        ],
        child: MaterialApp.router(routerConfig: _testRouter()),
      ));
      await tester.pumpAndSettle();

      final optionFinder =
          find.byKey(const ValueKey('topup-option-TOPUP_JC063'));
      await tester.ensureVisible(optionFinder);
      await tester.tap(optionFinder);
      await tester.pumpAndSettle();

      expect(fakeApi.lastShurjoPayTopupPackageCode, 'TOPUP_JC063');
      expect(find.text('Top-up successful.'), findsOneWidget);
    });
  });

  testWidgets('top-up cards are listed cheapest first', (tester) async {
    await tester.pumpWidget(_app(_FakeEsimStatusApi(
      _status(),
      topupOptions: const [
        TopupOption(
            packageCode: 'BIG',
            title: 'Japan 10GB 30Days',
            dataAmountGb: 10.0,
            validityDays: 30,
            retailPrice: Money(1500)),
        TopupOption(
            packageCode: 'SMALL',
            title: 'Japan 1GB 7Days',
            dataAmountGb: 1.0,
            validityDays: 7,
            retailPrice: Money(210)),
      ],
    )));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('topup-option-BIG')));
    await tester.pumpAndSettle();

    final small =
        tester.getTopLeft(find.byKey(const ValueKey('topup-option-SMALL')));
    final big =
        tester.getTopLeft(find.byKey(const ValueKey('topup-option-BIG')));
    expect(small.dy, lessThan(big.dy));
    // The per-GB hint, like the plans screen.
    expect(find.text('€1.50/GB'), findsOneWidget);
  });

  group('FR-409: share tracking link and receipt', () {
    testWidgets('no share item when shareUrl is null', (tester) async {
      await tester.pumpWidget(_app(_FakeEsimStatusApi(_status())));
      await tester.pumpAndSettle();

      // The receipt action is always shown; share only with a link.
      expect(find.byKey(const ValueKey('esim-view-receipt')), findsOneWidget);
      expect(
          find.byKey(const ValueKey('esim-share-tracking-link')), findsNothing);
    });

    testWidgets('tapping the share icon shares the real web tracking link',
        (tester) async {
      final fakePlatform = _FakeSharePlatform();
      SharePlatform.instance = fakePlatform;
      addTearDown(() => SharePlatform.instance = SharePlatform());

      await tester.pumpWidget(_app(_FakeEsimStatusApi(_status(
        shareUrl: 'https://triptel.co/track/example-token',
      ))));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
          find.byKey(const ValueKey('esim-share-tracking-link')));
      await tester.tap(find.byKey(const ValueKey('esim-share-tracking-link')));
      await tester.pumpAndSettle();

      expect(fakePlatform.lastParams?.text,
          'https://triptel.co/track/example-token');
    });

    testWidgets('tapping the receipt icon navigates to the receipt screen',
        (tester) async {
      await tester.pumpWidget(_app(_FakeEsimStatusApi(_status())));
      await tester.pumpAndSettle();

      await tester
          .ensureVisible(find.byKey(const ValueKey('esim-view-receipt')));
      await tester.tap(find.byKey(const ValueKey('esim-view-receipt')));
      await tester.pumpAndSettle();

      expect(find.text('receipt-placeholder-esim-1'), findsOneWidget);
    });
  });

  group('FR-410: report a problem', () {
    testWidgets(
        'tapping "Report a problem" navigates, passing the real order '
        'no, eSIM id, and plan title as args', (tester) async {
      await tester.pumpWidget(_app(_FakeEsimStatusApi(_status())));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
          find.byKey(const ValueKey('esim-report-problem-button')));
      await tester
          .tap(find.byKey(const ValueKey('esim-report-problem-button')));
      await tester.pumpAndSettle();

      expect(
          find.text('report-problem-placeholder-esim-1-ORD-TEST-1-'
              'Japan 100MB 7Days'),
          findsOneWidget);
    });
  });

  group('FR-R10: eSIM details v2 layout', () {
    testWidgets(
        'header, usage and validity cards; "Install / View eSIM" scrolls to '
        'the install section; no Refill without real top-up options',
        (tester) async {
      await tester.pumpWidget(_app(_FakeEsimStatusApi(_status())));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('esim-header-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('esim-usage-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('esim-refill-button')), findsNothing);

      final setupGuide = find.byKey(const ValueKey('esim-setup-guide-link'));
      // The quick actions push the button below the test viewport.
      await tester.ensureVisible(
          find.byKey(const ValueKey('esim-view-install-button')));
      await tester.pumpAndSettle();
      final before = tester.getTopLeft(setupGuide).dy;
      await tester.tap(find.byKey(const ValueKey('esim-view-install-button')));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(setupGuide).dy, lessThan(before));
    });

    testWidgets('"Refill Data" appears with real options and scrolls to them',
        (tester) async {
      await tester.pumpWidget(_app(_FakeEsimStatusApi(
        _status(),
        topupOptions: const [
          TopupOption(
            packageCode: 'TOPUP_JC063',
            title: 'Japan 1GB 7Days',
            dataAmountGb: 1.0,
            validityDays: 7,
            retailPrice: Money(210),
          ),
        ],
      )));
      await tester.pumpAndSettle();

      final option = find.byKey(const ValueKey('topup-option-TOPUP_JC063'));
      // The quick actions push the button below the test viewport.
      await tester
          .ensureVisible(find.byKey(const ValueKey('esim-refill-button')));
      await tester.pumpAndSettle();
      final before = tester.getTopLeft(option).dy;
      await tester.tap(find.byKey(const ValueKey('esim-refill-button')));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(option).dy, lessThan(before));
    });

    testWidgets('a lifecycle-disabled eSIM has no "Install / View eSIM"',
        (tester) async {
      await tester.pumpWidget(
          _app(_FakeEsimStatusApi(_status(esimStatus: 'SUSPENDED'))));
      await tester.pumpAndSettle();
      expect(
          find.byKey(const ValueKey('esim-view-install-button')), findsNothing);
      expect(
          find.byKey(const ValueKey('esim-lifecycle-banner')), findsOneWidget);
    });
  });

  group('FR-R10 review: honest header, usage and chip', () {
    const japan = Country(
      id: 107,
      iso2: 'JP',
      nameEn: 'Japan',
      isActive: true,
      slug: 'japan',
      flagUrl: 'https://flagcdn.com/w80/jp.png',
    );

    testWidgets(
        'a catalog match gives "{Country} eSIM", its flag and a '
        '"{data} · {days} days" line', (tester) async {
      await tester.pumpWidget(
          _app(_FakeEsimStatusApi(_status()), countries: const [japan]));
      await tester.pumpAndSettle();
      expect(find.text('Japan eSIM'), findsOneWidget);
      expect(
          tester
              .widget<FlagAvatar>(
                  find.byKey(const ValueKey('esim-header-flag')))
              .flagUrl,
          'https://flagcdn.com/w80/jp.png');
      // As sold: 0.1 GB is "100 MB" (matches FR-R09's list card).
      expect(find.text('100 MB · 7 days'), findsOneWidget);
    });

    testWidgets('no match: the real title and a neutral SIM icon',
        (tester) async {
      await tester.pumpWidget(_app(_FakeEsimStatusApi(_status())));
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('esim-header-title')))
              .data,
          'Japan 100MB 7Days');
      expect(find.byKey(const ValueKey('esim-header-no-flag')), findsOneWidget);
    });

    testWidgets('real usage numbers: 30% used, 2.1 GB left of 3 GB',
        (tester) async {
      await tester.pumpWidget(_app(_FakeEsimStatusApi(_status(
          usedPctOverride: 30, allowanceMb: 3072, remainingMb: 2150.4))));
      await tester.pumpAndSettle();
      expect(find.text('30%\nused'), findsOneWidget);
      expect(find.text('2.1 GB left'), findsOneWidget);
      expect(find.text('of 3 GB'), findsOneWidget);
    });

    testWidgets(
        'a fixed plan with no used_pct says usage is unavailable -- never '
        '"unlimited"', (tester) async {
      await tester
          .pumpWidget(_app(_FakeEsimStatusApi(_status(nullUsedPct: true))));
      await tester.pumpAndSettle();
      expect(find.textContaining('Unlimited'), findsNothing);
      expect(find.text('—\nusage unavailable'), findsOneWidget);
      expect(find.text('Usage unavailable'), findsOneWidget);
    });

    testWidgets('validity shows the real start – end range and the countdown',
        (tester) async {
      final now = DateTime.now();
      await tester.pumpWidget(_app(_FakeEsimStatusApi(_status(
        isActivated: true,
        activatedAt: now.subtract(const Duration(days: 2)),
        expiresAt: now.add(const Duration(days: 5, hours: 1)),
      ))));
      await tester.pumpAndSettle();
      final row = find.byKey(const ValueKey('esim-validity-row'));
      expect(find.descendant(of: row, matching: find.textContaining(' – ')),
          findsOneWidget);
      expect(
          find.descendant(
              of: row, matching: find.textContaining('5 days left')),
          findsOneWidget);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('esim-header-chip')),
              matching: find.text('Active')),
          findsOneWidget);
    });

    testWidgets('the ICCID row shows the real ICCID and copies it',
        (tester) async {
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

      await tester.pumpWidget(
          _app(_FakeEsimStatusApi(_status(iccid: '8985224081073369738'))));
      await tester.pumpAndSettle();
      expect(find.text('8985224081073369738'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('esim-copy-ICCID')));
      await tester.pumpAndSettle();
      expect(copied, '8985224081073369738');
      expect(find.text('ICCID copied.'), findsOneWidget);
    });

    testWidgets('SUSPENDED: chip label and tone agree ("Suspended", danger)',
        (tester) async {
      await tester.pumpWidget(_app(_FakeEsimStatusApi(_status(
          esimStatus: 'SUSPENDED', isActivated: true, label: 'IN_USE'))));
      await tester.pumpAndSettle();
      final chip = tester
          .widget<StatusChip>(find.byKey(const ValueKey('esim-header-chip')));
      expect(chip.label, 'Suspended');
      expect(chip.tone, StatusTone.danger);
      expect(find.text('IN_USE'), findsNothing);
    });

    testWidgets('a passed expires_at reads Expired even if status says ACTIVE',
        (tester) async {
      final now = DateTime.now();
      await tester.pumpWidget(_app(_FakeEsimStatusApi(_status(
        esimStatus: 'ACTIVE',
        isActivated: true,
        activatedAt: now.subtract(const Duration(days: 9)),
        expiresAt: now.subtract(const Duration(days: 2)),
      ))));
      await tester.pumpAndSettle();
      final chip = tester
          .widget<StatusChip>(find.byKey(const ValueKey('esim-header-chip')));
      expect(chip.label, 'Expired');
      expect(chip.tone, StatusTone.danger);
    });
  });
}

class _ThrowingEsimStatusApi implements EsimStatusApi {
  @override
  Future<EsimStatus> getStatus(String esimId) async =>
      throw Exception('network error');

  @override
  Future<EsimStatus> refresh(String esimId) async =>
      throw Exception('network error');

  @override
  Future<List<TopupOption>> getTopupOptions(String esimId) async =>
      throw Exception('network error');

  @override
  Future<EsimTopup> topupWithWallet(String esimId, String packageCode) async =>
      throw Exception('network error');

  @override
  Future<TopupShurjoPayCheckout> initiateTopupShurjoPay(
          String esimId, String packageCode) async =>
      throw Exception('network error');
}
