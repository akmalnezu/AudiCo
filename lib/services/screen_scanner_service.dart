import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Bridge ke layanan native Android (`MediaProjection`, Floating Overlay, dan Haptic).
class ScreenScannerService {
  static const _method = MethodChannel('audico/scanner');
  static const _frames = EventChannel('audico/screen_frames');

  bool get isNativeAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<bool> hasOverlayPermission() async {
    if (!isNativeAndroid) return false;
    try {
      return await _method.invokeMethod<bool>('hasOverlayPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> requestOverlayPermission() async {
    if (!isNativeAndroid) return;
    try {
      await _method.invokeMethod<bool>('requestOverlayPermission');
    } catch (_) {}
  }

  Future<void> requestNotificationPermission() async {
    if (!isNativeAndroid) return;
    try {
      await _method.invokeMethod<bool>('requestNotificationPermission');
    } catch (_) {}
  }

  Future<bool> startScreenScan() async {
    if (!isNativeAndroid) return false;
    try {
      return await _method.invokeMethod<bool>('startScreenScan') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> stopScreenScan() async {
    if (!isNativeAndroid) return;
    try {
      await _method.invokeMethod<bool>('stopScreenScan');
    } catch (_) {}
  }

  Future<void> updateOverlayText(String text) async {
    if (!isNativeAndroid) return;
    try {
      await _method.invokeMethod<void>('updateScanOverlay', {'text': text});
    } catch (_) {}
  }

  Future<void> triggerHaptic() async {
    if (!isNativeAndroid) return;
    try {
      await _method.invokeMethod<void>('triggerHaptic');
    } catch (_) {}
  }

  /// Aliran frame JPEG tangkapan layar dari `ScreenScannerService.kt`,
  /// atau string `"STOPPED"` saat layanan dihentikan dari overlay/notifikasi.
  Stream<dynamic> get frameStream {
    if (!isNativeAndroid) return const Stream.empty();
    return _frames.receiveBroadcastStream();
  }
}
