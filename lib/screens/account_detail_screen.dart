import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/design.dart';
import 'account_flow.dart';

/// Halaman "Detail Akun" yang dibuka dari Menu Profil:
/// - Edit Nama Tampilan
/// - Alamat Email & Status Verifikasi (terkunci jika tertaut Google, atau Ubah Email via OTP)
/// - Keamanan & Metode Masuk (logo Google asli untuk Google Sign-In + Email & Kata Sandi)
/// - Pengaturan Kata Sandi Adaptif:
///   * `hasPassword == false` -> Buat Kata Sandi (2x input tanpa sandi lama)
///   * `hasPassword == true`  -> Ubah Kata Sandi + Reset Kata Sandi via Email (wajib OTP)
class AccountDetailScreen extends StatelessWidget {
  const AccountDetailScreen({
    super.key,
    required this.userListenable,
    required this.onEditName,
    required this.onRequestEmailChange,
    required this.onConfirmEmailChange,
    required this.onSetPassword,
    required this.onChangePassword,
    required this.onRequestPasswordResetOtp,
    required this.onConfirmPasswordReset,
  });

  final ValueListenable<ApiUser?> userListenable;
  final Future<void> Function(String newName) onEditName;
  final Future<ApiRegisterOtpResult> Function(String newEmail) onRequestEmailChange;
  final Future<void> Function(String newEmail, String otp) onConfirmEmailChange;
  final Future<void> Function(String newPassword, String confirmPassword) onSetPassword;
  final Future<void> Function(String oldPassword, String newPassword) onChangePassword;
  final Future<ApiRegisterOtpResult> Function() onRequestPasswordResetOtp;
  final Future<void> Function(String otp, String newPassword, String confirmPassword) onConfirmPasswordReset;

  Widget _statusPill({
    required String label,
    required IconData icon,
    required Color bg,
    required Color fg,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: fg),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg),
        ),
      ],
    ),
  );

  Future<void> _showEditNameDialog(BuildContext context, String currentName) async {
    final ctrl = TextEditingController(text: currentName);
    final formKey = GlobalKey<FormState>();
    bool saving = false;
    String? err;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Ubah Nama Tampilan'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: ctrl,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Nama tampilan',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Nama tidak boleh kosong.' : null,
                ),
                if (err != null) ...[
                  const SizedBox(height: 10),
                  Text(err!, style: TextStyle(color: Colors.red.shade700, fontSize: 12)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() {
                        saving = true;
                        err = null;
                      });
                      try {
                        await onEditName(ctrl.text.trim());
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Nama tampilan berhasil diperbarui.'),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        }
                      } catch (e) {
                        setDialogState(() {
                          saving = false;
                          err = e.toString().replaceAll('Exception: ', '');
                        });
                      }
                    },
              child: saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
  }

  Widget _methodRow({
    required Widget leadingIcon,
    required String title,
    required String subtitle,
    required bool active,
    required String activeText,
    required String inactiveText,
  }) => Row(
    children: [
      Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? const Color(0xFFE9F2E4) : const Color(0xFFF2F4F1),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: const Color(0xFFDDE5DA)),
        ),
        child: leadingIcon,
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(subtitle, style: const TextStyle(fontSize: 11.5, color: AppTheme.muted)),
          ],
        ),
      ),
      const SizedBox(width: 8),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: active ? const Color(0xFFE6F4EA) : const Color(0xFFF1F3F1),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          active ? activeText : inactiveText,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: active ? const Color(0xFF1E7E34) : AppTheme.muted,
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Detail Akun')),
    body: ValueListenableBuilder<ApiUser?>(
      valueListenable: userListenable,
      builder: (context, user, _) {
        final displayName = (user?.name.isNotEmpty ?? false) ? user!.name : 'Pengguna AudiCo';
        final email = user?.email ?? '-';
        final isGoogleLinked = user?.isGoogleLinked ?? false;
        final isEmailVerified = user?.isEmailVerified ?? true;
        final hasPassword = user?.hasPassword ?? false;

        return PageBody(
          children: [
            const Heading(
              'Kredensial & Keamanan',
              subtitle: 'Kelola nama tampilan, alamat email, metode masuk, dan kata sandi akun kamu.',
            ),
            const SizedBox(height: 20),

            // 1. NAMA TAMPILAN (Dipindahkan dari Menu Profil)
            Panel(
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE9F2E4),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(Icons.person_outline, color: AppTheme.green, size: 21),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Nama Tampilan',
                          style: TextStyle(fontSize: 12, color: AppTheme.muted, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          displayName,
                          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    ),
                    onPressed: () => _showEditNameDialog(context, displayName),
                    icon: const Icon(Icons.edit_outlined, size: 15),
                    label: const Text('Edit', style: TextStyle(fontSize: 12.5)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 2. ALAMAT EMAIL & STATUS VERIFIKASI
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text(
                        'Alamat Email',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                      const Spacer(),
                      if (isGoogleLinked)
                        _statusPill(
                          label: 'Terhubung dengan Google',
                          icon: Icons.verified_user_outlined,
                          bg: const Color(0xFFE8F0FE),
                          fg: const Color(0xFF1A73E8),
                        )
                      else if (isEmailVerified)
                        _statusPill(
                          label: 'Terverifikasi',
                          icon: Icons.check_circle_outline,
                          bg: const Color(0xFFE6F4EA),
                          fg: const Color(0xFF1E7E34),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    decoration: BoxDecoration(
                      color: isGoogleLinked ? const Color(0xFFF3F5F2) : const Color(0xFFF8FAF6),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFDCE5D9)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isGoogleLinked ? Icons.lock_outline : Icons.mail_outline,
                          size: 18,
                          color: isGoogleLinked ? AppTheme.muted : AppTheme.green,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            email,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: isGoogleLinked ? AppTheme.muted : const Color(0xFF182A1E),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (isGoogleLinked)
                    const Text(
                      'Email akun yang terhubung dengan Google tidak dapat diubah.',
                      style: TextStyle(fontSize: 12, color: AppTheme.muted),
                    )
                  else
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => ChangeEmailScreen(
                              currentEmail: email,
                              onRequestOtp: onRequestEmailChange,
                              onConfirmOtp: onConfirmEmailChange,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.edit_outlined, size: 17),
                        label: const Text('Ubah Email'),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 3. KEAMANAN & METODE MASUK (Dengan Logo Google Asli)
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Keamanan & Metode Masuk',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 14),
                  _methodRow(
                    leadingIcon: const GoogleLogoIcon(size: 20),
                    title: 'Google Sign-In',
                    subtitle: isGoogleLinked
                        ? 'Akun Google tertaut untuk masuk cepat'
                        : 'Belum ditautkan dengan akun Google',
                    active: isGoogleLinked,
                    activeText: 'Aktif',
                    inactiveText: 'Tidak aktif',
                  ),
                  const SizedBox(height: 12),
                  _methodRow(
                    leadingIcon: Icon(
                      Icons.password_rounded,
                      size: 20,
                      color: hasPassword ? AppTheme.green : AppTheme.muted,
                    ),
                    title: 'Email & Kata Sandi',
                    subtitle: hasPassword
                        ? 'Kata sandi aktif untuk login dengan email'
                        : 'Belum memiliki kata sandi email',
                    active: hasPassword,
                    activeText: 'Aktif',
                    inactiveText: 'Belum diatur',
                  ),
                  const SizedBox(height: 18),
                  if (!hasPassword) ...[
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(shape: const StadiumBorder()),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => SetPasswordScreen(onSubmit: onSetPassword),
                          ),
                        ),
                        icon: const Icon(Icons.add_moderator_outlined, size: 18),
                        label: const Text('Buat Kata Sandi'),
                      ),
                    ),
                  ] else ...[
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(shape: const StadiumBorder()),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => ChangePasswordScreen(
                              onSubmit: onChangePassword,
                              onForgotPassword: () => Navigator.pushReplacement(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => ResetPasswordOtpScreen(
                                    email: email,
                                    onRequestOtp: onRequestPasswordResetOtp,
                                    onConfirmReset: onConfirmPasswordReset,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.lock_reset, size: 18),
                        label: const Text('Ubah Kata Sandi'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Notice(
              'Perubahan nama, email, atau kata sandi tetap terikat pada UID yang sama sehingga riwayat akun tidak terpisah.',
            ),
          ],
        );
      },
    ),
  );
}
