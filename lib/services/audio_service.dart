import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Audio Engine nyata AudiCo:
/// - Dual-player (`_ambientA` & `_ambientB`) untuk crossfade mulus antar-ambient loop.
/// - Player terpisah (`_sfxPlayer`) untuk one-shot SFX pertarungan menumpuk di atas ambient.
class AudioService {
  AudioService()
    : _ambientA = AudioPlayer(),
      _ambientB = AudioPlayer(),
      _sfxPlayer = AudioPlayer() {
    _configurePlayers();
  }

  final AudioPlayer _ambientA;
  final AudioPlayer _ambientB;
  final AudioPlayer _sfxPlayer;

  Future<void> _configurePlayers() async {
    // Nonaktifkan rebutan AudioFocus di Android agar dual-player crossfade,
    // one-shot SFX, dan pemutaran di background (di atas aplikasi komik) tetap bersuara.
    final ctx = AudioContext(
      android: AudioContextAndroid(
        isSpeakerphoneOn: false,
        stayAwake: true,
        contentType: AndroidContentType.music,
        usageType: AndroidUsageType.media,
        audioFocus: AndroidAudioFocus.none,
      ),
    );
    await _ambientA.setAudioContext(ctx);
    await _ambientB.setAudioContext(ctx);
    await _sfxPlayer.setAudioContext(ctx);
    await _ambientA.setReleaseMode(ReleaseMode.loop);
    await _ambientB.setReleaseMode(ReleaseMode.loop);
    await _sfxPlayer.setReleaseMode(ReleaseMode.stop);
  }

  bool _useA = true;
  String? _currentTrack;
  bool _playing = false;
  double _ambientVolume = 0.85;
  double _sfxVolume = 1.0;
  bool _spatialAudio = false;

  String? get currentTrack => _currentTrack;
  bool get isPlaying => _playing;
  double get ambientVolume => _ambientVolume;
  double get sfxVolume => _sfxVolume;
  bool get spatialAudio => _spatialAudio;

  /// Aktifkan/nonaktifkan mode 3D Spatial Audio (khusus pengguna PRO).
  Future<void> setSpatialAudio(bool enabled) async {
    _spatialAudio = enabled;
    try {
      await _ambientA.setBalance(0.0);
      await _ambientB.setBalance(0.0);
      await _sfxPlayer.setBalance(enabled ? 0.15 : 0.0);
    } catch (_) {}
  }

  AudioPlayer get _activePlayer => _useA ? _ambientA : _ambientB;
  AudioPlayer get _standbyPlayer => _useA ? _ambientB : _ambientA;

  /// Konversi path menjadi `Source` AudioPlayers:
  /// - `file://...` -> `DeviceFileSource` (file unduhan lokal perangkat)
  /// - `http(s)://...` -> `UrlSource` (streaming audio pack dinamis dari Admin Panel / Web)
  /// - lainnya -> `AssetSource` (aset bawaan Flutter Origin)
  Source _sourceFor(String trackOrPath) {
    final cleaned = trackOrPath.trim();
    if (cleaned.startsWith('file://')) {
      return DeviceFileSource(cleaned.substring('file://'.length));
    }
    if (cleaned.startsWith('http://') || cleaned.startsWith('https://')) {
      return UrlSource(cleaned);
    }
    return AssetSource(assetForOriginalTrack(cleaned));
  }

  /// Konversi nama track soundpack Original menjadi path relatif `AssetSource`
  /// (AudioPlayers otomatis menambahkan prefix `assets/`).
  String assetForOriginalTrack(String trackName) {
    final cleaned = trackName.trim();
    if (cleaned.startsWith('assets/')) {
      return cleaned.substring('assets/'.length);
    }
    if (cleaned.endsWith('.mp3')) {
      return 'audio/Original/$cleaned';
    }
    return 'audio/Original/$cleaned.mp3';
  }

  /// Kompatibilitas untuk preview Marketplace.
  String assetForScene(String scene) {
    switch (scene) {
      case 'Hutan Senja':
        return 'audio/Original/Forest_Sound.mp3';
      case 'Malam':
        return 'audio/Original/Night_Ambience.mp3';
      case 'Hujan di Kota':
        return 'audio/Original/Rain.mp3';
      default:
        return assetForOriginalTrack(scene);
    }
  }

  Future<void> playScene(String scene) async {
    await crossfadeToTrack(scene, fadeDurationMs: 400, force: true);
  }

  /// Perpindahan mulus tanpa menimpa suara:
  /// fade-out track lama -> stop -> fade-in track baru.
  /// Mendukung path penuh dari manifest (Origin maupun Premium) dengan fallback
  /// aman ke `Chill_Standby_Neutral` jika file audio premium belum tersedia.
  Future<void> crossfadeToTrack(
    String trackName, {
    String? assetPath,
    int fadeDurationMs = 700,
    bool force = false,
  }) async {
    if (!force && _currentTrack == trackName && _playing) return;

    final primarySource = assetPath != null && assetPath.isNotEmpty
        ? _sourceFor(assetPath)
        : AssetSource(assetForScene(trackName));
    final outgoing = _activePlayer;
    final incoming = _standbyPlayer;
    final halfMs = (fadeDurationMs / 2).round().clamp(150, 600);
    final steps = (halfMs / 35).round().clamp(4, 18);
    final stepDelay = Duration(milliseconds: (halfMs / steps).round());

    try {
      // 1. Fade-out halus track lama sampai senyap, lalu hentikan total (tanpa tumpang tindih)
      if (_playing) {
        for (var i = steps - 1; i >= 0; i--) {
          await outgoing.setVolume(_ambientVolume * (i / steps));
          await Future<void>.delayed(stepDelay);
        }
      }
      await outgoing.stop();

      // 2. Mulai track baru dari volume 0 lalu fade-in halus ke target volume
      await incoming.stop();
      await incoming.setVolume(0.0);
      try {
        await incoming.play(primarySource);
      } catch (e) {
        debugPrint('AudiCo asset missing ($trackName), fallback to Chill_Standby_Neutral: $e');
        await incoming.play(AssetSource('audio/Original/Chill_Standby_Neutral.mp3'));
      }

      for (var i = 1; i <= steps; i++) {
        await incoming.setVolume(_ambientVolume * (i / steps));
        await Future<void>.delayed(stepDelay);
      }

      _useA = !_useA;
      _currentTrack = trackName;
      _playing = true;
    } catch (e) {
      debugPrint('AudiCo AudioService transition error ($trackName): $e');
    }
  }

  /// Putar one-shot SFX singkat dengan menurunkan volume ambient sementara agar tidak bertabrakan.
  Future<void> playSfxTracks(
    List<String> sfxTracks, {
    List<String>? assetPaths,
  }) async {
    if (sfxTracks.isEmpty) return;
    if (_playing) {
      await _activePlayer.setVolume(_ambientVolume * 0.3);
    }
    for (var i = 0; i < sfxTracks.length; i++) {
      final path = (assetPaths != null && i < assetPaths.length)
          ? assetPaths[i]
          : sfxTracks[i];
      try {
        await _sfxPlayer.stop();
        await _sfxPlayer.setVolume(_sfxVolume);
        await _sfxPlayer.play(_sourceFor(path));
        await Future<void>.delayed(const Duration(milliseconds: 650));
      } catch (e) {
        debugPrint('AudiCo SFX error ($path): $e');
      }
    }
    if (_playing) {
      await _activePlayer.setVolume(_ambientVolume);
    }
  }

  Future<void> setAmbientVolume(double value) async {
    _ambientVolume = value.clamp(0.0, 1.0);
    if (_playing) {
      await _activePlayer.setVolume(_ambientVolume);
    }
  }

  Future<void> setSfxVolume(double value) async {
    _sfxVolume = value.clamp(0.0, 1.0);
    await _sfxPlayer.setVolume(_sfxVolume);
  }

  Future<void> pause() async {
    await _activePlayer.pause();
    _playing = false;
  }

  Future<void> resume() async {
    if (_currentTrack != null) {
      await _activePlayer.resume();
      _playing = true;
    }
  }

  Future<void> stop() async {
    await _ambientA.stop();
    await _ambientB.stop();
    await _sfxPlayer.stop();
    _playing = false;
  }

  Future<void> dispose() async {
    await _ambientA.dispose();
    await _ambientB.dispose();
    await _sfxPlayer.dispose();
  }
}
