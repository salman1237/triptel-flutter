import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../theme/tokens.dart';

/// eSIM activation QR. Rules.md: error correction H, logo 22% of QR width on a
/// white circular disc, app mark (not wordmark). Changing these needs a damage
/// test (test/features/esims/esim_qr_damage_test.dart) before shipping.
/// FR-F14: rounded modules and circular eyes.
class EsimQr extends StatelessWidget {
  const EsimQr({super.key, required this.data, this.size = 220, this.logo});

  final String data;
  final double size;
  final Widget? logo;

  static const logoFraction = 0.22;

  @override
  Widget build(BuildContext context) {
    final logoSize = size * logoFraction;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          QrImageView(
            data: data,
            size: size,
            errorCorrectionLevel: QrErrorCorrectLevel.H,
            backgroundColor: AppColors.surface,
            // FR-F14: rounded modules and eyes in the brand's darkest
            // tones -- still near-black on white for any camera, and the
            // full payload at EC H (proved by esim_qr_damage_test).
            eyeStyle: const QrEyeStyle(
              eyeShape: QrEyeShape.circle,
              color: AppColors.primaryDeep,
            ),
            dataModuleStyle: const QrDataModuleStyle(
              dataModuleShape: QrDataModuleShape.circle,
              color: AppColors.night,
            ),
          ),
          if (logo != null)
            Container(
              width: logoSize + 8,
              height: logoSize + 8,
              decoration: const BoxDecoration(
                  color: AppColors.surface, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: SizedBox(width: logoSize, height: logoSize, child: logo),
            ),
        ],
      ),
    );
  }
}

/// FR-F14 / Rules.md: the app mark (not the wordmark) every eSIM QR
/// carries on its white disc.
class EsimAppMark extends StatelessWidget {
  const EsimAppMark({super.key});

  static const asset = 'assets/branding/app_icon.png';

  @override
  Widget build(BuildContext context) => Image.asset(
        asset,
        fit: BoxFit.contain,
        semanticLabel: 'Triptel',
        // A missing asset must never hide the code under an error box.
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
}
