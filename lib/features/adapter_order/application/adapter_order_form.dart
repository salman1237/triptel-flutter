import '../../../core/config/env.dart';

/// FR-G07: per-field problems with the order form, or none. Mirrors the
/// backend's own checks (FR-A01) so the customer sees them before sending.
Map<String, String> validateAdapterOrder({
  required String fullName,
  required String phone,
  required String email,
  required String address,
  required int quantity,
}) {
  final errors = <String, String>{};
  if (fullName.trim().length < 2) errors['name'] = 'Enter your name.';
  final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length < 6) errors['phone'] = 'Enter a phone number we can call.';
  final e = email.trim();
  if (e.isNotEmpty && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e)) {
    errors['email'] = 'Enter a valid email, or leave it empty.';
  }
  if (address.trim().length < 8) {
    errors['address'] = 'Enter the full delivery address.';
  }
  if (quantity < 1 || quantity > 10) {
    errors['quantity'] = 'Order 1 to 10 adapters.';
  }
  return errors;
}

/// FR-G07: the web storefront's own adapter order page, on the same host as
/// the API the app talks to (beta in dev builds, never a hardcoded host).
Uri websiteAdapterUrl([String apiBaseUrl = Env.apiBaseUrl]) {
  final api = Uri.parse(apiBaseUrl);
  return Uri(
      scheme: api.scheme,
      host: api.host,
      port: api.hasPort ? api.port : null,
      path: '/adapter');
}

/// The prefilled WhatsApp / email text for ordering by message.
const adapterOrderMessage =
    "Hi Triptel, I'd like to order the Triptel eSIM adapter.";
