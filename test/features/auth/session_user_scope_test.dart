import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/features/auth/application/auth_providers.dart';
import 'package:triptel/features/auth/application/auth_state.dart';
import 'package:triptel/features/auth/data/auth_api.dart';
import 'package:triptel/features/auth/data/models/auth_token.dart';
import 'package:triptel/features/auth/data/models/current_user.dart';
import 'package:triptel/features/esims/application/esim_status_providers.dart';
import 'package:triptel/features/esims/application/my_esims_providers.dart';
import 'package:triptel/features/esims/data/esim_status_api.dart';
import 'package:triptel/features/esims/data/my_esims_api.dart';
import 'package:triptel/features/kyc/application/kyc_providers.dart';
import 'package:triptel/features/kyc/data/kyc_api.dart';
import 'package:triptel/features/referrals/application/referrals_providers.dart';
import 'package:triptel/features/referrals/data/referrals_api.dart';
import 'package:triptel/features/support/application/support_providers.dart';
import 'package:triptel/features/support/data/support_api.dart';
import 'package:triptel/features/wallet/application/wallet_providers.dart';
import 'package:triptel/features/wallet/data/wallets_api.dart';
import 'package:triptel/features/withdrawals/application/withdrawals_providers.dart';
import 'package:triptel/features/withdrawals/data/withdrawals_api.dart';

AuthToken _token(String id) => AuthToken(
      accessToken: 'jwt-$id',
      tokenType: 'bearer',
      role: 'USER',
      userId: id,
      username: id,
      mustChangePassword: false,
    );

class _SwitchableAuth extends AuthNotifier {
  @override
  Future<AuthState> build() async => AuthAuthenticated(_token('a'));

  void signInAs(String id) => state = AsyncData(AuthAuthenticated(_token(id)));
  void signOut() => state = const AsyncData(AuthUnauthenticated());
  void passwordChanged() {
    final s = state.value! as AuthAuthenticated;
    state = AsyncData(
        AuthAuthenticated(s.token.copyWith(mustChangePassword: false)));
  }
}

/// Answers /auth/me as whoever the server thinks is signed in.
class _ServerAuthApi implements AuthApi {
  String who = 'a';
  int calls = 0;

  @override
  Future<CurrentUser> fetchCurrentUser() async {
    calls++;
    return CurrentUser(
        id: who,
        email: '$who@example.com',
        username: who,
        role: 'USER',
        status: 'ACTIVE');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

/// Every API call is counted (by name), then fails: the provider lands in
/// AsyncError, which is fine -- what's tested is whether it fetched again.
final _calls = <String, int>{};

Object? _count(Invocation i) {
  final name = i.memberName.toString();
  _calls[name] = (_calls[name] ?? 0) + 1;
  throw UnimplementedError(name);
}

class _Kyc implements KycApi {
  @override
  dynamic noSuchMethod(Invocation i) => _count(i);
}

class _Wallets implements WalletsApi {
  @override
  dynamic noSuchMethod(Invocation i) => _count(i);
}

class _MyEsims implements MyEsimsApi {
  @override
  dynamic noSuchMethod(Invocation i) => _count(i);
}

class _EsimStatus implements EsimStatusApi {
  @override
  dynamic noSuchMethod(Invocation i) => _count(i);
}

class _Referrals implements ReferralsApi {
  @override
  dynamic noSuchMethod(Invocation i) => _count(i);
}

class _Support implements SupportApi {
  @override
  dynamic noSuchMethod(Invocation i) => _count(i);
}

class _Withdrawals implements WithdrawalsApi {
  @override
  dynamic noSuchMethod(Invocation i) => _count(i);
}

/// Every provider holding one signed-in user's data (DECISIONS 2026-12-07
/// FR-R15). A new per-user provider belongs in this table.
final _userScoped = <String, ProviderListenable<AsyncValue<Object?>>>{
  'kycStatus': kycStatusProvider,
  'myWallets': myWalletsProvider,
  'ledger': ledgerProvider,
  'myEsims': myEsimsProvider,
  'esimStatus(e1)': esimStatusProvider('e1'),
  'topupOptions(e1)': topupOptionsProvider('e1'),
  'referralSummary': referralSummaryProvider,
  'supportTickets': supportTicketsProvider,
  'supportTicket(t1)': supportTicketProvider('t1'),
  'payoutAccounts': payoutAccountsProvider,
  'withdrawalConfig': withdrawalConfigProvider,
  'withdrawals': withdrawalsProvider,
  'withdrawal(w1)': withdrawalProvider('w1'),
};

void main() {
  group('user-scoped providers refetch for a different user', () {
    for (final entry in _userScoped.entries) {
      test(entry.key, () async {
        _calls.clear();
        final c = ProviderContainer(overrides: [
          authNotifierProvider.overrideWith(_SwitchableAuth.new),
          kycApiProvider.overrideWithValue(_Kyc()),
          walletsApiProvider.overrideWithValue(_Wallets()),
          myEsimsApiProvider.overrideWithValue(_MyEsims()),
          esimStatusApiProvider.overrideWithValue(_EsimStatus()),
          referralsApiProvider.overrideWithValue(_Referrals()),
          supportApiProvider.overrideWithValue(_Support()),
          withdrawalsApiProvider.overrideWithValue(_Withdrawals()),
        ]);
        addTearDown(c.dispose);
        await c.read(authNotifierProvider.future);
        c.listen(entry.value, (_, __) {});
        await Future<void>.delayed(Duration.zero);
        final first = _calls.values.fold(0, (a, b) => a + b);
        expect(first, 1);

        (c.read(authNotifierProvider.notifier) as _SwitchableAuth)
            .signInAs('b');
        c.read(entry.value); // flush the rebuild
        await Future<void>.delayed(Duration.zero);
        expect(_calls.values.fold(0, (a, b) => a + b), 2,
            reason: "${entry.key} kept user a's data for user b");
      });
    }
  });

  late ProviderContainer c;
  late _ServerAuthApi api;

  setUp(() {
    api = _ServerAuthApi();
    c = ProviderContainer(overrides: [
      authNotifierProvider.overrideWith(_SwitchableAuth.new),
      authApiProvider.overrideWithValue(api),
    ]);
    addTearDown(c.dispose);
  });

  test('signing out and in as someone else refetches the profile', () async {
    c.listen(currentUserProvider, (_, __) {});
    await c.read(authNotifierProvider.future);
    expect((await c.read(currentUserProvider.future)).id, 'a');

    api.who = 'b';
    final auth = c.read(authNotifierProvider.notifier) as _SwitchableAuth;
    auth.signOut();
    auth.signInAs('b');
    expect((await c.read(currentUserProvider.future)).id, 'b');
  });

  test('a password change (same user) does not refetch', () async {
    c.listen(currentUserProvider, (_, __) {});
    await c.read(authNotifierProvider.future);
    await c.read(currentUserProvider.future);
    final before = api.calls;
    (c.read(authNotifierProvider.notifier) as _SwitchableAuth)
        .passwordChanged();
    await c.read(currentUserProvider.future);
    expect(api.calls, before);
  });
}
