import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/design.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.onAuth, required this.onGuest});
  final ValueChanged<bool> onAuth;
  final VoidCallback onGuest;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppTheme.green,
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Brand(light: true),
                const SizedBox(height: 48),
                Center(
                  child: Container(
                    width: 236,
                    height: 236,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: .05),
                    ),
                    padding: const EdgeInsets.all(30),
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: .08),
                      ),
                      padding: const EdgeInsets.all(28),
                      child: const CircleAvatar(
                        backgroundColor: AppTheme.lime,
                        child: Icon(
                          Icons.graphic_eq_rounded,
                          size: 64,
                          color: AppTheme.green,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                const WaveBars(color: AppTheme.lime),
                const SizedBox(height: 20),
                const Text(
                  'AUDIO IMERSIF UNTUK KOMIK',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppTheme.lime,
                    fontSize: 11,
                    letterSpacing: 2,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Komikmu punya suara.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 38,
                    height: 1.1,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Temukan suasana di setiap panel. Jelajahi pengalaman audio komik dalam demo AudiCo.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, height: 1.6),
                ),
                const SizedBox(height: 32),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.lime,
                    foregroundColor: AppTheme.green,
                  ),
                  onPressed: () => onAuth(true),
                  child: const Text('Mulai sekarang'),
                ),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: () => onAuth(false),
                  child: const Text('Sudah punya akun? Masuk'),
                ),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: AppTheme.lime),
                  onPressed: onGuest,
                  child: const Text('Jelajahi demo'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.register, required this.onDone});
  final bool register;
  final Future<void> Function(String name, String email, String password, bool isRegister) onDone;
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(),
      _email = TextEditingController(),
      _password = TextEditingController();
  late bool register = widget.register;
  bool visible = false;
  bool loading = false;
  String? errorMsg;
  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: PageBody(
      children: [
        const Brand(),
        const SizedBox(height: 32),
        Heading(
          register ? 'Buat akun AudiCo' : 'Selamat datang kembali',
          subtitle: register
              ? 'Mulai dengarkan cerita dari setiap panel.'
              : 'Masuk dan lanjutkan petualangan audionya.',
        ),
        const SizedBox(height: 24),
        Form(
          key: _form,
          child: Column(
            children: [
              if (register) ...[
                TextFormField(
                  key: const Key('name'),
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Nama lengkap',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  validator: (v) =>
                      v!.trim().isEmpty ? 'Nama wajib diisi.' : null,
                ),
                const SizedBox(height: 18),
              ],
              TextFormField(
                key: const Key('email'),
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  hintText: 'nama@email.com',
                  prefixIcon: Icon(Icons.mail_outline),
                ),
                validator: (v) =>
                    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v!.trim())
                    ? null
                    : 'Masukkan email yang valid.',
              ),
              const SizedBox(height: 18),
              TextFormField(
                key: const Key('password'),
                controller: _password,
                obscureText: !visible,
                decoration: InputDecoration(
                  labelText: 'Kata sandi',
                  hintText: 'Minimal 8 karakter',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    tooltip: visible
                        ? 'Sembunyikan kata sandi'
                        : 'Tampilkan kata sandi',
                    onPressed: () => setState(() => visible = !visible),
                    icon: Icon(
                      visible
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                  ),
                ),
                validator: (v) => v!.length < 8 ? 'Minimal 8 karakter.' : null,
              ),
              if (!register)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => info(
                      context,
                      'Pemulihan belum tersedia',
                      'Demo ini tidak memiliki server akun atau layanan email pemulihan.',
                    ),
                    child: const Text('Lupa kata sandi?'),
                  ),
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
                  child: Row(
                    children: [
                      Icon(Icons.error_outline, color: Colors.red.shade700, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          errorMsg!,
                          style: TextStyle(color: Colors.red.shade700, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: loading ? null : () async {
                    if (_form.currentState!.validate()) {
                      setState(() {
                        loading = true;
                        errorMsg = null;
                      });
                      try {
                        await widget.onDone(
                          _name.text.trim(),
                          _email.text.trim(),
                          _password.text,
                          register,
                        );
                      } catch (e) {
                        if (mounted) {
                          setState(() {
                            errorMsg = e.toString().replaceAll('Exception: ', '');
                          });
                        }
                      } finally {
                        if (mounted) setState(() => loading = false);
                      }
                    }
                  },
                  child: loading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text(register ? 'Buat akun' : 'Masuk'),
                ),
              ),
            ],
          ),
        ),
        if (!register) ...[
          const SizedBox(height: 12),
          const Center(
            child: Text('atau', style: TextStyle(color: AppTheme.muted)),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => info(
              context,
              'Google belum tersedia',
              'Provider Google belum dikonfigurasi. Gunakan formulir demo untuk menjelajahi UI.',
            ),
            icon: const Icon(Icons.public),
            label: const Text('Lanjutkan dengan Google'),
          ),
        ],
        TextButton(
          onPressed: () => setState(() {
            register = !register;
            _form.currentState?.reset();
          }),
          child: Text(
            register ? 'Sudah punya akun? Masuk' : 'Belum punya akun? Daftar',
          ),
        ),
        const Notice(
          'DEMO LOKAL • Bukan autentikasi aman. Gunakan kata sandi contoh, bukan kata sandi asli. Identitas hanya ada selama sesi; kata sandi tidak disimpan.',
        ),
        TextButton(
          onPressed: () => info(
            context,
            'Privasi demo',
            'Tidak ada akun server, pembayaran, atau tangkapan layar yang dikirim. Data sesi dihapus saat keluar atau aplikasi ditutup.',
          ),
          child: const Text('Kebijakan privasi & syarat demo'),
        ),
      ],
    ),
  );
}

class PermissionsScreen extends StatelessWidget {
  const PermissionsScreen({super.key, required this.onContinue});
  final VoidCallback onContinue;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Perizinan')),
    body: PageBody(
      children: [
        const Icon(Icons.layers_outlined, size: 72, color: AppTheme.green),
        const SizedBox(height: 24),
        const Heading(
          'Siapkan AudiCo',
          subtitle: 'Dua izin untuk pengalaman membaca yang menyatu.',
        ),
        const SizedBox(height: 24),
        for (final item in [
          (
            Icons.picture_in_picture_alt,
            'Tampil di atas aplikasi lain',
            'Kontrol audio tanpa meninggalkan komik.',
          ),
          (
            Icons.screenshot_monitor,
            'Perekaman layar',
            'Membaca suasana panel saat pemindaian aktif.',
          ),
        ]) ...[
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(item.$1, color: AppTheme.green),
                    const SizedBox(width: 10),
                    const Tag('WAJIB'),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  item.$2,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(item.$3),
                const SizedBox(height: 12),
                const Text(
                  'Belum diberikan • integrasi native belum tersedia',
                  style: TextStyle(color: AppTheme.muted, fontSize: 12),
                ),
                TextButton(
                  onPressed: () => info(
                    context,
                    'Izin belum tersedia',
                    'Prototype ini tidak meminta atau memberikan izin sistem. Lanjutkan demo untuk mencoba audio lokal; tidak ada overlay atau perekaman layar nyata.',
                  ),
                  child: const Text('Tentang izin'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        const Notice(
          'Privasi kamu penting. Demo tidak menangkap layar atau membaca aplikasi lain. Scan AI, overlay, dan izin native belum diimplementasikan.',
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: onContinue,
          child: const Text('Lanjutkan demo tanpa izin'),
        ),
      ],
    ),
  );
}
