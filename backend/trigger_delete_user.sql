-- Jalankan file ini di phpMyAdmin (tab SQL pada database `audico`) atau MySQL CLI
-- untuk memasang trigger hapus otomatis seluruh child ketika sebuah user dihapus.

USE audico;

DROP TRIGGER IF EXISTS trg_users_before_delete;

DELIMITER $$
CREATE TRIGGER trg_users_before_delete
BEFORE DELETE ON users
FOR EACH ROW
BEGIN
    DELETE FROM email_otps WHERE user_id = OLD.id;
    DELETE FROM daily_ai_usage WHERE user_id = OLD.id;
    DELETE FROM user_sound_packs WHERE user_id = OLD.id;
    DELETE FROM subscriptions WHERE user_id = OLD.id;
    DELETE FROM payments WHERE user_id = OLD.id;
END$$
DELIMITER ;
