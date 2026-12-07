import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:triptel/features/auth/application/auth_providers.dart';
import 'package:triptel/features/auth/application/auth_state.dart';
import 'package:triptel/features/auth/data/models/auth_token.dart';

class _SignedInAuth extends AuthNotifier {
  @override
  Future<AuthState> build() async => const AuthAuthenticated(AuthToken(
        accessToken: 'jwt',
        tokenType: 'bearer',
        role: 'USER',
        userId: 'u-1',
        username: 'alice',
        mustChangePassword: false,
      ));
}

/// FR-F09/F10: Wallet and My eSIMs show a guest prompt until auth says
/// someone is signed in; screen tests about signed-in data use this.
Override signedInOverride() =>
    authNotifierProvider.overrideWith(_SignedInAuth.new);
