/// FR-1104: contact shortcuts, built from `GET /settings/public`'s
/// `support_whatsapp`/`support_phone`/`support_email` (API.md section 1,
/// `PublicSettings` -- any field may be null, hide that shortcut, never
/// invent one). Pure URI builders so the launch targets are testable
/// without a widget tree (Architecture.md).
///
/// FR-G07: [text] / [subject] prefill the message (e.g. an adapter order).
Uri contactWhatsappUri(String number, {String? text}) {
  final digits = number.replaceAll(RegExp(r'[^0-9]'), '');
  return Uri.https('wa.me', '/$digits', text == null ? null : {'text': text});
}

Uri contactPhoneUri(String number) => Uri(scheme: 'tel', path: number);

Uri contactEmailUri(String email, {String? subject, String? body}) {
  // mailto wants %20, not '+', for spaces: build the query by hand.
  final query = [
    if (subject != null) 'subject=${Uri.encodeComponent(subject)}',
    if (body != null) 'body=${Uri.encodeComponent(body)}',
  ].join('&');
  return Uri(
      scheme: 'mailto', path: email, query: query.isEmpty ? null : query);
}
