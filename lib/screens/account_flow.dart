import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/design.dart';
import 'shop_flow.dart';

class SubscriptionScreen extends StatelessWidget {
  const SubscriptionScreen({super.key, required this.pro, required this.onBuy});
  final bool pro;
  final VoidCallback onBuy;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('AudiCo PRO')),
    body: PageBody(
      children: [
        Panel(
          dark: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Tag('PENGALAMAN PENUH'),
              const SizedBox(height: 20),
              const Text(
                'Cerita tanpa batas.',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                pro
                    ? 'Status PRO aktif untuk akun Anda.'
                    : 'Lebih dekat dengan cerita favoritmu.',
                style: const TextStyle(color: Colors.white70),
              ),
            ],
          ),
        ),
        const SizedBox(height: 26),
        const Text(
          'Semua yang kamu dapat',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        for (final b in [
          (Icons.all_inclusive, 'Scan unlimited', 'Konsep tanpa batas durasi'),
          (
            Icons.surround_sound,
            '3D Spatial Audio',
            'Konsep ruang suara imersif',
          ),
          (Icons.vibration, 'Haptic feedback', 'Konsep getaran mengikuti aksi'),
          (
            Icons.library_music_outlined,
            'Sound Pack eksklusif',
            'Konsep koleksi premium',
          ),
        ])
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(b.$1, color: AppTheme.green),
            title: Text(
              b.$2,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(b.$3),
          ),
        const SizedBox(height: 20),
        const Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Tag('BULANAN'),
              SizedBox(height: 12),
              Text(
                'Rp29.000 / bulan',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
              ),
              Text('Tidak ada tagihan atau perpanjangan otomatis di demo.'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Notice(
          'UI SIMULASI • Scan AI, spatial audio, haptic dan koleksi eksklusif belum diimplementasikan. PRO hanya mengubah status sesi demo.',
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: pro ? null : onBuy,
          child: Text(pro ? 'PRO aktif • simulasi' : 'Coba PRO • simulasi'),
        ),
      ],
    ),
  );
}

class OfflineScreen extends StatefulWidget {
  const OfflineScreen({
    super.key,
    required this.onRetry,
    required this.onProfile,
    required this.onHistory,
  });
  final VoidCallback onRetry, onProfile, onHistory;
  @override
  State<OfflineScreen> createState() => _OfflineScreenState();
}

class _OfflineScreenState extends State<OfflineScreen> {
  bool retried = false;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Mode offline')),
    body: PageBody(
      children: [
        const Notice(
          'SIMULASI OFFLINE • Bukan hasil pemeriksaan koneksi perangkat. Deteksi AI tidak tersedia dalam prototype.',
        ),
        const SizedBox(height: 28),
        const Icon(Icons.cloud_off_outlined, size: 80, color: AppTheme.muted),
        const SizedBox(height: 24),
        Heading(
          retried ? 'Simulasi offline dinonaktifkan' : 'Kamu sedang offline',
          subtitle: 'Tetap bisa menjelajah. Audio bawaan, profil, dan riwayat sesi tetap tersedia.',
        ),
        const SizedBox(height: 24),
        ListTile(
          leading: const Icon(Icons.person_outline),
          title: const Text('Profil pengguna'),
          subtitle: const Text('Identitas lokal sesi ini'),
          trailing: const Icon(Icons.chevron_right),
          onTap: widget.onProfile,
        ),
        ListTile(
          leading: const Icon(Icons.receipt_long_outlined),
          title: const Text('Riwayat transaksi'),
          subtitle: const Text('Transaksi demo sesi ini'),
          trailing: const Icon(Icons.chevron_right),
          onTap: widget.onHistory,
        ),
        const SizedBox(height: 16),
        const Text(
          'Audio bawaan • tersedia tanpa unduhan',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        const Text('Forest.mp3'),
        const PreviewPlayer(scene: 'Hutan Senja'),
        const SizedBox(height: 10),
        const Text(
          'Night.mp3 • Rain.mp3',
          style: TextStyle(color: AppTheme.muted),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () {
            widget.onRetry();
            setState(() => retried = true);
          },
          child: const Text('Coba lagi'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Kembali'),
        ),
      ],
    ),
  );
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({
    super.key,
    required this.name,
    required this.email,
    required this.onSave,
  });
  final String name, email;
  final void Function(String, String) onSave;
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.name),
      email = TextEditingController(text: widget.email);
  @override
  void dispose() {
    name.dispose();
    email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Edit profil')),
    body: PageBody(
      children: [
        Form(
          key: form,
          child: Column(
            children: [
              TextFormField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Nama lengkap'),
                validator: (v) =>
                    v!.trim().isEmpty ? 'Nama wajib diisi.' : null,
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: email,
                decoration: const InputDecoration(labelText: 'Email'),
                validator: (v) =>
                    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v!.trim())
                    ? null
                    : 'Masukkan email yang valid.',
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () {
                  if (form.currentState!.validate()) {
                    widget.onSave(name.text.trim(), email.text.trim());
                    Navigator.pop(context);
                  }
                },
                child: const Text('Simpan perubahan'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Notice(
          'Perubahan hanya berlaku untuk identitas demo di sesi ini.',
        ),
      ],
    ),
  );
}
