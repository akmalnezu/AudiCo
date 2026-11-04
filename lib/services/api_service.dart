import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

// ---------------------------------------------------------------------------
// Exceptions
// ---------------------------------------------------------------------------

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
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
  });
  final String id, name, email;
  final DateTime createdAt;

  factory ApiUser.fromJson(Map<String, dynamic> json) => ApiUser(
    id: json['id'] as String,
    name: json['name'] as String,
    email: json['email'] as String,
    createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ?? DateTime.now(),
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
    this.paidAt,
    this.title,
  });
  final String id, orderId, transactionStatus;
  final int grossAmount;
  final String? paymentType;
  final DateTime createdAt;
  final DateTime? paidAt;
  final String? title;

  factory ApiPayment.fromJson(Map<String, dynamic> json) => ApiPayment(
    id: json['id'] as String,
    orderId: json['order_id'] as String,
    grossAmount: json['gross_amount'] as int,
    transactionStatus: json['transaction_status'] as String,
    paymentType: json['payment_type'] as String?,
    createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ?? DateTime.now(),
    paidAt: json['paid_at'] != null ? DateTime.tryParse(json['paid_at'] as String) : null,
    title: json['title'] as String?,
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
      throw ApiException('Server tidak dapat dijangkau. Menggunakan mode demo.');
    }

    if (response.body.isEmpty) return <String, dynamic>{};
    final decoded = jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final detail = (decoded is Map ? decoded['detail']?.toString() : null) ?? 'Permintaan gagal';
      throw ApiException(detail, statusCode: response.statusCode);
    }
    return decoded;
  }

  // -------------------------------------------------------------------------
  // Auth
  // -------------------------------------------------------------------------

  /// Daftar atau login. Menyimpan token di memori.
  Future<ApiUser> authenticate({
    required String name,
    required String email,
    required String password,
    required bool register,
  }) async {
    final data = await _request(
      'POST',
      register ? '/api/auth/register' : '/api/auth/login',
      {if (register) 'name': name, 'email': email, 'password': password},
    ) as Map<String, dynamic>;
    _token = data['access_token'] as String;
    return ApiUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  /// Ambil data profil pengguna yang sedang login.
  Future<ApiUser> getMe() async {
    final data = await _request('GET', '/api/auth/me') as Map<String, dynamic>;
    return ApiUser.fromJson(data);
  }

  /// Update nama dan email.
  Future<ApiUser> updateProfile({required String name, required String email}) async {
    final data = await _request('PUT', '/api/auth/profile', {'name': name, 'email': email})
        as Map<String, dynamic>;
    return ApiUser.fromJson(data);
  }

  /// Ubah password. Membutuhkan password lama yang benar.
  Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    await _request('PUT', '/api/auth/password', {
      'old_password': oldPassword,
      'new_password': newPassword,
    });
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

  /// Upgrade ke PRO. Mengembalikan detail transaksi.
  Future<ApiPayment> upgradeToPro({
    required String planId,
    String paymentMethod = 'QRIS',
  }) async {
    final data = await _request('POST', '/api/subscription/upgrade', {
      'plan_id': planId,
      'payment_method': paymentMethod,
    }) as Map<String, dynamic>;
    return ApiPayment.fromJson(data);
  }

  // -------------------------------------------------------------------------
  // Sound Packs
  // -------------------------------------------------------------------------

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

  /// Beli Sound Pack. Mengembalikan detail transaksi.
  Future<ApiPayment> buySoundPack({
    required String packId,
    String paymentMethod = 'QRIS',
  }) async {
    final data = await _request('POST', '/api/sound-packs/$packId/buy', {
      'payment_method': paymentMethod,
    }) as Map<String, dynamic>;
    return ApiPayment.fromJson(data);
  }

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
