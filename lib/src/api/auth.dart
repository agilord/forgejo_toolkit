import 'dart:convert';

/// Authentication for the Forgejo API.
sealed class ForgejoAuth {
  const ForgejoAuth();

  /// HTTP basic authentication.
  const factory ForgejoAuth.userPassword(String username, String password) =
      UserPasswordAuth;

  /// An API token.
  const factory ForgejoAuth.token(String token) = TokenAuth;

  /// A [TokenAuth] if [token] is given, else a [UserPasswordAuth] if both
  /// [username] and [password] are, else `null`.
  static ForgejoAuth? fromCredentials({
    String? token,
    String? username,
    String? password,
  }) {
    if (token != null) return ForgejoAuth.token(token);
    if (username != null && password != null) {
      return ForgejoAuth.userPassword(username, password);
    }
    return null;
  }

  /// The value of the `Authorization` header.
  String get authorizationHeader;
}

/// HTTP basic authentication.
final class UserPasswordAuth extends ForgejoAuth {
  final String username;

  final String password;

  const UserPasswordAuth(this.username, this.password);

  @override
  String get authorizationHeader =>
      'Basic ${base64Encode(utf8.encode('$username:$password'))}';

  @override
  String toString() => 'UserPasswordAuth($username)';
}

/// An API token.
final class TokenAuth extends ForgejoAuth {
  final String token;

  const TokenAuth(this.token);

  @override
  String get authorizationHeader => 'token $token';

  @override
  String toString() => 'TokenAuth()';
}
