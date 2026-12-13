import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 640),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}

class Brand extends StatelessWidget {
  const Brand({super.key, this.light = false});
  final bool light;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: light ? Colors.white : AppTheme.green,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          Icons.graphic_eq,
          color: light ? AppTheme.green : Colors.white,
        ),
      ),
      const SizedBox(width: 10),
      Text(
        'AudiCo',
        style: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          color: light ? Colors.white : AppTheme.green,
        ),
      ),
    ],
  );
}

class Heading extends StatelessWidget {
  const Heading(this.title, {super.key, this.subtitle});
  final String title;
  final String? subtitle;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: const TextStyle(
          fontSize: 30,
          fontWeight: FontWeight.w800,
          height: 1.15,
          letterSpacing: -.7,
        ),
      ),
      if (subtitle != null) ...[
        const SizedBox(height: 10),
        Text(
          subtitle!,
          style: const TextStyle(color: AppTheme.muted, height: 1.5),
        ),
      ],
    ],
  );
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.dark = false});
  final Widget child;
  final bool dark;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: dark ? AppTheme.green : Colors.white,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: dark ? AppTheme.green : AppTheme.border),
    ),
    child: child,
  );
}

class Tag extends StatelessWidget {
  const Tag(this.label, {super.key});
  final String label;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: AppTheme.lime,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      label,
      style: const TextStyle(
        color: AppTheme.green,
        fontWeight: FontWeight.w700,
        fontSize: 10,
      ),
    ),
  );
}

class Notice extends StatelessWidget {
  const Notice(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      color: const Color(0xFFEAF0E5),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Text(
      text,
      style: const TextStyle(fontSize: 12, color: AppTheme.muted, height: 1.5),
    ),
  );
}

class WaveBars extends StatelessWidget {
  const WaveBars({super.key, this.color = AppTheme.green});
  final Color color;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 40,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final h in [12.0, 24.0, 16.0, 38.0, 28.0, 18.0, 32.0, 14.0, 22.0])
          Container(
            width: 5,
            height: h,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
      ],
    ),
  );
}

Future<void> info(BuildContext context, String title, String message) =>
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Mengerti'),
          ),
        ],
      ),
    );

/// Ikon logo Google 4 warna asli (merah, kuning, hijau, biru) yang tajam di semua resolusi.
class GoogleLogoIcon extends StatelessWidget {
  const GoogleLogoIcon({super.key, this.size = 20});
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

    canvas.drawArc(rect, 1.18 * math.pi, 0.62 * math.pi, false, arcPaint(const Color(0xFFEA4335)));
    canvas.drawArc(rect, 0.78 * math.pi, 0.43 * math.pi, false, arcPaint(const Color(0xFFFBBC05)));
    canvas.drawArc(rect, 0.22 * math.pi, 0.59 * math.pi, false, arcPaint(const Color(0xFF34A853)));
    canvas.drawArc(rect, -0.02 * math.pi, 0.27 * math.pi, false, arcPaint(const Color(0xFF4285F4)));

    final barPaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.fill;
    final barHalfH = strokeWidth * 0.48;
    canvas.drawRect(
      Rect.fromLTRB(
        cx - strokeWidth * 0.05,
        cy - barHalfH,
        cx + radius + strokeWidth * 0.48,
        cy + barHalfH,
      ),
      barPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
