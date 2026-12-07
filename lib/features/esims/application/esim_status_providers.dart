import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../bootstrap/application/bootstrap_providers.dart';
import '../data/esim_status_api.dart';
import '../data/models/esim_status.dart';
import '../data/models/topup_option.dart';
import '../../auth/application/auth_providers.dart';

final esimStatusApiProvider = Provider<EsimStatusApi>(
  (ref) => EsimStatusApiImpl(ref.watch(apiClientProvider)),
);

/// FR-403: one eSIM's status, keyed by id. Manual refresh (with its 30s
/// cooldown) is handled by the detail screen itself, not this provider --
/// `ref.invalidate` + re-await `.future` re-fetches the same way FR-402's
/// list does.
final esimStatusProvider =
    FutureProvider.family<EsimStatus, String>((ref, esimId) {
  ref.watch(sessionUserIdProvider);
  return ref.watch(esimStatusApiProvider).getStatus(esimId);
});

/// FR-407: an eSIM's available top-up packages, keyed by id.
final topupOptionsProvider =
    FutureProvider.family<List<TopupOption>, String>((ref, esimId) {
  ref.watch(sessionUserIdProvider);
  return ref.watch(esimStatusApiProvider).getTopupOptions(esimId);
});
