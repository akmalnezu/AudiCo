import 'package:flutter/material.dart';

String rupiah(int value) =>
    'Rp${value.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]}.')}';

/// Jenis slot audio dalam satu soundpack.
enum SoundSlotKind { ambientSetting, ambientMood, sfx }

/// Spesifikasi satu slot audio (ambient loop atau one-shot SFX) untuk manifest soundpack.
class SoundSlot {
  const SoundSlot({
    required this.slotKey,
    required this.trackName,
    required this.label,
    required this.kind,
    required this.assetPath,
  });

  final String slotKey;
  final String trackName;
  final String label;
  final SoundSlotKind kind;
  final String assetPath;
}

/// Manifest Soundpack AudiCo (Origin bawaan + Marketplace Premium).
///
/// Lokasi penempatan file audio `.mp3` hasil generate AI:
/// - Origin                  -> `assets/audio/Original/<trackName>.mp3`
/// - Fantasy & Medieval      -> `assets/audio/Fantasy_Medieval/<trackName>.mp3`
/// - Romance & Slice of Life -> `assets/audio/Romance_SliceOfLife/<trackName>.mp3`
class SoundPack {
  const SoundPack({
    required this.id,
    required this.title,
    required this.description,
    required this.amount,
    required this.icon,
    required this.category,
    required this.color,
    required this.assetDir,
    required this.genres,
    required this.ambientSettings,
    required this.ambientMoods,
    required this.sfxSlots,
    this.isOrigin = false,
    this.scene,
  });

  final String id;
  final String title;
  final String description;
  final String category;
  final int amount;
  final IconData icon;
  final Color color;
  final String assetDir;
  final List<String> genres;
  final List<SoundSlot> ambientSettings;
  final List<SoundSlot> ambientMoods;
  final List<SoundSlot> sfxSlots;
  final bool isOrigin;
  final String? scene;

  String get price => isOrigin ? 'Gratis (Bawaan)' : rupiah(amount);
  bool get isPremium => !isOrigin;

  /// Soundpack bawaan (di luar Marketplace, selalu dimiliki oleh semua user).
  static const origin = SoundPack(
    id: 'origin',
    title: 'Origin',
    description:
        'Soundpack bawaan AudiCo dengan 10 ambient latar/mood dan 4 SFX pertarungan sebagai jaring pengaman universal.',
    amount: 0,
    icon: Icons.graphic_eq_rounded,
    category: 'Bawaan',
    color: Color(0xFF205743),
    assetDir: 'assets/audio/Original',
    isOrigin: true,
    scene: 'Rain',
    genres: ['Universal', 'Action', 'Drama', 'Adventure'],
    ambientSettings: [
      SoundSlot(slotKey: 'rain', trackName: 'Rain', label: 'Hujan', kind: SoundSlotKind.ambientSetting, assetPath: 'assets/audio/Original/Rain.mp3'),
      SoundSlot(slotKey: 'snow', trackName: 'Snow_Wind', label: 'Salju & Angin', kind: SoundSlotKind.ambientSetting, assetPath: 'assets/audio/Original/Snow_Wind.mp3'),
      SoundSlot(slotKey: 'night', trackName: 'Night_Ambience', label: 'Suasana Malam', kind: SoundSlotKind.ambientSetting, assetPath: 'assets/audio/Original/Night_Ambience.mp3'),
      SoundSlot(slotKey: 'city', trackName: 'City_Ambience', label: 'Suasana Kota', kind: SoundSlotKind.ambientSetting, assetPath: 'assets/audio/Original/City_Ambience.mp3'),
      SoundSlot(slotKey: 'forest', trackName: 'Forest_Sound', label: 'Hutan', kind: SoundSlotKind.ambientSetting, assetPath: 'assets/audio/Original/Forest_Sound.mp3'),
      SoundSlot(slotKey: 'nature_general', trackName: 'Nature Ambience', label: 'Alam Terbuka', kind: SoundSlotKind.ambientSetting, assetPath: 'assets/audio/Original/Nature Ambience.mp3'),
    ],
    ambientMoods: [
      SoundSlot(slotKey: 'calm', trackName: 'Deep_Calm', label: 'Tenang & Santai', kind: SoundSlotKind.ambientMood, assetPath: 'assets/audio/Original/Deep_Calm.mp3'),
      SoundSlot(slotKey: 'melancholic', trackName: 'Melancholic_Sad', label: 'Sedih / Sendu', kind: SoundSlotKind.ambientMood, assetPath: 'assets/audio/Original/Melancholic_Sad.mp3'),
      SoundSlot(slotKey: 'tense', trackName: 'Heartbeat', label: 'Tegang / Mencekam', kind: SoundSlotKind.ambientMood, assetPath: 'assets/audio/Original/Heartbeat.mp3'),
      SoundSlot(slotKey: 'neutral', trackName: 'Chill_Standby_Neutral', label: 'Santai & Netral (Standby)', kind: SoundSlotKind.ambientMood, assetPath: 'assets/audio/Original/Chill_Standby_Neutral.mp3'),
    ],
    sfxSlots: [
      SoundSlot(slotKey: 'sword_fight', trackName: 'Sword_Fight', label: 'Tebasan Pedang', kind: SoundSlotKind.sfx, assetPath: 'assets/audio/Original/Sword_Fight.mp3'),
      SoundSlot(slotKey: 'fist_fight', trackName: 'Fist_Fight', label: 'Pukulan / Adu Fisik', kind: SoundSlotKind.sfx, assetPath: 'assets/audio/Original/Fist_Fight.mp3'),
      SoundSlot(slotKey: 'swosh_fight', trackName: 'Swosh_Fight', label: 'Ayunan Cepat', kind: SoundSlotKind.sfx, assetPath: 'assets/audio/Original/Swosh_Fight.mp3'),
      SoundSlot(slotKey: 'fall_fight', trackName: 'Fall_Fight', label: 'Jatuh / Benturan', kind: SoundSlotKind.sfx, assetPath: 'assets/audio/Original/Fall_Fight.mp3'),
    ],
  );

  /// Soundpack Premium 1: Fantasy & Medieval
  /// Tempat file audio hasil generate AI: `assets/audio/Fantasy_Medieval/`
  static const fantasyMedieval = SoundPack(
    id: 'fantasy_medieval',
    title: 'Fantasy & Medieval',
    description:
        'Atmosfer lengkap dunia fantasi & kerajaan: kastil, pasar pelabuhan, kuil kuno, dungeon, hutan magis, rawa gelap, kedai, mood epik hingga intrik gelap, serta efek sihir, petir, rantai besi, dan pertarungan pedang berat.',
    amount: 25000,
    icon: Icons.auto_awesome,
    category: 'Fantasy',
    color: Color(0xFF4A3B6E),
    assetDir: 'assets/audio/Fantasy_Medieval',
    scene: 'assets/audio/Fantasy_Medieval/Magic_Forest.mp3',
    genres: ['Fantasy', 'Isekai', 'Kingdom', 'Action-Adventure'],
    ambientSettings: [
      SoundSlot(slotKey: 'castle', trackName: 'Castle_Ambience', label: 'Kastil / Kerajaan', kind: SoundSlotKind.ambientSetting, assetPath: 'assets/audio/Fantasy_Medieval/Castle_Ambience.mp3'),
      SoundSlot(slotKey: 'dungeon_cave', trackName: 'Dungeon_Cave', label: 'Gua / Dungeon', kind: SoundSlotKind.ambientSetting, assetPath: 'assets/audio/Fantasy_Medieval/Dungeon_Cave.mp3'),
      SoundSlot(slotKey: 'magic_forest', trackName: 'Magic_Forest', label: 'Hutan Magis', kind: SoundSlotKind.ambientSetting, assetPath: 'assets/audio/Fantasy_Medieval/Magic_Forest.mp3'),
      SoundSlot(slotKey: 'tavern', trackName: 'Tavern_Ambience', label: 'Kedai / Tavern', kind: SoundSlotKind.ambientSetting, assetPath: 'assets/audio/Fantasy_Medieval/Tavern_Ambience.mp3'),
      SoundSlot(slotKey: 'royal_market_port', trackName: 'Royal_Market_Port', label: 'Pasar / Pelabuhan', kind: SoundSlotKind.ambientSetting, assetPath: 'assets/audio/Fantasy_Medieval/Royal_Market_Port.mp3'),
      SoundSlot(slotKey: 'ancient_temple_tower', trackName: 'Ancient_Temple_Tower', label: 'Kuil / Menara Kuno', kind: SoundSlotKind.ambientSetting, assetPath: 'assets/audio/Fantasy_Medieval/Ancient_Temple_Tower.mp3'),
      SoundSlot(slotKey: 'swamp_mire_ambient', trackName: 'Swamp_Mire_Ambient', label: 'Rawa / Hutan Gelap', kind: SoundSlotKind.ambientSetting, assetPath: 'assets/audio/Fantasy_Medieval/Swamp_Mire_Ambient.mp3'),
    ],
    ambientMoods: [
      SoundSlot(slotKey: 'heroic', trackName: 'Heroic_Theme', label: 'Heroik / Epik', kind: SoundSlotKind.ambientMood, assetPath: 'assets/audio/Fantasy_Medieval/Heroic_Theme.mp3'),
      SoundSlot(slotKey: 'magic_mystery', trackName: 'Magic_Mystery', label: 'Misteri Sihir', kind: SoundSlotKind.ambientMood, assetPath: 'assets/audio/Fantasy_Medieval/Magic_Mystery.mp3'),
      SoundSlot(slotKey: 'tense', trackName: 'Fantasy_Tense', label: 'Tegang (Fantasy)', kind: SoundSlotKind.ambientMood, assetPath: 'assets/audio/Fantasy_Medieval/Fantasy_Tense.mp3'),
      SoundSlot(slotKey: 'mood_royal_grandeur', trackName: 'Mood_Royal_Grandeur', label: 'Wibawa Kerajaan', kind: SoundSlotKind.ambientMood, assetPath: 'assets/audio/Fantasy_Medieval/Mood_Royal_Grandeur.mp3'),
      SoundSlot(slotKey: 'mood_dark_intrigue', trackName: 'Mood_Dark_Intrigue', label: 'Intrik Gelap', kind: SoundSlotKind.ambientMood, assetPath: 'assets/audio/Fantasy_Medieval/Mood_Dark_Intrigue.mp3'),
    ],
    sfxSlots: [
      SoundSlot(slotKey: 'magic_cast', trackName: 'Magic_Cast', label: 'Efek Sihir', kind: SoundSlotKind.sfx, assetPath: 'assets/audio/Fantasy_Medieval/Magic_Cast.mp3'),
      SoundSlot(slotKey: 'heavy_sword_slash', trackName: 'Heavy_Sword_Slash', label: 'Tebasan Pedang Berat', kind: SoundSlotKind.sfx, assetPath: 'assets/audio/Fantasy_Medieval/Heavy_Sword_Slash.mp3'),
      SoundSlot(slotKey: 'parry_clang', trackName: 'Parry_Clang', label: 'Tangkisan Pedang', kind: SoundSlotKind.sfx, assetPath: 'assets/audio/Fantasy_Medieval/Parry_Clang.mp3'),
      SoundSlot(slotKey: 'sfx_arcane_blast', trackName: 'Sfx_Arcane_Blast', label: 'Ledakan Sihir', kind: SoundSlotKind.sfx, assetPath: 'assets/audio/Fantasy_Medieval/Sfx_Arcane_Blast.mp3'),
      SoundSlot(slotKey: 'sfx_heavy_chain_clank', trackName: 'Sfx_Heavy_Chain_Clank', label: 'Rantai / Besi Berat', kind: SoundSlotKind.sfx, assetPath: 'assets/audio/Fantasy_Medieval/Sfx_Heavy_Chain_Clank.mp3'),
      SoundSlot(slotKey: 'sfx_lightning_crack', trackName: 'Sfx_Lightning_Crack', label: 'Kilat / Petir', kind: SoundSlotKind.sfx, assetPath: 'assets/audio/Fantasy_Medieval/Sfx_Lightning_Crack.mp3'),
    ],
  );

  /// Soundpack Premium 2: Romance & Slice of Life
  /// Tempat file audio hasil generate AI: `assets/audio/Romance_SliceOfLife/`
  static const romanceSliceOfLife = SoundPack(
    id: 'romance_slice_of_life',
    title: 'Romance & Slice of Life',
    description:
        'Suasana hangat kafe santai, angin sore, lorong sekolah, mood romantis lembut, serta SFX lonceng pintu dan detak berdebar.',
    amount: 22000,
    icon: Icons.favorite_outline_rounded,
    category: 'Romance',
    color: Color(0xFF9C5165),
    assetDir: 'assets/audio/Romance_SliceOfLife',
    scene: 'assets/audio/Romance_SliceOfLife/Warm_Romantic.mp3',
    genres: ['Romance', 'Slice of Life', 'School', 'Drama'],
    ambientSettings: [
      SoundSlot(slotKey: 'cafe', trackName: 'Cafe_Chill', label: 'Kafe Santai', kind: SoundSlotKind.ambientSetting, assetPath: 'assets/audio/Romance_SliceOfLife/Cafe_Chill.mp3'),
      SoundSlot(slotKey: 'evening_breeze', trackName: 'Evening_Breeze', label: 'Angin Sore / Jalanan', kind: SoundSlotKind.ambientSetting, assetPath: 'assets/audio/Romance_SliceOfLife/Evening_Breeze.mp3'),
      SoundSlot(slotKey: 'classroom_hallway', trackName: 'Classroom_Hallway', label: 'Kelas / Lorong Sekolah', kind: SoundSlotKind.ambientSetting, assetPath: 'assets/audio/Romance_SliceOfLife/Classroom_Hallway.mp3'),
    ],
    ambientMoods: [
      SoundSlot(slotKey: 'warm_romantic', trackName: 'Warm_Romantic', label: 'Hangat / Romantis', kind: SoundSlotKind.ambientMood, assetPath: 'assets/audio/Romance_SliceOfLife/Warm_Romantic.mp3'),
      SoundSlot(slotKey: 'soft_melancholic', trackName: 'Soft_Melancholic', label: 'Melankolis Lembut', kind: SoundSlotKind.ambientMood, assetPath: 'assets/audio/Romance_SliceOfLife/Soft_Melancholic.mp3'),
      SoundSlot(slotKey: 'calm', trackName: 'Slice_Of_Life_Calm', label: 'Santai (Slice of Life)', kind: SoundSlotKind.ambientMood, assetPath: 'assets/audio/Romance_SliceOfLife/Slice_Of_Life_Calm.mp3'),
    ],
    sfxSlots: [
      SoundSlot(slotKey: 'door_bell', trackName: 'Door_Bell', label: 'Lonceng Pintu / Bel', kind: SoundSlotKind.sfx, assetPath: 'assets/audio/Romance_SliceOfLife/Door_Bell.mp3'),
      SoundSlot(slotKey: 'soft_heartbeat_flutter', trackName: 'Soft_Heartbeat_Flutter', label: 'Efek Berdebar Halus', kind: SoundSlotKind.sfx, assetPath: 'assets/audio/Romance_SliceOfLife/Soft_Heartbeat_Flutter.mp3'),
    ],
  );

  /// Katalog Marketplace (hanya soundpack premium — Origin adalah bawaan).
  static const catalog = [fantasyMedieval, romanceSliceOfLife];

  /// Seluruh soundpack (Origin + Marketplace).
  static const allPacks = [origin, ...catalog];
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
