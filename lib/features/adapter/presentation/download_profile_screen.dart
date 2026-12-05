import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../application/activation_code.dart';
import '../application/ccid_providers.dart';
import '../application/profile_download.dart';
import '../data/keep_awake.dart';

enum _Phase { confirming, downloading, done }

/// FR-L917: download a profile via SGP.22 ES9+/ES10b from an
/// [ActivationCode] already parsed by FR-L902/L901. An explicit
/// "uses up the activation code" confirm step first
/// (`docs/Rules.md`), then a live progress screen (kept awake) with a
/// cancel option only before the point of no return, then the real
/// final outcome through [mapDownloadError]'s plain-language table.
class DownloadProfileScreen extends ConsumerStatefulWidget {
  const DownloadProfileScreen({
    super.key,
    required this.deviceId,
    required this.code,
  });

  final int deviceId;
  final ActivationCode code;

  @override
  ConsumerState<DownloadProfileScreen> createState() =>
      _DownloadProfileScreenState();
}

class _DownloadProfileScreenState extends ConsumerState<DownloadProfileScreen> {
  _Phase _phase = _Phase.confirming;
  ProfileDownloadState _state = ProfileDownloadState.connecting;
  ProfileDownloadResult? _result;
  final _confirmationCodeController = TextEditingController();
  StreamSubscription<String>? _progressSubscription;
  bool _cancelRequested = false;
  // Riverpod's `ref` can't be used inside `dispose()` (the widget is
  // already unmounting by then) -- captured eagerly in `initState()`
  // instead (not a lazy `late final` initializer: if `dispose()` were
  // the very first access, the read would happen too late, right back
  // into the same crash).
  late final KeepAwake _keepAwake;

  @override
  void initState() {
    super.initState();
    _keepAwake = ref.read(keepAwakeProvider);
  }

  @override
  void dispose() {
    _progressSubscription?.cancel();
    _confirmationCodeController.dispose();
    _keepAwake.disable();
    super.dispose();
  }

  Future<void> _startDownload() async {
    setState(() {
      _phase = _Phase.downloading;
      _state = ProfileDownloadState.connecting;
    });
    await _keepAwake.enable();

    final channel = ref.read(ccidChannelProvider);
    _progressSubscription = channel.watchDownloadProgress().listen((raw) {
      if (!mounted) return;
      setState(() => _state = parseProfileDownloadState(raw));
    });

    final confirmationCode = _confirmationCodeController.text.trim();
    final raw = await channel.downloadProfile(
      widget.deviceId,
      widget.code.smdpAddress,
      widget.code.matchingId,
      confirmationCode.isEmpty ? null : confirmationCode,
    );

    // Deliberately not awaited: `cancel()` on this broadcast stream's
    // subscription never resolves its own Future until the underlying
    // `EventChannel` stream itself completes -- which it never does
    // (same as every other long-lived broadcast stream in this app,
    // e.g. `watchReaders()`). Awaiting it here would hang this whole
    // continuation forever, right after a real download finished.
    // ignore: unawaited_futures
    _progressSubscription?.cancel();
    _progressSubscription = null;
    if (!mounted) return;
    await _keepAwake.disable();
    setState(() {
      _phase = _Phase.done;
      _result = ProfileDownloadResult.fromRaw(raw);
    });
  }

  Future<void> _cancel() async {
    setState(() => _cancelRequested = true);
    await ref.read(ccidChannelProvider).cancelDownload();
  }

  @override
  Widget build(BuildContext context) => TriptelScaffold(
        key: const ValueKey('download-profile-screen'),
        appBar: AppBar(title: const Text('Download profile')),
        body: switch (_phase) {
          _Phase.confirming => _ConfirmStep(
              code: widget.code,
              confirmationCodeController: _confirmationCodeController,
              onConfirm: _startDownload,
            ),
          _Phase.downloading => _ProgressStep(
              state: _state,
              cancelRequested: _cancelRequested,
              onCancel: _cancel,
            ),
          _Phase.done => _DoneStep(result: _result!),
        },
      );
}

class _ConfirmStep extends StatelessWidget {
  const _ConfirmStep({
    required this.code,
    required this.confirmationCodeController,
    required this.onConfirm,
  });

  final ActivationCode code;
  final TextEditingController confirmationCodeController;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 12),
          Text(code.maskedLabel(),
              style:
                  AppTypography.body().copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          Text(
            // docs/Rules.md: "A download uses up the activation code.
            // Always confirm first, and say so."
            'This uses up the activation code -- once the download '
            "starts, it can't be retried with the same code if it "
            'reaches the SM-DP+ server.',
            key: const ValueKey('download-profile-uses-up-warning'),
            style: AppTypography.caption(color: AppColors.inkMuted),
          ),
          if (code.confirmationCodeRequired) ...[
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('download-profile-confirmation-code-field'),
              controller: confirmationCodeController,
              decoration: const InputDecoration(labelText: 'Confirmation code'),
            ),
          ],
          const SizedBox(height: 24),
          PillButton(
            key: const ValueKey('download-profile-confirm-button'),
            label: 'Download profile',
            onPressed: onConfirm,
          ),
        ],
      );
}

class _ProgressStep extends StatelessWidget {
  const _ProgressStep({
    required this.state,
    required this.cancelRequested,
    required this.onCancel,
  });

  final ProfileDownloadState state;
  final bool cancelRequested;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 40),
          const Center(child: CircularProgressIndicator()),
          const SizedBox(height: 16),
          Center(
            child: Text(
              progressLabel(state),
              key: const ValueKey('download-profile-progress-label'),
              style: AppTypography.body(),
            ),
          ),
          if (cancelRequested) ...[
            const SizedBox(height: 16),
            Center(
              child: Text(
                'Cancelling…',
                style: AppTypography.caption(color: AppColors.inkMuted),
              ),
            ),
          ] else if (canCancelDuringState(state)) ...[
            const SizedBox(height: 32),
            PillButton(
              key: const ValueKey('download-profile-cancel-button'),
              label: 'Cancel',
              variant: PillButtonVariant.secondary,
              onPressed: onCancel,
            ),
          ],
        ],
      );
}

class _DoneStep extends StatelessWidget {
  const _DoneStep({required this.result});

  final ProfileDownloadResult result;

  @override
  Widget build(BuildContext context) {
    if (result.outcome == ProfileDownloadOutcome.success) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 24),
          Text(
            'Profile installed.',
            key: const ValueKey('download-profile-success'),
            style: AppTypography.headline(),
          ),
          const SizedBox(height: 8),
          Text(
            // docs/Rules.md: ICCIDs stay on-device, mask by default --
            // same mask-last-4 convention as the EID/profile list.
            _maskIccid(result.iccid),
            style: AppTypography.caption(color: AppColors.inkMuted),
          ),
        ],
      );
    }
    final message = mapDownloadError(result);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        Text(
          message,
          key: const ValueKey('download-profile-error'),
          style: AppTypography.body(color: AppColors.danger),
        ),
      ],
    );
  }
}

String _maskIccid(String? iccid) {
  if (iccid == null || iccid.isEmpty) return 'Unknown ICCID';
  return iccid.length > 4
      ? '${'•' * (iccid.length - 4)}${iccid.substring(iccid.length - 4)}'
      : iccid;
}
