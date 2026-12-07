import '../../../core/widgets/status_chip.dart';
import '../data/models/kyc_status.dart';

/// FR-1001 / FR-R15: the Identity Verification row's chip label and tone.
({String label, StatusTone tone}) kycStatusLabel(KycStatus status) {
  if (!status.submitted) {
    return (label: 'Not verified', tone: StatusTone.danger);
  }
  return switch (status.status) {
    'APPROVED' => (label: 'Verified', tone: StatusTone.success),
    'REJECTED' => (label: 'Rejected', tone: StatusTone.danger),
    'PENDING' => (label: 'Pending', tone: StatusTone.warning),
    _ => (label: status.status ?? 'Unknown', tone: StatusTone.warning),
  };
}

/// An account the backend already marks verified (`is_kyc_verified`, e.g.
/// set by an admin with no submission) is verified, whatever `/kyc/me`
/// says -- the same rule withdrawal eligibility uses (backend
/// `withdrawal_svc.eligibility`).
KycStatus withAccountVerification(KycStatus status,
    {required bool accountVerified}) {
  if (!accountVerified || (status.submitted && status.status == 'APPROVED')) {
    return status;
  }
  return KycStatus(
      submitted: true, status: 'APPROVED', submittedAt: status.submittedAt);
}
