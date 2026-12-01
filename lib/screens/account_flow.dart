import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/design.dart';

class SubscriptionScreen extends StatelessWidget {
  const SubscriptionScreen({
    super.key,
    required this.pro,
    required this.onBuy,
    this.endsAt,
  });
  final bool pro;
  final DateTime? endsAt;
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
                    ? (endsAt != null
                        ? 'Langganan PRO aktif hingga ${endsAt!.day}/${endsAt!.month}/${endsAt!.year}.'
                        : 'Status PRO aktif untuk akun Anda.')
                    : 'Nikmati pemindaian AI tanpa batas dan efek imersif penuh.',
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
          (Icons.all_inclusive, 'Scan unlimited', 'Pemindaian panel komik AI tanpa batas 15 menit/hari'),
          (Icons.surround_sound, '3D Spatial Audio', 'Audio imersif dengan transisi crossfade adaptif'),
          (Icons.vibration, 'Haptic feedback', 'Getaran fisik perangkat saat adegan aksi/pertarungan'),
          (Icons.library_music_outlined, 'Sound Pack eksklusif', 'Akses penuh ke seluruh Sound Pack premium'),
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
              SizedBox(height: 4),
              Text('Pembayaran langsung via QRIS, Virtual Account, E-Wallet, atau Gerai Retail.'),
            ],
          ),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: pro ? null : onBuy,
          child: Text(pro ? 'Langganan PRO Aktif' : 'Upgrade ke PRO sekarang'),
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
  final Future<void> Function(String, String) onSave;
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.name),
      email = TextEditingController(text: widget.email);
  bool saving = false;
  String? errorMsg;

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
              if (errorMsg != null) ...[
                const SizedBox(height: 14),
                Text(errorMsg!, style: TextStyle(color: Colors.red.shade700)),
              ],
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: saving
                      ? null
                      : () async {
                          if (!form.currentState!.validate()) return;
                          setState(() {
                            saving = true;
                            errorMsg = null;
                          });
                          try {
                            await widget.onSave(
                              name.text.trim(),
                              email.text.trim(),
                            );
                            if (context.mounted) Navigator.pop(context);
                          } catch (e) {
                            if (mounted) {
                              setState(() {
                                errorMsg = e.toString().replaceAll('Exception: ', '');
                              });
                            }
                          } finally {
                            if (mounted) setState(() => saving = false);
                          }
                        },
                  child: saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Simpan perubahan'),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, required this.onSubmit});
  final Future<void> Function(String oldPassword, String newPassword) onSubmit;

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _oldCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _oldCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Ubah kata sandi')),
    body: PageBody(
      children: [
        Form(
          key: _form,
          child: Column(
            children: [
              TextFormField(
                controller: _oldCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Kata sandi lama'),
                validator: (v) =>
                    (v == null || v.length < 8) ? 'Minimal 8 karakter.' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _newCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Kata sandi baru'),
                validator: (v) =>
                    (v == null || v.length < 8) ? 'Minimal 8 karakter.' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _confirmCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Konfirmasi kata sandi baru'),
                validator: (v) =>
                    v != _newCtrl.text ? 'Konfirmasi kata sandi tidak cocok.' : null,
              ),
              if (_error != null) ...[
                const SizedBox(height: 14),
                Text(_error!, style: TextStyle(color: Colors.red.shade700)),
              ],
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _saving
                      ? null
                      : () async {
                          if (!_form.currentState!.validate()) return;
                          setState(() {
                            _saving = true;
                            _error = null;
                          });
                          try {
                            await widget.onSubmit(_oldCtrl.text, _newCtrl.text);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Kata sandi berhasil diperbarui.'),
                                ),
                              );
                              Navigator.pop(context);
                            }
                          } catch (e) {
                            if (mounted) {
                              setState(() {
                                _error = e.toString().replaceAll('Exception: ', '');
                              });
                            }
                          } finally {
                            if (mounted) setState(() => _saving = false);
                          }
                        },
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Simpan kata sandi'),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
