import 'kyc_document_type.dart';

/// `GET /kyc/me` response (API.md §11). `status` is null until a
/// submission exists.
class KycStatus {
  const KycStatus({
    required this.submitted,
    this.status,
    this.rejectionReason,
    this.submittedAt,
    this.documentType,
  });

  final bool submitted;
  final String? status; // PENDING | APPROVED | REJECTED
  final String? rejectionReason;
  final DateTime? submittedAt;

  /// FR-F15b: the document the submission was made with (older ones read
  /// back as NID); null when nothing was submitted.
  final KycDocumentType? documentType;

  factory KycStatus.fromJson(Map<String, dynamic> json) => KycStatus(
        submitted: json['submitted'] as bool,
        status: json['status'] as String?,
        rejectionReason: json['rejection_reason'] as String?,
        submittedAt: json['submitted_at'] == null
            ? null
            : DateTime.parse(json['submitted_at'] as String),
        documentType: KycDocumentType.fromWire(json['document_type']),
      );
}
