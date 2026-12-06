import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../account/application/track_input.dart';

/// FR-501's entry point: paste a tracking link or token, open
/// `/track/<token>`. Lives in the Support tab since FR-R03 (it used to be
/// an Account row).
Future<void> showTrackEsimDialog(BuildContext context) async {
  final controller = TextEditingController();
  final token = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Track an eSIM'),
      content: TextField(
        key: const ValueKey('track-esim-field'),
        controller: controller,
        decoration: const InputDecoration(
            labelText: 'Tracking link or token',
            hintText: 'triptel.co/track/...'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const ValueKey('track-esim-submit'),
          onPressed: () => Navigator.of(dialogContext)
              .pop(resolveTrackingToken(controller.text)),
          child: const Text('Track'),
        ),
      ],
    ),
  );
  if (token != null && context.mounted) context.push('/track/$token');
}
