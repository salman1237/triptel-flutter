import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../application/kyc_image_picker.dart';
import '../application/kyc_providers.dart';
import '../application/kyc_status_label.dart';
import '../data/models/kyc_document_type.dart';
import '../data/models/kyc_status.dart';

/// FR-1003 / FR-R16 (screenbook p14): identity verification.
///
/// Not submitted: an intro -- "Verify your identity (KYC)", what it's for
/// (withdrawals need it: backend `withdrawal_svc.eligibility`), the real
/// FR-1003 steps (ID type + number (FR-F15b), front photo, back photo
/// optional, review --
/// no selfie, the backend doesn't take one), "Start Verification".
/// PENDING / APPROVED / REJECTED: a status view; PENDING and REJECTED can
/// (re)submit, since resubmitting resets to PENDING server-side (API.md §11).
/// The form itself (FR-1003) is unchanged behind "Start Verification".
class KycScreen extends ConsumerStatefulWidget {
  const KycScreen({super.key});

  @override
  ConsumerState<KycScreen> createState() => _KycScreenState();
}

class _KycScreenState extends ConsumerState<KycScreen> {
  bool _formOpen = false;

  @override
  Widget build(BuildContext context) {
    final statusAsync = ref.watch(effectiveKycProvider);
    void openForm() => setState(() => _formOpen = true);

    // Back (system or app bar) closes the form first, back to the intro or
    // status view, rather than leaving the screen.
    return PopScope(
      canPop: !_formOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _formOpen = false);
      },
      child: TriptelScaffold(
        key: const ValueKey('kyc-screen'),
        appBar: AppBar(
          centerTitle: true,
          title: Text('Identity Verification', style: AppTypography.headline()),
        ),
        body: switch (statusAsync) {
          AsyncData(:final value)
              when value.submitted && value.status == 'APPROVED' =>
            _StatusView(status: value),
          // FR-F15b: a resubmission starts on the type sent last time
          // (e.g. a rejected passport), never silently back on NID.
          AsyncData(:final value) when _formOpen => _KycForm(
              initialType: value.documentType,
              onSubmitted: () => setState(() => _formOpen = false),
            ),
          AsyncData(:final value) when !value.submitted =>
            _Intro(onStart: openForm),
          AsyncData(:final value) =>
            _StatusView(status: value, onResubmit: openForm),
          AsyncError() => Center(
              child: ErrorState(
                message: "We couldn't load your identity verification status.",
                onRetry: () => ref.invalidate(kycStatusProvider),
              ),
            ),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }
}

/// The real FR-1003 steps, in order.
const kycSteps = [
  (icon: Icons.badge_outlined, label: 'Choose your ID and enter its number'),
  (icon: Icons.photo_camera_outlined, label: 'Photo of the front of your ID'),
  (icon: Icons.flip_outlined, label: 'Photo of the back (optional)'),
  (icon: Icons.fact_check_outlined, label: 'Review by our team'),
];

class _Intro extends StatelessWidget {
  const _Intro({required this.onStart});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        const Center(
          child: SpotIllustration(
            icon: Icons.verified_user,
            accent: AppColors.success,
            secondaryIcon: Icons.smartphone,
          ),
        ),
        const SizedBox(height: 16),
        Text('Verify your identity (KYC)',
            key: const ValueKey('kyc-intro-title'),
            textAlign: TextAlign.center,
            style: AppTypography.title()),
        const SizedBox(height: 8),
        Text(
          'Verify once with your National ID to withdraw your wallet '
          'balance to a bank or mobile account.',
          textAlign: TextAlign.center,
          style: AppTypography.body(color: AppColors.inkMuted),
        ),
        const SizedBox(height: 20),
        Container(
          key: const ValueKey('kyc-steps'),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.card),
            boxShadow: const [appCardShadow],
          ),
          child: Column(
            children: [
              for (var i = 0; i < kycSteps.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      TintedIcon(
                          icon: kycSteps[i].icon,
                          accent: AppColors.success,
                          size: 36),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(kycSteps[i].label,
                            style: AppTypography.label()),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        PillButton(
          key: const ValueKey('kyc-start-button'),
          label: 'Start Verification',
          onPressed: onStart,
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_outline,
                size: 16, color: AppColors.successInk),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'Your documents are sent encrypted.',
                textAlign: TextAlign.center,
                style: AppTypography.caption(color: AppColors.inkMuted),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// PENDING / APPROVED / REJECTED (and any other real status string).
class _StatusView extends StatelessWidget {
  const _StatusView({required this.status, this.onResubmit});

  final KycStatus status;
  final VoidCallback? onResubmit;

  @override
  Widget build(BuildContext context) {
    final chip = kycStatusLabel(status);
    final (icon, accent, title, body) = switch (status.status) {
      'APPROVED' => (
          Icons.verified_user,
          AppColors.success,
          'Your identity is verified',
          'Withdrawals to a bank or mobile account are unlocked for you.',
        ),
      'REJECTED' => (
          Icons.gpp_bad_outlined,
          AppColors.danger,
          "Your verification wasn't approved",
          'Check the reason below and submit again.',
        ),
      _ => (
          Icons.hourglass_top_rounded,
          AppColors.warning,
          "We're reviewing your documents",
          "We'll update this status once our team has checked them.",
        ),
    };
    final submittedAt = status.submittedAt;

    return Column(
      key: ValueKey('kyc-status-${status.status}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        Center(child: SpotIllustration(icon: icon, accent: accent)),
        const SizedBox(height: 16),
        Center(
          child: StatusChip(
              key: const ValueKey('kyc-status-label'),
              label: chip.label,
              tone: chip.tone),
        ),
        const SizedBox(height: 12),
        Text(title, textAlign: TextAlign.center, style: AppTypography.title()),
        const SizedBox(height: 8),
        Text(body,
            textAlign: TextAlign.center,
            style: AppTypography.body(color: AppColors.inkMuted)),
        if (status.documentType != null) ...[
          const SizedBox(height: 8),
          Text(
            'Document: ${status.documentType!.label}',
            key: const ValueKey('kyc-document-type'),
            textAlign: TextAlign.center,
            style: AppTypography.label(),
          ),
        ],
        if (submittedAt != null) ...[
          const SizedBox(height: 8),
          Text(
            'Submitted ${DateFormat.yMMMd().format(submittedAt.toLocal())}',
            key: const ValueKey('kyc-submitted-at'),
            textAlign: TextAlign.center,
            style: AppTypography.caption(color: AppColors.inkMuted),
          ),
        ],
        if (status.status == 'REJECTED' &&
            (status.rejectionReason?.isNotEmpty ?? false)) ...[
          const SizedBox(height: 16),
          InfoBox(
            key: const ValueKey('kyc-rejection-reason'),
            icon: Icons.error_outline,
            text: status.rejectionReason!,
          ),
        ],
        if (onResubmit != null) ...[
          const SizedBox(height: 24),
          PillButton(
            key: const ValueKey('kyc-resubmit-button'),
            label: status.status == 'REJECTED'
                ? 'Try again'
                : 'Submit new documents',
            variant: status.status == 'REJECTED'
                ? PillButtonVariant.primary
                : PillButtonVariant.text,
            onPressed: onResubmit,
          ),
        ],
      ],
    );
  }
}

class _KycForm extends ConsumerStatefulWidget {
  const _KycForm({required this.onSubmitted, this.initialType});

  final VoidCallback onSubmitted;

  /// FR-F15b: the type of the last submission, if any.
  final KycDocumentType? initialType;

  @override
  ConsumerState<_KycForm> createState() => _KycFormState();
}

class _KycFormState extends ConsumerState<_KycForm> {
  final _nidController = TextEditingController();
  String? _frontPath;
  String? _backPath;
  bool _submitting = false;

  /// FR-F15b: which document this is (sent as `document_type`).
  late KycDocumentType _type = widget.initialType ?? KycDocumentType.nid;

  @override
  void dispose() {
    _nidController.dispose();
    super.dispose();
  }

  Future<void> _pickFront() async {
    final path = await ref.read(kycImagePickerProvider)();
    if (path != null) setState(() => _frontPath = path);
  }

  Future<void> _pickBack() async {
    final path = await ref.read(kycImagePickerProvider)();
    if (path != null) setState(() => _backPath = path);
  }

  Future<void> _submit() async {
    if (_nidController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Enter your ${_type.numberNoun}.')));
      return;
    }
    if (_frontPath == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Add a front photo of your ${_type.noun}.')));
      return;
    }

    setState(() => _submitting = true);
    try {
      await ref.read(kycApiProvider).submit(
            nidNumber: _nidController.text.trim(),
            documentFrontPath: _frontPath!,
            documentBackPath: _backPath,
            documentType: _type,
          );
      if (!mounted) return;
      ref.invalidate(kycStatusProvider);
      widget.onSubmitted();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Submitted for review.')));
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } on FileSystemException {
      // FR-F15: a chosen photo that no longer exists on the phone.
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:
              Text("We couldn't read that photo. Please choose it again.")));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Your ID document', style: AppTypography.headline()),
        const SizedBox(height: 4),
        Text(
          'Choose the document, enter its number and add clear photos.',
          style: AppTypography.body(color: AppColors.inkMuted),
        ),
        const SizedBox(height: 16),
        Text('Document type', style: AppTypography.label()),
        const SizedBox(height: 8),
        // FR-F15b: the five types the backend accepts (FR-M03).
        Wrap(
          key: const ValueKey('kyc-doc-type'),
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in KycDocumentType.values)
              ChoiceChip(
                key: ValueKey('kyc-doc-type-${t.wire}'),
                label: Text(t.label),
                selected: _type == t,
                showCheckmark: false,
                selectedColor: AppColors.primary,
                backgroundColor: AppColors.surface,
                side: BorderSide(
                    color: _type == t ? AppColors.primary : AppColors.line),
                labelStyle: AppTypography.label(
                    color: _type == t ? AppColors.surface : AppColors.ink),
                shape: const StadiumBorder(),
                onSelected: (_) => setState(() => _type = t),
              ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          key: const ValueKey('kyc-nid-field'),
          controller: _nidController,
          decoration: InputDecoration(labelText: _type.numberLabel),
        ),
        const SizedBox(height: 12),
        _DocPhotoSlot(
          side: 'front',
          emptyLabel: 'Add front photo',
          addedLabel: 'Front photo added',
          path: _frontPath,
          onPick: _pickFront,
          onRemove: () => setState(() => _frontPath = null),
        ),
        const SizedBox(height: 12),
        _DocPhotoSlot(
          side: 'back',
          emptyLabel: 'Add back photo (optional)',
          addedLabel: 'Back photo added',
          path: _backPath,
          onPick: _pickBack,
          onRemove: () => setState(() => _backPath = null),
        ),
        const SizedBox(height: 16),
        PillButton(
          key: const ValueKey('kyc-submit-button'),
          label: _submitting ? 'Submitting...' : 'Submit for review',
          onPressed: _submitting ? null : _submit,
        ),
      ],
    );
  }
}

/// FR-F15: one ID photo -- an inviting empty tile, or a thumbnail of the
/// chosen photo with Replace and Remove, so the customer can check it's
/// sharp and the right side before submitting. Keys keep FR-R16's
/// `kyc-<side>-photo-button` for the tap that picks.
class _DocPhotoSlot extends StatelessWidget {
  const _DocPhotoSlot({
    required this.side,
    required this.emptyLabel,
    required this.addedLabel,
    required this.path,
    required this.onPick,
    required this.onRemove,
  });

  final String side;
  final String emptyLabel;
  final String addedLabel;
  final String? path;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final chosen = path;
    final radius = BorderRadius.circular(AppRadius.card);
    if (chosen == null) {
      return Material(
        color: AppColors.surface,
        borderRadius: radius,
        child: InkWell(
          key: ValueKey('kyc-$side-photo-button'),
          borderRadius: radius,
          onTap: onPick,
          child: Container(
            height: 120,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: AppColors.lilac200, width: 1.5),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const TintedIcon(
                    icon: Icons.add_a_photo_outlined,
                    accent: AppColors.primary,
                    size: 44),
                const SizedBox(height: 8),
                Text(emptyLabel,
                    style: AppTypography.label(color: AppColors.primary)),
              ],
            ),
          ),
        ),
      );
    }
    return Container(
      key: ValueKey('kyc-$side-photo-preview'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: radius,
        boxShadow: const [appCardShadow],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.card - 8),
            child: InkWell(
              key: ValueKey('kyc-$side-photo-button'),
              onTap: onPick,
              child: Image.file(
                File(chosen),
                key: ValueKey('kyc-$side-photo-thumb'),
                height: 150,
                fit: BoxFit.cover,
                semanticLabel: addedLabel,
                // The file went away (cleared cache, moved): say so, so the
                // customer picks again instead of submitting a dead path.
                errorBuilder: (_, __, ___) => Container(
                  key: ValueKey('kyc-$side-photo-unavailable'),
                  height: 150,
                  color: AppColors.lilac50,
                  alignment: Alignment.center,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.broken_image_outlined,
                          color: AppColors.dangerInk, size: 36),
                      const SizedBox(height: 6),
                      Text('Photo unavailable, choose again',
                          style: AppTypography.caption(
                              color: AppColors.dangerInk)),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.check_circle_rounded,
                  size: 18, color: AppColors.success),
              const SizedBox(width: 6),
              Expanded(
                child: Text(addedLabel, style: AppTypography.label()),
              ),
              TextButton.icon(
                key: ValueKey('kyc-$side-photo-replace'),
                onPressed: onPick,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Replace'),
              ),
              IconButton(
                key: ValueKey('kyc-$side-photo-remove'),
                tooltip: 'Remove photo',
                onPressed: onRemove,
                icon: const Icon(Icons.delete_outline_rounded,
                    color: AppColors.danger),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
