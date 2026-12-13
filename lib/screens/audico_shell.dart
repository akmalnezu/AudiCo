import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';

import 'onboarding.dart';
import 'profile_screen.dart';
import 'account_detail_screen.dart';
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
import '../services/soundpack_storage.dart';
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
  final ValueNotifier<ApiUser?> _userNotifier = ValueNotifier<ApiUser?>(null);
  String name = '', email = '';
  int tab = 0;

  void _setUser(ApiUser? user) {
    _userNotifier.value = user;
    name = user?.name ?? '';
    email = user?.email ?? '';
  }

  final orders = <DemoOrder>[];
  final owned = <String>{};
  List<SoundPack> allPacks = List<SoundPack>.of(SoundPack.allPacks);
  Set<String> installedPackIds = <String>{'origin'};
  final activePackIds = <String>{'origin'};
  final _manuallyDisabledPackIds = <String>{};
  final Map<String, double> downloadProgress = {};
  final Map<String, String> downloadErrors = {};
  bool pro = false;
  DateTime? proEndsAt;
  bool hapticEnabled = true;
  bool spatialAudioEnabled = true;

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
          _setUser(user);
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
    _userNotifier.dispose();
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
      _setUser(user);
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

  Future<void> _refreshSoundpackCatalog() async {
    try {
      final fetched = await api.getSoundpackManifests();
      if (fetched.isNotEmpty && mounted) {
        setState(() => allPacks = fetched);
      }
    } catch (e) {
      debugPrint('AudiCo _refreshSoundpackCatalog error: $e');
    }
  }

  Future<void> _downloadPack(
    SoundPack pack, {
    void Function(double)? onExternalProgress,
  }) async {
    final uid = _userNotifier.value?.userId ?? '';
    final tok = api.token ?? '';
    if (uid.isEmpty || tok.isEmpty) {
      throw Exception('Sesi login tidak valid. Silakan masuk kembali.');
    }
    setState(() {
      downloadErrors.remove(pack.id);
      downloadProgress[pack.id] = 0.05;
    });
    try {
      await SoundpackStorage.downloadPack(
        userId: uid,
        pack: pack,
        baseUrl: api.baseUrl,
        token: tok,
        onProgress: (p) {
          onExternalProgress?.call(p);
          if (mounted) setState(() => downloadProgress[pack.id] = p);
        },
      );
      if (!mounted) return;
      setState(() {
        downloadProgress.remove(pack.id);
        installedPackIds.add(pack.id);
        if (!_manuallyDisabledPackIds.contains(pack.id)) {
          activePackIds.add(pack.id);
        }
      });
      _toast('${pack.title} berhasil diunduh & siap dipakai AI Deteksi Panel.');
    } catch (e) {
      final msg = e.toString().replaceAll('Exception: ', '');
      if (mounted) {
        setState(() {
          downloadProgress.remove(pack.id);
          downloadErrors[pack.id] = msg;
        });
      }
      rethrow;
    }
  }

  Future<void> _deleteInstalledPack(SoundPack pack) async {
    if (pack.isOrigin) {
      _toast('Soundpack Original bawaan tidak dapat dihapus.');
      return;
    }
    final uid = _userNotifier.value?.userId ?? '';
    await SoundpackStorage.deleteInstalledPack(userId: uid, packId: pack.id);
    if (!mounted) return;
    setState(() {
      installedPackIds.remove(pack.id);
      activePackIds.remove(pack.id);
      if (activePackIds.isEmpty) activePackIds.add('origin');
    });
    _toast('${pack.title} dihapus dari perangkat. Hak kepemilikan tetap aman.');
  }

  Future<void> syncUserData() async {
    if (!api.isAuthenticated) return;
    await _checkServerHealth();
    await _refreshSoundpackCatalog();
    try {
      final me = await api.getMe();
      final sub = await api.getSubscriptionStatus();
      final payments = await api.getPayments();
      final ownedPacks = await api.getOwnedSoundPacks();
      final quota = await api.getAiQuota();
      final localInstalled = await SoundpackStorage.getInstalledPackIds(me.userId);
      if (!mounted) return;
      setState(() {
        _setUser(me);
        pro = sub.isPro;
        proEndsAt = sub.endsAt;
        audio.setSpatialAudio(sub.isPro && spatialAudioEnabled);
        freeLimitMinutes = quota.freeLimitMinutes;
        usedTodayMinutes = quota.usedTodayMinutes;
        remainingMinutes = quota.remainingMinutes;
        installedPackIds = localInstalled;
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
            paidAt: p.paidAt,
            status: p.transactionStatus,
            channel: p.paymentChannel,
          )..paid = p.isPaid;
          orders.add(o);
        }
        owned.clear();
        final validInstalledActive = <String>{'origin'};
        for (final op in ownedPacks) {
          owned.add(op.title);
          // Hanya aktifkan otomatis di Merged Pool jika SUDAH dimiliki & SUDAH diunduh lokal
          for (final pack in allPacks.where((p) => !p.isOrigin)) {
            if (pack.title.toLowerCase() == op.title.toLowerCase() &&
                installedPackIds.contains(pack.id) &&
                !_manuallyDisabledPackIds.contains(pack.id)) {
              validInstalledActive.add(pack.id);
            }
          }
        }
        activePackIds
          ..clear()
          ..addAll(validInstalledActive);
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
      final uid = _userNotifier.value?.userId ?? '';
      final readyActivePacks = activePackIds
          .where((id) => id == 'origin' || installedPackIds.contains(id))
          .toList();
      if (readyActivePacks.isEmpty) readyActivePacks.add('origin');

      final res = await api.analyzePanel(
        imageBytes: bytes,
        filename: filename,
        currentTrack: audio.currentTrack,
        activePackIds: readyActivePacks,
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

      // Resolusi path audio lokal hasil unduhan / URL backend / aset Origin
      final playableAmbient = await SoundpackStorage.resolvePlayablePath(
        userId: uid,
        packId: res.resolvedPackId,
        assetPath: res.ambientAssetPath,
        baseUrl: api.baseUrl,
      );

      // Terapkan transisi audio nyata (smooth fade ambient + overlay one-shot SFX)
      if (res.shouldSwitch || audio.currentTrack == null) {
        await audio.crossfadeToTrack(
          res.ambientTrack,
          assetPath: playableAmbient,
          fadeDurationMs: res.fadeDurationMs,
          force: audio.currentTrack == null,
        );
      }
      if (res.sfxTracks.isNotEmpty) {
        final playableSfx = <String>[];
        for (final p in res.sfxAssetPaths) {
          playableSfx.add(
            await SoundpackStorage.resolvePlayablePath(
              userId: uid,
              packId: res.resolvedPackId,
              assetPath: p,
              baseUrl: api.baseUrl,
            ),
          );
        }
        await audio.playSfxTracks(
          res.sfxTracks,
          assetPaths: playableSfx,
        );
        if (pro && hapticEnabled) {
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
        owned: p.isOrigin ||
            owned.any((t) => t.toLowerCase() == p.title.toLowerCase()),
        installed: p.isOrigin || installedPackIds.contains(p.id),
        apiBaseUrl: api.baseUrl,
        onDownload: (pack, onProg) =>
            _downloadPack(pack, onExternalProgress: onProg),
        onDeleteInstalled: _deleteInstalledPack,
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
        title: const Text('Keluar dari AudiCo?'),
        content: const Text(
          'Kamu akan keluar dari sesi saat ini dan perlu masuk kembali untuk melanjutkan. Lanjutkan keluar?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Keluar'),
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
        _setUser(null);
        orders.clear();
        owned.clear();
        installedPackIds = <String>{'origin'};
        downloadProgress.clear();
        downloadErrors.clear();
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
        packs: allPacks,
        ownedTitles: owned,
        installedPackIds: installedPackIds,
        activePackIds: activePackIds,
        downloadProgress: downloadProgress,
        downloadErrors: downloadErrors,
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
        onDownloadPack: (pack) => _downloadPack(pack),
        onDeleteInstalledPack: _deleteInstalledPack,
        onOpenMarketplace: (pack) {
          Navigator.pop(c);
          openPack(pack);
        },
        onRefreshCatalog: syncUserData,
      ),
    ),
  );

  void saved() => openSoundpackSettings();

  void _openAudioMixer() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Audio Mixer & Fitur PRO',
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
            const Divider(height: 22),
            Row(
              children: [
                Icon(
                  pro ? Icons.vibration : Icons.lock_outline,
                  color: pro ? AppTheme.green : AppTheme.muted,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Haptic Feedback',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                      Text(
                        pro
                            ? 'Getaran perangkat saat adegan aksi terdeteksi'
                            : 'Terkunci • Khusus pengguna AudiCo PRO',
                        style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: pro && hapticEnabled,
                  onChanged: pro
                      ? (v) {
                          setState(() => hapticEnabled = v);
                          setModalState(() {});
                        }
                      : null,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  pro ? Icons.surround_sound : Icons.lock_outline,
                  color: pro ? AppTheme.green : AppTheme.muted,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '3D Spatial Audio',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                      Text(
                        pro
                            ? 'Pengalaman audio spasial 3D yang imersif'
                            : 'Terkunci • Khusus pengguna AudiCo PRO',
                        style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: pro && spatialAudioEnabled,
                  onChanged: pro
                      ? (v) async {
                          setState(() => spatialAudioEnabled = v);
                          await audio.setSpatialAudio(v);
                          setModalState(() {});
                        }
                      : null,
                ),
              ],
            ),
            if (!pro) ...[
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(shape: const StadiumBorder()),
                  onPressed: () {
                    Navigator.pop(ctx);
                    upgrade();
                  },
                  icon: const Icon(Icons.workspace_premium_outlined, size: 18),
                  label: const Text('Buka dengan AudiCo PRO'),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );

  void openAccountDetail() => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => AccountDetailScreen(
        userListenable: _userNotifier,
        onEditName: (newName) async {
          final updated = await api.updateDisplayName(name: newName);
          if (!mounted) return;
          setState(() => _setUser(updated));
        },
        onRequestEmailChange: (newEmail) =>
            api.requestEmailChange(newEmail: newEmail),
        onConfirmEmailChange: (newEmail, otp) async {
          final updated = await api.confirmEmailChange(newEmail: newEmail, otp: otp);
          if (!mounted) return;
          setState(() => _setUser(updated));
        },
        onSetPassword: (newPassword, confirmPassword) async {
          final updated = await api.setPassword(
            newPassword: newPassword,
            confirmPassword: confirmPassword,
          );
          if (!mounted) return;
          setState(() => _setUser(updated));
        },
        onChangePassword: (oldPassword, newPassword) async {
          final updated = await api.changePassword(
            oldPassword: oldPassword,
            newPassword: newPassword,
          );
          if (updated != null && mounted) {
            setState(() => _setUser(updated));
          }
        },
        onRequestPasswordResetOtp: () => api.requestPasswordResetOtp(),
        onConfirmPasswordReset: (otp, newPassword, confirmPassword) async {
          final updated = await api.confirmPasswordReset(
            otp: otp,
            newPassword: newPassword,
            confirmPassword: confirmPassword,
          );
          if (!mounted) return;
          setState(() => _setUser(updated));
        },
      ),
    ),
  );

  Widget profile() => ProfileScreen(
    userListenable: _userNotifier,
    pro: pro,
    onOpenAccountDetail: openAccountDetail,
    onOpenAudioMixer: _openAudioMixer,
    onOpenUpgrade: upgrade,
    onOpenTransactions: () => setState(() => tab = 2),
    onOpenSoundpacks: openSoundpackSettings,
    onOpenPermissions: permissions,
    onLogout: logout,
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
              if (pro && proEndsAt != null) ...[
                const SizedBox(height: 12),
                Builder(
                  builder: (_) {
                    const months = [
                      'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
                      'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
                    ];
                    final local = proEndsAt!.toLocal();
                    final hh = local.hour.toString().padLeft(2, '0');
                    final mm = local.minute.toString().padLeft(2, '0');
                    final expText =
                        '${local.day} ${months[local.month - 1]} ${local.year}, $hh:$mm';
                    return Row(
                      children: [
                        const Icon(
                          Icons.event_available_outlined,
                          size: 15,
                          color: AppTheme.green,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'PRO aktif hingga $expText',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.green,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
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
                    ? 'Menganalisis panel komik...'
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
          child: Builder(
            builder: (_) {
              final activePacks = allPacks
                  .where((p) => activePackIds.contains(p.id) && (p.isOrigin || installedPackIds.contains(p.id)))
                  .toList();
              final totalAudio = activePacks.fold<int>(
                0,
                (sum, p) =>
                    sum +
                    p.ambientSettings.length +
                    p.ambientMoods.length +
                    p.sfxSlots.length,
              );
              final packSummary = activePacks.length == 1 && activePacks.first.isOrigin
                  ? 'Soundpack Original • $totalAudio audio siap'
                  : '${activePacks.map((p) => p.title).join(' + ')} • $totalAudio audio siap';
              return Row(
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
                          'AI Deteksi Panel',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          !serverOnline
                              ? 'Server tidak terhubung'
                              : (analyzingPanel
                                  ? 'Memproses frame panel komik...'
                                  : packSummary),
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
              );
            },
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
            ? ShopScreen(
                onOpen: openPack,
                packs: allPacks.where((p) => !p.isOrigin).toList(),
                ownedTitles: owned,
                installedPackIds: installedPackIds,
                onRefresh: syncUserData,
              )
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
