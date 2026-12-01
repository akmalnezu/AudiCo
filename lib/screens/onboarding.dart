import 'package:flutter/material.dart';

import '../services/screen_scanner_service.dart';
import '../theme/app_theme.dart';
import '../widgets/design.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.onAuth});
  final ValueChanged<bool> onAuth;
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
                  'Temukan suasana di setiap panel komik secara real-time dengan AI.',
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
        TextButton(
          onPressed: () => setState(() {
            register = !register;
            errorMsg = null;
            _form.currentState?.reset();
          }),
          child: Text(
            register ? 'Sudah punya akun? Masuk' : 'Belum punya akun? Daftar',
          ),
        ),
        const SizedBox(height: 8),
        const Notice(
          'Privasi terjaga • Tangkapan layar panel komik hanya diproses sementara di RAM server AI dan tidak pernah disimpan.',
        ),
      ],
    ),
  );
}

class PermissionsScreen extends StatefulWidget {
  const PermissionsScreen({super.key, required this.onContinue});
  final VoidCallback onContinue;
  @override
  State<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends State<PermissionsScreen> {
  final _scanner = ScreenScannerService();
  bool _overlayGranted = false;

  @override
  void initState() {
    super.initState();
    _refreshPermissions();
  }

  Future<void> _refreshPermissions() async {
    final granted = await _scanner.hasOverlayPermission();
    if (mounted) setState(() => _overlayGranted = granted);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Perizinan')),
    body: PageBody(
      children: [
        const Icon(Icons.layers_outlined, size: 72, color: AppTheme.green),
        const SizedBox(height: 24),
        const Heading(
          'Siapkan AudiCo',
          subtitle: 'Izin sistem agar AudiCo dapat memindai panel komik dan menampilkan kontrol melayang.',
        ),
        const SizedBox(height: 24),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.picture_in_picture_alt, color: AppTheme.green),
                  const SizedBox(width: 10),
                  Tag(_overlayGranted ? 'AKTIF' : 'IZIN OVERLAY'),
                ],
              ),
              const SizedBox(height: 14),
              const Text(
                'Tampil di atas aplikasi lain',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text('Menampilkan kontrol audio melayang saat membaca di aplikasi komik.'),
              const SizedBox(height: 12),
              if (_scanner.isNativeAndroid)
                OutlinedButton(
                  onPressed: () async {
                    await _scanner.requestOverlayPermission();
                    await _refreshPermissions();
                  },
                  child: Text(_overlayGranted ? 'Izin sudah aktif' : 'Buka Pengaturan Overlay'),
                )
              else
                const Text(
                  'Pada versi Web, pemindaian dilakukan langsung dengan memilih gambar panel komik.',
                  style: TextStyle(color: AppTheme.muted, fontSize: 12),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.screenshot_monitor, color: AppTheme.green),
                  SizedBox(width: 10),
                  Tag('MEDIAPROJECTION'),
                ],
              ),
              const SizedBox(height: 14),
              const Text(
                'Perekaman layar & Notifikasi',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text('Izin perekaman layar akan diminta oleh sistem Android saat tombol "Aktifkan scan" ditekan.'),
              if (_scanner.isNativeAndroid) ...[
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => _scanner.requestNotificationPermission(),
                  child: const Text('Izinkan Notifikasi Media'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Notice(
          'Privasi terjamin • Gambar layar hanya diproses sementara di RAM server AI dan langsung dihapus setelah suasana terdeteksi.',
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: widget.onContinue,
          child: const Text('Lanjutkan ke Beranda'),
        ),
      ],
    ),
  );
}
