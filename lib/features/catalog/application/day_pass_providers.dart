import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../bootstrap/application/bootstrap_providers.dart';
import '../data/day_pass_api.dart';
import '../data/models/day_pass_quote.dart';

final dayPassApiProvider =
    Provider<DayPassApi>((ref) => DayPassApiImpl(ref.watch(apiClientProvider)));

/// FR-F06b: one quote per (Day Pass row, days). autoDispose so a stepper
/// run doesn't keep 365 quotes; the screen debounces before asking.
final dayPassQuoteProvider = FutureProvider.autoDispose
    .family<DayPassQuote, ({String productId, int days})>(
  (ref, key) => ref.watch(dayPassApiProvider).quote(key.productId, key.days),
);

/// FR-F06b: the stepper's range (API.md: 1-365 days).
const dayPassMinDays = 1;
const dayPassMaxDays = 365;
