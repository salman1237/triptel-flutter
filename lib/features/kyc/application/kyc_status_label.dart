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
