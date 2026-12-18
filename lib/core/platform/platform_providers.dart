import 'dart:io' show Platform;

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Test seam for Android-only entry points (the eSIM adapter, FR-G06/G07):
/// widget tests run on the host, never Android, so they override this.
final isAndroidProvider = Provider<bool>((ref) => Platform.isAndroid);
