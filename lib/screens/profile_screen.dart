import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/design.dart';

/// Menu Profil AudiCo (Ringkas & Rapi):
/// - Avatar Google / inisial + Nama tampilan
/// - UID (7 digit angka) tepat di bawah nama profil dengan font sekunder & tap/ikon salin
/// - Navigasi ke halaman "Detail Akun" (edit nama, email, metode masuk, buat/ubah/reset sandi)
/// - Menu utama aplikasi (Soundpack, Riwayat Transaksi, PRO, Audio Mixer, Perizinan, Keluar)
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    required this.userListenable,
    required this.pro,
    required this.onOpenAccountDetail,
    required this.onOpenAudioMixer,
    required this.onOpenUpgrade,
    required this.onOpenTransactions,
    required this.onOpenSoundpacks,
    required this.onOpenPermissions,
    required this.onLogout,
  });

  final ValueListenable<ApiUser?> userListenable;
  final bool pro;
  final VoidCallback onOpenAccountDetail;
  final VoidCallback onOpenAudioMixer;
  final VoidCallback onOpenUpgrade;
  final VoidCallback onOpenTransactions;
  final VoidCallback onOpenSoundpacks;
  final VoidCallback onOpenPermissions;
  final VoidCallback onLogout;

  Widget _avatarWidget(String displayName, String? avatarUrl) {
    final initial = displayName.trim().isNotEmpty
        ? displayName.trim()[0].toUpperCase()
        : 'A';
    final fallback = CircleAvatar(
      radius: 30,
      backgroundColor: const Color(0xFFE5EDD9),
      child: Text(
        initial,
        style: const TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w800,
          color: AppTheme.green,
        ),
      ),
    );
    if (avatarUrl == null || avatarUrl.trim().isEmpty) return fallback;
    return ClipOval(
      child: SizedBox(
        width: 60,
        height: 60,
        child: Image.network(
          avatarUrl.trim(),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback,
        ),
      ),
    );
  }

  Future<void> _copyUid(BuildContext context, String uid) async {
    if (uid.isEmpty || uid == '-') return;
    await Clipboard.setData(ClipboardData(text: uid));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('UID $uid berhasil disalin ke clipboard.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Widget _menuTile({
    required IconData icon,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
    Color? iconColor,
  }) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: const Color(0xFFEFF4EC),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Icon(icon, color: iconColor ?? AppTheme.green, size: 21),
    ),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
    subtitle: subtitle != null
        ? Text(subtitle, style: const TextStyle(fontSize: 12, color: AppTheme.muted))
        : null,
    trailing: const Icon(Icons.chevron_right, size: 20, color: AppTheme.muted),
    onTap: onTap,
  );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ApiUser?>(
    valueListenable: userListenable,
    builder: (context, user, _) {
      final displayName = (user?.name.isNotEmpty ?? false) ? user!.name : 'Pengguna AudiCo';
      final uid = user?.userId ?? '-';

      return PageBody(
        children: [
          const Heading('Profil', subtitle: 'Ringkasan akun dan pengaturan AudiCo.'),
          const SizedBox(height: 18),

          // KARTU IDENTITAS RINGKAS (Avatar, Nama, UID 7 digit tepat di bawah nama)
          Panel(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _avatarWidget(displayName, user?.avatarUrl),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => _copyUid(context, uid),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'UID: $uid',
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 12,
                                  color: AppTheme.muted,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Icon(Icons.copy_rounded, size: 13, color: AppTheme.muted),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Tag(pro ? 'PRO AKTIF' : 'PAKET GRATIS'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Banner Upgrade PRO (jika belum PRO)
          if (!pro) ...[
            Panel(
              dark: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Buka pengalaman penuh AudiCo',
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Scan AI tanpa batas, 3D Spatial Audio, dan Haptic Feedback saat adegan aksi.',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.lime,
                      foregroundColor: AppTheme.green,
                    ),
                    onPressed: onOpenUpgrade,
                    child: const Text('Upgrade ke PRO'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // NAVIGASI MENU UTAMA (termasuk Detail Akun)
          Panel(
            child: Column(
              children: [
                _menuTile(
                  icon: Icons.manage_accounts_outlined,
                  title: 'Detail Akun',
                  subtitle: 'Nama tampilan, email, metode masuk, dan kata sandi',
                  onTap: onOpenAccountDetail,
                ),
                const Divider(height: 8),
                _menuTile(
                  icon: Icons.library_music_outlined,
                  title: 'Pengaturan Soundpack',
                  subtitle: 'Kelola gabungan Origin & pack premium aktif',
                  onTap: onOpenSoundpacks,
                ),
                const Divider(height: 8),
                _menuTile(
                  icon: Icons.receipt_long_outlined,
                  title: 'Riwayat Transaksi',
                  subtitle: 'Pembelian soundpack dan langganan PRO',
                  onTap: onOpenTransactions,
                ),
                const Divider(height: 8),
                _menuTile(
                  icon: Icons.workspace_premium_outlined,
                  title: 'Langganan AudiCo PRO',
                  onTap: onOpenUpgrade,
                ),
                const Divider(height: 8),
                _menuTile(
                  icon: Icons.tune,
                  title: 'Audio Mixer & Fitur PRO',
                  onTap: onOpenAudioMixer,
                ),
                const Divider(height: 8),
                _menuTile(
                  icon: Icons.layers_outlined,
                  title: 'Perizinan Overlay & Layar',
                  onTap: onOpenPermissions,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red.shade700,
                side: BorderSide(color: Colors.red.shade200),
                shape: const StadiumBorder(),
              ),
              onPressed: onLogout,
              icon: const Icon(Icons.logout, size: 18),
              label: const Text('Keluar', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
          const SizedBox(height: 16),
        ],
      );
    },
  );
}
