import '../models/sound_pack.dart';
import 'soundpack_storage_io.dart'
    if (dart.library.js_interop) 'soundpack_storage_web.dart' as impl;

/// Manajemen penyimpanan lokal & pengunduhan soundpack per `user_id`:
/// - Soundpack Original (`origin`) selalu tersedia bawaan dan DILINDUNGI dari penghapusan.
/// - Soundpack Marketplace hanya dapat diunduh setelah user memiliki entitlement (`user_id`).
/// - Menghapus soundpack dari perangkat hanya menghapus file lokal untuk menghemat ruang,
///   tanpa mencabut hak kepemilikan akun (bisa diunduh ulang kapan saja).
class SoundpackStorage {
  static Future<Set<String>> getInstalledPackIds(String userId) =>
      impl.getInstalledPackIds(userId);

  static Future<void> downloadPack({
    required String userId,
    required SoundPack pack,
    required String baseUrl,
    required String token,
    required void Function(double progress) onProgress,
  }) => impl.downloadPack(
    userId: userId,
    pack: pack,
    baseUrl: baseUrl,
    token: token,
    onProgress: onProgress,
  );

  static Future<void> deleteInstalledPack({
    required String userId,
    required String packId,
  }) {
    if (packId.trim().toLowerCase() == 'origin') {
      throw Exception('Soundpack Original bawaan tidak dapat dihapus.');
    }
    return impl.deleteInstalledPack(userId: userId, packId: packId);
  }

  static Future<String> resolvePlayablePath({
    required String userId,
    required String packId,
    required String assetPath,
    required String baseUrl,
  }) => impl.resolvePlayablePath(
    userId: userId,
    packId: packId,
    assetPath: assetPath,
    baseUrl: baseUrl,
  );
}
