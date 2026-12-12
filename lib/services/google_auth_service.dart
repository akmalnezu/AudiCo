import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Layanan Login Google untuk Android & Web menggunakan `google_sign_in`.
///
/// ============================================================================
/// PANDUAN KONFIGURASI GOOGLE CLOUD CONSOLE:
/// 1. Buka https://console.cloud.google.com/apis/credentials
/// 2. Buat OAuth 2.0 Client ID tipe "Web application":
///    - Salin Client ID (format `xxxx.apps.googleusercontent.com`)
///    - Tempel di `backend/.env` pada `GOOGLE_CLIENT_ID=...`
///    - Pass Client ID yang SAMA ke Flutter saat menjalankan/build:
///        flutter run --dart-define=GOOGLE_WEB_CLIENT_ID=<WEB_CLIENT_ID>
///      (atau isi pada `kDefaultGoogleWebClientId` bila ingin hardcoded lokal)
/// 3. Khusus Android (`com.nezu.audico`):
///    - Buat OAuth 2.0 Client ID tipe "Android" di project yang SAMA.
///    - Isi Package name: `com.nezu.audico`
///    - Isi SHA-1 signing certificate (debug & release keystore).
/// 4. Khusus Flutter Web:
///    - Tambahkan Authorized JavaScript origins (mis. `http://localhost:8080`)
///      dan pasang `<meta name="google-signin-client_id" content="...">` di `web/index.html`.
/// ============================================================================
class GoogleSignInTokens {
  const GoogleSignInTokens({this.idToken, this.accessToken});
  final String? idToken;
  final String? accessToken;
}

class GoogleAuthService {
  static const String _envWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue: '',
  );

  static String get webClientId => _envWebClientId.trim();

  static GoogleSignIn _createClient(String clientId) {
    final cid = clientId.trim();
    if (kIsWeb) {
      return GoogleSignIn(
        clientId: cid.isNotEmpty ? cid : null,
        scopes: const ['email', 'profile'],
      );
    }
    return GoogleSignIn(
      serverClientId: cid.isNotEmpty ? cid : null,
      scopes: const ['email', 'profile'],
    );
  }

  static String _lastClientId = '';

  /// Jalankan alur Google Sign-In lalu kembalikan `idToken` (Android) atau `accessToken` (Web)
  /// untuk diverifikasi di backend. Mengembalikan `null` jika pengguna membatalkan popup.
  static Future<GoogleSignInTokens?> signInAndGetTokens({String? fallbackClientId}) async {
    final effectiveClientId = webClientId.isNotEmpty
        ? webClientId
        : (fallbackClientId ?? '').trim();
    if (effectiveClientId.isEmpty) {
      throw Exception(
        'GOOGLE_CLIENT_ID belum diatur di backend/.env maupun --dart-define=GOOGLE_WEB_CLIENT_ID.',
      );
    }
    _lastClientId = effectiveClientId;

    final googleSignIn = _createClient(effectiveClientId);
    try {
      await googleSignIn.signOut();
    } catch (_) {}

    final account = await googleSignIn.signIn();
    if (account == null) {
      return null;
    }

    final auth = await account.authentication;
    final idToken = auth.idToken;
    final accessToken = auth.accessToken;
    if ((idToken == null || idToken.isEmpty) &&
        (accessToken == null || accessToken.isEmpty)) {
      throw Exception(
        'Google Sign-In berhasil, tetapi token kosong. Pastikan Web Client ID '
        '(serverClientId) dan konfigurasi OAuth di Google Cloud Console sudah sesuai.',
      );
    }
    return GoogleSignInTokens(idToken: idToken, accessToken: accessToken);
  }

  /// Bersihkan sesi lokal Google Sign-In saat user logout dari AudiCo.
  static Future<void> signOut() async {
    final cid = webClientId.isNotEmpty ? webClientId : _lastClientId;
    if (cid.isEmpty) return;
    try {
      await _createClient(cid).signOut();
    } catch (_) {}
  }
}
