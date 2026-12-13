import 'dart:io';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../models/sound_pack.dart';

const _channel = MethodChannel('audico/storage');
String? _cachedBaseDir;

Future<Directory> _userSoundpacksRoot(String userId) async {
  if (_cachedBaseDir == null) {
    try {
      _cachedBaseDir = await _channel.invokeMethod<String>('getAppFilesDir');
    } catch (_) {
      _cachedBaseDir = null;
    }
  }
  final rootPath = _cachedBaseDir ?? Directory.systemTemp.path;
  final safeUid = userId.replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '_');
  final dir = Directory('$rootPath${Platform.pathSeparator}audico_soundpacks${Platform.pathSeparator}$safeUid');
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return dir;
}

String _safeFileName(String assetPath) {
  final parts = assetPath.split('/');
  return parts.isNotEmpty ? parts.last : 'track.mp3';
}

Future<Set<String>> getInstalledPackIds(String userId) async {
  final result = <String>{'origin'};
  if (userId.trim().isEmpty) return result;
  try {
    final root = await _userSoundpacksRoot(userId);
    if (!await root.exists()) return result;
    await for (final entity in root.list()) {
      if (entity is Directory) {
        final marker = File('${entity.path}${Platform.pathSeparator}.installed');
        if (await marker.exists()) {
          final id = entity.path.split(Platform.pathSeparator).last;
          if (id.isNotEmpty) result.add(id);
        }
      }
    }
  } catch (_) {}
  return result;
}

Future<void> downloadPack({
  required String userId,
  required SoundPack pack,
  required String baseUrl,
  required String token,
  required void Function(double progress) onProgress,
}) async {
  if (pack.isOrigin) {
    onProgress(1.0);
    return;
  }
  final slots = [
    ...pack.ambientSettings,
    ...pack.ambientMoods,
    ...pack.sfxSlots,
  ];
  final root = await _userSoundpacksRoot(userId);
  final packDir = Directory('${root.path}${Platform.pathSeparator}${pack.id}');
  if (await packDir.exists()) {
    await packDir.delete(recursive: true);
  }
  await packDir.create(recursive: true);

  final client = http.Client();
  try {
    final total = slots.isEmpty ? 1 : slots.length;
    for (var i = 0; i < slots.length; i++) {
      final slot = slots[i];
      final uri = Uri.parse('$baseUrl/api/sound-packs/${Uri.encodeComponent(pack.id)}/download-track')
          .replace(queryParameters: {'asset_path': slot.assetPath});
      final resp = await client.get(
        uri,
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 30));

      if (resp.statusCode != 200) {
        throw Exception('Gagal mengunduh "${slot.label}" (HTTP ${resp.statusCode}).');
      }
      final outFile = File('${packDir.path}${Platform.pathSeparator}${_safeFileName(slot.assetPath)}');
      await outFile.writeAsBytes(resp.bodyBytes, flush: true);
      onProgress((i + 1) / total);
    }
    final marker = File('${packDir.path}${Platform.pathSeparator}.installed');
    await marker.writeAsString(DateTime.now().toIso8601String(), flush: true);
    onProgress(1.0);
  } catch (e) {
    try {
      if (await packDir.exists()) await packDir.delete(recursive: true);
    } catch (_) {}
    rethrow;
  } finally {
    client.close();
  }
}

Future<void> deleteInstalledPack({
  required String userId,
  required String packId,
}) async {
  if (packId.trim().toLowerCase() == 'origin') {
    throw Exception('Soundpack Original bawaan tidak dapat dihapus.');
  }
  final root = await _userSoundpacksRoot(userId);
  final packDir = Directory('${root.path}${Platform.pathSeparator}$packId');
  if (await packDir.exists()) {
    await packDir.delete(recursive: true);
  }
}

Future<String> resolvePlayablePath({
  required String userId,
  required String packId,
  required String assetPath,
  required String baseUrl,
}) async {
  final cleaned = assetPath.trim().replaceFirst(RegExp(r'^/+'), '');
  if (packId == 'origin' || cleaned.startsWith('assets/audio/Original/')) {
    return cleaned;
  }
  if (userId.trim().isNotEmpty) {
    try {
      final root = await _userSoundpacksRoot(userId);
      final localFile = File(
        '${root.path}${Platform.pathSeparator}$packId${Platform.pathSeparator}${_safeFileName(cleaned)}',
      );
      if (await localFile.exists()) {
        return 'file://${localFile.path}';
      }
    } catch (_) {}
  }
  // Fallback streaming dari backend untuk preview Marketplace / pack dinamis dari Admin Panel
  if (cleaned.startsWith('uploads/') || cleaned.startsWith('assets/audio/')) {
    return '$baseUrl/$cleaned';
  }
  return cleaned;
}
