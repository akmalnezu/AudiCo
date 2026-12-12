import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_service.dart';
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
  const AuthScreen({
    super.key,
    required this.register,
    required this.onLoginEmail,
    required this.onRegisterEmail,
    required this.onVerifyOtp,
    required this.onResendOtp,
    required this.onLoginGoogle,
  });

  final bool register;
  final Future<void> Function(String email, String password) onLoginEmail;
  final Future<ApiRegisterOtpResult> Function(String name, String email, String password) onRegisterEmail;
  final Future<void> Function(String email, String otp) onVerifyOtp;
  final Future<ApiRegisterOtpResult> Function(String email) onResendOtp;
  final Future<void> Function() onLoginGoogle;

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
  bool loadingEmail = false;
  bool loadingGoogle = false;
  String? errorMsg;
  String? unverifiedEmail;

  bool get _busy => loadingEmail || loadingGoogle;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _openOtpScreen(ApiRegisterOtpResult otpInfo) async {
    if (!mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => OtpVerificationScreen(
          initialOtpInfo: otpInfo,
          onVerifyOtp: widget.onVerifyOtp,
          onResendOtp: widget.onResendOtp,
        ),
      ),
    );
  }

  Future<void> _submitEmailAuth() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      loadingEmail = true;
      errorMsg = null;
      unverifiedEmail = null;
    });
    try {
      final emailVal = _email.text.trim();
      if (register) {
        final otpInfo = await widget.onRegisterEmail(
          _name.text.trim(),
          emailVal,
          _password.text,
        );
        if (!mounted) return;
        setState(() => loadingEmail = false);
        await _openOtpScreen(otpInfo);
      } else {
        await widget.onLoginEmail(emailVal, _password.text);
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          errorMsg = e.message;
          if (e.code == 'EMAIL_NOT_VERIFIED' || e.statusCode == 403) {
            unverifiedEmail = (e.email != null && e.email!.isNotEmpty)
                ? e.email
                : _email.text.trim();
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          errorMsg = e.toString().replaceAll('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => loadingEmail = false);
    }
  }

  Future<void> _resendAndVerifyUnverified() async {
    final targetEmail = unverifiedEmail ?? _email.text.trim();
    if (targetEmail.isEmpty) return;
    setState(() {
      loadingEmail = true;
      errorMsg = null;
    });
    try {
      final otpInfo = await widget.onResendOtp(targetEmail);
      if (!mounted) return;
      setState(() {
        loadingEmail = false;
        unverifiedEmail = null;
      });
      await _openOtpScreen(otpInfo);
    } catch (e) {
      if (mounted) {
        setState(() {
          errorMsg = e.toString().replaceAll('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => loadingEmail = false);
    }
  }

  Future<void> _submitGoogleAuth() async {
    setState(() {
      loadingGoogle = true;
      errorMsg = null;
      unverifiedEmail = null;
    });
    try {
      await widget.onLoginGoogle();
    } catch (e) {
      if (mounted) {
        setState(() {
          errorMsg = e.toString().replaceAll('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => loadingGoogle = false);
    }
  }

  Widget _modeSwitcher() => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: const Color(0xFFE9EFE5),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: _busy
                ? null
                : () => setState(() {
                      register = false;
                      errorMsg = null;
                      unverifiedEmail = null;
                    }),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: BoxDecoration(
                color: !register ? AppTheme.green : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
              ),
              alignment: Alignment.center,
              child: Text(
                'Masuk',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: !register ? Colors.white : AppTheme.green,
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: GestureDetector(
            onTap: _busy
                ? null
                : () => setState(() {
                      register = true;
                      errorMsg = null;
                      unverifiedEmail = null;
                    }),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: BoxDecoration(
                color: register ? AppTheme.green : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
              ),
              alignment: Alignment.center,
              child: Text(
                'Daftar',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: register ? Colors.white : AppTheme.green,
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _googleButton() => SizedBox(
    width: double.infinity,
    height: 50,
    child: OutlinedButton(
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1F1F1F),
        side: const BorderSide(color: Color(0xFF747775), width: 1.0),
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: const StadiumBorder(),
      ),
      onPressed: _busy ? null : _submitGoogleAuth,
      child: loadingGoogle
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                const _GoogleLogoIcon(size: 20),
                const SizedBox(width: 12),
                Text(
                  register ? 'Daftar dengan Google' : 'Masuk dengan Google',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                    letterSpacing: 0.1,
                    color: Color(0xFF1F1F1F),
                  ),
                ),
              ],
            ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: PageBody(
      children: [
        const Brand(),
        const SizedBox(height: 22),
        Heading(
          register ? 'Buat akun baru' : 'Selamat datang kembali',
          subtitle: register
              ? 'Mulai dengarkan suasana di setiap panel komik.'
              : 'Masuk ke akun AudiCo kamu untuk melanjutkan.',
        ),
        const SizedBox(height: 20),
        _modeSwitcher(),
        const SizedBox(height: 20),
        Panel(
          child: Form(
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
                  const SizedBox(height: 14),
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
                const SizedBox(height: 14),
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
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.red.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.error_outline, color: Colors.red.shade700, size: 19),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                errorMsg!,
                                style: TextStyle(color: Colors.red.shade700, fontSize: 12.5),
                              ),
                            ),
                          ],
                        ),
                        if (unverifiedEmail != null) ...[
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _busy ? null : _resendAndVerifyUnverified,
                              icon: const Icon(Icons.mark_email_read_outlined, size: 17),
                              label: const Text('Verifikasi Email'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      shape: const StadiumBorder(),
                    ),
                    onPressed: _busy ? null : _submitEmailAuth,
                    child: loadingEmail
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : Text(
                            register ? 'Daftar' : 'Masuk',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            const Expanded(child: Divider()),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text(
                'atau',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
              ),
            ),
            const Expanded(child: Divider()),
          ],
        ),
        const SizedBox(height: 18),
        _googleButton(),
        const SizedBox(height: 20),
        const Notice(
          'Privasi terjaga • Panel komik hanya diproses sementara di memori dan tidak pernah disimpan.',
        ),
      ],
    ),
  );
}

/// Ikon logo Google 4 warna (merah, kuning, hijau, biru) yang tajam di semua resolusi.
class _GoogleLogoIcon extends StatelessWidget {
  const _GoogleLogoIcon({this.size = 20});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CustomPaint(painter: _GoogleLogoPainter()),
  );
}

class _GoogleLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final radius = size.width * 0.40;
    final strokeWidth = size.width * 0.19;
    final rect = Rect.fromCircle(center: Offset(cx, cy), radius: radius);

    Paint arcPaint(Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt;

    // Merah (atas)
    canvas.drawArc(rect, 1.18 * math.pi, 0.62 * math.pi, false, arcPaint(const Color(0xFFEA4335)));
    // Kuning (kiri)
    canvas.drawArc(rect, 0.78 * math.pi, 0.43 * math.pi, false, arcPaint(const Color(0xFFFBBC05)));
    // Hijau (bawah)
    canvas.drawArc(rect, 0.22 * math.pi, 0.59 * math.pi, false, arcPaint(const Color(0xFF34A853)));
    // Biru (kanan-bawah)
    canvas.drawArc(rect, -0.02 * math.pi, 0.27 * math.pi, false, arcPaint(const Color(0xFF4285F4)));

    // Palang horizontal biru pada huruf G
    final barPaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.fill;
    final barHalfH = strokeWidth * 0.48;
    canvas.drawRect(
      Rect.fromLTRB(cx - strokeWidth * 0.05, cy - barHalfH, cx + radius + strokeWidth * 0.48, cy + barHalfH),
      barPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Layar konfirmasi kode OTP 6 digit dengan 6 kotak PIN yang rapi.
class OtpVerificationScreen extends StatefulWidget {
  const OtpVerificationScreen({
    super.key,
    required this.initialOtpInfo,
    required this.onVerifyOtp,
    required this.onResendOtp,
  });

  final ApiRegisterOtpResult initialOtpInfo;
  final Future<void> Function(String email, String otp) onVerifyOtp;
  final Future<ApiRegisterOtpResult> Function(String email) onResendOtp;

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  final _otpCtrl = TextEditingController();
  final _focusNode = FocusNode();
  Timer? _timer;
  late int _expiryRemaining;
  int _resendCooldown = 30;
  late String _deliveryMode;
  bool _verifying = false;
  bool _resending = false;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _expiryRemaining = widget.initialOtpInfo.expiresInSeconds;
    _deliveryMode = widget.initialOtpInfo.deliveryMode;
    _focusNode.addListener(() {
      if (mounted) setState(() {});
    });
    _startTimer();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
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

  @override
  void dispose() {
    _timer?.cancel();
    _otpCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  String _formatDuration(int totalSeconds) {
    final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _submitOtp() async {
    final code = _otpCtrl.text.trim();
    if (code.length != 6) {
      setState(() => _errorMsg = 'Masukkan 6 digit kode OTP terlebih dahulu.');
      return;
    }
    setState(() {
      _verifying = true;
      _errorMsg = null;
    });
    try {
      await widget.onVerifyOtp(widget.initialOtpInfo.email, code);
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMsg = e.toString().replaceAll('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<void> _resendOtp() async {
    setState(() {
      _resending = true;
      _errorMsg = null;
    });
    try {
      final res = await widget.onResendOtp(widget.initialOtpInfo.email);
      if (!mounted) return;
      setState(() {
        _expiryRemaining = res.expiresInSeconds;
        _resendCooldown = 30;
        _deliveryMode = res.deliveryMode;
        _otpCtrl.clear();
      });
      _focusNode.requestFocus();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Kode OTP baru telah dikirim.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMsg = e.toString().replaceAll('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  Widget _buildOtpBoxes() {
    final text = _otpCtrl.text;
    final activeIndex = text.length.clamp(0, 5);

    return GestureDetector(
      onTap: () => _focusNode.requestFocus(),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Input tersembunyi yang menangani ketikan, paste 6 digit, dan backspace dengan mulus
          SizedBox(
            height: 58,
            child: Opacity(
              opacity: 0.0,
              child: TextField(
                controller: _otpCtrl,
                focusNode: _focusNode,
                keyboardType: TextInputType.number,
                maxLength: 6,
                autofocus: true,
                enableInteractiveSelection: false,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(counterText: ''),
                onChanged: (_) => setState(() => _errorMsg = null),
                onSubmitted: (_) => _submitOtp(),
              ),
            ),
          ),
          // 6 kotak digit visual yang rapi & responsif
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(6, (index) {
              final hasChar = index < text.length;
              final isFocused = _focusNode.hasFocus && index == activeIndex;
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    left: index == 0 ? 0 : 5,
                    right: index == 5 ? 0 : 5,
                  ),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    height: 58,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: hasChar ? const Color(0xFFF0F6EC) : Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isFocused
                            ? AppTheme.green
                            : (hasChar
                                ? AppTheme.green.withValues(alpha: 0.55)
                                : const Color(0xFFD5DFD2)),
                        width: isFocused ? 2.0 : 1.2,
                      ),
                    ),
                    child: Text(
                      hasChar ? text[index] : '',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.green,
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final expired = _expiryRemaining <= 0;
    final codeReady = _otpCtrl.text.trim().length == 6;

    return Scaffold(
      appBar: AppBar(title: const Text('Verifikasi Email')),
      body: PageBody(
        children: [
          const SizedBox(height: 8),
          Center(
            child: Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                color: Color(0xFFE9F2E4),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.mark_email_read_outlined,
                size: 36,
                color: AppTheme.green,
              ),
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Masukkan Kode Verifikasi',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: AppTheme.green,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Kami telah mengirimkan kode 6 digit ke',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, color: Colors.grey.shade700),
          ),
          const SizedBox(height: 4),
          Text(
            widget.initialOtpInfo.email,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppTheme.green,
            ),
          ),
          const SizedBox(height: 24),
          Panel(
            child: Column(
              children: [
                _buildOtpBoxes(),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      expired ? Icons.timer_off_outlined : Icons.schedule,
                      size: 15,
                      color: expired ? Colors.red.shade700 : AppTheme.muted,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      expired
                          ? 'Kode sudah kedaluwarsa'
                          : 'Kode berlaku ${_formatDuration(_expiryRemaining)}',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: expired ? Colors.red.shade700 : AppTheme.muted,
                      ),
                    ),
                  ],
                ),
                if (_deliveryMode == 'dev_console') ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3F6F1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'Mode Dev: cek kode OTP pada terminal backend',
                      style: TextStyle(fontSize: 11, color: AppTheme.muted),
                    ),
                  ),
                ],
                if (_errorMsg != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.red.shade200),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.error_outline, color: Colors.red.shade700, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _errorMsg!,
                            style: TextStyle(color: Colors.red.shade700, fontSize: 12.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton(
                    style: FilledButton.styleFrom(shape: const StadiumBorder()),
                    onPressed: (_verifying || expired || !codeReady) ? null : _submitOtp,
                    child: _verifying
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Text(
                            'Verifikasi',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                          ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Belum menerima kode?',
                style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
              ),
              TextButton(
                onPressed: (_resending || _resendCooldown > 0) ? null : _resendOtp,
                child: _resending
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        _resendCooldown > 0
                            ? 'Kirim ulang (${_resendCooldown}d)'
                            : 'Kirim ulang',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }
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
