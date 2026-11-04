import 'package:flutter/material.dart';

import '../models/sound_pack.dart';
import '../services/audio_service.dart';
import '../theme/app_theme.dart';
import '../widgets/design.dart';

class PackArt extends StatelessWidget {
  const PackArt(this.pack, {super.key, this.height = 180});
  final SoundPack pack;
  final double height;
  @override
  Widget build(BuildContext context) => Container(
    height: height,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [pack.color, pack.color.withValues(alpha: .7)],
      ),
    ),
    child: Stack(
      alignment: Alignment.center,
      children: [
        Positioned(
          right: -20,
          top: -40,
          child: Container(
            width: 180,
            height: 180,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white12, width: 24),
            ),
          ),
        ),
        Icon(pack.icon, size: height * .4, color: Colors.white70),
        const Positioned(
          bottom: 15,
          left: 18,
          child: Text(
            'A U D I C O   /   S O U N D S',
            style: TextStyle(color: Colors.white60, fontSize: 9),
          ),
        ),
      ],
    ),
  );
}

class ShopScreen extends StatefulWidget {
  const ShopScreen({super.key, required this.onOpen});
  final ValueChanged<SoundPack> onOpen;
  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  String category = 'Semua', query = '';
  @override
  Widget build(BuildContext context) {
    final packs = SoundPack.catalog
        .where(
          (p) =>
              (category == 'Semua' || p.category == category) &&
              p.title.toLowerCase().contains(query.toLowerCase()),
        )
        .toList();
    return PageBody(
      children: [
        const Heading(
          'Marketplace',
          subtitle: 'Suasana baru untuk setiap cerita.',
        ),
        const SizedBox(height: 24),
        TextField(
          decoration: const InputDecoration(
            hintText: 'Cari sound pack...',
            prefixIcon: Icon(Icons.search),
          ),
          onChanged: (v) => setState(() => query = v),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final c in ['Semua', 'Alam', 'Horror', 'Sci-fi'])
              ChoiceChip(
                label: Text(c),
                selected: c == category,
                onSelected: (_) => setState(() => category = c),
              ),
          ],
        ),
        const SizedBox(height: 24),
        const Text(
          'Sound pack pilihan',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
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
                  PackArt(p, height: p == SoundPack.catalog.first ? 180 : 120),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          p.title,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        p.price,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    p.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppTheme.muted, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  Tag(p.category),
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

class DetailScreen extends StatelessWidget {
  const DetailScreen({
    super.key,
    required this.pack,
    required this.onBuy,
    required this.owned,
  });
  final SoundPack pack;
  final VoidCallback onBuy;
  final bool owned;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Detail Sound Pack')),
    body: PageBody(
      children: [
        PackArt(pack, height: 240),
        const SizedBox(height: 24),
        Heading(pack.title, subtitle: pack.category),
        const SizedBox(height: 16),
        Text(pack.description),
        const SizedBox(height: 24),
        PreviewPlayer(scene: pack.scene),
        const SizedBox(height: 24),
        const Text(
          'Isi sound pack',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        Notice(
          pack.scene == null
              ? 'Konsep katalog • Audio Cyberpunk belum tersedia. Pembelian hanya simulasi kepemilikan.'
              : 'Demo menggunakan satu loop lokal ${pack.scene == "Malam"
                    ? "Night.mp3"
                    : pack.scene == "Hutan Senja"
                    ? "Forest.mp3"
                    : "Rain.mp3"}. Bukan koleksi audio premium yang terpisah.',
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: owned ? null : onBuy,
          child: Text(
            owned ? 'Dimiliki dalam sesi demo' : 'Beli • ${pack.price}',
          ),
        ),
      ],
    ),
  );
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
  });
  final String title;
  final int amount;
  final DemoOrder Function(String) onCreate;
  final ValueChanged<DemoOrder> onPaid;
  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  String method = 'QRIS';
  DemoOrder? order;
  bool confirming = false;
  Future<void> pay() async {
    if (confirming) return;
    setState(() => confirming = true);
    order ??= widget.onCreate(method);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Konfirmasi simulasi'),
        content: const Text(
          'Tidak ada uang yang ditagih. Konfirmasi hanya menandai transaksi lokal sebagai berhasil. Batal membiarkan pesanan berstatus pending.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Simulasikan berhasil'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    setState(() => confirming = false);
    if (ok == true) widget.onPaid(order!);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Pembayaran')),
    body: PageBody(
      children: [
        const Text(
          'Periksa pesanan sebelum membayar.',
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
              const Text('Akses sesi demo • tidak ada unduhan premium'),
              const SizedBox(height: 12),
              Text(
                rupiah(widget.amount),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
        const SizedBox(height: 26),
        const Text(
          'Metode pembayaran',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 14),
        for (final m in [
          ('QRIS', Icons.qr_code, 'Simulasi QR • tidak ada kode pembayaran'),
          (
            'E-Wallet',
            Icons.account_balance_wallet_outlined,
            'Simulasi GoPay, OVO, DANA',
          ),
          (
            'Transfer bank',
            Icons.account_balance_outlined,
            'Simulasi virtual account',
          ),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: InkWell(
              onTap: order == null ? () => setState(() => method = m.$1) : null,
              child: Panel(
                child: Row(
                  children: [
                    Icon(m.$2),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            m.$1,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            m.$3,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppTheme.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      method == m.$1
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                      color: AppTheme.green,
                    ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 16),
        Panel(
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [const Text('Subtotal'), Text(rupiah(widget.amount))],
              ),
              const Divider(height: 30),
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
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const Notice(
          'SIMULASI • Tidak terhubung ke payment gateway. Tidak ada pembayaran nyata atau data keuangan yang dikumpulkan.',
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: confirming ? null : pay,
          child: const Text('Bayar sekarang'),
        ),
      ],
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
          subtitle: 'Simulasi selesai. Tidak ada uang yang ditagih.',
        ),
        if (order.subscription) ...[
          const SizedBox(height: 16),
          const Tag('PRO AKTIF • SIMULASI'),
          const SizedBox(height: 12),
          const Notice(
            'Status PRO sesi diaktifkan. Scan AI, spatial audio, haptic dan unduhan eksklusif tetap berupa konsep, bukan layanan aktif.',
          ),
        ],
        const SizedBox(height: 24),
        Text('${order.title} ditambahkan ke sesi demo kamu.'),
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
          subtitle: 'Pembelian sound pack dan langganan.',
        ),
        const SizedBox(height: 20),
        const Notice(
          'Riwayat transaksi tersimpan di database akun Anda.',
        ),
        const SizedBox(height: 20),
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
        const SizedBox(height: 20),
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
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  o.title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${o.created.day}/${o.created.month}/${o.created.year} • ${o.id}',
                  style: const TextStyle(fontSize: 11, color: AppTheme.muted),
                ),
                const SizedBox(height: 12),
                Text(
                  rupiah(o.amount),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Text('${o.paid ? 'Berhasil' : 'Pending'} • ${o.method}'),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}
