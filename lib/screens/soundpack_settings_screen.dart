import 'package:flutter/material.dart';

import '../models/sound_pack.dart';
import '../theme/app_theme.dart';
import '../widgets/design.dart';

/// Halaman Pengaturan Soundpack (Merged Pool: Origin + Premium Aktif).
/// User dapat mengaktifkan/menonaktifkan tiap soundpack yang dimiliki, melihat
/// status kepemilikan (Origin vs Premium), serta meninjau isi slot ambient & SFX.
class SoundpackSettingsScreen extends StatefulWidget {
  const SoundpackSettingsScreen({
    super.key,
    required this.ownedTitles,
    required this.activePackIds,
    required this.onTogglePack,
    required this.onOpenMarketplace,
  });

  final Set<String> ownedTitles;
  final Set<String> activePackIds;
  final void Function(String packId, bool enabled) onTogglePack;
  final ValueChanged<SoundPack> onOpenMarketplace;

  @override
  State<SoundpackSettingsScreen> createState() => _SoundpackSettingsScreenState();
}

class _SoundpackSettingsScreenState extends State<SoundpackSettingsScreen> {
  late Set<String> _active = {...widget.activePackIds};

  bool _isOwned(SoundPack pack) =>
      pack.isOrigin ||
      widget.ownedTitles.any(
        (t) => t.toLowerCase() == pack.title.toLowerCase(),
      );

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
            style: const TextStyle(
              fontSize: 11,
              color: AppTheme.muted,
            ),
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
    final activeNames = SoundPack.allPacks
        .where((p) => _active.contains(p.id))
        .map((p) => p.title)
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan Soundpack')),
      body: PageBody(
        children: [
          const Heading(
            'Gabungan Soundpack',
            subtitle:
                'Aktifkan satu atau lebih soundpack. AI akan menggabungkan seluruh slot aktif secara mulus saat membaca komik.',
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
                  activeNames.join(' + '),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Pack premium yang aktif diprioritaskan untuk tema khususnya; Origin otomatis menjadi jaring pengaman bila slot tidak tersedia.',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          for (final pack in SoundPack.allPacks) ...[
            Builder(
              builder: (context) {
                final owned = _isOwned(pack);
                final enabled = owned && _active.contains(pack.id);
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
                                          : (owned
                                              ? 'PREMIUM • DIMILIKI'
                                              : 'PREMIUM • ${pack.price}'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: enabled,
                            onChanged: owned ? (v) => _toggle(pack, v) : null,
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
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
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
                      if (!owned) ...[
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => widget.onOpenMarketplace(pack),
                            icon: const Icon(Icons.storefront_outlined, size: 18),
                            label: Text('Buka ${pack.title} di Marketplace'),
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
