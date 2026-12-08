/// FR-405: lifecycle banners for the four terminal `esim_status` values
/// (API.md section 7) that mean the profile can no longer be installed or
/// topped up. `null` for every other status (ALLOCATED/RELEASED/INSTALLED/
/// ACTIVE) -- those are all normal, in-progress states.
String? lifecycleBannerMessage(String esimStatus) => switch (esimStatus) {
      'SUSPENDED' =>
        'This eSIM has been suspended -- install and top-up are unavailable.',
      'REVOKED' =>
        'This eSIM has been revoked -- install and top-up are unavailable.',
      'CANCELLED' =>
        'This order was cancelled -- install and top-up are unavailable.',
      'EXPIRED' =>
        'This eSIM has expired -- install and top-up are unavailable.',
      _ => null,
    };

/// FR-405: "disable install and top-up" for those same four statuses.
bool installAndTopupDisabled(String esimStatus) =>
    lifecycleBannerMessage(esimStatus) != null;

const _terminal = {'SUSPENDED', 'REVOKED', 'CANCELLED', 'EXPIRED'};

/// The supplier's own terminal states (eSIM Access `esimStatus`, carried
/// as `/esims/{id}/status`'s `status.supplier_status`) in this app's
/// vocabulary. An eSIM cancelled/refunded in the supplier's console never
/// updates Triptel's own `esim_status` (it stays RELEASED), so without this
/// it would show "Upcoming" with a working Install button forever.
String? supplierTerminalStatus(String? supplierStatus) =>
    switch (supplierStatus) {
      'CANCEL' => 'CANCELLED',
      'REVOKED' => 'REVOKED',
      'SUSPENDED' => 'SUSPENDED',
      'USED_EXPIRED' || 'UNUSED_EXPIRED' => 'EXPIRED',
      _ => null,
    };

/// The status to act on: Triptel's own when it is already terminal, else
/// the supplier's terminal state when there is one, else Triptel's.
String effectiveEsimStatus(String esimStatus, String? supplierStatus) =>
    _terminal.contains(esimStatus)
        ? esimStatus
        : (supplierTerminalStatus(supplierStatus) ?? esimStatus);
