import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/core/theme/tokens.dart';
import 'package:triptel/core/widgets/esim_qr.dart';
import 'package:zxing2/qrcode.dart';

/// Rules.md (QR): "Any change needs a damage test (decode after
/// crop/noise)". Renders the real [EsimQr] (logo disc included, solid --
/// the worst case for occlusion), decodes it with a real QR decoder, then
/// damages the pixels and decodes again. The payload must come back
/// byte-for-byte every time: no data lost (FR-F14).
const _payload = r'LPA:1$rsp-eu.simlessly.com$A1B2C3D4E5F6G7H8I9J0K1L2M3N4O5P6';

class _Pixels {
  _Pixels(this.width, this.height, this.argb);
  final int width;
  final int height;
  final Int32List argb;

  _Pixels copy() => _Pixels(width, height, Int32List.fromList(argb));

  /// What a real scanner does: try harder, and fall back to the other
  /// binarizer before giving up.
  String decode() {
    final source = RGBLuminanceSource(width, height, argb);
    final hints = DecodeHints()..put(DecodeHintType.tryHarder);
    try {
      return QRCodeReader()
          .decode(BinaryBitmap(HybridBinarizer(source)), hints: hints)
          .text;
    } on ReaderException {
      return QRCodeReader()
          .decode(BinaryBitmap(GlobalHistogramBinarizer(source)), hints: hints)
          .text;
    }
  }
}

Future<_Pixels> _render(WidgetTester tester) async {
  final key = GlobalKey();
  await tester.pumpWidget(MaterialApp(
    home: Center(
      child: RepaintBoundary(
        key: key,
        child: const ColoredBox(
          color: AppColors.surface,
          child: Padding(
            padding: EdgeInsets.all(16),
            child: EsimQr(
              data: _payload,
              logo: ColoredBox(color: AppColors.primary),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final rgba = data!.buffer.asUint8List();
    final argb = Int32List(image.width * image.height);
    for (var i = 0; i < argb.length; i++) {
      final r = rgba[i * 4], g = rgba[i * 4 + 1], b = rgba[i * 4 + 2];
      argb[i] = (0xFF << 24) | (r << 16) | (g << 8) | b;
    }
    return _Pixels(image.width, image.height, argb);
  }))!;
}

void main() {
  testWidgets('decodes to the exact payload, logo disc and all',
      (tester) async {
    final px = await _render(tester);
    expect(px.decode(), _payload);
  });

  testWidgets('still decodes with dirt specks over 1% of it', (tester) async {
    final px = (await _render(tester)).copy();
    final rnd = math.Random(7);
    final w = px.width, h = px.height;
    // 3x3 px specks (a third of a module at 2x), black or white, until ~1%
    // of the pixels are hit -- screen glare / lens dirt, not sensor noise.
    final specks = (w * h * 0.01 / 9).round();
    for (var i = 0; i < specks; i++) {
      final x0 = rnd.nextInt(w - 3), y0 = rnd.nextInt(h - 3);
      final c = rnd.nextBool() ? 0xFF000000 : 0xFFFFFFFF;
      for (var y = y0; y < y0 + 3; y++) {
        for (var x = x0; x < x0 + 3; x++) {
          px.argb[y * w + x] = c;
        }
      }
    }
    expect(px.decode(), _payload);
  });

  testWidgets('still decodes with a smudge over part of the data',
      (tester) async {
    final px = (await _render(tester)).copy();
    // A white blotch, ~3% of the code, in the data region (clear of the
    // finder eyes, timing lines and the alignment pattern).
    final w = px.width, h = px.height;
    for (var y = (h * 0.56).round(); y < (h * 0.72).round(); y++) {
      for (var x = (w * 0.26).round(); x < (w * 0.42).round(); x++) {
        px.argb[y * w + x] = 0xFFFFFFFF;
      }
    }
    expect(px.decode(), _payload);
  });

  testWidgets('still decodes when cropped tight to the code', (tester) async {
    final full = await _render(tester);
    // Drop the outer padding and most of the quiet zone (a tight crop, as
    // a screenshot or a phone camera framing it would).
    const trim = 36; // px at 2x: 16 dp padding + 2 dp of the quiet zone
    final w = full.width - 2 * trim, h = full.height - 2 * trim;
    final out = Int32List(w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        out[y * w + x] = full.argb[(y + trim) * full.width + (x + trim)];
      }
    }
    expect(_Pixels(w, h, out).decode(), _payload);
  });
}
