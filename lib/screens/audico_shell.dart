import 'package:flutter/material.dart';

import 'onboarding.dart';
import 'shop_flow.dart';
import 'account_flow.dart';
import '../theme/app_theme.dart';
import '../models/sound_pack.dart';
import '../widgets/design.dart';
import '../services/api_service.dart';

class AudiCoShell extends StatefulWidget {
  const AudiCoShell({super.key});
  @override
  State<AudiCoShell> createState() => _AudiCoShellState();
}

class _AudiCoShellState extends State<AudiCoShell> {
  final api = ApiService();
  bool entered = false;
  String name = '', email = '';
  int tab = 0;
  void auth(bool register) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (c) => AuthScreen(
          register: register,
          onDone: (n, e, p, isReg) async {
            final user = await api.authenticate(
              name: n,
              email: e,
              password: p,
              register: isReg,
            );
            if (!mounted) return;
            setState(() {
              name = user.name;
              email = user.email;
              entered = true;
            });
            await syncUserData();
            if (!mounted) return;
            Navigator.pop(c);
            permissions();
          },
        ),
      ),
    );
  }

  Future<void> syncUserData() async {
    if (!api.isAuthenticated) return;
    try {
      final sub = await api.getSubscriptionStatus();
      final payments = await api.getPayments();
      final ownedPacks = await api.getOwnedSoundPacks();
      if (!mounted) return;
      setState(() {
        pro = sub.isPro;
        orders.clear();
        for (final p in payments) {
          final isSub = p.orderId.startsWith('SUB-');
          final o = DemoOrder(
            id: p.orderId,
            title: p.title ?? (isSub ? 'AudiCo PRO • 1 bulan' : 'Sound Pack'),
            amount: p.grossAmount,
            method: p.paymentType ?? 'QRIS',
            created: p.createdAt,
            subscription: isSub,
          )..paid = (p.transactionStatus == 'settlement' || p.transactionStatus == 'paid');
          orders.add(o);
        }
        owned.clear();
        for (final op in ownedPacks) {
          owned.add(op.title);
        }
      });
    } catch (e) {
      debugPrint('AudiCo syncUserData error: $e');
    }
  }

  void permissions() => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (c) => PermissionsScreen(onContinue: () => Navigator.pop(c)),
    ),
  );
  final orders = <DemoOrder>[];
  final owned = <String>{};
  bool pro = false, offline = false, scanActive = false;
  int aiLatencyMs = 420;
  void openPack(SoundPack p) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (c) => DetailScreen(
        pack: p,
        owned: owned.contains(p.title),
        onBuy: () => checkout(p.title, p.amount),
      ),
    ),
  );
  void checkout(
    String title,
    int amount, {
    bool subscription = false,
  }) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (c) => CheckoutScreen(
        title: title,
        amount: amount,
        onCreate: (method) {
          final o = DemoOrder(
            id: 'AC-${DateTime.now().microsecondsSinceEpoch}-${orders.length + 1}',
            title: title,
            amount: amount,
            method: method,
            created: DateTime.now(),
            subscription: subscription,
          );
          setState(() => orders.add(o));
          return o;
        },
        onPaid: (o) async {
          if (api.isAuthenticated) {
            try {
              if (o.subscription) {
                final plans = await api.getSubscriptionPlans();
                if (plans.isNotEmpty) {
                  await api.upgradeToPro(
                    planId: plans.first.id,
                    paymentMethod: o.method,
                  );
                }
              } else {
                final packs = await api.getSoundPacks();
                final matching = packs.where((p) => p.title.toLowerCase() == o.title.toLowerCase());
                if (matching.isNotEmpty) {
                  await api.buySoundPack(
                    packId: matching.first.id,
                    paymentMethod: o.method,
                  );
                }
              }
              await syncUserData();
            } catch (e) {
              debugPrint('AudiCo checkout backend error: $e');
            }
          }
          setState(() {
            o.paid = true;
            if (o.subscription) {
              pro = true;
            } else {
              owned.add(o.title);
            }
          });
          if (!mounted) return;
          Navigator.pushReplacement(
            c,
            MaterialPageRoute<void>(
              builder: (_) => SuccessScreen(
                order: o,
                onHistory: () => finish(2),
                onHome: () => finish(0),
              ),
            ),
          );
        },
      ),
    ),
  );
  void finish(int index) {
    Navigator.popUntil(context, (r) => r.isFirst);
    setState(() => tab = index);
  }

  void upgrade() => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => SubscriptionScreen(
        pro: pro,
        onBuy: () =>
            checkout('AudiCo PRO • 1 bulan', 29000, subscription: true),
      ),
    ),
  );
  void offlinePage() {
    setState(() => offline = true);
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => OfflineScreen(
          onRetry: () => setState(() => offline = false),
          onProfile: () => finish(3),
          onHistory: () => finish(2),
        ),
      ),
    );
  }

  Future<void> logout() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Keluar dari akun?'),
        content: const Text(
          'Kamu akan keluar dari akun ini. Data langganan PRO dan riwayat transaksi kamu tersimpan aman di database.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Ya, keluar'),
          ),
        ],
      ),
    );
    if (yes == true && mounted) {
      await api.logout();
      setState(() {
        entered = false;
        name = '';
        email = '';
        orders.clear();
        owned.clear();
        pro = false;
        offline = false;
        scanActive = false;
        tab = 0;
      });
    }
  }

  Widget setting(IconData icon, String title, VoidCallback onTap) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, color: AppTheme.green),
    title: Text(title),
    trailing: const Icon(Icons.chevron_right, size: 20),
    onTap: onTap,
  );
  Widget profile() => PageBody(
    children: [
      const Heading('Profil', subtitle: 'Akun dan preferensi membaca kamu.'),
      const SizedBox(height: 24),
      Panel(
        child: Row(
          children: [
            const CircleAvatar(
              radius: 28,
              backgroundColor: Color(0xFFE5EDD9),
              child: Icon(
                Icons.person_outline,
                color: AppTheme.green,
                size: 30,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name.isEmpty ? 'Tamu demo' : name,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    email.isEmpty ? 'Belum masuk' : email,
                    style: const TextStyle(fontSize: 12, color: AppTheme.muted),
                  ),
                  const SizedBox(height: 8),
                  Tag(pro ? 'PRO AKTIF' : 'PAKET GRATIS'),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      Panel(
        dark: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Buka semua fitur AudiCo',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Jelajahi konsep pengalaman PRO.',
              style: TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.lime,
                foregroundColor: AppTheme.green,
              ),
              onPressed: upgrade,
              child: const Text('Lihat PRO'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      if (email.isEmpty)
        setting(Icons.login, 'Masuk atau daftar', () => auth(false)),
      setting(
        Icons.person_outline,
        'Edit profil',
        () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => EditProfileScreen(
              name: name,
              email: email,
              onSave: (n, e) async {
                if (api.isAuthenticated) {
                  try {
                    await api.updateProfile(name: n, email: e);
                  } catch (err) {
                    debugPrint('Update profile error: $err');
                  }
                }
                setState(() {
                  name = n;
                  email = e;
                });
              },
            ),
          ),
        ),
      ),
      setting(
        Icons.shield_outlined,
        'Keamanan',
        () => info(
          context,
          'Keamanan demo',
          'Tidak ada autentikasi server. Kata sandi tidak disimpan. Jangan gunakan kredensial asli. Semua data sesi dihapus saat keluar.',
        ),
      ),
      setting(
        Icons.workspace_premium_outlined,
        'Langganan AudiCo PRO',
        upgrade,
      ),
      setting(
        Icons.receipt_long_outlined,
        'Riwayat transaksi',
        () => setState(() => tab = 2),
      ),
      setting(Icons.library_music_outlined, 'Sound Pack tersimpan', saved),
      setting(Icons.cloud_off_outlined, 'Mode offline', offlinePage),
      setting(
        Icons.help_outline,
        'Pusat bantuan',
        () => info(
          context,
          'Tentang AudiCo',
          'Prototype lokal untuk menjelajahi audio komik. Audio bawaan dapat diputar; scan AI, overlay, autentikasi, dan pembayaran server belum tersedia.',
        ),
      ),
      setting(Icons.logout, 'Keluar', logout),
      const SizedBox(height: 16),
      const Notice(
        'AudiCo • Data akun, langganan PRO, dan riwayat transaksi tersimpan di database.',
      ),
    ],
  );
  void saved() => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Sound Pack tersimpan')),
        body: PageBody(
          children: [
            const Notice(
              'Kepemilikan simulasi sesi ini, bukan unduhan premium. Tiga audio contoh sudah dibundel dalam aplikasi.',
            ),
            const SizedBox(height: 20),
            if (owned.isEmpty) const Text('Belum ada sound pack tersimpan'),
            for (final p in SoundPack.catalog.where(
              (p) => owned.contains(p.title),
            ))
              ListTile(
                leading: Icon(p.icon),
                title: Text(p.title),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openPack(p),
              ),
          ],
        ),
      ),
    ),
  );
  Widget home() => PageBody(
    children: [
      Row(
        children: [
          const Expanded(child: Brand()),
          Stack(
            children: [
              IconButton(
                onPressed: () => info(context, 'Notifikasi', 'Belum ada notifikasi baru.'),
                icon: const Icon(Icons.notifications_none),
              ),
              Positioned(
                right: 11,
                top: 10,
                child: Container(width: 7, height: 7, decoration: const BoxDecoration(color: AppTheme.lime, shape: BoxShape.circle)),
              ),
            ],
          ),
        ],
      ),
      const SizedBox(height: 24),
      Heading('Hai, ${name.isEmpty ? 'Akmal' : name} 👋', subtitle: 'Siap menghidupkan suasana komikmu?'),
      const SizedBox(height: 22),
      if (!pro)
        Panel(
          dark: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Tag('AUDIO PRO'),
              const SizedBox(height: 14),
              const Text('Masuk lebih dalam.', style: TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              const Text('Scan tanpa batas + audio 3D', style: TextStyle(color: Colors.white70)),
              const SizedBox(height: 14),
              FilledButton(style: FilledButton.styleFrom(backgroundColor: AppTheme.lime, foregroundColor: AppTheme.green), onPressed: upgrade, child: const Text('Lihat PRO')),
            ],
          ),
        ),
      if (!pro) const SizedBox(height: 16),
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [const Expanded(child: Text('Sesi AI kamu', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))), Tag(pro ? 'PRO' : 'GRATIS')]),
          if (pro) const Padding(padding: EdgeInsets.only(top: 8), child: Text('AudiCo PRO • demo', style: TextStyle(color: AppTheme.muted, fontSize: 12))),
          const SizedBox(height: 16),
          Row(children: [Expanded(child: Text(pro ? 'Tanpa batas / hari' : '15 menit / hari', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: AppTheme.green))), const SizedBox(width: 8), Flexible(child: Text(scanActive ? 'Scan aktif' : 'Sesi belum dimulai', textAlign: TextAlign.end, style: const TextStyle(color: AppTheme.muted, fontSize: 12)))]),
          const SizedBox(height: 12),
          ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: pro ? 1 : (scanActive ? .28 : 0), minHeight: 8, backgroundColor: const Color(0xFFE6EEE1), color: AppTheme.green)),
        ]),
      ),
      const SizedBox(height: 16),
      SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: () => setState(() => scanActive = !scanActive), icon: Icon(scanActive ? Icons.stop : Icons.center_focus_strong), label: Text(scanActive ? 'Hentikan scan' : 'Aktifkan scan'))),
      const SizedBox(height: 12),
      Panel(child: Row(children: [Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: const Color(0xFFEAF0E5), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.cloud_done_outlined, color: AppTheme.green)), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Server AI', style: TextStyle(fontWeight: FontWeight.bold)), const SizedBox(height: 4), Text(scanActive ? 'Mengirim frame ke Server AI' : 'Siap memproses panel komik', style: const TextStyle(color: AppTheme.muted, fontSize: 12))])), Column(crossAxisAlignment: CrossAxisAlignment.end, children: [const Text('Latensi', style: TextStyle(color: AppTheme.muted, fontSize: 11)), Text('$aiLatencyMs ms', style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.green))])])),
      if (offline) ...[const SizedBox(height: 16), const Notice('Simulasi offline aktif • Scan AI tidak tersedia, audio lokal tetap tersedia.')],
      const SizedBox(height: 26),
      const Text('Suasana terakhir', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      const SizedBox(height: 6),
      const Text('Preview audio yang pernah terdeteksi', style: TextStyle(color: AppTheme.muted)),
      const SizedBox(height: 12),
      Panel(child: Row(children: [Container(width: 54, height: 54, decoration: BoxDecoration(color: const Color(0xFFEAF0E5), borderRadius: BorderRadius.circular(14)), child: const Icon(Icons.grain, color: AppTheme.green, size: 28)), const SizedBox(width: 14), const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Hujan di kota', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)), SizedBox(height: 5), Text('Ambient · 02:14', style: TextStyle(color: AppTheme.muted, fontSize: 12)), SizedBox(height: 6), Tag('AI 96%')])), IconButton(onPressed: () {}, icon: const Icon(Icons.play_circle_fill, color: AppTheme.green, size: 34))])),
      const SizedBox(height: 18),
      OutlinedButton.icon(onPressed: () => setState(() => tab = 1), icon: const Icon(Icons.headphones), label: const Text('Jelajahi sound pack')),
      const SizedBox(height: 12),
      const Notice('Mode demo • Latensi adalah indikator simulasi. Server AI, overlay, dan perekaman layar belum terhubung.'),
      TextButton(onPressed: offlinePage, child: const Text('Coba mode offline')),
    ],
  );
  @override
  Widget build(BuildContext context) {
    if (!entered) {
      return WelcomeScreen(
        onAuth: auth,
        onGuest: () => setState(() => entered = true),
      );
    }
    return Scaffold(
      body: SafeArea(
        child: tab == 1
            ? ShopScreen(onOpen: openPack)
            : tab == 2
            ? TransactionsScreen(orders: orders)
            : tab == 3
            ? profile()
            : home(),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Icons.storefront_outlined),
            label: 'Marketplace',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            label: 'Riwayat',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Profil',
          ),
        ],
      ),
    );
  }
}
