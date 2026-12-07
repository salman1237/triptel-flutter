import 'esim_setup_guide_content.dart';

/// FR-R18 (screenbook p19): the troubleshooting categories (the spec's
/// chips; no "Other" -- there is no real copy for one).
enum TroubleCategory {
  installation('Installation'),
  connection('Connection'),
  data('Data');

  const TroubleCategory(this.label);
  final String label;
}

/// What an issue's detail page can offer besides its steps.
enum TroubleAction { installGuide, myEsims }

typedef TroubleIssue = ({
  String id,
  TroubleCategory category,
  String title,
  String subtitle,
  List<String> steps,
  TroubleAction? action,
});

/// The backend AI assistant's own published fix (`ai_svc.py` system
/// prompt, ESIM PROBLEMS: "make sure the phone is eSIM-compatible and
/// carrier-unlocked") -- the one step not already in FR-901's copy.
const compatibleAndUnlockedStep =
    'Make sure your phone is eSIM-compatible and carrier-unlocked.';

/// FR-901's validity line ([iosSetupSteps] last step) without its
/// "That's it -- " opener, which only made sense at the end of the setup
/// guide. Same claim, true on both platforms (the backend AI prompt says the
/// same: validity starts at first activation).
final validityStartsStep = iosSetupSteps[5]
    .replaceFirst("That's it -- your validity", 'Your validity');

/// Every step is existing copy, picked for [platform] so an Android user
/// never reads an iPhone instruction (or the reverse): FR-901's ported web
/// guide ([setupGuideTroubleshooting], [iosSetupSteps], [androidSetupSteps]),
/// [compatibleAndUnlockedStep] or [validityStartsStep]. Nothing new is
/// claimed (FR-R18).
List<TroubleIssue> troubleshootingIssues(GuidePlatform platform) {
  final ios = platform == GuidePlatform.ios;
  return [
    (
      id: 'not-installing',
      category: TroubleCategory.installation,
      title: 'eSIM not installing?',
      subtitle: 'QR code not working or the install fails',
      steps: [
        // Wi-Fi, open the QR / "Install eSIM", the Settings path.
        ...(ios ? iosSetupSteps : androidSetupSteps).sublist(0, 3),
        compatibleAndUnlockedStep,
      ],
      action: TroubleAction.installGuide,
    ),
    (
      id: 'not-active-yet',
      category: TroubleCategory.installation,
      title: 'Plan not started yet?',
      subtitle: 'When your validity begins',
      steps: [
        validityStartsStep,
        // Data roaming on for the eSIM line.
        ios ? iosSetupSteps[4] : androidSetupSteps[3],
      ],
      action: TroubleAction.myEsims,
    ),
    (
      id: 'no-internet',
      category: TroubleCategory.connection,
      title: 'No internet or no data?',
      subtitle: "Installed, but can't get online",
      steps: [
        // eSIM enabled with data roaming on.
        ios ? iosSetupSteps[4] : androidSetupSteps[3],
        setupGuideTroubleshooting[2], // eSIM selected for mobile data
        setupGuideTroubleshooting[0], // airplane mode / restart
      ],
      action: null,
    ),
    (
      id: 'not-working-abroad',
      category: TroubleCategory.data,
      title: 'Data not working abroad?',
      subtitle: 'Check roaming and network settings',
      steps: [
        setupGuideTroubleshooting[1], // data roaming on for the eSIM line
        // Use the eSIM for data: the iPhone line labels / Android's
        // preferred data SIM.
        ios ? iosSetupSteps[3] : androidSetupSteps[4],
      ],
      action: null,
    ),
    (
      id: 'usage',
      category: TroubleCategory.data,
      title: 'Running low on data?',
      subtitle: 'Check usage, expiry and refills',
      steps: [
        setupGuideTroubleshooting[3], // usage + expiry from My eSIMs
      ],
      action: TroubleAction.myEsims,
    ),
  ];
}

TroubleIssue? troubleshootingIssue(String id, GuidePlatform platform) {
  for (final issue in troubleshootingIssues(platform)) {
    if (issue.id == id) return issue;
  }
  return null;
}
