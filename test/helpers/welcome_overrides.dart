import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:triptel/features/onboarding/application/welcome_providers.dart';

/// FR-G02: tests that pump the whole app but aren't about the welcome start
/// past it (signed out, welcome already left this launch). Secure storage
/// has no platform behind it in widget tests, so the real launch read would
/// never resolve.
final List<Override> skipWelcome = [
  storedSessionAtLaunchProvider.overrideWith((ref) async => false),
  welcomeDismissedProvider.overrideWith((ref) => true),
];
