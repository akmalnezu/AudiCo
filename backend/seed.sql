USE audico;

-- Reset data soundpack & scene_classes lama tanpa mengganggu users, payments, atau subscriptions
DELETE FROM user_sound_packs;
DELETE FROM sound_packs;
DELETE FROM scene_classes;

-- Kelas suasana dasar (Soundpack Origin)
INSERT INTO scene_classes (id, code, name, default_audio_path) VALUES
  (UUID(), 'rain', 'Hujan', 'assets/audio/Original/Rain.mp3'),
  (UUID(), 'snow', 'Salju & Angin', 'assets/audio/Original/Snow_Wind.mp3'),
  (UUID(), 'night', 'Malam', 'assets/audio/Original/Night_Ambience.mp3'),
  (UUID(), 'city', 'Kota', 'assets/audio/Original/City_Ambience.mp3'),
  (UUID(), 'forest', 'Hutan', 'assets/audio/Original/Forest_Sound.mp3'),
  (UUID(), 'nature_general', 'Alam Terbuka', 'assets/audio/Original/Nature Ambience.mp3');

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
