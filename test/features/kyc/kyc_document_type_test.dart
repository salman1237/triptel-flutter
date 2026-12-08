import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/core/network/api_client.dart';
import 'package:triptel/features/kyc/data/kyc_api.dart';
import 'package:triptel/features/kyc/data/models/kyc_document_type.dart';
import 'package:triptel/features/kyc/data/models/kyc_status.dart';

class _Capture implements HttpClientAdapter {
  RequestOptions? seen;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    seen = options;
    return ResponseBody.fromBytes(
        utf8.encode('{"status":"success","submission_status":"PENDING"}'), 200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        });
  }
}

/// FR-F15b / API.md section 11 (backend FR-M03).
void main() {
  test("parses beta's real /kyc/me with document_type", () {
    // Captured on beta 2026-12-08 (API.md section 11).
    final s = KycStatus.fromJson(const {
      'submitted': true,
      'status': 'PENDING',
      'document_type': 'PASSPORT',
      'rejection_reason': null,
      'submitted_at': '2026-12-08T03:41:28.359957+00:00',
    });
    expect(s.documentType, KycDocumentType.passport);
  });

  test('not submitted, or an unknown value: no type, never guessed', () {
    expect(
        KycStatus.fromJson(const {'submitted': false, 'status': null})
            .documentType,
        isNull);
    expect(KycDocumentType.fromWire('LIBRARY_CARD'), isNull);
  });

  test('the wire values are exactly the five the backend accepts', () {
    expect(KycDocumentType.values.map((t) => t.wire).toSet(), {
      'PASSPORT',
      'NID',
      'DRIVING_LICENSE',
      'BIRTH_CERTIFICATE',
      'OTHER',
    });
  });

  test('submit sends document_type with the number in nid_number', () async {
    final adapter = _Capture();
    final dio = Dio()..httpClientAdapter = adapter;
    final file = await _tempFile();
    await KycApiImpl(ApiClient(dio: dio)).submit(
      nidNumber: 'DL-998',
      documentFrontPath: file,
      documentType: KycDocumentType.drivingLicense,
    );
    final form = adapter.seen!.data as FormData;
    final fields = {for (final f in form.fields) f.key: f.value};
    expect(adapter.seen!.path, '/kyc/submit');
    expect(fields['document_type'], 'DRIVING_LICENSE');
    expect(fields['nid_number'], 'DL-998');
  });
}

Future<String> _tempFile() async {
  final dir = await Directory.systemTemp.createTemp('kyc');
  final f = File('${dir.path}/front.jpg')..writeAsBytesSync([1, 2, 3]);
  return f.path;
}
