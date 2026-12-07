import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../bootstrap/application/bootstrap_providers.dart';
import '../data/kyc_api.dart';
import '../data/models/kyc_status.dart';
import 'kyc_status_label.dart';
import '../../auth/application/auth_providers.dart';

final kycApiProvider = Provider<KycApi>(
  (ref) => KycApiImpl(ref.watch(apiClientProvider)),
);

/// FR-1001's Account screen shows this read-only; FR-1003's KycScreen
/// does the same read plus the submission flow.
final kycStatusProvider = FutureProvider<KycStatus>((ref) {
  ref.watch(sessionUserIdProvider);
  return ref.watch(kycApiProvider).getMe();
});

/// What the app shows: [kycStatusProvider] with [withAccountVerification]
/// applied once the profile is loaded (until then, `/kyc/me` alone).
final effectiveKycProvider = FutureProvider<KycStatus>((ref) async {
  final kyc = await ref.watch(kycStatusProvider.future);
  final user = ref.watch(currentUserProvider).valueOrNull;
  return withAccountVerification(kyc,
      accountVerified: user?.isKycVerified ?? false);
});
