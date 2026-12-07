import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:triptel/core/network/api_exception.dart';
import 'package:triptel/features/auth/application/auth_providers.dart';
import 'package:triptel/features/auth/application/auth_state.dart';
import 'package:triptel/features/auth/data/auth_api.dart';
import 'package:triptel/features/auth/data/models/auth_token.dart';
import 'package:triptel/features/auth/data/models/current_user.dart';
import 'package:triptel/features/auth/presentation/set_password_screen.dart';
import 'secure_storage_test_mock.dart';

class _FakeAuthApi implements AuthApi {
  _FakeAuthApi({this.error});
  final ApiException? error;

  @override
  Future<AuthToken> register({
    required String email,
    required String username,
    required String password,
    String? phone,
    String? fullName,
    String? referralCode,
  }) =>
      throw UnimplementedError();

  @override
  Future<AuthToken> login(
          {required String emailOrUsername, required String password}) =>
      throw UnimplementedError();

  @override
  Future<AuthToken> loginWithGoogle({required String credential}) =>
      throw UnimplementedError();

  @override
  Future<void> forgotPassword({required String email}) =>
      throw UnimplementedError();

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (error != null) throw error!;
  }

  @override
  Future<CurrentUser> fetchCurrentUser() => throw UnimplementedError();

  @override
  Future<void> updatePhone(String phone) => throw UnimplementedError();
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

Widget _testApp({AuthApi? authApi, bool signedInNoPending = false}) {
  final router = GoRouter(
    initialLocation: signedInNoPending ? '/account' : '/set-password',
    routes: [
      GoRoute(
        path: '/account',
        builder: (context, state) => TextButton(
            onPressed: () => context.push('/set-password'),
            child: const Text('account-placeholder')),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => const Text('forgot-placeholder'),
      ),
      GoRoute(
        path: '/set-password',
        builder: (context, state) => const SetPasswordScreen(),
      ),
      GoRoute(
          path: '/home',
          builder: (context, state) => const Text('home-placeholder')),
      GoRoute(
        path: '/my-esims',
        builder: (context, state) => const Text('my-esims-placeholder'),
      ),
    ],
  );

  return ProviderScope(
    overrides: [
      if (authApi != null) authApiProvider.overrideWithValue(authApi),
      if (signedInNoPending) authNotifierProvider.overrideWith(_SignedIn.new),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    installFakeSecureStorage();
  });

  testWidgets('submits and shows a success state with a Continue button',
      (tester) async {
    await tester.pumpWidget(_testApp(authApi: _FakeAuthApi()));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const ValueKey('set-password-current')), 'temp-pass');
    await tester.enterText(
        find.byKey(const ValueKey('set-password-new')), 'newpass123');
    await tester.tap(find.byKey(const ValueKey('set-password-submit')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('set-password-success')), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('home-placeholder'), findsOneWidget);
  });

  testWidgets('shows a client-side error for a short new password',
      (tester) async {
    await tester.pumpWidget(_testApp(authApi: _FakeAuthApi()));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const ValueKey('set-password-current')), 'temp-pass');
    await tester.enterText(
        find.byKey(const ValueKey('set-password-new')), 'short');
    await tester.tap(find.byKey(const ValueKey('set-password-submit')));
    await tester.pump();

    expect(find.text('Password must be at least 8 characters'), findsOneWidget);
    expect(find.byKey(const ValueKey('set-password-success')), findsNothing);
  });

  testWidgets('shows the real backend error (e.g. wrong current password)',
      (tester) async {
    await tester.pumpWidget(
      _testApp(
        authApi: _FakeAuthApi(
          error: const ApiException(
              statusCode: 400, message: 'Wrong current password'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const ValueKey('set-password-current')), 'wrong');
    await tester.enterText(
        find.byKey(const ValueKey('set-password-new')), 'newpass123');
    await tester.tap(find.byKey(const ValueKey('set-password-submit')));
    await tester.pumpAndSettle();

    expect(find.text('Wrong current password'), findsOneWidget);
    expect(find.byKey(const ValueKey('set-password-success')), findsNothing);
  });

  testWidgets(
    'the "Not now" link navigates to My eSIMs without requiring the password change (FR-105: never blocks it)',
    (tester) async {
      await tester.pumpWidget(_testApp(authApi: _FakeAuthApi()));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('set-password-skip')));
      await tester.pumpAndSettle();

      expect(find.text('my-esims-placeholder'), findsOneWidget);
    },
  );

  group('FR-R15: from Account, as a plain password change', () {
    Future<void> open(WidgetTester tester) async {
      await tester.pumpWidget(
          _testApp(authApi: _FakeAuthApi(), signedInNoPending: true));
      await tester.pumpAndSettle();
      await tester.tap(find.text('account-placeholder'));
      await tester.pumpAndSettle();
    }

    testWidgets('says "Change password", with no "Not now" skip',
        (tester) async {
      await open(tester);
      expect(find.text('Change password'), findsOneWidget);
      expect(find.text('Set your password'), findsNothing);
      expect(find.byKey(const ValueKey('set-password-skip')), findsNothing);
      expect(find.textContaining('buy eSIMs'), findsNothing);
    });

    testWidgets('Continue after success goes back to Account', (tester) async {
      await open(tester);
      await tester.enterText(
          find.byKey(const ValueKey('set-password-current')), 'old-pass');
      await tester.enterText(
          find.byKey(const ValueKey('set-password-new')), 'newpass123');
      await tester.tap(find.byKey(const ValueKey('set-password-submit')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('set-password-continue')));
      await tester.pumpAndSettle();
      expect(find.text('account-placeholder'), findsOneWidget);
      expect(find.text('home-placeholder'), findsNothing);
    });

    testWidgets('offers "Forgot your current password?"', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('set-password-forgot')));
      await tester.pumpAndSettle();
      expect(find.text('forgot-placeholder'), findsOneWidget);
    });
  });
}
