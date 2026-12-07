/// FR-901: static content ported from the web's `/guides/esim-setup-guide`
/// (`docs/API.md` has no endpoint for this -- it's static copy, same on
/// both platforms, no backend call needed).
const iosSetupSteps = [
  'Connect your iPhone to Wi-Fi (installing an eSIM needs an internet '
      'connection).',
  'Open the QR code from your order, or open My eSIMs in this app and '
      'tap "Install eSIM".',
  'Go to Settings -> Cellular (or Mobile Service) -> Add eSIM -> Use QR '
      'Code, and scan it -- or tap the install link directly.',
  'Choose labels for your lines (e.g. keep your home line as default for '
      'calls/SMS, and use the new eSIM for data) under Settings -> '
      'Cellular.',
  "Turn on Data Roaming for the new eSIM: Settings -> Cellular -> [your "
      'eSIM] -> Network Selection / Data Roaming -> On.',
  "That's it -- your validity period starts counting once the eSIM "
      'connects to a network in your destination, not at install.',
];

const androidSetupSteps = [
  'Connect your Android phone to Wi-Fi.',
  'Open the QR code from your order, or open My eSIMs in this app and '
      'tap "Install eSIM" (on supported devices this installs directly, '
      'no scanning needed).',
  'Otherwise go to Settings -> Network & internet -> SIMs (or '
      '"Connections" -> "SIM card manager" on Samsung) -> Add eSIM / '
      'Download a SIM -> scan the QR code.',
  'Make sure the new eSIM is enabled, and that mobile data + data '
      'roaming are turned on for it under its SIM settings.',
  'Set your preferred SIM for mobile data to the new eSIM so your phone '
      'actually uses it abroad.',
];

const setupGuideTroubleshooting = [
  'Toggle Airplane Mode on and off, or restart your phone.',
  'Check the eSIM line has Data Roaming turned on -- most data-only '
      'eSIMs need this explicitly enabled.',
  'Make sure the eSIM line (not your home SIM) is selected for mobile '
      'data.',
  "Check your eSIM's usage and expiry any time from My eSIMs.",
  // Web's source links this to /support with the order number; no
  // general support-ticket screen exists yet (FR-1101/1102, not_started
  // -- only FR-410's per-eSIM "Report a problem" does), so this stays
  // plain text rather than a dead link.
  'Still stuck? Contact Support with your order number.',
];

/// FR-R11 (screenbook p17/p18): the step-by-step guide's platforms.
enum GuidePlatform {
  ios('iPhone (iOS)'),
  android('Android');

  const GuidePlatform(this.label);
  final String label;
}

/// One step of the p18 guide: its indicator name, heading, and sub-steps.
typedef GuideStep = ({String name, String title, List<String> items});

/// The same FR-901 copy as [iosSetupSteps] / [androidSetupSteps], re-chunked
/// into p18's four steps (Install · Activate · Setup · Done) -- every
/// sentence is the existing ported web text, nothing new is claimed. The
/// Done step also shows [setupGuideTroubleshooting].
List<GuideStep> installGuideSteps(GuidePlatform platform) => switch (platform) {
      GuidePlatform.ios => [
          (
            name: 'Install',
            title: 'Install the eSIM',
            items: iosSetupSteps.sublist(0, 3),
          ),
          (
            name: 'Activate',
            title: 'Turn on data roaming',
            items: [iosSetupSteps[4]],
          ),
          (
            name: 'Setup',
            title: 'Set up your lines',
            items: [iosSetupSteps[3]],
          ),
          (
            name: 'Done',
            title: 'Connect & enjoy',
            items: [iosSetupSteps[5]],
          ),
        ],
      GuidePlatform.android => [
          (
            name: 'Install',
            title: 'Install the eSIM',
            items: androidSetupSteps.sublist(0, 3),
          ),
          (
            name: 'Activate',
            title: 'Turn on the eSIM and roaming',
            items: [androidSetupSteps[3]],
          ),
          (
            name: 'Setup',
            title: 'Use it for mobile data',
            items: [androidSetupSteps[4]],
          ),
          (
            name: 'Done',
            title: 'Connect & enjoy',
            items: const [],
          ),
        ],
    };
