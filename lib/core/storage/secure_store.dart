import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// JWT + `must_change_password` live here ONLY (Rules.md) — never in
/// `shared_preferences`, logs, or widget state outside the auth provider.
class SecureStore {
  SecureStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _tokenKey = 'auth.accessToken';
  static const _mustChangeKey = 'auth.mustChangePassword';
  static const _guestTokenKey = 'support.guestToken';
  static const _guestTicketIdKey = 'support.guestTicketId';

  Future<void> saveToken(String accessToken,
      {required bool mustChangePassword}) async {
    await _storage.write(key: _tokenKey, value: accessToken);
    await _storage.write(
        key: _mustChangeKey, value: mustChangePassword.toString());
  }

  Future<String?> readToken() => _storage.read(key: _tokenKey);

  Future<bool> readMustChangePassword() async =>
      (await _storage.read(key: _mustChangeKey)) == 'true';

  Future<void> clear() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _mustChangeKey);
  }

  /// FR-C908: a signed-out customer's guest support-chat identity --
  /// bearer-equivalent for its tickets (Rules.md), so it lives here next
  /// to the JWT, never in `shared_preferences` or logs. Minted once by
  /// `POST /support/guest/session` and kept until FR-C909's claim on
  /// sign-in clears it.
  Future<void> saveGuestToken(String token) =>
      _storage.write(key: _guestTokenKey, value: token);

  Future<String?> readGuestToken() => _storage.read(key: _guestTokenKey);

  /// The one active guest ticket id -- there is no guest ticket *list*
  /// endpoint (API.md section 12), so this is the only way the app knows
  /// which guest conversation to resume.
  Future<void> saveGuestTicketId(String id) =>
      _storage.write(key: _guestTicketIdKey, value: id);

  Future<String?> readGuestTicketId() => _storage.read(key: _guestTicketIdKey);

  Future<void> clearGuest() async {
    await _storage.delete(key: _guestTokenKey);
    await _storage.delete(key: _guestTicketIdKey);
  }
}
