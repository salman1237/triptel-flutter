import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/secure_store_provider.dart';

/// FR-G02: the traveller clip behind the welcome and the signed-out Account
/// header (DECISIONS 2026-12-18).
const welcomeVideoAsset = 'assets/videos/welcome.mp4';

/// FR-G02: whether a session token was stored when the app started. Read
/// once from secure storage (local, no network), before the router is shown
/// (BootstrapGate waits for it). If storage can't be read, the answer is
/// "yes": the welcome must never stand in front of a customer who may well
/// be signed in.
final storedSessionAtLaunchProvider = FutureProvider<bool>((ref) async {
  try {
    return await ref.read(secureStoreProvider).readToken() != null;
  } catch (_) {
    return true;
  }
});

/// FR-G02: set once the customer leaves the welcome (any button), so it
/// shows at most once per cold start. In memory only: the next cold start
/// shows it again while they're still signed out.
final welcomeDismissedProvider = StateProvider<bool>((ref) => false);

/// FR-G02's rule, pure so it's testable without a router: open on the
/// welcome only when no session was stored at launch, nobody has signed in
/// since, and it hasn't been left yet this launch. Unknown (still loading)
/// never shows it.
bool shouldShowWelcome({
  required bool? storedSessionAtLaunch,
  required bool signedInNow,
  required bool dismissed,
}) =>
    storedSessionAtLaunch == false && !signedInNow && !dismissed;
