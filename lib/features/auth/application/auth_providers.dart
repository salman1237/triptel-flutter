import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/storage/secure_store_provider.dart';
import '../../bootstrap/application/bootstrap_providers.dart';
import '../data/auth_api.dart';
import '../data/google_auth_service.dart';
import '../data/models/auth_token.dart';
import '../data/models/current_user.dart';
import 'auth_state.dart';

final authApiProvider =
    Provider<AuthApi>((ref) => AuthApiImpl(ref.watch(apiClientProvider)));

/// FR-1002's Profile screen.
final currentUserProvider = FutureProvider<CurrentUser>((ref) {
  ref.watch(sessionUserIdProvider);
  return ref.watch(authApiProvider).fetchCurrentUser();
});

final googleAuthServiceProvider =
    Provider<GoogleAuthService>((ref) => GoogleAuthServiceImpl());

/// FR-101/102/105/107/108's session state.
class AuthNotifier extends AsyncNotifier<AuthState> {
  /// FR-107: a token already in secure storage (from a previous app run) is
  /// restored via `GET /auth/me`, which doesn't return `must_change_password`
  /// (API.md §2) — that flag is read from secure storage instead. A 401
  /// means the token no longer works, so it's cleared and the app falls
  /// back to signed-out; any other failure (e.g. network down) propagates
  /// as an `AsyncError`, which the UI already treats like unauthenticated.
  @override
  Future<AuthState> build() async {
    final secureStore = ref.watch(secureStoreProvider);
    final accessToken = await secureStore.readToken();
    if (accessToken == null) return const AuthUnauthenticated();

    try {
      final user = await ref.read(authApiProvider).fetchCurrentUser();
      final mustChangePassword = await secureStore.readMustChangePassword();
      return AuthAuthenticated(AuthToken(
        accessToken: accessToken,
        tokenType: 'bearer',
        role: user.role,
        userId: user.id,
        username: user.username,
        mustChangePassword: mustChangePassword,
      ));
    } on ApiException catch (e) {
      if (e.isUnauthorized) {
        await secureStore.clear();
        return const AuthUnauthenticated();
      }
      if (e.isSuspended) {
        await secureStore.clear();
        return const AuthSuspended();
      }
      rethrow;
    }
  }

  Future<void> register({
    required String email,
    required String username,
    required String password,
    String? phone,
    String? fullName,
    String? referralCode,
  }) async {
    final token = await ref.read(authApiProvider).register(
          email: email,
          username: username,
          password: password,
          phone: phone,
          fullName: fullName,
          referralCode: referralCode,
        );
    await ref.read(secureStoreProvider).saveToken(token.accessToken,
        mustChangePassword: token.mustChangePassword);
    state = AsyncData(AuthAuthenticated(token));
  }

  /// FR-109: on a 403 "Account suspended", there's no token to clear (login
  /// never issues one for a suspended account) but the state still flips to
  /// [AuthSuspended] so the UI routes to the dedicated screen instead of an
  /// inline error — swallowed here rather than rethrown, since the state
  /// change itself is what the caller should react to.
  Future<void> login(
      {required String emailOrUsername, required String password}) async {
    try {
      final token = await ref
          .read(authApiProvider)
          .login(emailOrUsername: emailOrUsername, password: password);
      await ref.read(secureStoreProvider).saveToken(token.accessToken,
          mustChangePassword: token.mustChangePassword);
      state = AsyncData(AuthAuthenticated(token));
    } on ApiException catch (e) {
      if (e.isSuspended) {
        state = const AsyncData(AuthSuspended());
        return;
      }
      rethrow;
    }
  }

  /// `credential` is the Google ID token obtained with `serverClientId`.
  /// Google sign-ups carry no referral code — FR-802 (claim a referrer
  /// after the fact) is the intended follow-up, not built yet.
  Future<void> loginWithGoogle({required String credential}) async {
    try {
      final token = await ref
          .read(authApiProvider)
          .loginWithGoogle(credential: credential);
      await ref.read(secureStoreProvider).saveToken(token.accessToken,
          mustChangePassword: token.mustChangePassword);
      state = AsyncData(AuthAuthenticated(token));
    } on ApiException catch (e) {
      if (e.isSuspended) {
        state = const AsyncData(AuthSuspended());
        return;
      }
      rethrow;
    }
  }

  /// FR-105: clears `must_change_password` both server-side (via the API
  /// call succeeding) and in local state/storage, without starting a new
  /// session — the user stays signed in with the same access token.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await ref.read(authApiProvider).changePassword(
        currentPassword: currentPassword, newPassword: newPassword);

    final current = state.value;
    if (current is AuthAuthenticated) {
      final updatedToken = current.token.copyWith(mustChangePassword: false);
      await ref
          .read(secureStoreProvider)
          .saveToken(updatedToken.accessToken, mustChangePassword: false);
      state = AsyncData(AuthAuthenticated(updatedToken));
    }
  }

  Future<void> logout() async {
    await ref.read(secureStoreProvider).clear();
    state = const AsyncData(AuthUnauthenticated());
  }
}

final authNotifierProvider =
    AsyncNotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);

/// The signed-in user's id, or null. Every provider holding one user's data
/// watches this, so signing out and back in as someone else refetches
/// instead of showing the previous account's name, balance or eSIMs. A
/// password change keeps the same id, so it triggers no refetch.
final sessionUserIdProvider = Provider<String?>((ref) {
  final state = ref.watch(authNotifierProvider).valueOrNull;
  return state is AuthAuthenticated ? state.token.userId : null;
});
