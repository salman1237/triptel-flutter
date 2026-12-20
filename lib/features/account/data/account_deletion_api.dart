import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../bootstrap/application/bootstrap_providers.dart';

/// One reason the account can't be deleted yet (wallet money, a pending
/// withdrawal, an order in progress, a business account). The backend's
/// message is shown as-is.
class DeletionBlocker {
  const DeletionBlocker({required this.code, required this.message});

  factory DeletionBlocker.fromJson(Map<String, dynamic> json) =>
      DeletionBlocker(
          code: json['code'] as String? ?? '',
          message: json['message'] as String? ?? '');

  final String code;
  final String message;
}

/// `GET /auth/me/deletion` (API.md §2).
class DeletionCheck {
  const DeletionCheck({
    required this.canDelete,
    required this.blockers,
    required this.requiresPassword,
    this.confirmWord = 'DELETE',
  });

  factory DeletionCheck.fromJson(Map<String, dynamic> json) => DeletionCheck(
        canDelete: json['can_delete'] as bool? ?? false,
        blockers: [
          for (final b in (json['blockers'] as List? ?? const []))
            DeletionBlocker.fromJson(b as Map<String, dynamic>),
        ],
        requiresPassword: json['requires_password'] as bool? ?? true,
        confirmWord: json['confirm_word'] as String? ?? 'DELETE',
      );

  final bool canDelete;
  final List<DeletionBlocker> blockers;
  final bool requiresPassword;
  final String confirmWord;
}

/// FR-G19 (backend FR-U01): self-service account deletion, which Google
/// Play requires of apps that let people create accounts.
abstract class AccountDeletionApi {
  Future<DeletionCheck> check();

  /// `POST /auth/me/delete`. 400 = wrong confirm word or password; 409 =
  /// something now blocks deletion (re-check to show it).
  Future<void> delete({required String confirm, String? password});
}

class AccountDeletionApiImpl implements AccountDeletionApi {
  AccountDeletionApiImpl(this._client);

  final ApiClient _client;

  @override
  Future<DeletionCheck> check() async {
    final data = await _client.get('/auth/me/deletion');
    return DeletionCheck.fromJson(data as Map<String, dynamic>);
  }

  @override
  Future<void> delete({required String confirm, String? password}) async {
    await _client.post('/auth/me/delete', data: {
      'confirm': confirm,
      if (password != null) 'password': password,
    });
  }
}

final accountDeletionApiProvider = Provider<AccountDeletionApi>(
    (ref) => AccountDeletionApiImpl(ref.watch(apiClientProvider)));
