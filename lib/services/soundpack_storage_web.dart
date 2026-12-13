import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:http/http.dart' as http;

import '../models/sound_pack.dart';

@JS('window.localStorage')
external JSObject get _localStorage;

String _storageKey(String userId) => 'audico_installed_packs_$userId';

Future<Set<String>> getInstalledPackIds(String userId) async {
  final result = <String>{'origin'};
  if (userId.trim().isEmpty) return result;
  try {
    final raw = _localStorage.callMethod<JSString?>('getItem'.toJS, _storageKey(userId).toJS)?.toDart;
    if (raw != null && raw.isNotEmpty) {
      final list = jsonDecode(raw) as List<dynamic>;
      for (final item in list) {
        final id = item.toString().trim();
        if (id.isNotEmpty) result.add(id);
      }
    }
  } catch (_) {}
  return result;
}

void _saveInstalled(String userId, Set<String> ids) {
  final cleaned = ids.where((e) => e.isNotEmpty).toList();
  _localStorage.callMethod<JSAny?>(
    'setItem'.toJS,
    _storageKey(userId).toJS,
    jsonEncode(cleaned).toJS,
  );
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
      onProgress((i + 1) / total);
    }
    final current = await getInstalledPackIds(userId);
    current.add(pack.id);
    _saveInstalled(userId, current);
    onProgress(1.0);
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
  final current = await getInstalledPackIds(userId);
  current.remove(packId);
  _saveInstalled(userId, current);
}

Future<String> resolvePlayablePath({
  required String userId,
  required String packId,
  required String assetPath,
  required String baseUrl,
}) async {
  final cleaned = assetPath.trim().replaceFirst(RegExp(r'^/+'), '');
  if (cleaned.startsWith('uploads/')) {
    return '$baseUrl/$cleaned';
  }
  if (packId == 'origin' || cleaned.startsWith('assets/audio/Original/')) {
    return cleaned;
  }
  if (cleaned.startsWith('assets/audio/')) {
    return '$baseUrl/$cleaned';
  }
  return cleaned;
}
