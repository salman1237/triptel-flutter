import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:triptel/core/network/api_client.dart';
import 'package:triptel/core/network/api_exception.dart';
import 'package:triptel/features/support/application/faq_providers.dart';
import 'package:triptel/features/support/data/faq_api.dart';
import 'package:triptel/features/support/data/models/faq_article.dart';
import 'package:triptel/features/support/presentation/faq_screen.dart';

/// `test/fixtures/support_faq.json` is the backend's own test data,
/// verbatim, as the endpoint returns it (active only, by title):
/// backend/tests/test_support_faq_public.py, API.md section 12. Beta itself
/// has no FAQ articles yet and answers `[]` (also covered below).
List<FaqArticle> _fixture() => [
      for (final j in jsonDecode(
          File('test/fixtures/support_faq.json').readAsStringSync()) as List)
        FaqArticle.fromJson(j as Map<String, dynamic>),
    ];

class _Adapter implements HttpClientAdapter {
  _Adapter(this.body, {this.status = 200});
  final String body;
  final int status;
  RequestOptions? seen;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    seen = options;
    return ResponseBody.fromBytes(utf8.encode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }
}

class _FakeFaqApi implements FaqApi {
  _FakeFaqApi(this.result);
  final Object result;
  int calls = 0;

  @override
  Future<List<FaqArticle>> getFaq() async {
    calls++;
    if (result is Exception) throw result as Exception;
    return result as List<FaqArticle>;
  }
}

Widget _app(FaqApi api) => ProviderScope(
      overrides: [faqApiProvider.overrideWithValue(api)],
      child: MaterialApp.router(
        routerConfig: GoRouter(routes: [
          GoRoute(path: '/', builder: (c, s) => const FaqScreen()),
        ]),
      ),
    );

void main() {
  group('model + API', () {
    test('parses the fixture: tags split and trimmed, [] when none', () {
      final a = _fixture();
      expect(a.map((x) => x.title),
          ['Activation problems', 'Data roaming', 'Installing your eSIM']);
      expect(a.last.tags, ['install', 'qr']);
    });

    test('GET /support/faq, no auth needed, parses the list', () async {
      final adapter =
          _Adapter(File('test/fixtures/support_faq.json').readAsStringSync());
      final dio = Dio()..httpClientAdapter = adapter;
      final list = await FaqApiImpl(ApiClient(dio: dio)).getFaq();
      expect(adapter.seen!.path, '/support/faq');
      expect(adapter.seen!.method, 'GET');
      expect(adapter.seen!.headers.containsKey('Authorization'), isFalse);
      expect(list.map((a) => a.title), contains('Data roaming'));
    });

    test("beta's real answer today: [] parses to an empty list", () async {
      final dio = Dio()..httpClientAdapter = _Adapter('[]');
      expect(await FaqApiImpl(ApiClient(dio: dio)).getFaq(), isEmpty);
    });

    test('a 422 surfaces as ApiException', () async {
      final dio = Dio()
        ..httpClientAdapter = _Adapter('{"detail":"bad"}', status: 422);
      expect(FaqApiImpl(ApiClient(dio: dio)).getFaq(),
          throwsA(isA<ApiException>()));
    });
  });

  group("filters (the backend test's own assertions, on the device)", () {
    List<String> titles({String q = '', String? tag}) =>
        [for (final a in filterFaq(_fixture(), query: q, tag: tag)) a.title];

    test('q matches title, body or tag, case-insensitively', () {
      expect(titles(q: 'INSTALLING'), ['Installing your eSIM']); // title
      expect(titles(q: 'restart'), ['Activation problems']); // body
      expect(titles(q: 'activation'), ['Activation problems']); // title+tag
      expect(titles(q: 'qr'), ['Installing your eSIM']); // tag
      expect(titles(q: 'nothing-matches'), isEmpty);
    });

    test('tag matches one whole tag, case-insensitively', () {
      expect(titles(tag: 'data'), ['Activation problems']); // not data-roaming
      expect(titles(tag: 'DATA-ROAMING'), ['Data roaming']);
      expect(titles(tag: 'qr'), ['Installing your eSIM']);
    });

    test('chips come from the tags (most used first, then A-Z)', () {
      expect(faqTagChips(_fixture()),
          ['activation', 'Data', 'data-roaming', 'install', 'qr']);
    });
  });

  group('FR-R23 screen', () {
    testWidgets('search, tag chips and an accordion over the real list',
        (tester) async {
      await tester.pumpWidget(_app(_FakeFaqApi(_fixture())));
      await tester.pumpAndSettle();

      expect(find.text('Installing your eSIM'), findsOneWidget);
      expect(find.text('Scan the QR code from My eSIMs.'), findsNothing);
      await tester.tap(find.text('Installing your eSIM'));
      await tester.pumpAndSettle();
      expect(find.text('Scan the QR code from My eSIMs.'), findsOneWidget);

      // Tag chip narrows the list.
      await tester.tap(find.descendant(
          of: find.byKey(const ValueKey('faq-tags')),
          matching: find.text('data-roaming')));
      await tester.pumpAndSettle();
      expect(find.text('Data roaming'), findsOneWidget);
      expect(find.text('Activation problems'), findsNothing);

      // Back to All, then search.
      await tester.tap(find.descendant(
          of: find.byKey(const ValueKey('faq-tags')),
          matching: find.text('All')));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.descendant(
              of: find.byKey(const ValueKey('faq-search')),
              matching: find.byType(TextField)),
          'restart');
      await tester.pumpAndSettle();
      expect(find.text('Activation problems'), findsOneWidget);
      expect(find.text('Installing your eSIM'), findsNothing);

      await tester.enterText(
          find.descendant(
              of: find.byKey(const ValueKey('faq-search')),
              matching: find.byType(TextField)),
          'zzzz');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('faq-no-match')), findsOneWidget);
    });

    testWidgets('no articles: an honest empty state, never made-up FAQs',
        (tester) async {
      await tester.pumpWidget(_app(_FakeFaqApi(const <FaqArticle>[])));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('faq-empty')), findsOneWidget);
      expect(find.text('Chat with Support'), findsOneWidget);
      expect(find.byType(ExpansionTile), findsNothing);
    });

    testWidgets('pull to refresh on the empty state asks again',
        (tester) async {
      final api = _FakeFaqApi(const <FaqArticle>[]);
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();
      await tester.fling(
          find.byKey(const ValueKey('faq-empty')), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(api.calls, 2);
    });

    testWidgets('a load error shows a working retry', (tester) async {
      final api = _FakeFaqApi(Exception('network'));
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();
      expect(find.text("We couldn't load the FAQs."), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(api.calls, 2);
    });

    testWidgets('fits 360 dp at text scale 1.3', (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(_app(_FakeFaqApi(_fixture())));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
