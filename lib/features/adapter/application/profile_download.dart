/// FR-L917: the real, observed SGP.22 ES9+/ES10b download states, as
/// reported live by the native orchestration (`lpa_jni.c`'s
/// `nativeDownloadProfile`) -- never a prediction, never invented
/// client-side. Order matches the real protocol sequence.
enum ProfileDownloadState {
  connecting,
  gettingChallenge,
  initiatingAuthentication,
  authenticatingServer,
  authenticatingClient,
  preparingDownload,
  downloadingProfile,
  installingProfile,
  sendingNotification,
  success,
  cancelled,
  failed,

  /// The native side reported a state string this Dart code doesn't
  /// recognize yet -- surfaced honestly, never silently mapped.
  unknown,
}

ProfileDownloadState parseProfileDownloadState(String? raw) => switch (raw) {
      'connecting' => ProfileDownloadState.connecting,
      'gettingChallenge' => ProfileDownloadState.gettingChallenge,
      'initiatingAuthentication' =>
        ProfileDownloadState.initiatingAuthentication,
      'authenticatingServer' => ProfileDownloadState.authenticatingServer,
      'authenticatingClient' => ProfileDownloadState.authenticatingClient,
      'preparingDownload' => ProfileDownloadState.preparingDownload,
      'downloadingProfile' => ProfileDownloadState.downloadingProfile,
      'installingProfile' => ProfileDownloadState.installingProfile,
      'sendingNotification' => ProfileDownloadState.sendingNotification,
      _ => ProfileDownloadState.unknown,
    };

/// FR-L917/DECISIONS.md: cancel is only honored by the native side up
/// to and including `preparingDownload` -- once the SM-DP+ has
/// generated a profile package bound to this eUICC/transaction
/// (`downloadingProfile` onward), the UI stops offering it, since the
/// native loop stops polling for it at that point regardless.
bool canCancelDuringState(ProfileDownloadState state) => switch (state) {
      ProfileDownloadState.connecting ||
      ProfileDownloadState.gettingChallenge ||
      ProfileDownloadState.initiatingAuthentication ||
      ProfileDownloadState.authenticatingServer ||
      ProfileDownloadState.authenticatingClient ||
      ProfileDownloadState.preparingDownload =>
        true,
      _ => false,
    };

/// A human label for the progress screen -- plain language, no raw
/// protocol step names shown to the user.
String progressLabel(ProfileDownloadState state) => switch (state) {
      ProfileDownloadState.connecting => 'Connecting to the card…',
      ProfileDownloadState.gettingChallenge => 'Preparing the request…',
      ProfileDownloadState.initiatingAuthentication =>
        'Contacting the SM-DP+ server…',
      ProfileDownloadState.authenticatingServer =>
        "Verifying the server's certificate…",
      ProfileDownloadState.authenticatingClient =>
        'Authenticating with the server…',
      ProfileDownloadState.preparingDownload => 'Preparing the profile…',
      ProfileDownloadState.downloadingProfile => 'Downloading the profile…',
      ProfileDownloadState.installingProfile =>
        'Installing the profile on the card…',
      ProfileDownloadState.sendingNotification => 'Finishing up…',
      ProfileDownloadState.success => 'Done.',
      ProfileDownloadState.cancelled => 'Cancelled.',
      ProfileDownloadState.failed => 'Failed.',
      ProfileDownloadState.unknown => 'Working…',
    };

enum ProfileDownloadOutcome { success, cancelled, failed, unknown }

/// FR-L917: the final, real outcome of a download attempt.
class ProfileDownloadResult {
  const ProfileDownloadResult({
    required this.outcome,
    this.stage,
    this.iccid,
    this.reasonCode,
    this.subjectCode,
    this.subjectIdentifier,
    this.message,
  });

  final ProfileDownloadOutcome outcome;

  /// Which ES9+/ES10b step this result came from, e.g.
  /// `"installingProfile"` on an install-time failure.
  final String? stage;

  /// The real ICCID of the newly installed profile, only present on
  /// [ProfileDownloadOutcome.success].
  final String? iccid;

  /// SGP.22's own `FunctionExecutionStatus.statusCodeData.reasonCode`
  /// (e.g. "8.8.1"), only present for an ES9+/HTTP-stage failure.
  final String? reasonCode;
  final String? subjectCode;
  final String? subjectIdentifier;

  /// A raw diagnostic message from lpac (e.g. "HTTP status code
  /// error") or this app's own native glue (e.g. "The card rejected
  /// the profile.") -- never shown verbatim to the user; see
  /// [mapDownloadError].
  final String? message;

  factory ProfileDownloadResult.fromRaw(Map<String, dynamic> raw) =>
      ProfileDownloadResult(
        outcome: _parseOutcome(raw['outcome'] as String?),
        stage: raw['stage'] as String?,
        iccid: raw['iccid'] as String?,
        reasonCode: raw['reasonCode'] as String?,
        subjectCode: raw['subjectCode'] as String?,
        subjectIdentifier: raw['subjectIdentifier'] as String?,
        message: raw['message'] as String?,
      );
}

ProfileDownloadOutcome _parseOutcome(String? raw) => switch (raw) {
      'success' => ProfileDownloadOutcome.success,
      'cancelled' => ProfileDownloadOutcome.cancelled,
      'failed' => ProfileDownloadOutcome.failed,
      _ => ProfileDownloadOutcome.unknown,
    };

/// FR-L917's pure-Dart error-mapping table: a raw SGP.22/lpac code or
/// message maps to a plain-language explanation; anything this table
/// doesn't recognize falls back to a generic message plus the raw
/// code, so support can still act on it (`docs/OpenEUICC_Reference.md`
/// section 2.5's "mapping-table concept").
String mapDownloadError(ProfileDownloadResult result) {
  if (result.outcome == ProfileDownloadOutcome.cancelled) {
    return 'Cancelled before the download reached the point of no return. '
        'The activation code was not used.';
  }

  // ES10b.LoadBoundProfilePackage install-time failures: this app's own
  // native glue (lpa_jni.c) passes the real
  // `es10b_error_reason` enum ordinal through `subjectIdentifier` when
  // `stage == "installingProfile"` -- these values are documented in
  // the vendored third_party/lpac-euicc/euicc/es10b.h itself.
  if (result.stage == 'installingProfile') {
    final reason = int.tryParse(result.subjectIdentifier ?? '');
    final message = switch (reason) {
      1 => 'The server sent incorrect input values.',
      2 => "The card rejected the server's signature.",
      3 => 'The download session expired -- try again from the start.',
      9 => 'A profile with this ICCID is already on the card.',
      10 => "There isn't enough free space on the card for this profile.",
      11 => 'The install was interrupted -- try again.',
      13 => "The profile doesn't match what the card expected.",
      14 => 'This is a test profile, not usable on this card.',
      15 => "The card's policy doesn't allow this profile.",
      _ => null,
    };
    if (message != null) return message;
  }

  // ES9+/HTTP-stage failures: lpac's own documented diagnostic
  // messages (third_party/lpac-euicc/euicc/es9p.c) for the handful of
  // cases that aren't a real SM-DP+-reported error.
  final message = result.message;
  if (message == 'HTTP transport failed') {
    return "Couldn't reach the SM-DP+ server -- check your connection "
        'and try again.';
  }
  if (message == 'HTTP status code error') {
    return 'The SM-DP+ server returned an error. The activation code may '
        'already be used, or the server is unavailable.';
  }
  if (message == 'Couldn\'t open a session with the card.') {
    return "Couldn't connect to the card -- make sure it's still "
        'plugged in.';
  }
  if (message ==
      "The card rejected the download (wrong confirmation "
          'code?).') {
    return 'The card rejected the download -- double-check the '
        'confirmation code.';
  }

  // Install-stage failures carry two codes worth keeping on screen for
  // support even when neither maps to a known reason above:
  // `subjectCode` is which BPP segment was in flight
  // (bppCommandId -- InitialiseSecureChannel/ConfigureISDP/
  // StoreMetadata(2)/ReplaceSessionKeys/LoadProfileElements) and
  // `subjectIdentifier` is the card's own error reason (often
  // UNDEFINED for a transport-level failure, which is itself a
  // meaningful diagnostic signal: it means the segmented exchange
  // never got as far as the card reporting an explicit error).
  if (result.stage == 'installingProfile' &&
      result.subjectCode != null &&
      result.subjectIdentifier != null) {
    return "Couldn't download the profile (stage: ${result.subjectCode}, "
        'reason: ${result.subjectIdentifier}). Contact support if this '
        'keeps happening.';
  }

  final rawCode = result.reasonCode ??
      result.subjectCode ??
      result.subjectIdentifier ??
      result.stage;
  return rawCode != null && rawCode.isNotEmpty
      ? "Couldn't download the profile (code: $rawCode). Contact support "
          'if this keeps happening.'
      : "Couldn't download the profile. Contact support if this keeps "
          'happening.';
}
