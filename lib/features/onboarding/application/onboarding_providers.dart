import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/shared_prefs_provider.dart';

const onboardingSeenKey = 'onboarding.seen';

/// FR-R04: whether the first-launch welcome has been shown (or skipped)
/// on this install. A local flag only -- nothing about it is sent anywhere.
class OnboardingSeenNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    final prefs = await ref.watch(sharedPreferencesProvider.future);
    return prefs.getBool(onboardingSeenKey) ?? false;
  }

  Future<void> markSeen() async {
    state = const AsyncData(true);
    final prefs = await ref.read(sharedPreferencesProvider.future);
    await prefs.setBool(onboardingSeenKey, true);
  }
}

final onboardingSeenProvider =
    AsyncNotifierProvider<OnboardingSeenNotifier, bool>(
        OnboardingSeenNotifier.new);
