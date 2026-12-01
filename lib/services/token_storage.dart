import 'token_storage_io.dart' if (dart.library.js_interop) 'token_storage_web.dart' as impl;

/// Penyimpanan sesi login (JWT) permanen di Android (SharedPreferences) & Web (localStorage).
class TokenStorage {
  static Future<void> saveToken(String token) => impl.saveToken(token);
  static Future<String?> loadToken() => impl.loadToken();
  static Future<void> clearToken() => impl.clearToken();
}
