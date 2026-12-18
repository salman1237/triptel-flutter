import 'esim_verdict.dart';

/// FR-G06: what Home says about this phone and eSIM.
enum HomeEsimCard {
  /// Still checking: nothing shown yet (no layout jump to a wrong answer).
  hidden,
  supported,

  /// No eSIM on an Android phone: offer the Triptel eSIM adapter (FR-G07).
  notSupportedAdapter,

  /// No eSIM on iOS: the adapter is Android-only (it is set up with an
  /// Android SIM-manager app, Rules: eSIM adapter), so no adapter offer.
  notSupported,

  /// "We couldn't confirm" -- never shown as "not supported" (Rules).
  unknown,
}

/// FR-G06's rule, pure. A failed check reads as [HomeEsimCard.unknown].
HomeEsimCard homeEsimCard(
  EsimVerdict? verdict, {
  required bool loading,
  required bool isAndroid,
}) {
  if (loading) return HomeEsimCard.hidden;
  return switch (verdict?.kind) {
    EsimVerdictKind.supported => HomeEsimCard.supported,
    EsimVerdictKind.notSupported =>
      isAndroid ? HomeEsimCard.notSupportedAdapter : HomeEsimCard.notSupported,
    _ => HomeEsimCard.unknown,
  };
}
