import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:triptel/core/network/api_exception.dart';
import 'package:triptel/core/widgets/widgets.dart';
import 'package:triptel/features/account/data/account_deletion_api.dart';
import 'package:triptel/features/account/presentation/delete_account_screen.dart';
import 'package:triptel/features/auth/application/auth_providers.dart';
import 'package:triptel/features/auth/application/auth_state.dart';
import 'package:triptel/features/auth/data/models/auth_token.dart';

import '../auth/secure_storage_test_mock.dart';

/// FR-G19: Account -> Delete account (Google Play requires in-app account
/// deletion). Backend rules: FR-U01 in the web repo.

class _FakeApi implements AccountDeletionApi {
  _FakeApi(this.result, {this.deleteError});

  DeletionCheck result;
  ApiException? deleteError;
  final deletes = <(String, String?)>[];
  int checks = 0;

  @override
  Future<DeletionCheck> check() async {
    checks++;
    return result;
  }

  @override
  Future<void> delete({required String confirm, String? password}) async {
    deletes.add((confirm, password));
    final e = deleteError;
    if (e != null) throw e;
  }
}

class _SignedIn extends AuthNotifier {
  @override
  Future<AuthState> build() async => const AuthAuthenticated(AuthToken(
        accessToken: 'jwt',
        tokenType: 'bearer',
        role: 'USER',
        userId: 'u-1',
        username: 'alice',
        mustChangePassword: false,
      ));
}

const _canDelete =
    DeletionCheck(canDelete: true, blockers: [], requiresPassword: true);

Future<ProviderContainer> _pump(WidgetTester tester, _FakeApi api) async {
  final router = GoRouter(initialLocation: '/account/delete', routes: [
    GoRoute(
        path: '/account/delete',
        builder: (_, __) => const DeleteAccountScreen()),
    GoRoute(
        path: '/home',
        builder: (_, __) => const Text('home', key: ValueKey('home-page'))),
  ]);
  final container = ProviderContainer(overrides: [
    accountDeletionApiProvider.overrideWithValue(api),
    authNotifierProvider.overrideWith(_SignedIn.new),
  ]);
  addTearDown(container.dispose);
  await container.read(authNotifierProvider.future);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(routerConfig: router),
  ));
  await tester.pumpAndSettle();
  return container;
}

Finder get _button => find.byKey(const ValueKey('delete-account-button'));

bool _enabled(WidgetTester tester) =>
    tester.widget<PillButton>(_button).onPressed != null;

void main() {
  setUp(installFakeSecureStorage);

  testWidgets(
      'needs the password and DELETE, then deletes, signs out and goes Home',
      (tester) async {
    final api = _FakeApi(_canDelete);
    final container = await _pump(tester, api);
    expect(find.textContaining('Kept, without your contact details'),
        findsOneWidget);
    await tester.ensureVisible(_button);
    expect(_enabled(tester), isFalse);

    await tester.enterText(
        find.byKey(const ValueKey('delete-account-confirm')), 'delete');
    await tester.pump();
    expect(_enabled(tester), isFalse, reason: 'password still missing');
    await tester.enterText(
        find.byKey(const ValueKey('delete-account-password')), 'secret-pw');
    await tester.pump();
    expect(_enabled(tester), isTrue);

    await tester.ensureVisible(_button);
    await tester.tap(_button);
    await tester.pumpAndSettle();
    expect(api.deletes, [('delete', 'secret-pw')]);
    expect(
        container.read(authNotifierProvider).value, isA<AuthUnauthenticated>());
    expect(find.byKey(const ValueKey('home-page')), findsOneWidget);
  });

  testWidgets('a Google account confirms with the word alone', (tester) async {
    final api = _FakeApi(const DeletionCheck(
        canDelete: true, blockers: [], requiresPassword: false));
    await _pump(tester, api);
    expect(find.byKey(const ValueKey('delete-account-password')), findsNothing);
    await tester.enterText(
        find.byKey(const ValueKey('delete-account-confirm')), 'DELETE');
    await tester.pump();
    await tester.ensureVisible(_button);
    await tester.tap(_button);
    await tester.pumpAndSettle();
    expect(api.deletes, [('DELETE', null)]);
  });

  testWidgets('blockers are shown and there is nothing to press',
      (tester) async {
    final api = _FakeApi(const DeletionCheck(
      canDelete: false,
      requiresPassword: true,
      blockers: [
        DeletionBlocker(
            code: 'WALLET_BALANCE',
            message: 'Your wallet still has money in it.'),
      ],
    ));
    await _pump(tester, api);
    expect(
        find.byKey(const ValueKey('delete-account-blocked')), findsOneWidget);
    expect(find.text('Your wallet still has money in it.'), findsOneWidget);
    expect(_button, findsNothing);
  });

  testWidgets('a wrong password shows the server message and stays signed in',
      (tester) async {
    final api = _FakeApi(_canDelete,
        deleteError: const ApiException(
            statusCode: 400, message: 'Your password is not correct'));
    final container = await _pump(tester, api);
    await tester.enterText(
        find.byKey(const ValueKey('delete-account-password')), 'wrong');
    await tester.enterText(
        find.byKey(const ValueKey('delete-account-confirm')), 'DELETE');
    await tester.pump();
    await tester.ensureVisible(_button);
    await tester.tap(_button);
    await tester.pumpAndSettle();
    expect(find.text('Your password is not correct'), findsOneWidget);
    expect(
        container.read(authNotifierProvider).value, isA<AuthAuthenticated>());
  });

  testWidgets('if something now blocks it (409), the blockers are reloaded',
      (tester) async {
    final api = _FakeApi(_canDelete,
        deleteError: const ApiException(statusCode: 409, message: 'blocked'));
    await _pump(tester, api);
    await tester.enterText(
        find.byKey(const ValueKey('delete-account-password')), 'pw');
    await tester.enterText(
        find.byKey(const ValueKey('delete-account-confirm')), 'DELETE');
    await tester.pump();
    api.result = const DeletionCheck(
      canDelete: false,
      requiresPassword: true,
      blockers: [
        DeletionBlocker(
            code: 'ORDER_IN_PROGRESS', message: 'An order is still running.'),
      ],
    );
    await tester.ensureVisible(_button);
    await tester.tap(_button);
    await tester.pumpAndSettle();
    expect(api.checks, 2);
    expect(find.text('An order is still running.'), findsOneWidget);
  });
}
