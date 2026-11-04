import 'package:flutter/material.dart';

String rupiah(int value) =>
    'Rp${value.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]}.')}';

class SoundPack {
  const SoundPack({
    required this.title,
    required this.description,
    required this.amount,
    required this.icon,
    required this.category,
    required this.color,
    this.scene,
  });
  final String title, description, category;
  final int amount;
  final IconData icon;
  final Color color;
  final String? scene;
  String get price => rupiah(amount);
  bool get isPro => false;
  static const catalog = [
    SoundPack(
      title: 'Horror Ambience',
      description: 'Masuki dunia penuh misteri. Suasana malam yang sunyi menemani panel paling menegangkan.',
      amount: 19000,
      icon: Icons.nightlight_round,
      category: 'Horror',
      color: Color(0xFF48445F),
      scene: 'Malam',
    ),
    SoundPack(
      title: 'Forest Calm',
      description:
          'Istirahat di antara pepohonan, burung, dan angin hutan yang lembut.',
      amount: 12000,
      icon: Icons.forest,
      category: 'Alam',
      color: Color(0xFF35634B),
      scene: 'Hutan Senja',
    ),
    SoundPack(
      title: 'Cyberpunk City',
      description: 'Cahaya neon dan kota masa depan. Konsep pack sci-fi untuk petualangan urban.',
      amount: 24000,
      icon: Icons.location_city,
      category: 'Sci-fi',
      color: Color(0xFF3C526B),
    ),
    SoundPack(
      title: 'Rainy Window',
      description: 'Rintik hujan di jendela untuk momen membaca yang tenang.',
      amount: 15000,
      icon: Icons.water_drop_outlined,
      category: 'Alam',
      color: Color(0xFF527B7C),
      scene: 'Hujan di Kota',
    ),
  ];
}

class DemoOrder {
  DemoOrder({
    required this.id,
    required this.title,
    required this.amount,
    required this.method,
    required this.created,
    this.subscription = false,
  });
  final String id, title, method;
  final int amount;
  final DateTime created;
  final bool subscription;
  bool paid = false;
}
