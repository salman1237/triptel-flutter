import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:triptel/core/widgets/widgets.dart';
import 'package:triptel/features/auth/application/auth_providers.dart';
import 'package:triptel/features/auth/application/auth_state.dart';
import 'package:triptel/features/guides/application/esim_setup_guide_content.dart';
import 'package:triptel/features/guides/application/troubleshooting_content.dart';
import 'package:triptel/features/guides/presentation/troubleshooting_screen.dart';

import '../auth/secure_storage_test_mock.dart';

class _SignedOut extends AuthNotifier {
  @override
  Future<AuthState> build() async => const AuthUnauthenticated();
}

const _android = GuidePlatform.android;

Widget _app(String initial, {GuidePlatform platform = _android}) {
  final router = GoRouter(initialLocation: initial, routes: [
    GoRoute(
        path: '/troubleshooting',
        builder: (_, __) => TroubleshootingScreen(platform: platform)),
    GoRoute(
        path: '/troubleshooting/:id',
        builder: (_, s) => TroubleshootingIssueScreen(
            issueId: s.pathParameters['id']!, platform: platform)),
    GoRoute(
        path: '/guides/install',
        builder: (_, __) => const Text('install-guide-placeholder')),
    GoRoute(
        path: '/my-esims',
        builder: (_, __) => const Text('my-esims-placeholder')),
    GoRoute(
        path: '/support/guest',
        builder: (_, __) => const Text('guest-chat-placeholder')),
  ]);
  return ProviderScope(
    overrides: [authNotifierProvider.overrideWith(_SignedOut.new)],
    child: MaterialApp.router(routerConfig: router),
  );
}

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
}

void main() {
  setUp(installFakeSecureStorage);

  group('content (FR-R18: nothing new invented)', () {
    final allowed = {
      ...iosSetupSteps,
      ...androidSetupSteps,
      ...setupGuideTroubleshooting,
      compatibleAndUnlockedStep,
      validityStartsStep,
    };

    for (final platform in GuidePlatform.values) {
      test('${platform.name}: every step is existing copy', () {
        for (final issue in troubleshootingIssues(platform)) {
          expect(issue.steps, isNotEmpty, reason: issue.id);
          for (final step in issue.steps) {
            expect(allowed, contains(step), reason: '${issue.id}: $step');
          }
        }
      });
    }

    test('no step speaks to the other platform', () {
      final android =
          troubleshootingIssues(GuidePlatform.android).expand((i) => i.steps);
      final ios =
          troubleshootingIssues(GuidePlatform.ios).expand((i) => i.steps);
      for (final step in android) {
        expect(step, isNot(contains('iPhone')));
        expect(step, isNot(contains('Cellular')));
      }
      for (final step in ios) {
        expect(step, isNot(contains('Android')));
        expect(step, isNot(contains('Samsung')));
      }
    });

    test('validityStartsStep is the guide line without its opener', () {
      expect(validityStartsStep, startsWith('Your validity period starts'));
      expect(iosSetupSteps[5], endsWith(validityStartsStep.substring(4)));
    });

    test('each issue answers with exactly its own steps', () {
      Map<String, List<String>> stepsOf(GuidePlatform p) => {
            for (final i in troubleshootingIssues(p)) i.id: i.steps,
          };
      expect(stepsOf(GuidePlatform.android), {
        'not-installing': [
          androidSetupSteps[0],
          androidSetupSteps[1],
          androidSetupSteps[2],
          compatibleAndUnlockedStep,
        ],
        'not-active-yet': [validityStartsStep, androidSetupSteps[3]],
        'no-internet': [
          androidSetupSteps[3],
          setupGuideTroubleshooting[2],
          setupGuideTroubleshooting[0],
        ],
        'not-working-abroad': [
          setupGuideTroubleshooting[1],
          androidSetupSteps[4],
        ],
        'usage': [setupGuideTroubleshooting[3]],
      });
      expect(stepsOf(GuidePlatform.ios), {
        'not-installing': [
          iosSetupSteps[0],
          iosSetupSteps[1],
          iosSetupSteps[2],
          compatibleAndUnlockedStep,
        ],
        'not-active-yet': [validityStartsStep, iosSetupSteps[4]],
        'no-internet': [
          iosSetupSteps[4],
          setupGuideTroubleshooting[2],
          setupGuideTroubleshooting[0],
        ],
        'not-working-abroad': [setupGuideTroubleshooting[1], iosSetupSteps[3]],
        'usage': [setupGuideTroubleshooting[3]],
      });
    });

    test('ids are unique and every category has an issue', () {
      final issues = troubleshootingIssues(_android);
      final ids = issues.map((i) => i.id).toList();
      expect(ids.toSet(), hasLength(ids.length));
      for (final c in TroubleCategory.values) {
        expect(issues.where((i) => i.category == c), isNotEmpty,
            reason: c.label);
      }
      expect(troubleshootingIssue('no-internet', _android)?.title,
          'No internet or no data?');
      expect(troubleshootingIssue('nope', _android), isNull);
    });
  });

  testWidgets('list: All shows every issue; a chip narrows to its category',
      (tester) async {
    _tall(tester);
    await tester.pumpWidget(_app('/troubleshooting'));
    await tester.pumpAndSettle();

    expect(
        find.text('Facing an issue? Try these quick fixes before '
            'contacting support.'),
        findsOneWidget);
    expect(find.byType(IconTileRow),
        findsNWidgets(troubleshootingIssues(_android).length));

    final dataChip = find.byKey(const ValueKey('filter-chip-Data'));
    await tester.dragUntilVisible(
        dataChip,
        find.byKey(const ValueKey('troubleshooting-filter')),
        const Offset(-120, 0));
    await tester.tap(dataChip);
    await tester.pumpAndSettle();
    final dataIssues = troubleshootingIssues(_android)
        .where((i) => i.category == TroubleCategory.data)
        .toList();
    expect(find.byType(IconTileRow), findsNWidgets(dataIssues.length));
    expect(find.text('Data not working abroad?'), findsOneWidget);
    expect(find.text('eSIM not installing?'), findsNothing);
  });

  testWidgets('a row opens that issue with its numbered fix steps',
      (tester) async {
    _tall(tester);
    await tester.pumpWidget(_app('/troubleshooting'));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const ValueKey('troubleshooting-issue-no-internet')));
    await tester.pumpAndSettle();

    final issue = troubleshootingIssue('no-internet', _android)!;
    expect(find.byKey(const ValueKey('troubleshooting-detail-no-internet')),
        findsOneWidget);
    for (var i = 0; i < issue.steps.length; i++) {
      expect(find.text(issue.steps[i]), findsOneWidget);
      expect(find.text('${i + 1}'), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('troubleshooting-action')), findsNothing);
  });

  testWidgets('the install issue links to the install guide', (tester) async {
    _tall(tester);
    await tester.pumpWidget(_app('/troubleshooting/not-installing'));
    await tester.pumpAndSettle();
    expect(find.text(compatibleAndUnlockedStep), findsOneWidget);
    await tester
        .ensureVisible(find.byKey(const ValueKey('troubleshooting-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('troubleshooting-action')));
    await tester.pumpAndSettle();
    expect(find.text('install-guide-placeholder'), findsOneWidget);
  });

  testWidgets('the usage issue goes to My eSIMs', (tester) async {
    _tall(tester);
    await tester.pumpWidget(_app('/troubleshooting/usage'));
    await tester.pumpAndSettle();
    await tester
        .ensureVisible(find.byKey(const ValueKey('troubleshooting-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('troubleshooting-action')));
    await tester.pumpAndSettle();
    expect(find.text('my-esims-placeholder'), findsOneWidget);
  });

  testWidgets('"Still stuck?" opens the support chat (guest here)',
      (tester) async {
    _tall(tester);
    await tester.pumpWidget(_app('/troubleshooting/no-internet'));
    await tester.pumpAndSettle();
    expect(find.text(setupGuideTroubleshooting[4]), findsOneWidget);
    await tester
        .ensureVisible(find.byKey(const ValueKey('troubleshooting-chat')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('troubleshooting-chat')));
    await tester.pumpAndSettle();
    expect(find.text('guest-chat-placeholder'), findsOneWidget);
  });

  testWidgets('an unknown issue id shows a not-found state', (tester) async {
    await tester.pumpWidget(_app('/troubleshooting/nope'));
    await tester.pumpAndSettle();
    expect(find.byType(EmptyState), findsOneWidget);
  });
}
