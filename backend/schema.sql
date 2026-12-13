CREATE DATABASE IF NOT EXISTS audico CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE audico;

CREATE TABLE users (id CHAR(36) PRIMARY KEY, name VARCHAR(100) NOT NULL, email VARCHAR(150) NOT NULL UNIQUE, password_hash VARCHAR(255) NULL, is_email_verified BOOLEAN NOT NULL DEFAULT TRUE, is_admin BOOLEAN NOT NULL DEFAULT FALSE, google_sub VARCHAR(128) NULL UNIQUE, auth_provider VARCHAR(30) NOT NULL DEFAULT 'email', avatar_url VARCHAR(500) NULL, created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP);
CREATE TABLE email_otps (id CHAR(36) PRIMARY KEY, user_id CHAR(36) NOT NULL, email VARCHAR(150) NOT NULL, otp_hash VARCHAR(255) NOT NULL, expires_at DATETIME NOT NULL, attempts INT NOT NULL DEFAULT 0, is_used BOOLEAN NOT NULL DEFAULT FALSE, created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, INDEX idx_email_otps_user (user_id), INDEX idx_email_otps_email (email), FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE);
CREATE TABLE sound_packs (id CHAR(36) PRIMARY KEY, slug VARCHAR(80) NULL UNIQUE, title VARCHAR(100) NOT NULL, description TEXT NULL, genres VARCHAR(255) NULL, price INT NOT NULL, is_origin BOOLEAN NOT NULL DEFAULT FALSE, is_premium_only BOOLEAN NOT NULL DEFAULT FALSE, asset_dir VARCHAR(255) NULL, created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP);
CREATE TABLE scene_classes (id CHAR(36) PRIMARY KEY, sound_pack_id CHAR(36) NULL, audio_category VARCHAR(30) NOT NULL DEFAULT 'ambient_setting', code VARCHAR(60) NOT NULL, name VARCHAR(100) NOT NULL, track_name VARCHAR(120) NULL, default_audio_path VARCHAR(255), is_active BOOLEAN NOT NULL DEFAULT TRUE, UNIQUE KEY uq_pack_cat_code (sound_pack_id, audio_category, code), INDEX idx_scene_pack (sound_pack_id), INDEX idx_scene_category (audio_category), FOREIGN KEY (sound_pack_id) REFERENCES sound_packs(id) ON DELETE CASCADE);
CREATE TABLE daily_ai_usage (user_id CHAR(36) NOT NULL, usage_date DATE NOT NULL, duration_minutes INT NOT NULL DEFAULT 0, PRIMARY KEY (user_id, usage_date), FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE);
CREATE TABLE app_settings (`key` VARCHAR(50) PRIMARY KEY, `value` VARCHAR(100) NOT NULL, description VARCHAR(200), updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP);
CREATE TABLE subscription_plans (id CHAR(36) PRIMARY KEY, name VARCHAR(50) NOT NULL, duration_days INT NOT NULL, price INT NOT NULL, is_active BOOLEAN NOT NULL DEFAULT TRUE);
CREATE TABLE payments (id CHAR(36) PRIMARY KEY, user_id CHAR(36) NOT NULL, plan_id CHAR(36), order_id VARCHAR(100) NOT NULL UNIQUE, gross_amount INT NOT NULL, payment_type VARCHAR(50), transaction_status VARCHAR(50) NOT NULL DEFAULT 'pending', paid_at DATETIME NULL, created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP, FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE, FOREIGN KEY (plan_id) REFERENCES subscription_plans(id));
CREATE TABLE subscriptions (id CHAR(36) PRIMARY KEY, user_id CHAR(36) NOT NULL, plan_id CHAR(36) NOT NULL, payment_id CHAR(36) NOT NULL UNIQUE, starts_at DATETIME NOT NULL, ends_at DATETIME NOT NULL, FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE, FOREIGN KEY (plan_id) REFERENCES subscription_plans(id), FOREIGN KEY (payment_id) REFERENCES payments(id) ON DELETE CASCADE);
CREATE TABLE user_sound_packs (id CHAR(36) PRIMARY KEY, user_id CHAR(36) NOT NULL, sound_pack_id CHAR(36) NOT NULL, payment_id CHAR(36), purchased_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, UNIQUE KEY uq_user_pack (user_id, sound_pack_id), FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE, FOREIGN KEY (sound_pack_id) REFERENCES sound_packs(id) ON DELETE CASCADE, FOREIGN KEY (payment_id) REFERENCES payments(id) ON DELETE SET NULL);
CREATE TABLE activity_logs (id CHAR(36) PRIMARY KEY, actor_type VARCHAR(20) NOT NULL, actor_id CHAR(36) NULL, target_user_id CHAR(36) NULL, action VARCHAR(80) NOT NULL, details TEXT NULL, created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, INDEX idx_logs_actor (actor_type, actor_id), INDEX idx_logs_target (target_user_id), INDEX idx_logs_action (action), INDEX idx_logs_created (created_at));

-- Trigger otomatis menghapus seluruh data child milik user sebelum baris user dihapus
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
