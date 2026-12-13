import 'package:flutter/material.dart';

import '../models/sound_pack.dart';
import '../theme/app_theme.dart';
import '../widgets/design.dart';

/// Halaman Pengaturan Soundpack (Merged Pool: Origin + Premium Terinstal & Aktif).
/// - Soundpack Original selalu tersedia bawaan & DILINDUNGI dari penghapusan.
/// - Soundpack yang sudah dimiliki user dapat diunduh ke perangkat (dengan progres & retry)
///   atau dihapus dari penyimpanan lokal untuk menghemat ruang tanpa mencabut hak kepemilikan.
class SoundpackSettingsScreen extends StatefulWidget {
  const SoundpackSettingsScreen({
    super.key,
    required this.packs,
    required this.ownedTitles,
    required this.installedPackIds,
    required this.activePackIds,
    required this.downloadProgress,
    required this.downloadErrors,
    required this.onTogglePack,
    required this.onDownloadPack,
    required this.onDeleteInstalledPack,
    required this.onOpenMarketplace,
    required this.onRefreshCatalog,
  });

  final List<SoundPack> packs;
  final Set<String> ownedTitles;
  final Set<String> installedPackIds;
  final Set<String> activePackIds;
  final Map<String, double> downloadProgress;
  final Map<String, String> downloadErrors;
  final void Function(String packId, bool enabled) onTogglePack;
  final Future<void> Function(SoundPack pack) onDownloadPack;
  final Future<void> Function(SoundPack pack) onDeleteInstalledPack;
  final ValueChanged<SoundPack> onOpenMarketplace;
  final Future<void> Function() onRefreshCatalog;

  @override
  State<SoundpackSettingsScreen> createState() => _SoundpackSettingsScreenState();
}

class _SoundpackSettingsScreenState extends State<SoundpackSettingsScreen> {
  late Set<String> _active = {...widget.activePackIds};
  late Set<String> _installed = {...widget.installedPackIds};
  late Map<String, double> _progress = {...widget.downloadProgress};
  late Map<String, String> _errors = {...widget.downloadErrors};
  bool _refreshing = false;

  bool _isOwned(SoundPack pack) =>
      pack.isOrigin ||
      widget.ownedTitles.any(
        (t) => t.toLowerCase() == pack.title.toLowerCase(),
      );

  bool _isInstalled(SoundPack pack) =>
      pack.isOrigin || _installed.contains(pack.id);

  void _toggle(SoundPack pack, bool value) {
    if (!value && _active.length <= 1 && _active.contains(pack.id)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Minimal 1 soundpack harus tetap aktif.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    setState(() {
      if (value) {
        _active.add(pack.id);
      } else {
        _active.remove(pack.id);
      }
    });
    widget.onTogglePack(pack.id, value);
  }

  Future<void> _handleDownload(SoundPack pack) async {
    setState(() {
      _errors.remove(pack.id);
      _progress[pack.id] = 0.05;
    });
    try {
      await widget.onDownloadPack(pack);
      if (!mounted) return;
      setState(() {
        _progress.remove(pack.id);
        _installed.add(pack.id);
        _active.add(pack.id);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _progress.remove(pack.id);
        _errors[pack.id] = e.toString().replaceAll('Exception: ', '');
      });
    }
  }

  Future<void> _handleDelete(SoundPack pack) async {
    if (pack.isOrigin) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Hapus ${pack.title} dari perangkat?'),
        content: const Text(
          'File audio lokal akan dihapus untuk menghemat ruang penyimpanan. Hak kepemilikan akunmu tetap aman dan kamu bisa mengunduhnya kembali kapan saja.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Hapus Lokal')),
        ],
      ),
    );
    if (yes != true) return;
    await widget.onDeleteInstalledPack(pack);
    if (!mounted) return;
    setState(() {
      _installed.remove(pack.id);
      _active.remove(pack.id);
      if (_active.isEmpty) _active.add('origin');
    });
  }

  Widget _slotChips(String title, List<SoundSlot> slots, Color accent) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: AppTheme.muted,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '(${slots.length})',
            style: const TextStyle(fontSize: 11, color: AppTheme.muted),
          ),
        ],
      ),
      const SizedBox(height: 6),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final s in slots)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: accent.withValues(alpha: 0.18)),
              ),
              child: Text(
                s.label,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
              ),
            ),
        ],
      ),
    ],
  );

  Widget _slotSummaryBar(SoundPack pack) {
    final total =
        pack.ambientSettings.length + pack.ambientMoods.length + pack.sfxSlots.length;
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFF6F9F4),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE1EAE0)),
        ),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          dense: true,
          visualDensity: VisualDensity.compact,
          initiallyExpanded: false,
          title: Text(
            'Daftar Slot Audio ($total track)',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            '${pack.ambientSettings.length} Latar · ${pack.ambientMoods.length} Mood · ${pack.sfxSlots.length} SFX',
            style: const TextStyle(fontSize: 11, color: AppTheme.muted),
          ),
          children: [
            const Divider(height: 12),
            _slotChips('Ambient Latar / Tempat', pack.ambientSettings, pack.color),
            const SizedBox(height: 10),
            _slotChips('Ambient Mood', pack.ambientMoods, pack.color),
            const SizedBox(height: 10),
            _slotChips('One-Shot SFX', pack.sfxSlots, pack.color),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeNames = widget.packs
        .where((p) => _active.contains(p.id) && _isInstalled(p))
        .map((p) => p.title)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pengaturan Soundpack'),
        actions: [
          IconButton(
            tooltip: 'Sinkronkan katalog & AI terbaru',
            onPressed: _refreshing
                ? null
                : () async {
                    setState(() => _refreshing = true);
                    await widget.onRefreshCatalog();
                    if (mounted) setState(() => _refreshing = false);
                  },
            icon: _refreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
          ),
        ],
      ),
      body: PageBody(
        children: [
          const Heading(
            'Gabungan Soundpack',
            subtitle:
                'Unduh soundpack yang kamu miliki, lalu aktifkan untuk digabungkan pada AI Deteksi Panel.',
          ),
          const SizedBox(height: 18),
          Panel(
            dark: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Tag('MERGED POOL AKTIF'),
                const SizedBox(height: 12),
                Text(
                  activeNames.isEmpty ? 'Origin' : activeNames.join(' + '),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Soundpack terinstal yang aktif diprioritaskan oleh AI Deteksi Panel; Origin selalu menjadi jaring pengaman otomatis.',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          for (final pack in widget.packs) ...[
            Builder(
              builder: (context) {
                final owned = _isOwned(pack);
                final installed = _isInstalled(pack);
                final enabled = owned && installed && _active.contains(pack.id);
                final dlProgress = _progress[pack.id];
                final dlError = _errors[pack.id];

                return Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: pack.color.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(pack.icon, color: pack.color),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  pack.title,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    Tag(
                                      pack.isOrigin
                                          ? 'ORIGIN • BAWAAN'
                                          : (!owned
                                              ? 'PREMIUM • ${pack.price}'
                                              : (installed
                                                  ? 'TERINSTAL'
                                                  : 'DIMILIKI • BELUM DIUNDUH')),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: enabled,
                            onChanged: (owned && installed)
                                ? (v) => _toggle(pack, v)
                                : null,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        pack.description,
                        style: const TextStyle(fontSize: 12, color: AppTheme.muted),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final g in pack.genres)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: pack.color.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                g,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: pack.color,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _slotSummaryBar(pack),

                      // Progres unduh / tombol unduh / tombol hapus lokal (Origin DILINDUNGI)
                      if (dlProgress != null) ...[
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Mengunduh file audio ke perangkat...',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ),
                            Text(
                              '${(dlProgress * 100).round()}%',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.green,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(value: dlProgress, minHeight: 7),
                        ),
                      ] else if (dlError != null) ...[
                        const SizedBox(height: 12),
                        Text(dlError, style: TextStyle(color: Colors.red.shade700, fontSize: 12)),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () => _handleDownload(pack),
                            icon: const Icon(Icons.refresh, size: 18),
                            label: const Text('Coba Unduh Ulang'),
                          ),
                        ),
                      ] else if (!owned) ...[
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => widget.onOpenMarketplace(pack),
                            icon: const Icon(Icons.storefront_outlined, size: 18),
                            label: Text('Buka ${pack.title} di Marketplace'),
                          ),
                        ),
                      ] else if (!pack.isOrigin && !installed) ...[
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () => _handleDownload(pack),
                            icon: const Icon(Icons.download_rounded, size: 18),
                            label: Text('Unduh ${pack.title}'),
                          ),
                        ),
                      ] else if (!pack.isOrigin && installed) ...[
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.red.shade700,
                              side: BorderSide(color: Colors.red.shade200),
                            ),
                            onPressed: () => _handleDelete(pack),
                            icon: const Icon(Icons.delete_outline, size: 18),
                            label: const Text('Hapus dari Perangkat'),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }
}
