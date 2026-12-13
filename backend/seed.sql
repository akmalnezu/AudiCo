USE audico;

-- Reset data soundpack & scene_classes lama tanpa mengganggu users, payments, atau subscriptions
DELETE FROM user_sound_packs;
DELETE FROM sound_packs;
DELETE FROM scene_classes;

-- Kelas suasana aktif (Origin + Fantasy & Medieval + Romance & Slice of Life)
INSERT INTO scene_classes (id, code, name, default_audio_path) VALUES
  (UUID(), 'rain', 'Hujan', 'assets/audio/Original/Rain.mp3'),
  (UUID(), 'snow', 'Salju & Angin', 'assets/audio/Original/Snow_Wind.mp3'),
  (UUID(), 'night', 'Suasana Malam', 'assets/audio/Original/Night_Ambience.mp3'),
  (UUID(), 'city', 'Suasana Kota', 'assets/audio/Original/City_Ambience.mp3'),
  (UUID(), 'forest', 'Hutan', 'assets/audio/Original/Forest_Sound.mp3'),
  (UUID(), 'nature_general', 'Alam Terbuka', 'assets/audio/Original/Nature Ambience.mp3'),
  (UUID(), 'calm', 'Tenang & Santai', 'assets/audio/Original/Deep_Calm.mp3'),
  (UUID(), 'melancholic', 'Sedih / Sendu', 'assets/audio/Original/Melancholic_Sad.mp3'),
  (UUID(), 'tense', 'Tegang / Mencekam', 'assets/audio/Original/Heartbeat.mp3'),
  (UUID(), 'neutral', 'Santai & Netral (Standby)', 'assets/audio/Original/Chill_Standby_Neutral.mp3'),
  (UUID(), 'castle', 'Kastil / Kerajaan', 'assets/audio/Fantasy_Medieval/Castle_Ambience.mp3'),
  (UUID(), 'dungeon_cave', 'Gua / Dungeon', 'assets/audio/Fantasy_Medieval/Dungeon_Cave.mp3'),
  (UUID(), 'magic_forest', 'Hutan Magis', 'assets/audio/Fantasy_Medieval/Magic_Forest.mp3'),
  (UUID(), 'tavern', 'Kedai / Tavern', 'assets/audio/Fantasy_Medieval/Tavern_Ambience.mp3'),
  (UUID(), 'royal_market_port', 'Pasar / Pelabuhan', 'assets/audio/Fantasy_Medieval/Royal_Market_Port.mp3'),
  (UUID(), 'ancient_temple_tower', 'Kuil / Menara Kuno', 'assets/audio/Fantasy_Medieval/Ancient_Temple_Tower.mp3'),
  (UUID(), 'swamp_mire_ambient', 'Rawa / Hutan Gelap', 'assets/audio/Fantasy_Medieval/Swamp_Mire_Ambient.mp3'),
  (UUID(), 'heroic', 'Heroik / Epik', 'assets/audio/Fantasy_Medieval/Heroic_Theme.mp3'),
  (UUID(), 'magic_mystery', 'Misteri Sihir', 'assets/audio/Fantasy_Medieval/Magic_Mystery.mp3'),
  (UUID(), 'mood_royal_grandeur', 'Wibawa Kerajaan', 'assets/audio/Fantasy_Medieval/Mood_Royal_Grandeur.mp3'),
  (UUID(), 'mood_dark_intrigue', 'Intrik Gelap', 'assets/audio/Fantasy_Medieval/Mood_Dark_Intrigue.mp3'),
  (UUID(), 'cafe', 'Kafe Santai', 'assets/audio/Romance_SliceOfLife/Cafe_Chill.mp3'),
  (UUID(), 'evening_breeze', 'Angin Sore / Jalanan', 'assets/audio/Romance_SliceOfLife/Evening_Breeze.mp3'),
  (UUID(), 'classroom_hallway', 'Kelas / Lorong Sekolah', 'assets/audio/Romance_SliceOfLife/Classroom_Hallway.mp3'),
  (UUID(), 'warm_romantic', 'Hangat / Romantis', 'assets/audio/Romance_SliceOfLife/Warm_Romantic.mp3'),
  (UUID(), 'soft_melancholic', 'Melankolis Lembut', 'assets/audio/Romance_SliceOfLife/Soft_Melancholic.mp3');

-- Paket langganan PRO (hanya insert jika belum ada)
INSERT INTO subscription_plans (id, name, duration_days, price)
SELECT UUID(), 'PRO Bulanan', 30, 29000
WHERE NOT EXISTS (SELECT 1 FROM subscription_plans WHERE name = 'PRO Bulanan');

-- Katalog Soundpack Marketplace Baru (di luar soundpack bawaan Origin)
INSERT INTO sound_packs (id, title, price, is_premium_only) VALUES
  (UUID(), 'Fantasy & Medieval', 25000, FALSE),
  (UUID(), 'Romance & Slice of Life', 22000, FALSE);

-- Pengaturan global (aman dijalankan ulang)
INSERT INTO app_settings (`key`, `value`, description) VALUES
  ('free_ai_minutes', '15', 'Kuota AI harian pengguna gratis')
ON DUPLICATE KEY UPDATE description = VALUES(description);
