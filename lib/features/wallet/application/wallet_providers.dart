import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../bootstrap/application/bootstrap_providers.dart';
import '../data/models/ledger_entry.dart';
import '../data/models/wallet.dart';
import '../data/wallets_api.dart';
import '../../auth/application/auth_providers.dart';

final walletsApiProvider = Provider<WalletsApi>(
  (ref) => WalletsApiImpl(ref.watch(apiClientProvider)),
);

/// FR-601: the signed-in user's real wallets (DEFAULT/REWARD/COMMISSION).
final myWalletsProvider = FutureProvider<List<Wallet>>((ref) {
  ref.watch(sessionUserIdProvider);
  return ref.watch(walletsApiProvider).getMyWallets();
});

/// FR-R13: how many recent entries Transactions loads (API.md §5's
/// `limit`, no server maximum). The screen says so when it hits the cap.
const ledgerPageSize = 200;

/// FR-602 / FR-R13: the recent ledger across every wallet type. FR-R13's
/// type chips filter it client-side, so it's fetched once per visit.
final ledgerProvider = FutureProvider<List<LedgerEntry>>((ref) {
  ref.watch(sessionUserIdProvider);
  return ref.watch(walletsApiProvider).getLedger(limit: ledgerPageSize);
});
