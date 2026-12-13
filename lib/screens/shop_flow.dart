import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/sound_pack.dart';
import '../services/api_service.dart';
import '../services/audio_service.dart';
import '../services/url_opener.dart';
import '../theme/app_theme.dart';
import '../widgets/design.dart';

class PackArt extends StatelessWidget {
  const PackArt(this.pack, {super.key, this.height = 152});
  final SoundPack pack;
  final double height;

  @override
  Widget build(BuildContext context) {
    final totalTracks =
        pack.ambientSettings.length + pack.ambientMoods.length + pack.sfxSlots.length;
    final coverUrl = (pack.coverImageUrl ?? '').trim();
    final hasCover = coverUrl.startsWith('http://') || coverUrl.startsWith('https://');
    return Container(
      width: double.infinity,
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [pack.color, pack.color.withValues(alpha: .74)],
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (hasCover) ...[
            Positioned.fill(
              child: Image.network(
                coverUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Icon(
                  pack.icon,
                  size: height * .38,
                  color: Colors.white.withValues(alpha: .85),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: .36),
                      Colors.transparent,
                      Colors.black.withValues(alpha: .28),
                    ],
                  ),
                ),
              ),
            ),
          ] else ...[
            Positioned(
              right: -34,
              top: -46,
              child: Container(
                width: 170,
                height: 170,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white12, width: 22),
                ),
              ),
            ),
            Positioned(
              left: -28,
              bottom: -52,
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: .06),
                ),
              ),
            ),
            Icon(pack.icon, size: height * .38, color: Colors.white.withValues(alpha: .85)),
          ],
          Positioned(
            top: 12,
            left: 14,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: .22),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                pack.category.toUpperCase(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ),
          Positioned(
            top: 12,
            right: 14,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .18),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '$totalTracks audio',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const Positioned(
            bottom: 12,
            left: 14,
            child: Text(
              'A U D I C O   S O U N D S',
              style: TextStyle(
                color: Colors.white60,
                fontSize: 9,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ShopScreen extends StatefulWidget {
  const ShopScreen({
    super.key,
    required this.onOpen,
    this.packs,
    this.ownedTitles = const {},
    this.installedPackIds = const {'origin'},
    this.onRefresh,
  });
  final ValueChanged<SoundPack> onOpen;
  final List<SoundPack>? packs;
  final Set<String> ownedTitles;
  final Set<String> installedPackIds;
  final Future<void> Function()? onRefresh;
  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  String category = 'Semua', query = '';
  bool _refreshing = false;

  @override
  Widget build(BuildContext context) {
    final catalog = (widget.packs ?? SoundPack.catalog)
        .where((p) => !p.isOrigin)
        .toList();
    final categories = <String>{'Semua', ...catalog.map((p) => p.category)};
    if (!categories.contains(category)) category = 'Semua';

    final packs = catalog
        .where(
          (p) =>
              (category == 'Semua' || p.category == category) &&
              p.title.toLowerCase().contains(query.toLowerCase()),
        )
        .toList();
    return PageBody(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Expanded(
              child: Heading(
                'Marketplace',
                subtitle: 'Tambahkan atmosfer tema baru untuk komik favoritmu.',
              ),
            ),
            if (widget.onRefresh != null)
              IconButton(
                tooltip: 'Muat ulang katalog terbaru',
                onPressed: _refreshing
                    ? null
                    : () async {
                        setState(() => _refreshing = true);
                        await widget.onRefresh!();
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
        const SizedBox(height: 20),
        TextField(
          decoration: const InputDecoration(
            hintText: 'Cari sound pack...',
            prefixIcon: Icon(Icons.search),
          ),
          onChanged: (v) => setState(() => query = v),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final c in categories)
              ChoiceChip(
                label: Text(c),
                selected: c == category,
                onSelected: (_) => setState(() => category = c),
              ),
          ],
        ),
        const SizedBox(height: 22),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Sound pack pilihan',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),
            Text(
              '${packs.length} paket',
              style: const TextStyle(color: AppTheme.muted, fontSize: 12),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (packs.isEmpty) const Notice('Tidak ada sound pack yang cocok.'),
        for (final p in packs) ...[
          InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () => widget.onOpen(p),
            child: Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PackArt(p, height: 148),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          p.title,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAF3E4),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          p.price,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                            color: AppTheme.green,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    p.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppTheme.muted,
                      fontSize: 12,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final g in p.genres.take(3))
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: p.color.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  g,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: p.color,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Preview',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.green,
                            ),
                          ),
                          SizedBox(width: 2),
                          Icon(
                            Icons.chevron_right,
                            size: 18,
                            color: AppTheme.green,
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ],
    );
  }
}

class DetailScreen extends StatefulWidget {
  const DetailScreen({
    super.key,
    required this.pack,
    required this.onBuy,
    required this.owned,
    this.installed = false,
    this.apiBaseUrl,
    this.onDownload,
    this.onDeleteInstalled,
  });
  final SoundPack pack;
  final VoidCallback onBuy;
  final bool owned;
  final bool installed;
  final String? apiBaseUrl;
  final Future<void> Function(SoundPack pack, void Function(double) onProgress)? onDownload;
  final Future<void> Function(SoundPack pack)? onDeleteInstalled;

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  AudioService? _audio;
  SoundSlot? _selectedSlot;
  bool _playing = false;
  bool _busy = false;
  late bool _installed = widget.installed;
  double? _downloadProgress;
  String? _downloadError;

  @override
  void initState() {
    super.initState();
    final all = _allSlots;
    if (all.isNotEmpty) {
      _selectedSlot = all.first;
    }
  }

  List<SoundSlot> get _allSlots => [
    ...widget.pack.ambientSettings,
    ...widget.pack.ambientMoods,
    ...widget.pack.sfxSlots,
  ];

  @override
  void dispose() {
    _audio?.dispose();
    super.dispose();
  }

  String _kindLabel(SoundSlotKind kind) => switch (kind) {
    SoundSlotKind.ambientSetting => 'Ambient Latar (Loop)',
    SoundSlotKind.ambientMood => 'Ambient Mood (Loop)',
    SoundSlotKind.sfx => 'One-Shot SFX',
  };

  String _resolvePreviewPath(SoundSlot slot) {
    final cleaned = slot.assetPath.trim().replaceFirst(RegExp(r'^/+'), '');
    if (cleaned.startsWith('uploads/') && widget.apiBaseUrl != null && widget.apiBaseUrl!.isNotEmpty) {
      return '${widget.apiBaseUrl}/$cleaned';
    }
    return slot.assetPath;
  }

  Future<void> _playOrToggleSlot(SoundSlot slot) async {
    if (_busy) return;
    final isSameAndPlaying = _playing && _selectedSlot?.trackName == slot.trackName;
    final playable = _resolvePreviewPath(slot);

    setState(() {
      _busy = true;
      _selectedSlot = slot;
    });

    try {
      _audio ??= AudioService();
      if (isSameAndPlaying) {
        await _audio!.stop();
        if (mounted) setState(() => _playing = false);
      } else if (slot.kind == SoundSlotKind.sfx) {
        await _audio!.stop();
        if (mounted) setState(() => _playing = true);
        await _audio!.playSfxTracks(
          [slot.trackName],
          assetPaths: [playable],
        );
        if (mounted) setState(() => _playing = false);
      } else {
        await _audio!.crossfadeToTrack(
          slot.trackName,
          assetPath: playable,
          fadeDurationMs: 250,
          force: true,
        );
        if (mounted) setState(() => _playing = true);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _playing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Audio "${slot.label}" belum tersedia atau gagal diputar.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _sectionTrackList({
    required String title,
    required IconData icon,
    required List<SoundSlot> slots,
  }) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: AppTheme.green),
            const SizedBox(width: 8),
            Text(
              title,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const Spacer(),
            Text(
              '${slots.length} track',
              style: const TextStyle(fontSize: 11, color: AppTheme.muted),
            ),
          ],
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < slots.length; i++) ...[
          Builder(
            builder: (context) {
              final slot = slots[i];
              final isSelected = _selectedSlot?.trackName == slot.trackName;
              final isPlayingThis = isSelected && _playing;
              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _playOrToggleSlot(slot),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? const Color(0xFFEAF3E4)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isPlayingThis
                            ? Icons.pause_circle_filled
                            : Icons.play_circle_outline,
                        color: isSelected ? AppTheme.green : AppTheme.muted,
                        size: 26,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              slot.label,
                              style: TextStyle(
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                fontSize: 14,
                                color: isSelected ? AppTheme.green : null,
                              ),
                            ),
                            Text(
                              slot.trackName,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppTheme.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (isPlayingThis)
                        const Tag('DIPUTAR')
                      else
                        Text(
                          slot.kind == SoundSlotKind.sfx ? 'SFX' : 'Loop',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.muted,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
          if (i < slots.length - 1) const Divider(height: 6),
        ],
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final pack = widget.pack;
    final totalAmbient = pack.ambientSettings.length + pack.ambientMoods.length;
    final totalSfx = pack.sfxSlots.length;
    final activeSlot = _selectedSlot;

    return Scaffold(
      appBar: AppBar(title: const Text('Detail Sound Pack')),
      body: PageBody(
        children: [
          PackArt(pack, height: 200),
          const SizedBox(height: 20),

          // Judul, harga & status kepemilikan
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pack.title,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${totalAmbient + totalSfx} audio • $totalAmbient Ambient Loop · $totalSfx One-Shot SFX',
                      style: const TextStyle(color: AppTheme.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    pack.price,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.green,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Tag(widget.owned ? 'DIMILIKI' : pack.category.toUpperCase()),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Deskripsi & Genre yang cocok
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Tentang Sound Pack',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  pack.description,
                  style: const TextStyle(height: 1.5, fontSize: 13),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Genre komik yang cocok',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.muted,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final g in pack.genres)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: pack.color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          g,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: pack.color,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Panel Pemutar Preview Interaktif
          Panel(
            dark: true,
            child: Column(
              children: [
                const WaveBars(color: AppTheme.lime),
                const SizedBox(height: 12),
                Text(
                  activeSlot != null ? activeSlot.label : 'Pilih track di bawah',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  activeSlot != null
                      ? _kindLabel(activeSlot.kind)
                      : 'Ketuk salah satu audio untuk mendengarkan preview',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.lime,
                    foregroundColor: AppTheme.green,
                  ),
                  onPressed: activeSlot == null || _busy
                      ? null
                      : () => _playOrToggleSlot(activeSlot),
                  icon: Icon(_playing ? Icons.stop : Icons.play_arrow),
                  label: Text(
                    _playing ? 'Hentikan preview' : 'Putar preview terpilih',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Daftar Track yang Bisa Dipilih untuk Preview
          const Text(
            'Pilih audio untuk preview',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          const Text(
            'Ketuk track mana saja di bawah untuk langsung mendengarkannya.',
            style: TextStyle(color: AppTheme.muted, fontSize: 12),
          ),
          const SizedBox(height: 12),

          if (pack.ambientSettings.isNotEmpty) ...[
            _sectionTrackList(
              title: 'Ambient Latar / Tempat',
              icon: Icons.landscape_outlined,
              slots: pack.ambientSettings,
            ),
            const SizedBox(height: 12),
          ],
          if (pack.ambientMoods.isNotEmpty) ...[
            _sectionTrackList(
              title: 'Ambient Mood',
              icon: Icons.mood_outlined,
              slots: pack.ambientMoods,
            ),
            const SizedBox(height: 12),
          ],
          if (pack.sfxSlots.isNotEmpty) ...[
            _sectionTrackList(
              title: 'One-Shot SFX',
              icon: Icons.bolt_outlined,
              slots: pack.sfxSlots,
            ),
            const SizedBox(height: 12),
          ],

          const SizedBox(height: 12),
          if (!widget.owned)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: widget.onBuy,
                icon: const Icon(Icons.shopping_bag_outlined),
                label: Text('Beli Sound Pack • ${pack.price}'),
              ),
            )
          else if (_downloadProgress != null) ...[
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Mengunduh soundpack ke perangkat...',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
                Text(
                  '${(_downloadProgress! * 100).round()}%',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.green),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(value: _downloadProgress, minHeight: 8),
            ),
          ] else if (!_installed && widget.onDownload != null) ...[
            if (_downloadError != null) ...[
              Text(_downloadError!, style: TextStyle(color: Colors.red.shade700, fontSize: 12)),
              const SizedBox(height: 8),
            ],
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () async {
                  setState(() {
                    _downloadError = null;
                    _downloadProgress = 0.05;
                  });
                  try {
                    await widget.onDownload!(pack, (p) {
                      if (mounted) setState(() => _downloadProgress = p);
                    });
                    if (mounted) {
                      setState(() {
                        _downloadProgress = null;
                        _installed = true;
                      });
                    }
                  } catch (e) {
                    if (mounted) {
                      setState(() {
                        _downloadProgress = null;
                        _downloadError = e.toString().replaceAll('Exception: ', '');
                      });
                    }
                  }
                },
                icon: const Icon(Icons.download_rounded),
                label: Text(_downloadError != null ? 'Coba Unduh Ulang' : 'Unduh Soundpack'),
              ),
            ),
          ] else ...[
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: null,
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('Terinstal di Perangkat'),
              ),
            ),
            if (!pack.isOrigin && widget.onDeleteInstalled != null) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red.shade700,
                    side: BorderSide(color: Colors.red.shade200),
                  ),
                  onPressed: () async {
                    await widget.onDeleteInstalled!(pack);
                    if (mounted) setState(() => _installed = false);
                  },
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Hapus dari Perangkat'),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class PreviewPlayer extends StatefulWidget {
  const PreviewPlayer({super.key, required this.scene});
  final String? scene;
  @override
  State<PreviewPlayer> createState() => _PreviewPlayerState();
}

class _PreviewPlayerState extends State<PreviewPlayer> {
  AudioService? audio;
  bool playing = false, busy = false;
  @override
  void dispose() {
    audio?.dispose();
    super.dispose();
  }

  Future<void> toggle() async {
    setState(() => busy = true);
    try {
      audio ??= AudioService();
      if (playing) {
        await audio!.pause();
      } else {
        await audio!.playScene(widget.scene!);
      }
      if (mounted) setState(() => playing = !playing);
    } catch (_) {
      if (mounted) {
        setState(() => playing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Audio tidak dapat diputar. Coba lagi.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      children: [
        const WaveBars(),
        const SizedBox(height: 12),
        Text(
          widget.scene == null
              ? 'Preview belum tersedia'
              : 'Contoh lokal • ${widget.scene}',
          style: const TextStyle(color: AppTheme.muted, fontSize: 12),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: widget.scene == null || busy ? null : toggle,
          icon: Icon(playing ? Icons.pause : Icons.play_arrow),
          label: Text(playing ? 'Hentikan preview' : 'Dengarkan preview'),
        ),
      ],
    ),
  );
}

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({
    super.key,
    required this.title,
    required this.amount,
    required this.onCreate,
    required this.onPaid,
    this.onStartMidtrans,
    this.onCheckStatus,
    this.qrProxyUrl,
  });
  final String title;
  final int amount;
  final DemoOrder Function(String) onCreate;
  final ValueChanged<DemoOrder> onPaid;
  final Future<ApiPayment?> Function(String method, String? channel)? onStartMidtrans;
  final Future<ApiPayment?> Function(String orderId)? onCheckStatus;
  final String Function(String qrUrl)? qrProxyUrl;
  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  // Kategori utama: qris | bank_transfer | ewallet | cstore
  String method = 'qris';
  String bankChannel = 'bca';
  String ewalletChannel = 'gopay';
  String cstoreChannel = 'indomaret';

  DemoOrder? order;
  ApiPayment? midtransPayment;
  bool confirming = false;
  bool checkingStatus = false;
  String? errorMsg;

  Timer? _pollTimer;
  Timer? _countdownTimer;
  Duration? _remaining;

  @override
  void dispose() {
    _stopTimers();
    super.dispose();
  }

  void _stopTimers() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _countdownTimer?.cancel();
    _countdownTimer = null;
  }

  String? get _selectedChannel => switch (method) {
    'bank_transfer' => bankChannel,
    'ewallet' => ewalletChannel,
    'cstore' => cstoreChannel,
    _ => null,
  };

  String get _methodLabel => switch (method) {
    'qris' => 'QRIS',
    'bank_transfer' => 'VA ${bankChannel.toUpperCase()}',
    'ewallet' => switch (ewalletChannel) {
      'gopay' => 'GoPay',
      'shopeepay' => 'ShopeePay',
      'dana' => 'DANA',
      'ovo' => 'OVO',
      _ => 'E-Wallet',
    },
    'cstore' => cstoreChannel == 'alfamart' ? 'Alfamart' : 'Indomaret',
    _ => 'QRIS',
  };

  void _startCountdown(String? expiryTimeStr) {
    _countdownTimer?.cancel();
    if (expiryTimeStr == null || expiryTimeStr.isEmpty) return;
    // Format Midtrans: "YYYY-MM-DD HH:mm:ss" (WIB / UTC+7)
    final normalized = expiryTimeStr.replaceFirst(' ', 'T');
    final parsed = DateTime.tryParse('$normalized+07:00') ??
        DateTime.tryParse(normalized);
    if (parsed == null) return;

    void update() {
      final diff = parsed.difference(DateTime.now());
      if (!mounted) return;
      setState(() => _remaining = diff.isNegative ? Duration.zero : diff);
      if (diff.isNegative) _countdownTimer?.cancel();
    }

    update();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) => update());
  }

  void _startAutoPolling() {
    _pollTimer?.cancel();
    if (widget.onCheckStatus == null) return;
    _pollTimer = Timer.periodic(
      const Duration(seconds: 4),
      (_) => _checkMidtransStatus(silent: true),
    );
  }

  String _formatDuration(Duration d) {
    final h = d.inHours.toString().padLeft(2, '0');
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  Future<void> _copyText(String label, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$label disalin: $value')),
      );
    }
  }

  Future<void> _openDeepLink(String url) async {
    final opened = await openExternalUrl(url);
    if (!opened) {
      await _copyText('Link aplikasi', url);
    }
  }

  Future<void> _checkMidtransStatus({bool silent = false}) async {
    final mp = midtransPayment;
    if (mp == null || widget.onCheckStatus == null || checkingStatus) return;
    if (!silent) {
      setState(() {
        checkingStatus = true;
        errorMsg = null;
      });
    }
    try {
      final updated = await widget.onCheckStatus!(mp.orderId);
      if (!mounted) return;
      if (updated != null) {
        // Pertahankan detail instruksi/VA/QR dari charge awal, hanya update status
        setState(() {
          midtransPayment = ApiPayment(
            id: updated.id,
            orderId: updated.orderId,
            grossAmount: updated.grossAmount,
            transactionStatus: updated.transactionStatus,
            createdAt: updated.createdAt,
            paymentType: updated.paymentType ?? mp.paymentType,
            paymentChannel: mp.paymentChannel,
            paidAt: updated.paidAt,
            title: updated.title ?? mp.title,
            vaNumber: mp.vaNumber,
            bank: mp.bank,
            billerCode: mp.billerCode,
            billKey: mp.billKey,
            qrUrl: mp.qrUrl,
            qrString: mp.qrString,
            deeplinkUrl: mp.deeplinkUrl,
            paymentCode: mp.paymentCode,
            store: mp.store,
            expiryTime: mp.expiryTime,
            instructions: mp.instructions,
          );
        });
        if (updated.isPaid) {
          _stopTimers();
          final doneOrder = DemoOrder(
            id: updated.orderId,
            title: updated.title ?? widget.title,
            amount: updated.grossAmount,
            method: _methodLabel,
            created: updated.createdAt,
            subscription: updated.orderId.startsWith('SUB-'),
          )..paid = true;
          widget.onPaid(doneOrder);
          return;
        }
        if (updated.isFailed) {
          _stopTimers();
          if (!silent) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Transaksi ${updated.transactionStatus}. Silakan buat pembayaran baru.'),
              ),
            );
          }
          return;
        }
        if (!silent) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Status saat ini: ${updated.transactionStatus}. Selesaikan pembayaran terlebih dahulu.',
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (!silent && mounted) {
        setState(() => errorMsg = e.toString().replaceAll('Exception: ', ''));
      }
    } finally {
      if (!silent && mounted) setState(() => checkingStatus = false);
    }
  }

  Future<void> pay() async {
    if (confirming) return;

    // Alur Midtrans Core API In-App (tanpa redirect keluar)
    if (widget.onStartMidtrans != null) {
      setState(() {
        confirming = true;
        errorMsg = null;
      });
      try {
        final payment = await widget.onStartMidtrans!(method, _selectedChannel);
        if (!mounted) return;
        if (payment != null) {
          if (payment.isPaid) {
            final doneOrder = DemoOrder(
              id: payment.orderId,
              title: payment.title ?? widget.title,
              amount: payment.grossAmount,
              method: _methodLabel,
              created: payment.createdAt,
              subscription: payment.orderId.startsWith('SUB-'),
            )..paid = true;
            setState(() => confirming = false);
            widget.onPaid(doneOrder);
            return;
          }
          setState(() {
            midtransPayment = payment;
            confirming = false;
          });
          _startCountdown(payment.expiryTime);
          _startAutoPolling();
          return;
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            confirming = false;
            errorMsg = e.toString().replaceAll('Exception: ', '');
          });
        }
        return;
      }
      setState(() => confirming = false);
      return;
    }

    // Pembayaran wajib terhubung ke backend Midtrans Core API
    setState(() {
      errorMsg = 'Silakan login terlebih dahulu untuk melakukan pembayaran.';
    });
  }

  Widget _copyBox(String label, String value) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: const Color(0xFFF3F7F0),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xFFD5E3CE)),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(fontSize: 11, color: AppTheme.muted),
              ),
              const SizedBox(height: 4),
              SelectableText(
                value,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                  color: AppTheme.green,
                ),
              ),
            ],
          ),
        ),
        IconButton.filledTonal(
          tooltip: 'Salin $label',
          onPressed: () => _copyText(label, value),
          icon: const Icon(Icons.copy, size: 18),
        ),
      ],
    ),
  );

  Widget _buildInAppPaymentView(ApiPayment mp) {
    final qrImageUrl = mp.qrUrl != null && mp.qrUrl!.isNotEmpty
        ? (widget.qrProxyUrl != null ? widget.qrProxyUrl!(mp.qrUrl!) : mp.qrUrl!)
        : null;

    return PageBody(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Tag(
              mp.isFailed
                  ? 'TRANSAKSI ${mp.transactionStatus.toUpperCase()}'
                  : 'MENUNGGU PEMBAYARAN',
            ),
            if (_remaining != null && !mp.isFailed)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF3E0),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.timer_outlined, size: 15, color: Color(0xFFE65100)),
                    const SizedBox(width: 4),
                    Text(
                      _formatDuration(_remaining!),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: Color(0xFFE65100),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                mp.title ?? widget.title,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                'Order ID: ${mp.orderId}',
                style: const TextStyle(fontSize: 11, color: AppTheme.muted),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Total tagihan', style: TextStyle(color: AppTheme.muted)),
                  Text(
                    rupiah(mp.grossAmount),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.green,
                    ),
                  ),
                ],
              ),
              if (mp.expiryTime != null) ...[
                const SizedBox(height: 6),
                Text(
                  'Batas waktu: ${mp.expiryTime} WIB',
                  style: const TextStyle(fontSize: 11, color: AppTheme.muted),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 1. QRIS / E-Wallet QR Code
        if (qrImageUrl != null) ...[
          Panel(
            child: Column(
              children: [
                Text(
                  'Scan QR $_methodLabel',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE0E6DC)),
                  ),
                  child: Image.network(
                    qrImageUrl,
                    width: 220,
                    height: 220,
                    fit: BoxFit.contain,
                    loadingBuilder: (context, child, progress) => progress == null
                        ? child
                        : const SizedBox(
                            width: 220,
                            height: 220,
                            child: Center(child: CircularProgressIndicator()),
                          ),
                    errorBuilder: (context, error, stack) => const SizedBox(
                      width: 220,
                      height: 120,
                      child: Center(
                        child: Text(
                          'Gambar QR gagal dimuat.\nPastikan backend aktif.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                ),
                if (mp.qrString != null && mp.qrString!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  TextButton.icon(
                    onPressed: () => _copyText('Kode QRIS', mp.qrString!),
                    icon: const Icon(Icons.copy, size: 16),
                    label: const Text('Salin string QRIS (untuk simulator)'),
                  ),
                ],
                if (mp.deeplinkUrl != null && mp.deeplinkUrl!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => _openDeepLink(mp.deeplinkUrl!),
                      icon: const Icon(Icons.open_in_new),
                      label: Text('Buka aplikasi $_methodLabel'),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
        ] else if (mp.deeplinkUrl != null && mp.deeplinkUrl!.isNotEmpty) ...[
          // E-Wallet Deep Link (mis. ShopeePay)
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pembayaran $_methodLabel',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Lanjutkan pembayaran langsung di aplikasi e-wallet Anda.',
                  style: TextStyle(color: AppTheme.muted, fontSize: 13),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => _openDeepLink(mp.deeplinkUrl!),
                    icon: const Icon(Icons.open_in_new),
                    label: Text('Buka aplikasi $_methodLabel'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // 2. Virtual Account (BCA / BNI / BRI / Permata)
        if (mp.vaNumber != null && mp.vaNumber!.isNotEmpty) ...[
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Virtual Account ${(mp.bank ?? bankChannel).toUpperCase()}',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                _copyBox('Nomor Virtual Account', mp.vaNumber!),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // 2b. Mandiri Bill Payment (Biller Code & Bill Key)
        if (mp.billKey != null && mp.billKey!.isNotEmpty) ...[
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Mandiri Bill Payment',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                if (mp.billerCode != null) ...[
                  _copyBox('Kode Perusahaan (Biller Code)', mp.billerCode!),
                  const SizedBox(height: 10),
                ],
                _copyBox('Kode Bayar (Bill Key)', mp.billKey!),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // 4. Gerai Retail (Indomaret / Alfamart)
        if (mp.paymentCode != null && mp.paymentCode!.isNotEmpty) ...[
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Gerai ${(mp.store ?? cstoreChannel).toUpperCase()}',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Tunjukkan kode pembayaran dan nominal tagihan di bawah ini kepada kasir.',
                  style: TextStyle(fontSize: 12, color: AppTheme.muted),
                ),
                const SizedBox(height: 12),
                _copyBox('Kode Pembayaran', mp.paymentCode!),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Panduan Pembayaran
        if (mp.instructions.isNotEmpty) ...[
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Panduan pembayaran',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                for (var i = 0; i < mp.instructions.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${i + 1}. ',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppTheme.green,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            mp.instructions[i],
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        if (errorMsg != null) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.red.shade200),
            ),
            child: Text(
              errorMsg!,
              style: TextStyle(color: Colors.red.shade700, fontSize: 13),
            ),
          ),
          const SizedBox(height: 12),
        ],

        if (!mp.isFailed) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: const [
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 8),
              Text(
                'Memantau status pembayaran secara otomatis...',
                style: TextStyle(fontSize: 12, color: AppTheme.muted),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: checkingStatus ? null : () => _checkMidtransStatus(),
            icon: const Icon(Icons.refresh),
            label: Text(
              checkingStatus ? 'Memeriksa status...' : 'Cek status pembayaran',
            ),
          ),
        ] else ...[
          FilledButton(
            onPressed: () => setState(() {
              midtransPayment = null;
              _remaining = null;
              errorMsg = null;
            }),
            child: const Text('Pilih metode pembayaran lain'),
          ),
        ],
      ],
    );
  }

  Widget _channelChips(
    List<(String, String)> items,
    String selected,
    ValueChanged<String> onSelected,
  ) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final item in items)
          ChoiceChip(
            label: Text(item.$2),
            selected: selected == item.$1,
            onSelected: (_) => setState(() => onSelected(item.$1)),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final mp = midtransPayment;
    return Scaffold(
      appBar: AppBar(
        title: Text(mp != null ? 'Detail Pembayaran' : 'Pembayaran'),
      ),
      body: mp != null
          ? _buildInAppPaymentView(mp)
          : PageBody(
              children: [
                const Text(
                  'Pilih metode pembayaran untuk menyelesaikan pesanan langsung di aplikasi.',
                  style: TextStyle(color: AppTheme.muted),
                ),
                const SizedBox(height: 20),
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Midtrans Core API • Pembayaran In-App',
                        style: const TextStyle(color: AppTheme.muted, fontSize: 12),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        rupiah(widget.amount),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.green,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  'Metode pembayaran',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 14),

                // 1. QRIS
                _methodCard(
                  id: 'qris',
                  icon: Icons.qr_code_2,
                  title: 'QRIS',
                  subtitle: 'Tampilkan kode QRIS langsung di aplikasi',
                ),

                // 2. Transfer Bank (Virtual Account)
                _methodCard(
                  id: 'bank_transfer',
                  icon: Icons.account_balance_outlined,
                  title: 'Transfer Bank (Virtual Account)',
                  subtitle: 'BCA, BNI, BRI, Mandiri, Permata',
                  extra: method == 'bank_transfer'
                      ? _channelChips(
                          const [
                            ('bca', 'BCA'),
                            ('bni', 'BNI'),
                            ('bri', 'BRI'),
                            ('mandiri', 'Mandiri'),
                            ('permata', 'Permata'),
                          ],
                          bankChannel,
                          (v) => bankChannel = v,
                        )
                      : null,
                ),

                // 3. E-Wallet
                _methodCard(
                  id: 'ewallet',
                  icon: Icons.account_balance_wallet_outlined,
                  title: 'E-Wallet',
                  subtitle: 'GoPay, ShopeePay, DANA, OVO',
                  extra: method == 'ewallet'
                      ? _channelChips(
                          const [
                            ('gopay', 'GoPay'),
                            ('shopeepay', 'ShopeePay'),
                            ('dana', 'DANA'),
                            ('ovo', 'OVO'),
                          ],
                          ewalletChannel,
                          (v) => ewalletChannel = v,
                        )
                      : null,
                ),

                // 4. Gerai Retail (Over the Counter)
                _methodCard(
                  id: 'cstore',
                  icon: Icons.storefront_outlined,
                  title: 'Gerai Retail (Over the Counter)',
                  subtitle: 'Indomaret & Alfamart',
                  extra: method == 'cstore'
                      ? _channelChips(
                          const [
                            ('indomaret', 'Indomaret'),
                            ('alfamart', 'Alfamart'),
                          ],
                          cstoreChannel,
                          (v) => cstoreChannel = v,
                        )
                      : null,
                ),

                const SizedBox(height: 12),
                Panel(
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Metode dipilih'),
                          Text(
                            _methodLabel,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                      const Divider(height: 26),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Expanded(
                            child: Text(
                              'Total pembayaran',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            rupiah(widget.amount),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const Notice(
                  'MIDTRANS CORE API • Kode QR / Virtual Account / Kode Pembayaran tampil langsung di dalam aplikasi.',
                ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.red.shade200),
                    ),
                    child: Text(
                      errorMsg!,
                      style: TextStyle(color: Colors.red.shade700, fontSize: 13),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: confirming ? null : pay,
                  child: confirming
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text('Bayar dengan $_methodLabel'),
                ),
              ],
            ),
    );
  }

  Widget _methodCard({
    required String id,
    required IconData icon,
    required String title,
    required String subtitle,
    Widget? extra,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: order == null ? () => setState(() => method = id) : null,
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: method == id ? AppTheme.green : null),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  method == id
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: AppTheme.green,
                ),
              ],
            ),
            if (extra != null) extra,
          ],
        ),
      ),
    ),
  );
}

class SuccessScreen extends StatelessWidget {
  const SuccessScreen({
    super.key,
    required this.order,
    required this.onHistory,
    required this.onHome,
  });
  final DemoOrder order;
  final VoidCallback onHistory, onHome;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(automaticallyImplyLeading: false),
    body: PageBody(
      children: [
        const SizedBox(height: 40),
        const Icon(Icons.check_circle, size: 96, color: AppTheme.green),
        const SizedBox(height: 28),
        Heading(
          order.subscription
              ? 'Selamat datang di PRO!'
              : 'Pembayaran berhasil!',
          subtitle: 'Transaksi terverifikasi dan tersimpan di akun kamu.',
        ),
        if (order.subscription) ...[
          const SizedBox(height: 16),
          const Tag('PRO AKTIF'),
          const SizedBox(height: 12),
          const Notice(
            'Langganan AudiCo PRO telah aktif. Scan AI tanpa batas, audio adaptif, dan haptic feedback siap digunakan.',
          ),
        ],
        const SizedBox(height: 24),
        Text('${order.title} telah ditambahkan ke akun kamu.'),
        const SizedBox(height: 24),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Nomor pesanan'),
              Text(
                order.id,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              Text('Total  ${rupiah(order.amount)}'),
            ],
          ),
        ),
        const SizedBox(height: 32),
        FilledButton(onPressed: onHistory, child: const Text('Lihat riwayat')),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: onHome,
          child: const Text('Kembali ke beranda'),
        ),
      ],
    ),
  );
}

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key, required this.orders});
  final List<DemoOrder> orders;
  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  String filter = 'Semua';

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
    'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
  ];

  String _formatDateTime(DateTime dt) {
    final local = dt.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '${local.day} ${_months[local.month - 1]} ${local.year}, $hh:$mm';
  }

  String _formatMethod(DemoOrder o) {
    final raw = (o.channel?.isNotEmpty == true ? o.channel! : o.method).trim();
    if (raw.isEmpty) return 'Pembayaran Digital';
    return raw.replaceAll('_', ' ').toUpperCase();
  }

  Widget _detailRow(String label, String value, {Widget? trailing}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 126,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12.5, color: AppTheme.muted),
          ),
        ),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 6),
          trailing,
        ],
      ],
    ),
  );

  void _showOrderDetail(BuildContext context, DemoOrder o) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Detail Pembelian',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: o.paid ? const Color(0xFFE6F4EA) : const Color(0xFFFFF4E5),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    o.paid ? 'Berhasil' : 'Pending',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: o.paid ? const Color(0xFF1E7E34) : const Color(0xFFB26A00),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    o.subscription ? 'LANGGANAN PRO' : 'SOUND PACK',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      color: AppTheme.muted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    o.title,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    rupiah(o.amount),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.green,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _detailRow(
              'ID Transaksi',
              o.id,
              trailing: InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: o.id));
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('ID Transaksi berhasil disalin.'),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                },
                child: const Padding(
                  padding: EdgeInsets.all(2),
                  child: Icon(Icons.copy_rounded, size: 16, color: AppTheme.green),
                ),
              ),
            ),
            const Divider(height: 4),
            _detailRow('Status', o.paid ? 'Pembayaran Berhasil' : 'Menunggu Pembayaran'),
            const Divider(height: 4),
            _detailRow('Metode', _formatMethod(o)),
            const Divider(height: 4),
            _detailRow('Waktu Transaksi', _formatDateTime(o.created)),
            if (o.paidAt != null) ...[
              const Divider(height: 4),
              _detailRow('Waktu Lunas', _formatDateTime(o.paidAt!)),
            ],
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: FilledButton(
                style: FilledButton.styleFrom(shape: const StadiumBorder()),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Tutup'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final orders = widget.orders
        .where(
          (o) => filter == 'Semua' || (filter == 'Berhasil' ? o.paid : !o.paid),
        )
        .toList()
        .reversed;
    return PageBody(
      children: [
        const Heading(
          'Riwayat',
          subtitle: 'Ketuk salah satu transaksi untuk melihat detail pembelian.',
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 8,
          children: [
            for (final f in ['Semua', 'Berhasil', 'Pending'])
              ChoiceChip(
                label: Text(f),
                selected: filter == f,
                onSelected: (_) => setState(() => filter = f),
              ),
          ],
        ),
        const SizedBox(height: 18),
        if (orders.isEmpty)
          const Panel(
            child: Column(
              children: [
                Icon(
                  Icons.receipt_long_outlined,
                  size: 48,
                  color: AppTheme.muted,
                ),
                SizedBox(height: 12),
                Text('Belum ada transaksi'),
                Text(
                  'Jelajahi marketplace untuk menemukan suasana baru.',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        for (final o in orders) ...[
          InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () => _showOrderDetail(context, o),
            child: Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          o.title,
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: o.paid ? const Color(0xFFE6F4EA) : const Color(0xFFFFF4E5),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          o.paid ? 'Berhasil' : 'Pending',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: o.paid ? const Color(0xFF1E7E34) : const Color(0xFFB26A00),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${_formatDateTime(o.created)} • ${o.id}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              rupiah(o.amount),
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.green,
                              ),
                            ),
                            Text(
                              _formatMethod(o),
                              style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
                            ),
                          ],
                        ),
                      ),
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Detail',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.green,
                            ),
                          ),
                          SizedBox(width: 2),
                          Icon(Icons.chevron_right, size: 18, color: AppTheme.green),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}
