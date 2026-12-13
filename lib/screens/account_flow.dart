import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/design.dart';
import 'onboarding.dart';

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
          (
            Icons.all_inclusive,
            'Scan AI tanpa batas',
            'Pemindaian panel komik AI sepuasnya tanpa batas kuota harian 15 menit',
            true,
          ),
          (
            Icons.vibration,
            'Haptic Feedback',
            'Getaran fisik perangkat saat mendeteksi adegan aksi (khusus pengguna Pro)',
            true,
          ),
          (
            Icons.surround_sound,
            '3D Spatial Audio',
            'Pengalaman audio spasial 3D yang imersif saat membaca komik (khusus pengguna Pro)',
            true,
          ),
        ])
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: pro ? const Color(0xFFE9F2E4) : const Color(0xFFF2F4F1),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(b.$1, color: pro ? AppTheme.green : AppTheme.muted, size: 21),
            ),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    b.$2,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: pro ? const Color(0xFFE6F4EA) : const Color(0xFFF1F3F1),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        pro ? Icons.check_circle_outline : Icons.lock_outline,
                        size: 12,
                        color: pro ? const Color(0xFF1E7E34) : AppTheme.muted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        pro ? 'Aktif' : 'Khusus PRO',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: pro ? const Color(0xFF1E7E34) : AppTheme.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(b.$3, style: const TextStyle(fontSize: 12.5)),
            ),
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

class ChangeEmailScreen extends StatefulWidget {
  const ChangeEmailScreen({
    super.key,
    required this.currentEmail,
    required this.onRequestOtp,
    required this.onConfirmOtp,
  });

  final String currentEmail;
  final Future<ApiRegisterOtpResult> Function(String newEmail) onRequestOtp;
  final Future<void> Function(String newEmail, String otp) onConfirmOtp;

  @override
  State<ChangeEmailScreen> createState() => _ChangeEmailScreenState();
}

class _ChangeEmailScreenState extends State<ChangeEmailScreen> {
  final _form = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final newEmail = _emailCtrl.text.trim().toLowerCase();
    if (newEmail == widget.currentEmail.toLowerCase()) {
      setState(() => _error = 'Email baru harus berbeda dari email saat ini.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final otpInfo = await widget.onRequestOtp(newEmail);
      if (!mounted) return;
      setState(() => _sending = false);
      await Navigator.push<void>(
        context,
        MaterialPageRoute<void>(
          builder: (otpCtx) => OtpVerificationScreen(
            initialOtpInfo: otpInfo,
            onVerifyOtp: (email, otp) async {
              await widget.onConfirmOtp(email, otp);
              if (otpCtx.mounted) Navigator.pop(otpCtx);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Alamat email berhasil diperbarui.'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
                Navigator.pop(context);
              }
            },
            onResendOtp: (email) => widget.onRequestOtp(email),
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceAll('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Ubah Email')),
    body: PageBody(
      children: [
        const Heading(
          'Ganti alamat email',
          subtitle:
              'Kami akan mengirimkan kode OTP 6 digit ke alamat email baru untuk memastikan keamanan akunmu.',
        ),
        const SizedBox(height: 20),
        Panel(
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Email saat ini',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.currentEmail,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 18),
                TextFormField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Alamat email baru',
                    hintText: 'emailbaru@contoh.com',
                    prefixIcon: Icon(Icons.mail_outline),
                  ),
                  validator: (v) =>
                      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v!.trim())
                          ? null
                          : 'Masukkan alamat email yang valid.',
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: TextStyle(color: Colors.red.shade700, fontSize: 13)),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton(
                    style: FilledButton.styleFrom(shape: const StadiumBorder()),
                    onPressed: _sending ? null : _submit,
                    child: _sending
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Text('Kirim Kode OTP'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class SetPasswordScreen extends StatefulWidget {
  const SetPasswordScreen({super.key, required this.onSubmit});
  final Future<void> Function(String newPassword, String confirmPassword) onSubmit;

  @override
  State<SetPasswordScreen> createState() => _SetPasswordScreenState();
}

class _SetPasswordScreenState extends State<SetPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _showNew = false;
  bool _showConfirm = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Buat Kata Sandi')),
    body: PageBody(
      children: [
        const Heading(
          'Buat kata sandi akun',
          subtitle:
              'Tambahkan kata sandi agar kamu juga bisa masuk menggunakan Email & Kata Sandi selain Google.',
        ),
        const SizedBox(height: 20),
        Panel(
          child: Form(
            key: _form,
            child: Column(
              children: [
                TextFormField(
                  controller: _newCtrl,
                  obscureText: !_showNew,
                  decoration: InputDecoration(
                    labelText: 'Kata sandi baru',
                    hintText: 'Minimal 8 karakter',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _showNew = !_showNew),
                      icon: Icon(_showNew ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                    ),
                  ),
                  validator: (v) =>
                      (v == null || v.length < 8) ? 'Minimal 8 karakter.' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _confirmCtrl,
                  obscureText: !_showConfirm,
                  decoration: InputDecoration(
                    labelText: 'Konfirmasi kata sandi baru',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _showConfirm = !_showConfirm),
                      icon: Icon(_showConfirm ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                    ),
                  ),
                  validator: (v) =>
                      v != _newCtrl.text ? 'Konfirmasi kata sandi tidak cocok.' : null,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  Text(_error!, style: TextStyle(color: Colors.red.shade700, fontSize: 13)),
                ],
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton(
                    style: FilledButton.styleFrom(shape: const StadiumBorder()),
                    onPressed: _saving
                        ? null
                        : () async {
                            if (!_form.currentState!.validate()) return;
                            setState(() {
                              _saving = true;
                              _error = null;
                            });
                            try {
                              await widget.onSubmit(_newCtrl.text, _confirmCtrl.text);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Kata sandi berhasil dibuat. Kamu kini bisa login pakai email & sandi.'),
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                                Navigator.pop(context);
                              }
                            } catch (e) {
                              if (mounted) {
                                setState(() => _error = e.toString().replaceAll('Exception: ', ''));
                              }
                            } finally {
                              if (mounted) setState(() => _saving = false);
                            }
                          },
                    child: _saving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Text('Simpan Kata Sandi'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({
    super.key,
    required this.onSubmit,
    this.onForgotPassword,
  });
  final Future<void> Function(String oldPassword, String newPassword) onSubmit;
  final VoidCallback? onForgotPassword;

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _oldCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _showOld = false;
  bool _showNew = false;
  bool _showConfirm = false;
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
    appBar: AppBar(title: const Text('Ubah Kata Sandi')),
    body: PageBody(
      children: [
        const Heading(
          'Perbarui kata sandi',
          subtitle: 'Masukkan kata sandi lama diikuti kata sandi baru kamu.',
        ),
        const SizedBox(height: 20),
        Panel(
          child: Form(
            key: _form,
            child: Column(
              children: [
                TextFormField(
                  controller: _oldCtrl,
                  obscureText: !_showOld,
                  decoration: InputDecoration(
                    labelText: 'Kata sandi lama',
                    prefixIcon: const Icon(Icons.lock_clock_outlined),
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _showOld = !_showOld),
                      icon: Icon(_showOld ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                    ),
                  ),
                  validator: (v) =>
                      (v == null || v.length < 8) ? 'Minimal 8 karakter.' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _newCtrl,
                  obscureText: !_showNew,
                  decoration: InputDecoration(
                    labelText: 'Kata sandi baru',
                    hintText: 'Minimal 8 karakter',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _showNew = !_showNew),
                      icon: Icon(_showNew ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                    ),
                  ),
                  validator: (v) =>
                      (v == null || v.length < 8) ? 'Minimal 8 karakter.' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _confirmCtrl,
                  obscureText: !_showConfirm,
                  decoration: InputDecoration(
                    labelText: 'Konfirmasi kata sandi baru',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _showConfirm = !_showConfirm),
                      icon: Icon(_showConfirm ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                    ),
                  ),
                  validator: (v) =>
                      v != _newCtrl.text ? 'Konfirmasi kata sandi tidak cocok.' : null,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  Text(_error!, style: TextStyle(color: Colors.red.shade700, fontSize: 13)),
                ],
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton(
                    style: FilledButton.styleFrom(shape: const StadiumBorder()),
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
                                    behavior: SnackBarBehavior.floating,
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
                        : const Text('Simpan Kata Sandi'),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (widget.onForgotPassword != null) ...[
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Lupa kata sandi lama?',
                style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
              ),
              TextButton(
                onPressed: _saving ? null : widget.onForgotPassword,
                child: const Text(
                  'Reset via Email',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ],
    ),
  );
}

/// Layar Reset Kata Sandi dengan wajib kirim & verifikasi kode OTP ke email aktif.
class ResetPasswordOtpScreen extends StatefulWidget {
  const ResetPasswordOtpScreen({
    super.key,
    required this.email,
    required this.onRequestOtp,
    required this.onConfirmReset,
  });

  final String email;
  final Future<ApiRegisterOtpResult> Function() onRequestOtp;
  final Future<void> Function(String otp, String newPassword, String confirmPassword) onConfirmReset;

  @override
  State<ResetPasswordOtpScreen> createState() => _ResetPasswordOtpScreenState();
}

class _ResetPasswordOtpScreenState extends State<ResetPasswordOtpScreen> {
  final _form = GlobalKey<FormState>();
  final _otpCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  Timer? _timer;
  bool _codeSent = false;
  int _expiryRemaining = 0;
  int _resendCooldown = 0;
  String? _deliveryMode;
  bool _sendingCode = false;
  bool _submitting = false;
  bool _showNew = false;
  bool _showConfirm = false;
  String? _error;

  @override
  void dispose() {
    _timer?.cancel();
    _otpCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        if (_expiryRemaining > 0) _expiryRemaining--;
        if (_resendCooldown > 0) _resendCooldown--;
      });
    });
  }

  String _formatDuration(int totalSeconds) {
    final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _sendOrResendCode() async {
    setState(() {
      _sendingCode = true;
      _error = null;
    });
    try {
      final res = await widget.onRequestOtp();
      if (!mounted) return;
      setState(() {
        _codeSent = true;
        _expiryRemaining = res.expiresInSeconds;
        _resendCooldown = 30;
        _deliveryMode = res.deliveryMode;
      });
      _startTimer();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.deliveryMode == 'dev_console'
                ? 'Kode reset sandi dikirim (Mode Dev: cek terminal backend).'
                : 'Kode verifikasi reset sandi telah dikirim ke ${widget.email}.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceAll('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _sendingCode = false);
    }
  }

  Future<void> _submitReset() async {
    if (!_codeSent) {
      setState(() => _error = 'Kirim kode verifikasi ke email terlebih dahulu.');
      return;
    }
    if (_expiryRemaining <= 0) {
      setState(() => _error = 'Kode verifikasi sudah kedaluwarsa. Silakan kirim ulang kode.');
      return;
    }
    if (!_form.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.onConfirmReset(
        _otpCtrl.text.trim(),
        _newCtrl.text,
        _confirmCtrl.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Kata sandi berhasil direset.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceAll('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final expired = _codeSent && _expiryRemaining <= 0;
    final canSubmit = _codeSent &&
        !expired &&
        !_submitting &&
        _otpCtrl.text.trim().length == 6 &&
        _newCtrl.text.length >= 8 &&
        _confirmCtrl.text == _newCtrl.text;

    return Scaffold(
      appBar: AppBar(title: const Text('Reset Kata Sandi')),
      body: PageBody(
        children: [
          const Heading(
            'Reset kata sandi via email',
            subtitle:
                'Kirim kode verifikasi 6 digit ke email aktif kamu terlebih dahulu, lalu masukkan kode beserta kata sandi baru.',
          ),
          const SizedBox(height: 18),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '1. Verifikasi Email Aktif',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.grey.shade600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.email,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                    onPressed: (_sendingCode || _resendCooldown > 0) ? null : _sendOrResendCode,
                    icon: _sendingCode
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(_codeSent ? Icons.refresh : Icons.send_outlined, size: 17),
                    label: Text(
                      _resendCooldown > 0
                          ? 'Kirim Ulang Kode (${_resendCooldown}d)'
                          : (_codeSent ? 'Kirim Ulang Kode' : 'Kirim Kode'),
                    ),
                  ),
                ),
                if (_codeSent) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        expired ? Icons.timer_off_outlined : Icons.schedule,
                        size: 14,
                        color: expired ? Colors.red.shade700 : AppTheme.muted,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        expired
                            ? 'Kode sudah kedaluwarsa'
                            : 'Kode berlaku ${_formatDuration(_expiryRemaining)}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: expired ? Colors.red.shade700 : AppTheme.muted,
                        ),
                      ),
                      if (_deliveryMode == 'dev_console') ...[
                        const Spacer(),
                        const Text(
                          'Mode Dev (cek terminal)',
                          style: TextStyle(fontSize: 11, color: AppTheme.muted),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Panel(
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '2. Masukkan Kode & Kata Sandi Baru',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _otpCtrl,
                    enabled: _codeSent,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setState(() => _error = null),
                    decoration: const InputDecoration(
                      labelText: 'Kode verifikasi email (6 digit)',
                      hintText: '123456',
                      prefixIcon: Icon(Icons.pin_outlined),
                      counterText: '',
                    ),
                    validator: (v) =>
                        (v == null || v.trim().length != 6) ? 'Masukkan 6 digit kode verifikasi.' : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _newCtrl,
                    enabled: _codeSent,
                    obscureText: !_showNew,
                    onChanged: (_) => setState(() => _error = null),
                    decoration: InputDecoration(
                      labelText: 'Kata sandi baru',
                      hintText: 'Minimal 8 karakter',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        onPressed: () => setState(() => _showNew = !_showNew),
                        icon: Icon(_showNew ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                      ),
                    ),
                    validator: (v) =>
                        (v == null || v.length < 8) ? 'Minimal 8 karakter.' : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _confirmCtrl,
                    enabled: _codeSent,
                    obscureText: !_showConfirm,
                    onChanged: (_) => setState(() => _error = null),
                    decoration: InputDecoration(
                      labelText: 'Konfirmasi kata sandi baru',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        onPressed: () => setState(() => _showConfirm = !_showConfirm),
                        icon: Icon(_showConfirm ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                      ),
                    ),
                    validator: (v) =>
                        v != _newCtrl.text ? 'Konfirmasi kata sandi tidak cocok.' : null,
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    Text(_error!, style: TextStyle(color: Colors.red.shade700, fontSize: 13)),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton(
                      style: FilledButton.styleFrom(shape: const StadiumBorder()),
                      onPressed: canSubmit ? _submitReset : null,
                      child: _submitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('Simpan Kata Sandi Baru'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
