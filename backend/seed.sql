USE audico;
INSERT INTO scene_classes (id, code, name, default_audio_path) VALUES (UUID(), 'rain', 'Hujan di Kota', 'assets/audio/Rain.mp3'), (UUID(), 'forest', 'Hutan Senja', 'assets/audio/Forest.mp3'), (UUID(), 'night', 'Malam', 'assets/audio/Night.mp3');
INSERT INTO subscription_plans (id, name, duration_days, price) VALUES (UUID(), 'PRO Bulanan', 30, 29000);
INSERT INTO sound_packs (id, title, price, is_premium_only) VALUES (UUID(), 'Horror Ambience', 19000, FALSE), (UUID(), 'Forest Calm', 12000, FALSE), (UUID(), 'Cyberpunk City', 24000, FALSE), (UUID(), 'Rainy Window', 15000, FALSE);
INSERT INTO app_settings (`key`, `value`, description) VALUES ('free_ai_minutes', '15', 'Kuota AI harian pengguna gratis');
