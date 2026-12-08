/// FR-F15b (backend FR-M03): the ID document a customer verifies with.
/// [wire] is the exact `document_type` string the API takes and returns.
enum KycDocumentType {
  nid('NID', 'National ID', 'NID number', 'NID number', 'NID'),
  passport(
      'PASSPORT', 'Passport', 'Passport number', 'passport number', 'passport'),
  drivingLicense('DRIVING_LICENSE', 'Driving licence', 'Licence number',
      'licence number', 'driving licence'),
  birthCertificate(
      'BIRTH_CERTIFICATE',
      'Birth certificate',
      'Birth certificate number',
      'birth certificate number',
      'birth certificate'),
  other('OTHER', 'Other ID', 'Document number', 'document number', 'document');

  const KycDocumentType(
      this.wire, this.label, this.numberLabel, this.numberNoun, this.noun);

  final String wire;
  final String label;

  /// The number field's label for this document.
  final String numberLabel;

  /// The same, mid-sentence: "Enter your passport number."
  final String numberNoun;

  /// For sentences: "Add a front photo of your [noun]."
  final String noun;

  /// Null for a value this app doesn't know (never guessed).
  static KycDocumentType? fromWire(Object? value) {
    for (final t in values) {
      if (t.wire == value) return t;
    }
    return null;
  }
}
