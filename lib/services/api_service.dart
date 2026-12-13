import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/sound_pack.dart';

// ---------------------------------------------------------------------------
// Exceptions
// ---------------------------------------------------------------------------

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.code, this.email});
  final String message;
  final int? statusCode;
  final String? code;
  final String? email;
  @override
  String toString() => message;
}

// ---------------------------------------------------------------------------
// Data classes
// ---------------------------------------------------------------------------

class ApiUser {
  const ApiUser({
    required this.id,
    required this.name,
    required this.email,
    required this.createdAt,
    this.isEmailVerified = true,
    this.isGoogleLinked = false,
    this.hasPassword = false,
    this.authProvider = 'email',
    this.avatarUrl,
  });
  final String id, name, email, authProvider;
  final bool isEmailVerified;
  final bool isGoogleLinked;
  final bool hasPassword;
  final String? avatarUrl;
  final DateTime createdAt;

  String get userId => id;

  factory ApiUser.fromJson(Map<String, dynamic> json) {
    final provider = json['auth_provider'] as String? ?? 'email';
    final rawId = (json['user_id'] ?? json['id']) as String;
    return ApiUser(
      id: rawId,
      name: json['name'] as String,
      email: json['email'] as String,
      isEmailVerified: json['is_email_verified'] as bool? ?? true,
      isGoogleLinked:
          json['is_google_linked'] as bool? ?? provider.contains('google'),
      hasPassword:
          json['has_password'] as bool? ?? provider.contains('email'),
      authProvider: provider,
      avatarUrl: json['avatar_url'] as String?,
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ?? DateTime.now(),
    );
  }
}

class ApiRegisterOtpResult {
  const ApiRegisterOtpResult({
    required this.requiresOtp,
    required this.email,
    required this.expiresInSeconds,
    required this.deliveryMode,
    required this.message,
  });
  final bool requiresOtp;
  final String email;
  final int expiresInSeconds;
  final String deliveryMode;
  final String message;

  factory ApiRegisterOtpResult.fromJson(Map<String, dynamic> json) =>
      ApiRegisterOtpResult(
        requiresOtp: json['requires_otp'] as bool? ?? true,
        email: json['email'] as String? ?? '',
        expiresInSeconds: (json['expires_in_seconds'] as num?)?.toInt() ?? 600,
        deliveryMode: json['delivery_mode'] as String? ?? 'smtp',
        message: json['message'] as String? ?? 'Kode OTP telah dikirim ke email Anda.',
      );
}

class ApiSubscriptionStatus {
  const ApiSubscriptionStatus({
    required this.isPro,
    this.endsAt,
    this.planName,
    this.planPrice,
  });
  final bool isPro;
  final DateTime? endsAt;
  final String? planName;
  final int? planPrice;

  factory ApiSubscriptionStatus.fromJson(Map<String, dynamic> json) {
    final plan = json['plan'] as Map<String, dynamic>?;
    return ApiSubscriptionStatus(
      isPro: json['is_pro'] as bool,
      endsAt: json['ends_at'] != null ? DateTime.tryParse(json['ends_at'] as String) : null,
      planName: plan?['name'] as String?,
      planPrice: plan?['price'] as int?,
    );
  }
}

class ApiSubscriptionPlan {
  const ApiSubscriptionPlan({
    required this.id,
    required this.name,
    required this.durationDays,
    required this.price,
  });
  final String id, name;
  final int durationDays, price;

  factory ApiSubscriptionPlan.fromJson(Map<String, dynamic> json) => ApiSubscriptionPlan(
    id: json['id'] as String,
    name: json['name'] as String,
    durationDays: json['duration_days'] as int,
    price: json['price'] as int,
  );
}

class ApiPayment {
  const ApiPayment({
    required this.id,
    required this.orderId,
    required this.grossAmount,
    required this.transactionStatus,
    required this.createdAt,
    this.paymentType,
    this.paymentChannel,
    this.paidAt,
    this.title,
    this.vaNumber,
    this.bank,
    this.billerCode,
    this.billKey,
    this.qrUrl,
    this.qrString,
    this.deeplinkUrl,
    this.paymentCode,
    this.store,
    this.expiryTime,
    this.instructions = const [],
  });
  final String id, orderId, transactionStatus;
  final int grossAmount;
  final String? paymentType;
  final String? paymentChannel;
  final DateTime createdAt;
  final DateTime? paidAt;
  final String? title;
  final String? vaNumber;
  final String? bank;
  final String? billerCode;
  final String? billKey;
  final String? qrUrl;
  final String? qrString;
  final String? deeplinkUrl;
  final String? paymentCode;
  final String? store;
  final String? expiryTime;
  final List<String> instructions;

  bool get isPaid =>
      transactionStatus == 'settlement' ||
      transactionStatus == 'capture' ||
      transactionStatus == 'paid';

  bool get isFailed =>
      transactionStatus == 'expire' ||
      transactionStatus == 'cancel' ||
      transactionStatus == 'deny';

  factory ApiPayment.fromJson(Map<String, dynamic> json) => ApiPayment(
    id: json['id'] as String,
    orderId: json['order_id'] as String,
    grossAmount: json['gross_amount'] as int,
    transactionStatus: json['transaction_status'] as String,
    paymentType: json['payment_type'] as String?,
    paymentChannel: json['payment_channel'] as String?,
    createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ?? DateTime.now(),
    paidAt: json['paid_at'] != null ? DateTime.tryParse(json['paid_at'] as String) : null,
    title: json['title'] as String?,
    vaNumber: json['va_number'] as String?,
    bank: json['bank'] as String?,
    billerCode: json['biller_code'] as String?,
    billKey: json['bill_key'] as String?,
    qrUrl: json['qr_url'] as String?,
    qrString: json['qr_string'] as String?,
    deeplinkUrl: json['deeplink_url'] as String?,
    paymentCode: json['payment_code'] as String?,
    store: json['store'] as String?,
    expiryTime: json['expiry_time'] as String?,
    instructions: (json['instructions'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        const [],
  );
}

class ApiSoundPack {
  const ApiSoundPack({
    required this.id,
    required this.title,
    required this.price,
    required this.isPremiumOnly,
    required this.createdAt,
  });
  final String id, title;
  final int price;
  final bool isPremiumOnly;
  final DateTime createdAt;

  factory ApiSoundPack.fromJson(Map<String, dynamic> json) => ApiSoundPack(
    id: json['id'] as String,
    title: json['title'] as String,
    price: json['price'] as int,
    isPremiumOnly: json['is_premium_only'] as bool,
    createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ?? DateTime.now(),
  );
}

class ApiOwnedPack {
  const ApiOwnedPack({
    required this.soundPackId,
    required this.title,
    required this.purchasedAt,
  });
  final String soundPackId, title;
  final DateTime purchasedAt;

  factory ApiOwnedPack.fromJson(Map<String, dynamic> json) => ApiOwnedPack(
    soundPackId: json['sound_pack_id'] as String,
    title: json['title'] as String,
    purchasedAt: DateTime.tryParse(json['purchased_at'] as String? ?? '') ?? DateTime.now(),
  );
}

class ApiAiQuota {
  const ApiAiQuota({
    required this.isPro,
    required this.freeLimitMinutes,
    required this.usedTodayMinutes,
    this.remainingMinutes,
  });
  final bool isPro;
  final int freeLimitMinutes, usedTodayMinutes;
  final int? remainingMinutes; // null = unlimited (PRO)

  factory ApiAiQuota.fromJson(Map<String, dynamic> json) => ApiAiQuota(
    isPro: json['is_pro'] as bool,
    freeLimitMinutes: json['free_limit_minutes'] as int,
    usedTodayMinutes: json['used_today_minutes'] as int,
    remainingMinutes: json['remaining_minutes'] as int?,
  );
}

class ApiScanResult {
  const ApiScanResult({
    required this.sceneCode,
    required this.sceneName,
    required this.quota,
    this.audioPath,
  });
  final String sceneCode, sceneName;
  final String? audioPath;
  final ApiAiQuota quota;

  factory ApiScanResult.fromJson(Map<String, dynamic> json) => ApiScanResult(
    sceneCode: json['scene_code'] as String,
    sceneName: json['scene_name'] as String,
    audioPath: json['audio_path'] as String?,
    quota: ApiAiQuota.fromJson(json['quota'] as Map<String, dynamic>),
  );
}

class ApiScene {
  const ApiScene({required this.id, required this.code, required this.name, this.defaultAudioPath});
  final String id, code, name;
  final String? defaultAudioPath;

  factory ApiScene.fromJson(Map<String, dynamic> json) => ApiScene(
    id: json['id'] as String,
    code: json['code'] as String,
    name: json['name'] as String,
    defaultAudioPath: json['default_audio_path'] as String?,
  );
}

class ApiPanelScanResult {
  const ApiPanelScanResult({
    required this.soundpack,
    required this.resolvedPackId,
    required this.activePackIds,
    required this.weatherOrSetting,
    required this.mood,
    required this.sfxTriggers,
    required this.confidence,
    required this.ambientTrack,
    required this.ambientAssetPath,
    required this.sfxTracks,
    required this.sfxAssetPaths,
    required this.shouldSwitch,
    required this.transitionType,
    required this.fadeDurationMs,
    required this.fallback,
    this.message,
    this.latencyMs = 0,
  });

  final String soundpack;
  final String resolvedPackId;
  final List<String> activePackIds;
  final String weatherOrSetting;
  final String mood;
  final List<String> sfxTriggers;
  final double confidence;
  final String ambientTrack;
  final String ambientAssetPath;
  final List<String> sfxTracks;
  final List<String> sfxAssetPaths;
  final bool shouldSwitch;
  final String transitionType;
  final int fadeDurationMs;
  final bool fallback;
  final String? message;
  final int latencyMs;

  factory ApiPanelScanResult.fromJson(
    Map<String, dynamic> json, {
    int latencyMs = 0,
  }) {
    final analysis = (json['analysis'] as Map<String, dynamic>?) ?? const {};
    return ApiPanelScanResult(
      soundpack: json['soundpack'] as String? ?? 'Origin',
      resolvedPackId: json['resolved_pack_id'] as String? ?? 'origin',
      activePackIds: (json['active_pack_ids'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const ['origin'],
      weatherOrSetting: analysis['weather_or_setting'] as String? ?? 'none',
      mood: analysis['mood'] as String? ?? 'neutral',
      sfxTriggers: (analysis['sfx_triggers'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      confidence: (analysis['confidence'] as num?)?.toDouble() ?? 0.0,
      ambientTrack: json['ambient_track'] as String? ?? 'Chill_Standby_Neutral',
      ambientAssetPath: json['ambient_asset_path'] as String? ??
          'assets/audio/Original/Chill_Standby_Neutral.mp3',
      sfxTracks: (json['sfx_tracks'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      sfxAssetPaths: (json['sfx_asset_paths'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      shouldSwitch: json['should_switch'] as bool? ?? false,
      transitionType: json['transition_type'] as String? ?? 'none',
      fadeDurationMs: (json['fade_duration_ms'] as num?)?.toInt() ?? 700,
      fallback: json['fallback'] as bool? ?? false,
      message: json['message'] as String?,
      latencyMs: latencyMs,
    );
  }
}

// ---------------------------------------------------------------------------
// Service
// ---------------------------------------------------------------------------

class ApiService {
  ApiService({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      baseUrl = baseUrl ??
          (const String.fromEnvironment('AUDICO_API_URL').isNotEmpty
              ? const String.fromEnvironment('AUDICO_API_URL')
              : (kIsWeb ? 'http://localhost:8000' : 'http://10.0.2.2:8000'));

  final http.Client _client;
  final String baseUrl;
  String? _token;

  bool get isAuthenticated => _token != null;
  String? get token => _token;
  void setToken(String? value) => _token = value;

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    if (_token != null) 'Authorization': 'Bearer $_token',
  };

  // -------------------------------------------------------------------------
  // Core request helper
  // -------------------------------------------------------------------------

  Future<dynamic> _request(
    String method,
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    final uri = Uri.parse('$baseUrl$path');
    late http.Response response;
    try {
      response = await switch (method) {
        'GET' => _client.get(uri, headers: _headers),
        'PUT' => _client.put(uri, headers: _headers, body: jsonEncode(body)),
        'DELETE' => _client.delete(uri, headers: _headers),
        _ => _client.post(uri, headers: _headers, body: jsonEncode(body)),
      }.timeout(const Duration(seconds: 10));
    } catch (_) {
      throw ApiException('Server backend tidak dapat dijangkau ($baseUrl). Pastikan server aktif.');
    }

    if (response.body.isEmpty) return <String, dynamic>{};
    final decoded = jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final rawDetail = decoded is Map ? decoded['detail'] : null;
      if (rawDetail is Map) {
        throw ApiException(
          rawDetail['message']?.toString() ?? 'Permintaan gagal',
          statusCode: response.statusCode,
          code: rawDetail['code']?.toString(),
          email: rawDetail['email']?.toString(),
        );
      }
      final detail = rawDetail?.toString() ?? 'Permintaan gagal';
      throw ApiException(detail, statusCode: response.statusCode);
    }
    return decoded;
  }

  // -------------------------------------------------------------------------
  // Auth (Email + Password dengan OTP Email & Login Google)
  // -------------------------------------------------------------------------

  /// Daftar akun baru dengan Email + Password -> server mengirim kode OTP ke email.
  Future<ApiRegisterOtpResult> registerWithOtp({
    required String name,
    required String email,
    required String password,
  }) async {
    final data = await _request(
      'POST',
      '/api/auth/register',
      {'name': name, 'email': email, 'password': password},
    ) as Map<String, dynamic>;
    return ApiRegisterOtpResult.fromJson(data);
  }

  /// Konfirmasi kode OTP 6 digit pendaftaran -> aktifkan akun & simpan JWT.
  Future<ApiUser> verifyEmailOtp({
    required String email,
    required String otp,
  }) async {
    final data = await _request(
      'POST',
      '/api/auth/verify-otp',
      {'email': email, 'otp': otp},
    ) as Map<String, dynamic>;
    _token = data['access_token'] as String;
    return ApiUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  /// Kirim ulang kode OTP 6 digit ke email pengguna yang belum terverifikasi.
  Future<ApiRegisterOtpResult> resendEmailOtp({required String email}) async {
    final data = await _request(
      'POST',
      '/api/auth/resend-otp',
      {'email': email},
    ) as Map<String, dynamic>;
    return ApiRegisterOtpResult.fromJson(data);
  }

  /// Login dengan Email + Password (hanya untuk akun yang sudah terverifikasi OTP).
  Future<ApiUser> loginWithEmail({
    required String email,
    required String password,
  }) async {
    final data = await _request(
      'POST',
      '/api/auth/login',
      {'email': email, 'password': password},
    ) as Map<String, dynamic>;
    _token = data['access_token'] as String;
    return ApiUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  /// Ambil konfigurasi autentikasi publik dari backend (mis. GOOGLE_CLIENT_ID).
  Future<String> getGoogleClientId() async {
    final data = await _request('GET', '/api/auth/config') as Map<String, dynamic>;
    return (data['google_client_id'] as String? ?? '').trim();
  }

  /// Login / daftar instan menggunakan Google ID Token (Android) atau Access Token (Web).
  Future<ApiUser> loginWithGoogle({String? idToken, String? accessToken}) async {
    final data = await _request(
      'POST',
      '/api/auth/google',
      {
        if (idToken != null && idToken.isNotEmpty) 'id_token': idToken,
        if (accessToken != null && accessToken.isNotEmpty) 'access_token': accessToken,
      },
    ) as Map<String, dynamic>;
    _token = data['access_token'] as String;
    return ApiUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  /// Helper kompatibilitas login email.
  Future<ApiUser> authenticate({
    required String name,
    required String email,
    required String password,
    required bool register,
  }) async {
    if (register) {
      throw ApiException('Gunakan registerWithOtp() dan verifyEmailOtp() untuk pendaftaran.');
    }
    return loginWithEmail(email: email, password: password);
  }

  /// Ambil data profil pengguna yang sedang login.
  Future<ApiUser> getMe() async {
    final data = await _request('GET', '/api/auth/me') as Map<String, dynamic>;
    return ApiUser.fromJson(data);
  }

  /// Update nama tampilan pengguna (email tidak diubah di endpoint ini).
  Future<ApiUser> updateDisplayName({required String name}) async {
    final data = await _request('PUT', '/api/auth/profile', {'name': name})
        as Map<String, dynamic>;
    return ApiUser.fromJson(data);
  }

  /// Kompatibilitas lama untuk update nama.
  Future<ApiUser> updateProfile({required String name, required String email}) async {
    final data = await _request('PUT', '/api/auth/profile', {'name': name, 'email': email})
        as Map<String, dynamic>;
    return ApiUser.fromJson(data);
  }

  /// Minta OTP ke alamat email baru (khusus akun belum tertaut Google).
  Future<ApiRegisterOtpResult> requestEmailChange({required String newEmail}) async {
    final data = await _request('POST', '/api/auth/email-change/request', {
      'new_email': newEmail,
    }) as Map<String, dynamic>;
    return ApiRegisterOtpResult.fromJson(data);
  }

  /// Konfirmasi OTP email baru dan perbarui email pada user_id yang sama.
  Future<ApiUser> confirmEmailChange({
    required String newEmail,
    required String otp,
  }) async {
    final data = await _request('POST', '/api/auth/email-change/confirm', {
      'email': newEmail,
      'otp': otp,
    }) as Map<String, dynamic>;
    return ApiUser.fromJson(data);
  }

  /// Buat kata sandi pertama kali untuk akun murni Google (tanpa sandi lama).
  Future<ApiUser> setPassword({
    required String newPassword,
    required String confirmPassword,
  }) async {
    final data = await _request('POST', '/api/auth/password/set', {
      'new_password': newPassword,
      'confirm_password': confirmPassword,
    }) as Map<String, dynamic>;
    return ApiUser.fromJson(data);
  }

  /// Ubah password. Membutuhkan password lama yang benar.
  Future<ApiUser?> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    final data = await _request('PUT', '/api/auth/password', {
      'old_password': oldPassword,
      'new_password': newPassword,
    });
    if (data is Map<String, dynamic> && data['user'] is Map<String, dynamic>) {
      return ApiUser.fromJson(data['user'] as Map<String, dynamic>);
    }
    return null;
  }

  /// Minta kode OTP ke email aktif untuk Reset Kata Sandi.
  Future<ApiRegisterOtpResult> requestPasswordResetOtp() async {
    final data = await _request('POST', '/api/auth/password/reset/request')
        as Map<String, dynamic>;
    return ApiRegisterOtpResult.fromJson(data);
  }

  /// Konfirmasi kode OTP email + simpan kata sandi baru (Reset Kata Sandi).
  Future<ApiUser> confirmPasswordReset({
    required String otp,
    required String newPassword,
    required String confirmPassword,
  }) async {
    final data = await _request('POST', '/api/auth/password/reset/confirm', {
      'otp': otp,
      'new_password': newPassword,
      'confirm_password': confirmPassword,
    }) as Map<String, dynamic>;
    return ApiUser.fromJson(data);
  }

  /// Logout — menghapus token lokal dan memberi tahu server.
  Future<void> logout() async {
    if (_token != null) {
      try {
        await _request('POST', '/api/auth/logout');
      } catch (_) {}
    }
    _token = null;
  }

  // -------------------------------------------------------------------------
  // Subscription
  // -------------------------------------------------------------------------

  /// Status PRO pengguna (aktif / kapan berakhir).
  Future<ApiSubscriptionStatus> getSubscriptionStatus() async {
    final data = await _request('GET', '/api/subscription/status') as Map<String, dynamic>;
    return ApiSubscriptionStatus.fromJson(data);
  }

  /// Daftar paket langganan yang tersedia.
  Future<List<ApiSubscriptionPlan>> getSubscriptionPlans() async {
    final data = await _request('GET', '/api/subscription/plans') as List<dynamic>;
    return data.map((e) => ApiSubscriptionPlan.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Upgrade ke PRO (Midtrans Core API in-app).
  Future<ApiPayment> upgradeToPro({
    required String planId,
    String paymentMethod = 'qris',
    String? paymentChannel,
  }) async {
    final data = await _request('POST', '/api/subscription/upgrade', {
      'plan_id': planId,
      'payment_method': paymentMethod,
      if (paymentChannel != null) 'payment_channel': paymentChannel,
    }) as Map<String, dynamic>;
    return ApiPayment.fromJson(data);
  }

  // -------------------------------------------------------------------------
  // Sound Packs
  // -------------------------------------------------------------------------

  /// Ambil manifest lengkap seluruh soundpack dinamis (Origin + Marketplace + Pack baru Admin Panel).
  Future<List<SoundPack>> getSoundpackManifests() async {
    final data = await _request('GET', '/api/scanner/soundpacks') as List<dynamic>;
    return data
        .whereType<Map<String, dynamic>>()
        .map(SoundPack.fromManifestJson)
        .toList();
  }

  /// Katalog Sound Pack di Marketplace. Opsional filter berdasarkan query [q].
  Future<List<ApiSoundPack>> getSoundPacks({String? q}) async {
    final path = q != null && q.isNotEmpty
        ? '/api/sound-packs?q=${Uri.encodeQueryComponent(q)}'
        : '/api/sound-packs';
    final data = await _request('GET', path) as List<dynamic>;
    return data.map((e) => ApiSoundPack.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Daftar Sound Pack yang sudah dimiliki pengguna.
  Future<List<ApiOwnedPack>> getOwnedSoundPacks() async {
    final data = await _request('GET', '/api/sound-packs/owned') as List<dynamic>;
    return data.map((e) => ApiOwnedPack.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Beli Sound Pack (Midtrans Core API in-app).
  Future<ApiPayment> buySoundPack({
    required String packId,
    String paymentMethod = 'qris',
    String? paymentChannel,
  }) async {
    final data = await _request('POST', '/api/sound-packs/$packId/buy', {
      'payment_method': paymentMethod,
      if (paymentChannel != null) 'payment_channel': paymentChannel,
    }) as Map<String, dynamic>;
    return ApiPayment.fromJson(data);
  }

  /// URL proxy gambar QR Midtrans lewat backend agar aman dari CORS di Flutter Web.
  String qrProxyUrl(String qrUrl) =>
      '$baseUrl/api/payments/qr-proxy?url=${Uri.encodeQueryComponent(qrUrl)}';

  // -------------------------------------------------------------------------
  // Payments
  // -------------------------------------------------------------------------

  /// Riwayat semua transaksi pengguna.
  Future<List<ApiPayment>> getPayments() async {
    final data = await _request('GET', '/api/payments') as List<dynamic>;
    return data.map((e) => ApiPayment.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Detail satu transaksi berdasarkan [paymentId].
  Future<ApiPayment> getPayment(String paymentId) async {
    final data = await _request('GET', '/api/payments/$paymentId') as Map<String, dynamic>;
    return ApiPayment.fromJson(data);
  }

  /// Sinkronisasi status pembayaran langsung ke Midtrans Sandbox API.
  Future<ApiPayment> syncPaymentStatus(String orderId) async {
    final data = await _request('POST', '/api/payments/$orderId/sync') as Map<String, dynamic>;
    return ApiPayment.fromJson(data);
  }

  // -------------------------------------------------------------------------
  // AI Quota & Scan
  // -------------------------------------------------------------------------

  /// Kuota harian AI pengguna (PRO = unlimited, Gratis = terbatas).
  Future<ApiAiQuota> getAiQuota() async {
    final data = await _request('GET', '/api/ai/quota') as Map<String, dynamic>;
    return ApiAiQuota.fromJson(data);
  }

  /// Catat hasil scan AI dan perbarui kuota harian.
  /// [sceneCode] adalah kode suasana dari model AI, [durationSeconds] durasi sesi.
  Future<ApiScanResult> recordScan({
    required String sceneCode,
    required int durationSeconds,
  }) async {
    final data = await _request('POST', '/api/ai/scan', {
      'scene_code': sceneCode,
      'duration_seconds': durationSeconds,
    }) as Map<String, dynamic>;
    return ApiScanResult.fromJson(data);
  }

  // -------------------------------------------------------------------------
  // Scenes & Settings
  // -------------------------------------------------------------------------

  /// Daftar kelas suasana/cuaca yang dikenali model AI.
  Future<List<ApiScene>> getScenes() async {
    final data = await _request('GET', '/api/scenes') as List<dynamic>;
    return data.map((e) => ApiScene.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Cek koneksi & latensi server backend nyata (`GET /health`).
  /// Mengembalikan latensi dalam milidetik jika online, atau `null` jika offline.
  Future<int?> checkHealth() async {
    final sw = Stopwatch()..start();
    try {
      final res = await _client
          .get(Uri.parse('$baseUrl/health'))
          .timeout(const Duration(seconds: 4));
      sw.stop();
      return res.statusCode == 200 ? sw.elapsedMilliseconds : null;
    } catch (_) {
      return null;
    }
  }

  /// Kirim gambar panel komik nyata ke `POST /api/scanner/analyze-panel`.
  Future<ApiPanelScanResult> analyzePanel({
    required Uint8List imageBytes,
    required String filename,
    String? currentTrack,
    List<String>? activePackIds,
  }) async {
    final sw = Stopwatch()..start();
    final uri = Uri.parse('$baseUrl/api/scanner/analyze-panel');
    final req = http.MultipartRequest('POST', uri);
    if (_token != null) {
      req.headers['Authorization'] = 'Bearer $_token';
    }
    if (currentTrack != null && currentTrack.isNotEmpty) {
      req.fields['current_track'] = currentTrack;
    }
    if (activePackIds != null && activePackIds.isNotEmpty) {
      req.fields['active_pack_ids'] = activePackIds.join(',');
    }
    req.files.add(
      http.MultipartFile.fromBytes(
        'image',
        imageBytes,
        filename: filename.isNotEmpty ? filename : 'panel.jpg',
      ),
    );

    late http.Response response;
    try {
      final streamed = await _client.send(req).timeout(const Duration(seconds: 45));
      response = await http.Response.fromStream(streamed);
    } catch (e) {
      throw ApiException('Gagal mengirim panel komik ke Server AI: $e');
    }
    sw.stop();

    final decoded = response.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        decoded['detail']?.toString() ?? 'Analisis panel gagal',
        statusCode: response.statusCode,
      );
    }
    return ApiPanelScanResult.fromJson(decoded, latencyMs: sw.elapsedMilliseconds);
  }

  /// Ambil nilai satu pengaturan aplikasi (mis. 'free_ai_minutes').
  Future<String?> getSetting(String key) async {
    try {
      final data = await _request('GET', '/api/settings/$key') as Map<String, dynamic>;
      return data['value'] as String?;
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }
}
