import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';

import 'onboarding.dart';
import 'shop_flow.dart';
import 'account_flow.dart';
import 'soundpack_settings_screen.dart';
import '../theme/app_theme.dart';
import '../models/sound_pack.dart';
import '../widgets/design.dart';
import '../services/api_service.dart';
import '../services/audio_service.dart';
import '../services/google_auth_service.dart';
import '../services/screen_scanner_service.dart';
import '../services/panel_picker.dart';
import '../services/token_storage.dart';

class AudiCoShell extends StatefulWidget {
  const AudiCoShell({super.key});
  @override
  State<AudiCoShell> createState() => _AudiCoShellState();
}

class _AudiCoShellState extends State<AudiCoShell> {
  final api = ApiService();
  final audio = AudioService();
  final screenScanner = ScreenScannerService();

  bool entered = false;
  bool restoringSession = true;
  String name = '', email = '';
  int tab = 0;

  final orders = <DemoOrder>[];
  final owned = <String>{};
  final activePackIds = <String>{'origin'};
  final _manuallyDisabledPackIds = <String>{};
  bool pro = false;
  DateTime? proEndsAt;

  // Status server & kuota AI nyata dari backend
  bool serverOnline = true;
  int? aiLatencyMs;
  int freeLimitMinutes = 15;
  int usedTodayMinutes = 0;
  int? remainingMinutes = 15;

  // Status AI Comic Panel Scanner nyata
  bool scanActive = false;
  bool analyzingPanel = false;
  ApiPanelScanResult? lastScan;
  String? scannerError;
  StreamSubscription<dynamic>? _frameSub;
  DateTime? _scanSessionStart;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    await _checkServerHealth();
    try {
      final savedToken = await TokenStorage.loadToken();
      if (savedToken != null && savedToken.isNotEmpty) {
        api.setToken(savedToken);
        final user = await api.getMe();
        if (!mounted) return;
        setState(() {
          name = user.name;
          email = user.email;
          entered = true;
        });
        await syncUserData();
      }
    } catch (_) {
      // Token kedaluwarsa atau tidak valid -> hapus dan arahkan ke Welcome
      api.setToken(null);
      await TokenStorage.clearToken();
    } finally {
      if (mounted) setState(() => restoringSession = false);
    }
  }

  @override
  void dispose() {
    _frameSub?.cancel();
    screenScanner.stopScreenScan();
    audio.dispose();
    super.dispose();
  }

  Future<void> _checkServerHealth() async {
    final latency = await api.checkHealth();
    if (!mounted) return;
    setState(() {
      serverOnline = latency != null;
      aiLatencyMs = latency;
    });
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _completeSignIn(ApiUser user) async {
    if (api.token != null) {
      await TokenStorage.saveToken(api.token!);
    }
    if (!mounted) return;
    setState(() {
      name = user.name;
      email = user.email;
      entered = true;
    });
    await syncUserData();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    permissions();
  }

  void auth(bool register) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (c) => AuthScreen(
          register: register,
          onLoginEmail: (e, p) async {
            final user = await api.loginWithEmail(email: e, password: p);
            await _completeSignIn(user);
          },
          onRegisterEmail: (n, e, p) =>
              api.registerWithOtp(name: n, email: e, password: p),
          onVerifyOtp: (e, otp) async {
            final user = await api.verifyEmailOtp(email: e, otp: otp);
            await _completeSignIn(user);
          },
          onResendOtp: (e) => api.resendEmailOtp(email: e),
          onLoginGoogle: () async {
            final serverClientId = GoogleAuthService.webClientId.isEmpty
                ? await api.getGoogleClientId()
                : GoogleAuthService.webClientId;
            final tokens = await GoogleAuthService.signInAndGetTokens(
              fallbackClientId: serverClientId,
            );
            if (tokens == null) return; // Pengguna membatalkan popup Google
            final user = await api.loginWithGoogle(
              idToken: tokens.idToken,
              accessToken: tokens.accessToken,
            );
            await _completeSignIn(user);
          },
        ),
      ),
    );
  }

  Future<void> syncUserData() async {
    if (!api.isAuthenticated) return;
    await _checkServerHealth();
    try {
      final sub = await api.getSubscriptionStatus();
      final payments = await api.getPayments();
      final ownedPacks = await api.getOwnedSoundPacks();
      final quota = await api.getAiQuota();
      if (!mounted) return;
      setState(() {
        pro = sub.isPro;
        proEndsAt = sub.endsAt;
        freeLimitMinutes = quota.freeLimitMinutes;
        usedTodayMinutes = quota.usedTodayMinutes;
        remainingMinutes = quota.remainingMinutes;
        orders.clear();
        for (final p in payments) {
          final isSub = p.orderId.startsWith('SUB-');
          final o = DemoOrder(
            id: p.orderId,
            title: p.title ?? (isSub ? 'AudiCo PRO • 1 bulan' : 'Sound Pack'),
            amount: p.grossAmount,
            method: p.paymentType ?? 'QRIS',
            created: p.createdAt,
            subscription: isSub,
          )..paid = p.isPaid;
          orders.add(o);
        }
        owned.clear();
        for (final op in ownedPacks) {
          owned.add(op.title);
          // Otomatis aktifkan soundpack premium yang dimiliki ke Merged Pool
          // kecuali user sengaja menonaktifkannya di Pengaturan Soundpack
          for (final pack in SoundPack.catalog) {
            if (pack.title.toLowerCase() == op.title.toLowerCase() &&
                !_manuallyDisabledPackIds.contains(pack.id)) {
              activePackIds.add(pack.id);
            }
          }
        }
      });
    } catch (e) {
      debugPrint('AudiCo syncUserData error: $e');
    }
  }

  void permissions() => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (c) => PermissionsScreen(onContinue: () => Navigator.pop(c)),
    ),
  );

  // -------------------------------------------------------------------------
  // Real AI Comic Panel Scanner + Audio Engine
  // -------------------------------------------------------------------------

  Future<void> _processPanelBytes(
    Uint8List bytes, {
    String filename = 'panel.jpg',
  }) async {
    if (analyzingPanel) return;
    if (!pro && remainingMinutes != null && remainingMinutes! <= 0) {
      _toast('Kuota AI harian habis. Upgrade ke PRO untuk scan tanpa batas.');
      await _stopNativeScan();
      return;
    }

    setState(() {
      analyzingPanel = true;
      scannerError = null;
    });

    try {
      final res = await api.analyzePanel(
        imageBytes: bytes,
        filename: filename,
        currentTrack: audio.currentTrack,
        activePackIds: activePackIds.toList(),
      );
      if (!mounted) return;

      debugPrint(
        '[AudiCo] Panel analyzed: pack=${res.resolvedPackId} track=${res.ambientTrack} '
        'conf=${res.confidence} switch=${res.shouldSwitch} fallback=${res.fallback} msg=${res.message}',
      );
      setState(() {
        lastScan = res;
        aiLatencyMs = res.latencyMs;
        serverOnline = true;
        if (res.fallback) {
          scannerError = res.message;
        }
      });

      // Terapkan transisi audio nyata (smooth fade ambient + overlay one-shot SFX)
      if (res.shouldSwitch || audio.currentTrack == null) {
        await audio.crossfadeToTrack(
          res.ambientTrack,
          assetPath: res.ambientAssetPath,
          fadeDurationMs: res.fadeDurationMs,
          force: audio.currentTrack == null,
        );
      }
      if (res.sfxTracks.isNotEmpty) {
        await audio.playSfxTracks(
          res.sfxTracks,
          assetPaths: res.sfxAssetPaths,
        );
        if (pro) {
          await screenScanner.triggerHaptic();
        }
      }

      final pct = (res.confidence * 100).round();
      await screenScanner.updateOverlayText(
        res.fallback ? 'Fallback • Standby' : '${res.ambientTrack} • $pct%',
      );

      if (mounted) setState(() {});
    } catch (e) {
      final msg = e.toString().replaceAll('Exception: ', '');
      await screenScanner.updateOverlayText('Error AI');
      if (mounted) {
        setState(() {
          scannerError = msg;
        });
      }
    } finally {
      if (mounted) setState(() => analyzingPanel = false);
    }
  }

  Future<void> _toggleNativeScreenScan() async {
    if (scanActive) {
      await _stopNativeScan();
      return;
    }
    if (!pro && remainingMinutes != null && remainingMinutes! <= 0) {
      _toast('Kuota AI harian habis. Upgrade ke PRO untuk melanjutkan.');
      upgrade();
      return;
    }

    // Pasang listener stream frame SEBELUM memulai MediaProjection agar frame pertama tidak terlewat
    await _frameSub?.cancel();
    _frameSub = screenScanner.frameStream.listen((event) {
      if (event == 'STOPPED') {
        _stopNativeScan();
      } else if (event is Uint8List) {
        _processPanelBytes(event, filename: 'screen_panel.jpg');
      }
    });

    final started = await screenScanner.startScreenScan();
    if (!started) {
      await _frameSub?.cancel();
      _frameSub = null;
      _toast('Izin perekaman layar (MediaProjection) ditolak.');
      return;
    }

    _scanSessionStart = DateTime.now();

    // Mulai latar santai netral (Chill_Standby_Neutral) segera setelah izin MediaProjection disetujui
    await audio.crossfadeToTrack(
      'Chill_Standby_Neutral',
      assetPath: 'assets/audio/Original/Chill_Standby_Neutral.mp3',
      fadeDurationMs: 400,
      force: true,
    );
    await screenScanner.updateOverlayText('Chill_Standby_Neutral');

    if (mounted) {
      setState(() {
        scanActive = true;
        scannerError = null;
      });
    }
    _toast('Scan layar aktif. Buka aplikasi komik favoritmu sekarang.');
  }

  Future<void> _stopNativeScan() async {
    await _frameSub?.cancel();
    _frameSub = null;
    await screenScanner.stopScreenScan();
    await audio.stop();

    // Catat durasi sesi ke backend untuk kuota harian
    if (_scanSessionStart != null && api.isAuthenticated) {
      final elapsedSec = DateTime.now()
          .difference(_scanSessionStart!)
          .inSeconds
          .clamp(1, 300);
      _scanSessionStart = null;
      try {
        await api.recordScan(
          sceneCode: _sceneCodeForQuota(lastScan?.weatherOrSetting),
          durationSeconds: elapsedSec,
        );
        await syncUserData();
      } catch (_) {}
    }

    if (mounted) setState(() => scanActive = false);
  }

  String _sceneCodeForQuota(String? weather) {
    if (weather == 'rain' || weather == 'forest' || weather == 'night') {
      return weather!;
    }
    return 'rain';
  }

  Future<void> _scanPanelFromImagePicker() async {
    if (!pro && remainingMinutes != null && remainingMinutes! <= 0) {
      _toast('Kuota AI harian habis. Upgrade ke PRO untuk scan tanpa batas.');
      upgrade();
      return;
    }
    final picked = await pickComicPanelImage();
    if (picked == null) return;
    await _processPanelBytes(picked.bytes, filename: picked.filename);
    if (api.isAuthenticated) {
      try {
        await api.recordScan(
          sceneCode: _sceneCodeForQuota(lastScan?.weatherOrSetting),
          durationSeconds: 30,
        );
        await syncUserData();
      } catch (_) {}
    }
  }

  Future<void> _toggleAudioPlayback() async {
    if (audio.isPlaying) {
      await audio.pause();
    } else if (audio.currentTrack != null) {
      await audio.resume();
    } else {
      await audio.crossfadeToTrack(
        'Chill_Standby_Neutral',
        assetPath: 'assets/audio/Original/Chill_Standby_Neutral.mp3',
        fadeDurationMs: 400,
        force: true,
      );
    }
    if (mounted) setState(() {});
  }

  // -------------------------------------------------------------------------
  // Marketplace, Checkout & Account Flows
  // -------------------------------------------------------------------------

  void openPack(SoundPack p) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (c) => DetailScreen(
        pack: p,
        owned: owned.contains(p.title),
        onBuy: () => checkout(p.title, p.amount),
      ),
    ),
  );

  void checkout(
    String title,
    int amount, {
    bool subscription = false,
  }) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (c) => CheckoutScreen(
        title: title,
        amount: amount,
        onCreate: (method) => DemoOrder(
          id: 'AC-${DateTime.now().microsecondsSinceEpoch}',
          title: title,
          amount: amount,
          method: method,
          created: DateTime.now(),
          subscription: subscription,
        ),
        onStartMidtrans: api.isAuthenticated
            ? (method, channel) async {
                ApiPayment? created;
                if (subscription) {
                  final plans = await api.getSubscriptionPlans();
                  if (plans.isEmpty) {
                    throw ApiException('Paket langganan PRO belum tersedia di database.');
                  }
                  created = await api.upgradeToPro(
                    planId: plans.first.id,
                    paymentMethod: method,
                    paymentChannel: channel,
                  );
                } else {
                  final packs = await api.getSoundPacks();
                  final matching = packs.where(
                    (p) => p.title.toLowerCase() == title.toLowerCase(),
                  );
                  if (matching.isEmpty) {
                    throw ApiException('Sound Pack tidak ditemukan di database.');
                  }
                  created = await api.buySoundPack(
                    packId: matching.first.id,
                    paymentMethod: method,
                    paymentChannel: channel,
                  );
                }
                await syncUserData();
                return created;
              }
            : null,
        onCheckStatus: api.isAuthenticated
            ? (orderId) async {
                final updated = await api.syncPaymentStatus(orderId);
                await syncUserData();
                return updated;
              }
            : null,
        qrProxyUrl: api.qrProxyUrl,
        onPaid: (o) async {
          await syncUserData();
          if (!mounted) return;
          Navigator.pushReplacement(
            c,
            MaterialPageRoute<void>(
              builder: (_) => SuccessScreen(
                order: o,
                onHistory: () => finish(2),
                onHome: () => finish(0),
              ),
            ),
          );
        },
      ),
    ),
  );

  void finish(int index) {
    Navigator.popUntil(context, (r) => r.isFirst);
    setState(() => tab = index);
  }

  void upgrade() => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => SubscriptionScreen(
        pro: pro,
        endsAt: proEndsAt,
        onBuy: () => checkout('AudiCo PRO • 1 bulan', 29000, subscription: true),
      ),
    ),
  );

  Future<void> logout() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Keluar dari akun?'),
        content: const Text(
          'Kamu akan keluar dari akun ini. Data langganan PRO dan riwayat transaksi tersimpan aman di database.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Ya, keluar'),
          ),
        ],
      ),
    );
    if (yes == true && mounted) {
      await _stopNativeScan();
      await audio.stop();
      await api.logout();
      await GoogleAuthService.signOut();
      await TokenStorage.clearToken();
      setState(() {
        entered = false;
        name = '';
        email = '';
        orders.clear();
        owned.clear();
        _manuallyDisabledPackIds.clear();
        activePackIds
          ..clear()
          ..add('origin');
        pro = false;
        proEndsAt = null;
        lastScan = null;
        scannerError = null;
        tab = 0;
      });
    }
  }

  void openSoundpackSettings() => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (c) => SoundpackSettingsScreen(
        ownedTitles: owned,
        activePackIds: activePackIds,
        onTogglePack: (packId, enabled) {
          setState(() {
            if (enabled) {
              _manuallyDisabledPackIds.remove(packId);
              activePackIds.add(packId);
            } else {
              _manuallyDisabledPackIds.add(packId);
              activePackIds.remove(packId);
            }
          });
        },
        onOpenMarketplace: (pack) {
          Navigator.pop(c);
          openPack(pack);
        },
      ),
    ),
  );

  void saved() => openSoundpackSettings();

  void _openAudioMixer() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Audio Mixer',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Text('Volume Ambient (${(audio.ambientVolume * 100).round()}%)'),
            Slider(
              value: audio.ambientVolume,
              onChanged: (v) async {
                await audio.setAmbientVolume(v);
                setModalState(() {});
              },
            ),
            const SizedBox(height: 8),
            Text('Volume SFX Pertarungan (${(audio.sfxVolume * 100).round()}%)'),
            Slider(
              value: audio.sfxVolume,
              onChanged: (v) async {
                await audio.setSfxVolume(v);
                setModalState(() {});
              },
            ),
          ],
        ),
      ),
    ),
  );

  Widget setting(IconData icon, String title, VoidCallback onTap) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, color: AppTheme.green),
    title: Text(title),
    trailing: const Icon(Icons.chevron_right, size: 20),
    onTap: onTap,
  );

  Widget profile() => PageBody(
    children: [
      const Heading('Profil', subtitle: 'Akun dan preferensi membaca kamu.'),
      const SizedBox(height: 24),
      Panel(
        child: Row(
          children: [
            const CircleAvatar(
              radius: 28,
              backgroundColor: Color(0xFFE5EDD9),
              child: Icon(
                Icons.person_outline,
                color: AppTheme.green,
                size: 30,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name.isEmpty ? 'Pengguna AudiCo' : name,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    email,
                    style: const TextStyle(fontSize: 12, color: AppTheme.muted),
                  ),
                  const SizedBox(height: 8),
                  Tag(pro ? 'PRO AKTIF' : 'PAKET GRATIS'),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      if (!pro) ...[
        Panel(
          dark: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Buka semua fitur AudiCo',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Scan AI tanpa batas, audio adaptif penuh, dan haptic feedback.',
                style: TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.lime,
                  foregroundColor: AppTheme.green,
                ),
                onPressed: upgrade,
                child: const Text('Upgrade ke PRO'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
      ],
      setting(
        Icons.person_outline,
        'Edit profil',
        () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => EditProfileScreen(
              name: name,
              email: email,
              onSave: (n, e) async {
                final updated = await api.updateProfile(name: n, email: e);
                if (!mounted) return;
                setState(() {
                  name = updated.name;
                  email = updated.email;
                });
              },
            ),
          ),
        ),
      ),
      setting(
        Icons.lock_outline,
        'Ubah kata sandi',
        () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => ChangePasswordScreen(
              onSubmit: (oldP, newP) => api.changePassword(
                oldPassword: oldP,
                newPassword: newP,
              ),
            ),
          ),
        ),
      ),
      setting(Icons.tune, 'Audio Mixer (Ambient & SFX)', _openAudioMixer),
      setting(
        Icons.workspace_premium_outlined,
        'Langganan AudiCo PRO',
        upgrade,
      ),
      setting(
        Icons.receipt_long_outlined,
        'Riwayat transaksi',
        () => setState(() => tab = 2),
      ),
      setting(Icons.library_music_outlined, 'Pengaturan Soundpack', openSoundpackSettings),
      setting(Icons.layers_outlined, 'Perizinan Overlay & Layar', permissions),
      setting(Icons.logout, 'Keluar', logout),
      const SizedBox(height: 16),
      const Notice(
        'AudiCo • Data akun, langganan PRO, dan riwayat transaksi tersimpan di database.',
      ),
    ],
  );

  Widget home() {
    final quotaProgress = pro
        ? 1.0
        : (freeLimitMinutes > 0
            ? ((remainingMinutes ?? freeLimitMinutes) / freeLimitMinutes).clamp(0.0, 1.0)
            : 0.0);

    final trackTitle = lastScan?.ambientTrack ?? audio.currentTrack ?? 'Belum ada deteksi';
    final confidencePct = lastScan != null ? '${(lastScan!.confidence * 100).round()}%' : '-';

    return PageBody(
      children: [
        if (!serverOnline) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.red.shade200),
            ),
            child: Row(
              children: [
                Icon(Icons.cloud_off, color: Colors.red.shade700, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Anda sedang offline. Fitur deteksi AI audio tidak tersedia.',
                    style: TextStyle(color: Colors.red.shade700, fontSize: 12),
                  ),
                ),
                TextButton(
                  onPressed: _checkServerHealth,
                  child: const Text('Coba lagi'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Brand(),
            IconButton(
              tooltip: 'Audio Mixer',
              onPressed: _openAudioMixer,
              icon: const Icon(Icons.tune),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Heading(
          'Halo, ${name.isEmpty ? 'Pembaca' : name}',
          subtitle: 'Hidupkan suasana setiap panel komikmu.',
        ),
        const SizedBox(height: 20),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Tag(pro ? 'AUDICO PRO' : 'PAKET GRATIS'),
                  const Spacer(),
                  Text(
                    pro ? 'Scan tanpa batas' : 'Sisa kuota harian',
                    style: const TextStyle(color: AppTheme.muted, fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      pro
                          ? 'Tanpa batas / hari'
                          : '${remainingMinutes ?? freeLimitMinutes} / $freeLimitMinutes menit',
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.green,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      scanActive ? 'Overlay aktif' : (analyzingPanel ? 'Menganalisis...' : 'Siap memindai'),
                      textAlign: TextAlign.end,
                      style: const TextStyle(color: AppTheme.muted, fontSize: 12),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: quotaProgress,
                  minHeight: 8,
                  backgroundColor: const Color(0xFFE6EEE1),
                  color: AppTheme.green,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Tombol scan nyata: MediaProjection di Android, atau Scan Panel Komik (Gemini 2.5 Flash) di Web
        if (screenScanner.isNativeAndroid) ...[
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _toggleNativeScreenScan,
              icon: Icon(scanActive ? Icons.stop : Icons.center_focus_strong),
              label: Text(
                scanActive ? 'Hentikan scan layar' : 'Aktifkan scan layar (Overlay)',
              ),
            ),
          ),
        ] else ...[
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: analyzingPanel ? null : _scanPanelFromImagePicker,
              icon: analyzingPanel
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.document_scanner_outlined),
              label: Text(
                analyzingPanel
                    ? 'Menganalisis panel via Gemini AI...'
                    : 'Scan gambar panel komik (AI)',
              ),
            ),
          ),
        ],

        if (scannerError != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.red.shade200),
            ),
            child: Text(
              scannerError!,
              style: TextStyle(color: Colors.red.shade700, fontSize: 12),
            ),
          ),
        ],

        const SizedBox(height: 12),
        Panel(
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: serverOnline ? const Color(0xFFEAF0E5) : Colors.red.shade50,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  serverOnline ? Icons.cloud_done_outlined : Icons.cloud_off,
                  color: serverOnline ? AppTheme.green : Colors.red.shade700,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Server AI (Gemini Flash)',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      !serverOnline
                          ? 'Server tidak terhubung'
                          : (analyzingPanel
                              ? 'Memproses frame panel komik...'
                              : 'Soundpack Original • 14 audio siap'),
                      style: const TextStyle(color: AppTheme.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text('Latensi', style: TextStyle(color: AppTheme.muted, fontSize: 11)),
                  Text(
                    aiLatencyMs != null ? '$aiLatencyMs ms' : '-',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.green),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const Text(
          'Suasana terdeteksi',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        const Text(
          'Audio latar aktif dari hasil pemindaian AI',
          style: TextStyle(color: AppTheme.muted),
        ),
        const SizedBox(height: 12),
        Panel(
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF0E5),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  audio.isPlaying ? Icons.graphic_eq : Icons.music_note,
                  color: AppTheme.green,
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      trackTitle,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      lastScan != null
                          ? 'Mood: ${lastScan!.mood} · Latar: ${lastScan!.weatherOrSetting}'
                          : 'Pindai panel komik untuk memutar audio otomatis',
                      style: const TextStyle(color: AppTheme.muted, fontSize: 12),
                    ),
                    if (lastScan != null) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Tag('AI $confidencePct'),
                          if (lastScan!.sfxTracks.isNotEmpty)
                            Tag('SFX: ${lastScan!.sfxTracks.join(", ")}'),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                onPressed: _toggleAudioPlayback,
                icon: Icon(
                  audio.isPlaying ? Icons.pause_circle_filled : Icons.play_circle_fill,
                  color: AppTheme.green,
                  size: 36,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        OutlinedButton.icon(
          onPressed: openSoundpackSettings,
          icon: const Icon(Icons.library_music_outlined),
          label: Text(
            'Pengaturan Soundpack (${activePackIds.length} aktif)',
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => setState(() => tab = 1),
          icon: const Icon(Icons.headphones),
          label: const Text('Jelajahi Marketplace'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (restoringSession) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Brand(),
              SizedBox(height: 20),
              CircularProgressIndicator(),
            ],
          ),
        ),
      );
    }
    if (!entered) {
      return WelcomeScreen(onAuth: auth);
    }
    return Scaffold(
      body: SafeArea(
        child: tab == 1
            ? ShopScreen(onOpen: openPack)
            : tab == 2
            ? TransactionsScreen(orders: orders)
            : tab == 3
            ? profile()
            : home(),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) {
          setState(() => tab = i);
          if (i == 0 || i == 2 || i == 3) {
            syncUserData();
          }
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Icons.storefront_outlined),
            label: 'Marketplace',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            label: 'Riwayat',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Profil',
          ),
        ],
      ),
    );
  }
}
