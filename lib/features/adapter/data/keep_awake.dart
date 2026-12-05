import 'package:flutter/services.dart';

const _keepAwakeChannel = MethodChannel('co.triptel.app/keep-awake');

/// FR-L917: keeps the screen on while a profile download is in
/// progress (`docs/Functional_Requirements.md`'s own requirement) --
/// a thin wrapper so the download screen's widget tests can fake it
/// instead of touching a real platform channel.
abstract class KeepAwake {
  Future<void> enable();
  Future<void> disable();
}

class KeepAwakeImpl implements KeepAwake {
  @override
  Future<void> enable() => _keepAwakeChannel.invokeMethod<void>('enable');

  @override
  Future<void> disable() => _keepAwakeChannel.invokeMethod<void>('disable');
}
