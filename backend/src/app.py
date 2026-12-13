"""
AudiCo Backend API  —  FastAPI + SQLAlchemy + MySQL
Semua endpoint yang dibutuhkan oleh aplikasi Flutter AudiCo sesuai SRS.
Kompatibel penuh dengan Python 3.10 s/d 3.14+.
"""

import base64
import hashlib
import json
import os
import ssl
import urllib.parse
from datetime import date, datetime, timedelta, timezone
from typing import Any, Dict, Generator, List, Optional
from uuid import uuid4

import httpx
from dotenv import load_dotenv
from fastapi import Body, Depends, FastAPI, HTTPException, Path, Query, Response
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse, RedirectResponse
from fastapi.security import OAuth2PasswordBearer
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, ConfigDict, EmailStr, Field
from pydantic_settings import BaseSettings
from sqlalchemy import (
    Boolean,
    Column,
    Date,
    DateTime,
    ForeignKey,
    Integer,
    String,
    create_engine,
    select,
    text,
    update,
)
from sqlalchemy.orm import declarative_base, sessionmaker, Session
from sqlalchemy.pool import NullPool

from auth_utils import (
    JwtDecodeError,
    decode_jwt_hs256,
    encode_jwt_hs256,
    generate_otp_code,
    generate_user_id_candidate,
    hash_otp_code,
    hash_password_pure,
    parse_google_client_ids,
    send_otp_email,
    verify_google_access_token,
    verify_google_id_token,
    verify_otp_hash,
    verify_password_pure,
)
from admin_router import build_admin_router
from scanner import router as scanner_router
import tidb_http_dbapi
from soundpack_manifest import (
    ORIGIN_PACK_ID,
    SOUNDPACK_REGISTRY,
    sync_dynamic_pack_to_registry,
)

load_dotenv()

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------

class Settings(BaseSettings):
    db_host: str = "127.0.0.1"
    db_port: int = 3306
    db_name: str = "audico"
    db_user: str = "root"
    db_password: str = ""
    # TiDB Cloud wajib SSL/TLS ("auto" mengaktifkan SSL otomatis untuk host non-localhost / port 4000)
    db_ssl: str = "auto"
    db_use_null_pool: bool = False
    db_skip_startup_migration: bool = False
    cloudflare_workers: bool = False

    jwt_secret: str = "dev-only-change-this"
    jwt_expire_minutes: int = 1440
    cors_origins: str = "*"
    admin_origin_url: str = ""
    midtrans_server_key: str = ""
    midtrans_is_production: bool = False

    # Konfigurasi Email OTP via HTTP REST API (Resend / Brevo) — kompatibel Cloudflare Workers
    email_provider: str = "resend"
    email_api_key: str = ""
    email_sender: str = "AudiCo <no-reply@audico.app>"
    otp_expire_minutes: int = 10
    otp_max_attempts: int = 5
    otp_resend_cooldown_seconds: int = 30

    # Konfigurasi Google OAuth — Web Client ID dari Google Cloud Console
    google_client_id: str = ""

    # Konfigurasi Akun Admin Panel (diambil dari env/secret)
    admin_email: str = "admin@audico.app"
    admin_password: str = "AdminAudiCo123!"

    # Konfigurasi Cloudflare R2 Object Storage (S3-compatible)
    r2_account_id: str = ""
    r2_access_key_id: str = ""
    r2_secret_access_key: str = ""
    r2_bucket_name: str = ""
    r2_public_url: str = ""


def _build_database_url(cfg: Settings) -> str:
    user_enc = urllib.parse.quote_plus(cfg.db_user)
    pwd_enc = urllib.parse.quote_plus(cfg.db_password)
    return (
        f"mysql+pymysql://{user_enc}:{pwd_enc}"
        f"@{cfg.db_host}:{cfg.db_port}/{cfg.db_name}?charset=utf8mb4"
    )


def _should_use_ssl(cfg: Settings) -> bool:
    mode = (cfg.db_ssl or "auto").strip().lower()
    if mode in ("1", "true", "yes", "on", "required"):
        return True
    if mode in ("0", "false", "no", "off", "disabled"):
        return False
    host = (cfg.db_host or "").strip().lower()
    return host not in ("127.0.0.1", "localhost", "::1") or int(cfg.db_port) == 4000


def _create_db_engine(cfg: Settings):
    if cfg.cloudflare_workers:
        # Di Cloudflare Python Workers (Pyodide/WASM), socket TCP POSIX tidak tersedia.
        # Gunakan TiDB Cloud Serverless HTTPS SQL Gateway (`/v1beta/sql`) via `httpx`.
        return create_engine(
            "mysql+pymysql://",
            creator=lambda: tidb_http_dbapi.connect(
                host=cfg.db_host,
                user=cfg.db_user,
                password=cfg.db_password,
                database=cfg.db_name,
            ),
            poolclass=NullPool,
        )

    connect_args: Dict[str, Any] = {"connect_timeout": 10}
    if _should_use_ssl(cfg):
        # TiDB Cloud Serverless mewajibkan koneksi TLS/SSL terverifikasi
        ssl_ctx = ssl.create_default_context()
        connect_args["ssl"] = ssl_ctx

    engine_kwargs: Dict[str, Any] = {"connect_args": connect_args}
    if cfg.db_use_null_pool:
        engine_kwargs["poolclass"] = NullPool
    else:
        engine_kwargs["pool_pre_ping"] = True
        engine_kwargs["pool_recycle"] = 280
    return create_engine(_build_database_url(cfg), **engine_kwargs)


settings = Settings()
DATABASE_URL = _build_database_url(settings)
engine = _create_db_engine(settings)
SessionLocal = sessionmaker(bind=engine, autoflush=False)
Base = declarative_base()
_db_initialized = False


def configure_runtime_env() -> None:
    """
    Dipanggil oleh `src/entry.py` Cloudflare Workers setelah menyalin secrets `self.env`
    ke `os.environ`, agar `settings`, `engine` (TiDB Cloud HTTPS), dan `SessionLocal`
    selalu memakai konfigurasi runtime terbaru.
    """
    global settings, DATABASE_URL, engine, SessionLocal, _db_initialized
    settings = Settings()
    DATABASE_URL = _build_database_url(settings)
    try:
        engine.dispose()
    except Exception:
        pass
    engine = _create_db_engine(settings)
    SessionLocal = sessionmaker(bind=engine, autoflush=False)
    _db_initialized = False

# ---------------------------------------------------------------------------
# ORM Models (Menggunakan declarative Column klasik — 100% aman di Python 3.14)
# ---------------------------------------------------------------------------

class User(Base):
    __tablename__ = "users"
    id = Column(String(36), primary_key=True, default=lambda: str(uuid4()))
    name = Column(String(100), nullable=False)
    email = Column(String(150), unique=True, index=True, nullable=False)
    password_hash = Column(String(255), nullable=True)
    is_email_verified = Column(Boolean, default=True, nullable=False)
    is_admin = Column(Boolean, default=False, nullable=False)
    google_sub = Column(String(128), unique=True, index=True, nullable=True)
    auth_provider = Column(String(30), default="email", nullable=False)
    avatar_url = Column(String(500), nullable=True)
    created_at = Column(DateTime, default=datetime.utcnow, nullable=False)
    updated_at = Column(DateTime, default=datetime.utcnow, onupdate=datetime.utcnow, nullable=False)

    @property
    def user_id(self) -> str:
        return str(self.id)

    @property
    def is_google_linked(self) -> bool:
        return bool(self.google_sub)

    @property
    def has_password(self) -> bool:
        return bool(self.password_hash)


class EmailOtp(Base):
    __tablename__ = "email_otps"
    id = Column(String(36), primary_key=True, default=lambda: str(uuid4()))
    user_id = Column(String(36), ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False)
    email = Column(String(150), index=True, nullable=False)
    otp_hash = Column(String(255), nullable=False)
    expires_at = Column(DateTime, nullable=False)
    attempts = Column(Integer, default=0, nullable=False)
    is_used = Column(Boolean, default=False, nullable=False)
    created_at = Column(DateTime, default=datetime.utcnow, nullable=False)


class SubscriptionPlan(Base):
    __tablename__ = "subscription_plans"
    id = Column(String(36), primary_key=True, default=lambda: str(uuid4()))
    name = Column(String(50), nullable=False)
    duration_days = Column(Integer, nullable=False)
    price = Column(Integer, nullable=False)
    is_active = Column(Boolean, default=True, nullable=False)


class Payment(Base):
    __tablename__ = "payments"
    id = Column(String(36), primary_key=True, default=lambda: str(uuid4()))
    user_id = Column(String(36), ForeignKey("users.id"), nullable=False)
    plan_id = Column(String(36), ForeignKey("subscription_plans.id"), nullable=True)
    order_id = Column(String(100), unique=True, nullable=False)
    gross_amount = Column(Integer, nullable=False)
    payment_type = Column(String(50), nullable=True)
    transaction_status = Column(String(50), default="pending", nullable=False)
    paid_at = Column(DateTime, nullable=True)
    created_at = Column(DateTime, default=datetime.utcnow, nullable=False)
    updated_at = Column(DateTime, default=datetime.utcnow, onupdate=datetime.utcnow, nullable=False)


class Subscription(Base):
    __tablename__ = "subscriptions"
    id = Column(String(36), primary_key=True, default=lambda: str(uuid4()))
    user_id = Column(String(36), ForeignKey("users.id"), nullable=False)
    plan_id = Column(String(36), ForeignKey("subscription_plans.id"), nullable=False)
    payment_id = Column(String(36), ForeignKey("payments.id"), unique=True, nullable=False)
    starts_at = Column(DateTime, nullable=False)
    ends_at = Column(DateTime, nullable=False)


class SoundPack(Base):
    __tablename__ = "sound_packs"
    id = Column(String(36), primary_key=True, default=lambda: str(uuid4()))
    slug = Column(String(80), unique=True, nullable=True)
    title = Column(String(100), nullable=False)
    description = Column(String(1000), nullable=True)
    genres = Column(String(255), nullable=True)
    price = Column(Integer, nullable=False)
    is_origin = Column(Boolean, default=False, nullable=False)
    is_premium_only = Column(Boolean, default=False, nullable=False)
    asset_dir = Column(String(255), nullable=True)
    cover_image_url = Column(String(500), nullable=True)
    created_at = Column(DateTime, default=datetime.utcnow, nullable=False)


class UserSoundPack(Base):
    __tablename__ = "user_sound_packs"
    id = Column(String(36), primary_key=True, default=lambda: str(uuid4()))
    user_id = Column(String(36), ForeignKey("users.id"), nullable=False)
    sound_pack_id = Column(String(36), ForeignKey("sound_packs.id"), nullable=False)
    payment_id = Column(String(36), ForeignKey("payments.id"), nullable=True)
    purchased_at = Column(DateTime, default=datetime.utcnow, nullable=False)


class SceneClass(Base):
    __tablename__ = "scene_classes"
    id = Column(String(36), primary_key=True, default=lambda: str(uuid4()))
    sound_pack_id = Column(String(36), ForeignKey("sound_packs.id", ondelete="CASCADE"), index=True, nullable=True)
    audio_category = Column(String(30), default="ambient_setting", index=True, nullable=False)
    code = Column(String(60), nullable=False)
    name = Column(String(100), nullable=False)
    track_name = Column(String(120), nullable=True)
    default_audio_path = Column(String(255), nullable=True)
    is_active = Column(Boolean, default=True, nullable=False)


class ActivityLog(Base):
    __tablename__ = "activity_logs"
    id = Column(String(36), primary_key=True, default=lambda: str(uuid4()))
    actor_type = Column(String(20), nullable=False)  # 'admin' | 'user'
    actor_id = Column(String(36), index=True, nullable=True)
    target_user_id = Column(String(36), index=True, nullable=True)
    action = Column(String(80), index=True, nullable=False)
    details = Column(String(2000), nullable=True)
    created_at = Column(DateTime, default=datetime.utcnow, index=True, nullable=False)


class DailyAiUsage(Base):
    __tablename__ = "daily_ai_usage"
    user_id = Column(String(36), ForeignKey("users.id"), primary_key=True)
    usage_date = Column(Date, primary_key=True)
    duration_minutes = Column(Integer, default=0, nullable=False)


class AppSetting(Base):
    __tablename__ = "app_settings"
    key = Column(String(50), primary_key=True)
    value = Column(String(100), nullable=False)
    description = Column(String(200), nullable=True)
    updated_at = Column(DateTime, default=datetime.utcnow, onupdate=datetime.utcnow, nullable=False)


# ---------------------------------------------------------------------------
# Pydantic Schemas
# ---------------------------------------------------------------------------

class UserOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: str
    user_id: str
    name: str
    email: EmailStr
    is_email_verified: bool = True
    is_admin: bool = False
    is_google_linked: bool = False
    has_password: bool = False
    auth_provider: str = "email"
    avatar_url: Optional[str] = None
    created_at: datetime


class AuthIn(BaseModel):
    email: EmailStr
    password: str = Field(min_length=8, max_length=128)


class RegisterIn(AuthIn):
    name: str = Field(min_length=1, max_length=100)


class RegisterOtpOut(BaseModel):
    requires_otp: bool = True
    email: EmailStr
    expires_in_seconds: int
    delivery_mode: str = "smtp"
    message: str


class VerifyOtpIn(BaseModel):
    email: EmailStr
    otp: str = Field(min_length=6, max_length=6, pattern=r"^\d{6}$")


class ResendOtpIn(BaseModel):
    email: EmailStr


class GoogleAuthIn(BaseModel):
    id_token: Optional[str] = Field(default=None, min_length=20)
    access_token: Optional[str] = Field(default=None, min_length=20)


class AuthOut(BaseModel):
    access_token: str
    token_type: str = "bearer"
    user: UserOut


class ProfileIn(BaseModel):
    name: str = Field(min_length=1, max_length=100)
    email: Optional[EmailStr] = None


class EmailChangeRequestIn(BaseModel):
    new_email: EmailStr


class SetPasswordIn(BaseModel):
    new_password: str = Field(min_length=8, max_length=128)
    confirm_password: str = Field(min_length=8, max_length=128)


class ChangePasswordIn(BaseModel):
    old_password: str = Field(min_length=8, max_length=128)
    new_password: str = Field(min_length=8, max_length=128)


class ResetPasswordConfirmIn(BaseModel):
    otp: str = Field(min_length=6, max_length=6, pattern=r"^\d{6}$")
    new_password: str = Field(min_length=8, max_length=128)
    confirm_password: str = Field(min_length=8, max_length=128)


class SubscriptionPlanOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: str
    name: str
    duration_days: int
    price: int


class SubscriptionStatusOut(BaseModel):
    is_pro: bool
    ends_at: Optional[datetime] = None
    plan: Optional[SubscriptionPlanOut] = None


class UpgradeIn(BaseModel):
    plan_id: str
    payment_method: str = Field(default="qris", max_length=50)
    payment_channel: Optional[str] = Field(default=None, max_length=50)


class PaymentOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: str
    order_id: str
    gross_amount: int
    payment_type: Optional[str] = None
    payment_channel: Optional[str] = None
    transaction_status: str
    paid_at: Optional[datetime] = None
    created_at: datetime
    title: Optional[str] = None
    va_number: Optional[str] = None
    bank: Optional[str] = None
    biller_code: Optional[str] = None
    bill_key: Optional[str] = None
    qr_url: Optional[str] = None
    qr_string: Optional[str] = None
    deeplink_url: Optional[str] = None
    payment_code: Optional[str] = None
    store: Optional[str] = None
    expiry_time: Optional[str] = None
    instructions: Optional[List[str]] = None


class SoundPackOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: str
    title: str
    price: int
    is_premium_only: bool
    cover_image_url: Optional[str] = None
    created_at: datetime


class OwnedSoundPackOut(BaseModel):
    sound_pack_id: str
    title: str
    purchased_at: datetime


class BuySoundPackIn(BaseModel):
    payment_method: str = Field(default="qris", max_length=50)
    payment_channel: Optional[str] = Field(default=None, max_length=50)


class SceneClassOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: str
    code: str
    name: str
    default_audio_path: Optional[str] = None


class AiQuotaOut(BaseModel):
    is_pro: bool
    free_limit_minutes: int
    used_today_minutes: int
    remaining_minutes: Optional[int] = None


class AiScanIn(BaseModel):
    scene_code: str = Field(description="Kode suasana hasil klasifikasi model di sisi klien/server AI terpisah")
    duration_seconds: int = Field(ge=1, le=300, description="Durasi sesi scan dalam detik untuk dicatat ke kuota")


class AiScanOut(BaseModel):
    scene_code: str
    scene_name: str
    audio_path: Optional[str] = None
    quota: AiQuotaOut


class AppSettingOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    key: str
    value: str
    description: Optional[str] = None


# ---------------------------------------------------------------------------
# App & Dependencies
# ---------------------------------------------------------------------------

def hash_password(password: str) -> str:
    return hash_password_pure(password)


def verify_password(plain_password: str, hashed_password: Optional[str]) -> bool:
    return verify_password_pure(plain_password, hashed_password)


def ensure_auth_schema() -> None:
    """
    Migrasi aman & idempoten khusus tabel autentikasi (`users` & `email_otps`)
    saat server dinyalakan, tanpa menyentuh tabel payment/soundpack/transaksi.
    Akun lama yang sudah ada tetap berstatus `is_email_verified = TRUE`.
    """
    try:
        with engine.begin() as conn:
            existing_cols = {
                row[0]
                for row in conn.execute(
                    text(
                        "SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS "
                        "WHERE TABLE_SCHEMA = :db AND TABLE_NAME = 'users'"
                    ),
                    {"db": settings.db_name},
                )
            }
            if not existing_cols:
                return
            if "is_email_verified" not in existing_cols:
                conn.execute(
                    text("ALTER TABLE users ADD COLUMN is_email_verified TINYINT(1) NOT NULL DEFAULT 1")
                )
            if "is_admin" not in existing_cols:
                conn.execute(
                    text("ALTER TABLE users ADD COLUMN is_admin TINYINT(1) NOT NULL DEFAULT 0")
                )
            if "google_sub" not in existing_cols:
                conn.execute(
                    text("ALTER TABLE users ADD COLUMN google_sub VARCHAR(128) NULL UNIQUE")
                )
            if "auth_provider" not in existing_cols:
                conn.execute(
                    text("ALTER TABLE users ADD COLUMN auth_provider VARCHAR(30) NOT NULL DEFAULT 'email'")
                )
            if "avatar_url" not in existing_cols:
                conn.execute(
                    text("ALTER TABLE users ADD COLUMN avatar_url VARCHAR(500) NULL")
                )
            # Izinkan password_hash NULL untuk akun yang mendaftar langsung via Google
            conn.execute(text("ALTER TABLE users MODIFY COLUMN password_hash VARCHAR(255) NULL"))

            # Migrasi aman kolom tambahan pada sound_packs
            sp_cols = {
                row[0]
                for row in conn.execute(
                    text(
                        "SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS "
                        "WHERE TABLE_SCHEMA = :db AND TABLE_NAME = 'sound_packs'"
                    ),
                    {"db": settings.db_name},
                )
            }
            if sp_cols:
                if "slug" not in sp_cols:
                    conn.execute(text("ALTER TABLE sound_packs ADD COLUMN slug VARCHAR(80) NULL UNIQUE"))
                if "description" not in sp_cols:
                    conn.execute(text("ALTER TABLE sound_packs ADD COLUMN description TEXT NULL"))
                if "genres" not in sp_cols:
                    conn.execute(text("ALTER TABLE sound_packs ADD COLUMN genres VARCHAR(255) NULL"))
                if "is_origin" not in sp_cols:
                    conn.execute(text("ALTER TABLE sound_packs ADD COLUMN is_origin TINYINT(1) NOT NULL DEFAULT 0"))
                if "asset_dir" not in sp_cols:
                    conn.execute(text("ALTER TABLE sound_packs ADD COLUMN asset_dir VARCHAR(255) NULL"))

            # Migrasi aman kolom & index pada scene_classes (bedakan soundpack & 3 kategori audio)
            sc_cols = {
                row[0]
                for row in conn.execute(
                    text(
                        "SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS "
                        "WHERE TABLE_SCHEMA = :db AND TABLE_NAME = 'scene_classes'"
                    ),
                    {"db": settings.db_name},
                )
            }
            if sc_cols:
                if "sound_pack_id" not in sc_cols:
                    conn.execute(text("ALTER TABLE scene_classes ADD COLUMN sound_pack_id CHAR(36) NULL"))
                    conn.execute(text("CREATE INDEX idx_scene_pack ON scene_classes (sound_pack_id)"))
                if "audio_category" not in sc_cols:
                    conn.execute(
                        text(
                            "ALTER TABLE scene_classes ADD COLUMN audio_category VARCHAR(30) NOT NULL DEFAULT 'ambient_setting'"
                        )
                    )
                    conn.execute(text("CREATE INDEX idx_scene_category ON scene_classes (audio_category)"))
                if "track_name" not in sc_cols:
                    conn.execute(text("ALTER TABLE scene_classes ADD COLUMN track_name VARCHAR(120) NULL"))
                conn.execute(text("ALTER TABLE scene_classes MODIFY COLUMN code VARCHAR(60) NOT NULL"))

                # Ganti UNIQUE lama pada (code) menjadi UNIQUE komposit (sound_pack_id, audio_category, code)
                idx_rows = list(
                    conn.execute(
                        text(
                            "SELECT INDEX_NAME, GROUP_CONCAT(COLUMN_NAME ORDER BY SEQ_IN_INDEX) AS cols "
                            "FROM INFORMATION_SCHEMA.STATISTICS "
                            "WHERE TABLE_SCHEMA = :db AND TABLE_NAME = 'scene_classes' AND NON_UNIQUE = 0 "
                            "GROUP BY INDEX_NAME"
                        ),
                        {"db": settings.db_name},
                    )
                )
                has_composite = False
                for idx_name, cols in idx_rows:
                    if idx_name == "PRIMARY":
                        continue
                    if cols == "code":
                        conn.execute(text(f"ALTER TABLE scene_classes DROP INDEX `{idx_name}`"))
                    elif idx_name == "uq_pack_cat_code" or cols == "sound_pack_id,audio_category,code":
                        has_composite = True
                if not has_composite:
                    try:
                        conn.execute(
                            text(
                                "ALTER TABLE scene_classes ADD UNIQUE KEY uq_pack_cat_code "
                                "(sound_pack_id, audio_category, code)"
                            )
                        )
                    except Exception:
                        pass

            # Buat tabel email_otps jika belum ada
            conn.execute(
                text(
                    "CREATE TABLE IF NOT EXISTS email_otps ("
                    "id CHAR(36) PRIMARY KEY, "
                    "user_id CHAR(36) NOT NULL, "
                    "email VARCHAR(150) NOT NULL, "
                    "otp_hash VARCHAR(255) NOT NULL, "
                    "expires_at DATETIME NOT NULL, "
                    "attempts INT NOT NULL DEFAULT 0, "
                    "is_used TINYINT(1) NOT NULL DEFAULT 0, "
                    "created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, "
                    "INDEX idx_email_otps_user (user_id), "
                    "INDEX idx_email_otps_email (email), "
                    "FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE"
                    ") CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci"
                )
            )

            # Buat tabel activity_logs untuk audit aksi admin & log aktivitas user
            conn.execute(
                text(
                    "CREATE TABLE IF NOT EXISTS activity_logs ("
                    "id CHAR(36) PRIMARY KEY, "
                    "actor_type VARCHAR(20) NOT NULL, "
                    "actor_id CHAR(36) NULL, "
                    "target_user_id CHAR(36) NULL, "
                    "action VARCHAR(80) NOT NULL, "
                    "details TEXT NULL, "
                    "created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, "
                    "INDEX idx_logs_actor (actor_type, actor_id), "
                    "INDEX idx_logs_target (target_user_id), "
                    "INDEX idx_logs_action (action), "
                    "INDEX idx_logs_created (created_at)"
                    ") CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci"
                )
            )

            # Pasang trigger BEFORE DELETE pada users agar seluruh child otomatis terhapus
            conn.execute(text("DROP TRIGGER IF EXISTS trg_users_before_delete"))
            conn.execute(
                text(
                    "CREATE TRIGGER trg_users_before_delete "
                    "BEFORE DELETE ON users "
                    "FOR EACH ROW "
                    "BEGIN "
                    "  DELETE FROM email_otps WHERE user_id = OLD.id; "
                    "  DELETE FROM daily_ai_usage WHERE user_id = OLD.id; "
                    "  DELETE FROM user_sound_packs WHERE user_id = OLD.id; "
                    "  DELETE FROM subscriptions WHERE user_id = OLD.id; "
                    "  DELETE FROM payments WHERE user_id = OLD.id; "
                    "END"
                )
            )
    except Exception as exc:
        print(f"[AudiCo Auth] Peringatan migrasi skema auth (akan dicoba saat DB aktif): {exc}", flush=True)


def log_activity(
    session: Session,
    *,
    actor_type: str,
    action: str,
    actor_id: Optional[str] = None,
    target_user_id: Optional[str] = None,
    details: Optional[str] = None,
) -> None:
    """Catat aktivitas user maupun tindakan administratif ke `activity_logs`."""
    try:
        session.add(
            ActivityLog(
                id=str(uuid4()),
                actor_type=actor_type,
                actor_id=str(actor_id) if actor_id else None,
                target_user_id=str(target_user_id) if target_user_id else None,
                action=action,
                details=details,
            )
        )
    except Exception:
        pass


def sync_all_packs_to_manifest(session: Session) -> None:
    """
    Sinkronkan seluruh soundpack & scene_classes aktif dari database ke `SOUNDPACK_REGISTRY`
    in-memory agar AI Deteksi Panel langsung mengenali soundpack & track baru dari Admin Panel.
    """
    packs = list(session.scalars(select(SoundPack)))
    for pack in packs:
        slug = (pack.slug or pack.title.lower().replace(" ", "_")).strip().lower()
        rows = list(
            session.scalars(
                select(SceneClass).where(
                    SceneClass.sound_pack_id == pack.id,
                    SceneClass.is_active == True,
                )
            )
        )
        # Jangan kosongkan pack bawaan jika belum ada baris DB
        if not rows and slug in SOUNDPACK_REGISTRY:
            continue
        genres_list = [g.strip() for g in (pack.genres or "").split(",") if g.strip()]
        sync_dynamic_pack_to_registry(
            slug=slug,
            title=pack.title,
            description=pack.description or "",
            price=int(pack.price),
            genres=genres_list,
            is_origin=bool(pack.is_origin),
            asset_dir=pack.asset_dir or "",
            cover_image_url=pack.cover_image_url,
            tracks=[
                {
                    "audio_category": r.audio_category,
                    "code": r.code,
                    "name": r.name,
                    "track_name": r.track_name or r.code,
                    "default_audio_path": r.default_audio_path or "",
                }
                for r in rows
            ],
        )


def ensure_marketplace_soundpacks() -> None:
    """
    Bootstrap akun Admin, sinkronkan seluruh soundpack bawaan (Origin, Fantasy & Medieval,
    Romance & Slice of Life) beserta 3 kategori audio (ambient_setting, ambient_mood, sfx)
    ke `sound_packs` & `scene_classes`, serta sinkronkan pack dinamis ke AI Deteksi Panel.
    """
    try:
        with SessionLocal() as session:
            # 1. Bootstrap akun Admin dari .env (ADMIN_EMAIL / ADMIN_PASSWORD)
            admin_email = settings.admin_email.strip().lower()
            if admin_email and settings.admin_password.strip():
                adm = session.scalar(select(User).where(User.email == admin_email))
                if not adm:
                    adm = User(
                        id=_generate_unique_user_id(session),
                        name="Admin AudiCo",
                        email=admin_email,
                        password_hash=hash_password(settings.admin_password.strip()),
                        is_email_verified=True,
                        is_admin=True,
                        auth_provider="email",
                    )
                    session.add(adm)
                    session.flush()
                elif not adm.is_admin:
                    adm.is_admin = True

            # 2. Sinkronkan 3 soundpack bawaan (Origin + Fantasy & Medieval + Romance & SoL)
            pack_id_by_slug: Dict[str, str] = {}
            for slug in (ORIGIN_PACK_ID, "fantasy_medieval", "romance_slice_of_life"):
                manifest = SOUNDPACK_REGISTRY.get(slug)
                if not manifest:
                    continue
                pack = session.scalar(
                    select(SoundPack).where(
                        (SoundPack.slug == slug) | (SoundPack.title == manifest.title)
                    )
                )
                if not pack:
                    pack = SoundPack(
                        id=str(uuid4()),
                        slug=slug,
                        title=manifest.title,
                        description=manifest.description,
                        genres=", ".join(manifest.genres),
                        price=manifest.price,
                        is_origin=manifest.is_origin,
                        is_premium_only=False,
                        asset_dir=manifest.asset_dir,
                    )
                    session.add(pack)
                    session.flush()
                else:
                    pack.slug = slug
                    pack.is_origin = manifest.is_origin
                    if not pack.description:
                        pack.description = manifest.description
                    if not pack.genres:
                        pack.genres = ", ".join(manifest.genres)
                    if not pack.asset_dir:
                        pack.asset_dir = manifest.asset_dir
                    if not pack.is_origin and pack.price != manifest.price:
                        pack.price = manifest.price
                pack_id_by_slug[slug] = str(pack.id)

            # 3. Bersihkan baris scene_classes lama yang yatim (sound_pack_id IS NULL)
            for orphan in list(session.scalars(select(SceneClass).where(SceneClass.sound_pack_id.is_(None)))):
                session.delete(orphan)
            session.flush()

            # 4. Sinkronkan seluruh track 3 kategori dalam 1 SELECT + 1 bulk INSERT
            #    (hemat subrequest agar jauh di bawah batas 50 subrequest Cloudflare Workers)
            r2_pub = settings.r2_public_url.strip().rstrip("/")

            def _to_cloud_audio_path(asset_path: str) -> str:
                cleaned = asset_path.strip().lstrip("/")
                if r2_pub and cleaned.startswith("assets/audio/"):
                    encoded = urllib.parse.quote(cleaned, safe="/-_.~")
                    return f"{r2_pub}/{encoded}"
                return cleaned

            existing_rows = list(session.scalars(select(SceneClass)))
            existing_keys = {
                (str(sc.sound_pack_id), str(sc.audio_category), str(sc.code))
                for sc in existing_rows
            }
            rows_to_insert: List[Dict[str, Any]] = []
            for slug, pid in pack_id_by_slug.items():
                manifest = SOUNDPACK_REGISTRY.get(slug)
                if not manifest:
                    continue
                cat_tables = [
                    ("ambient_setting", manifest.ambient_setting_slots),
                    ("ambient_mood", manifest.ambient_mood_slots),
                    ("sfx", manifest.sfx_slots),
                ]
                for cat, table in cat_tables:
                    for key, slot in table.items():
                        if (pid, cat, key) not in existing_keys:
                            rows_to_insert.append(
                                {
                                    "id": str(uuid4()),
                                    "sound_pack_id": pid,
                                    "audio_category": cat,
                                    "code": key,
                                    "name": slot.label_id,
                                    "track_name": slot.track_name,
                                    "default_audio_path": _to_cloud_audio_path(slot.asset_path),
                                    "is_active": True,
                                }
                            )
            if rows_to_insert:
                # Single multi-row INSERT (hanya 1 subrequest HTTP ke TiDB Cloud!)
                session.execute(SceneClass.__table__.insert().values(rows_to_insert))
            if r2_pub:
                # Migrasi satu-shot path lokal `assets/audio/...` ke URL publik Cloudflare R2
                session.execute(
                    text(
                        "UPDATE scene_classes "
                        "SET default_audio_path = CONCAT(:r2, '/', REPLACE(default_audio_path, ' ', '%20')) "
                        "WHERE default_audio_path LIKE 'assets/audio/%'"
                    ),
                    {"r2": r2_pub},
                )

            # 5. Pastikan paket PRO Bulanan tersedia
            pro_plan = session.scalar(
                select(SubscriptionPlan).where(SubscriptionPlan.is_active == True)
            )
            if not pro_plan:
                session.add(
                    SubscriptionPlan(
                        id=str(uuid4()),
                        name="PRO Bulanan",
                        duration_days=30,
                        price=29000,
                        is_active=True,
                    )
                )
            session.commit()

            # 6. Muat ulang seluruh soundpack DB (termasuk yang ditambah Admin) ke AI manifest
            sync_all_packs_to_manifest(session)
    except Exception as exc:
        print(f"[AudiCo Catalog] Peringatan sinkronisasi soundpack: {exc}", flush=True)


app = FastAPI(title="AudiCo API", version="1.0.0", description="Backend REST API aplikasi AudiCo")


def _resolve_cors_origins() -> List[str]:
    origins = [x.strip().rstrip("/") for x in settings.cors_origins.split(",") if x.strip()]
    admin_origin = settings.admin_origin_url.strip().rstrip("/")
    if admin_origin and admin_origin not in origins:
        origins.append(admin_origin)
    return origins or ["*"]


def _ensure_initialized_once() -> None:
    """Pastikan tabel DB, akun admin, dan katalog soundpack sudah terinisialisasi sekali per isolate."""
    global _db_initialized
    if _db_initialized or settings.db_skip_startup_migration:
        return
    if settings.cloudflare_workers and settings.db_host in ("127.0.0.1", "localhost", ""):
        return
    # Fast-path: di Cloudflare Workers, jika tabel sudah terisi lengkap & sudah pakai R2 URL, langsung sinkronkan manifest saja
    if settings.cloudflare_workers:
        try:
            with SessionLocal() as session:
                # Pastikan kolom cover_image_url tersedia pada sound_packs (aman & idempoten)
                try:
                    session.execute(text("SELECT cover_image_url FROM sound_packs LIMIT 1"))
                except Exception:
                    try:
                        session.execute(
                            text("ALTER TABLE sound_packs ADD COLUMN cover_image_url VARCHAR(500) NULL")
                        )
                        session.commit()
                    except Exception:
                        pass
                sc_count = session.execute(text("SELECT COUNT(*) FROM scene_classes")).scalar() or 0
                local_left = 0
                if settings.r2_public_url.strip():
                    local_left = (
                        session.execute(
                            text("SELECT COUNT(*) FROM scene_classes WHERE default_audio_path LIKE 'assets/audio/%'")
                        ).scalar()
                        or 0
                    )
                if sc_count > 0 and local_left == 0:
                    sync_all_packs_to_manifest(session)
                    _db_initialized = True
                    return
        except Exception:
            pass
    try:
        Base.metadata.create_all(bind=engine)
    except Exception as exc:
        print(f"[AudiCo DB] Peringatan create_all: {exc}", flush=True)
    if not settings.cloudflare_workers:
        ensure_auth_schema()
    ensure_marketplace_soundpacks()
    _db_initialized = True


@app.on_event("startup")
def _startup_auth_schema():
    _ensure_initialized_once()


_cors_origins = _resolve_cors_origins()
app.add_middleware(
    CORSMiddleware,
    allow_origins=_cors_origins,
    allow_origin_regex=r"https://.*\.pages\.dev|http://localhost(:\d+)?|http://127\.0\.0\.1(:\d+)?",
    allow_credentials="*" not in _cors_origins,
    allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
    allow_headers=["Authorization", "Content-Type", "Accept", "Origin", "X-Requested-With"],
)
app.include_router(scanner_router)
oauth2 = OAuth2PasswordBearer(tokenUrl="/api/auth/login")


def get_db() -> Generator[Session, None, None]:
    _ensure_initialized_once()
    session = SessionLocal()
    try:
        yield session
    finally:
        session.close()


def make_token(user: User) -> str:
    exp_ts = int((datetime.now(timezone.utc) + timedelta(minutes=settings.jwt_expire_minutes)).timestamp())
    return encode_jwt_hs256({"sub": str(user.id), "exp": exp_ts}, settings.jwt_secret)


def get_current_user(
    token: str = Depends(oauth2),
    session: Session = Depends(get_db),
) -> User:
    try:
        payload = decode_jwt_hs256(token, settings.jwt_secret)
        user_id = payload.get("sub")
    except JwtDecodeError:
        raise HTTPException(status_code=401, detail="Token tidak valid")
    user = session.get(User, user_id)
    if not user:
        raise HTTPException(status_code=401, detail="Akun tidak ditemukan")
    return user


def get_active_subscription(user: User, session: Session) -> Optional[Subscription]:
    now = datetime.utcnow()
    return session.scalar(
        select(Subscription)
        .where(Subscription.user_id == user.id, Subscription.ends_at > now)
        .order_by(Subscription.ends_at.desc())
    )


def get_free_limit(session: Session) -> int:
    setting = session.get(AppSetting, "free_ai_minutes")
    try:
        return int(setting.value) if setting else 15
    except (ValueError, TypeError):
        return 15


def get_today_usage(user: User, session: Session) -> DailyAiUsage:
    today = date.today()
    usage = session.get(DailyAiUsage, {"user_id": user.id, "usage_date": today})
    if not usage:
        usage = DailyAiUsage(user_id=user.id, usage_date=today, duration_minutes=0)
        session.add(usage)
        session.flush()
    return usage


# ---------------------------------------------------------------------------
# Midtrans Sandbox / Production Helpers
# ---------------------------------------------------------------------------

def midtrans_enabled() -> bool:
    return bool(settings.midtrans_server_key.strip())


def midtrans_charge_url() -> str:
    if settings.midtrans_is_production:
        return "https://api.midtrans.com/v2/charge"
    return "https://api.sandbox.midtrans.com/v2/charge"


def midtrans_status_url(order_id: str) -> str:
    if settings.midtrans_is_production:
        return f"https://api.midtrans.com/v2/{order_id}/status"
    return f"https://api.sandbox.midtrans.com/v2/{order_id}/status"


def midtrans_request(url: str, method: str = "GET", payload: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    auth_raw = f"{settings.midtrans_server_key.strip()}:".encode("utf-8")
    auth_b64 = base64.b64encode(auth_raw).decode("ascii")
    headers = {
        "Accept": "application/json",
        "Content-Type": "application/json",
        "Authorization": f"Basic {auth_b64}",
    }
    try:
        with httpx.Client(timeout=15.0) as client:
            resp = client.request(method.upper(), url, headers=headers, json=payload)
        if resp.status_code >= 400:
            raise HTTPException(
                status_code=502,
                detail=f"Midtrans API error ({resp.status_code}): {resp.text[:400]}",
            )
        return resp.json()
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(status_code=502, detail=f"Gagal menghubungi Midtrans: {e}")


def build_payment_instructions(method: str, channel: Optional[str], details: Dict[str, Any]) -> List[str]:
    m = method.lower()
    ch = (channel or "").lower()
    if m == "qris" or (m == "ewallet" and ch in ("dana", "ovo")):
        label = ch.upper() if ch in ("dana", "ovo") else "aplikasi e-wallet / m-banking"
        return [
            f"Buka {label} yang mendukung QRIS.",
            "Pilih menu Scan / Bayar QRIS lalu pindai kode QR di atas.",
            "Periksa nominal tagihan dan selesaikan pembayaran.",
            "Status pembayaran akan otomatis terverifikasi di aplikasi ini.",
        ]
    if m == "bank_transfer":
        if ch == "mandiri":
            biller = details.get("biller_code") or "-"
            bill_key = details.get("bill_key") or "-"
            return [
                "Buka aplikasi Livin' by Mandiri atau ATM Mandiri.",
                "Pilih menu Bayar > Multipayment.",
                f"Masukkan Kode Perusahaan (Biller Code): {biller}.",
                f"Masukkan Kode Bayar (Bill Key): {bill_key}.",
                "Periksa detail tagihan lalu konfirmasi pembayaran.",
            ]
        bank_name = (details.get("bank") or ch or "BANK").upper()
        va = details.get("va_number") or "-"
        return [
            f"Buka aplikasi mobile banking / internet banking / ATM {bank_name}.",
            f"Pilih menu Transfer > {bank_name} Virtual Account.",
            f"Masukkan nomor Virtual Account: {va}.",
            "Pastikan nama dan nominal tagihan sudah sesuai, lalu konfirmasi.",
        ]
    if m == "ewallet":
        wallet_name = "GoPay" if ch == "gopay" else "ShopeePay"
        return [
            f"Scan kode QR di atas dengan aplikasi {wallet_name}, atau klik tombol buka aplikasi.",
            f"Konfirmasi pembayaran di aplikasi {wallet_name} Anda.",
            "Kembali ke AudiCo — status pembayaran otomatis diperbarui.",
        ]
    if m == "cstore":
        store_name = "Indomaret" if ch == "indomaret" else "Alfamart"
        code = details.get("payment_code") or "-"
        return [
            f"Datangi gerai {store_name} terdekat.",
            f"Sampaikan ke kasir ingin membayar tagihan Midtrans / AudiCo.",
            f"Tunjukkan Kode Pembayaran: {code}.",
            "Bayar sesuai nominal tagihan dan simpan struk pembayaran.",
        ]
    return ["Selesaikan pembayaran sesuai instruksi yang ditampilkan."]


def charge_midtrans_core(
    order_id: str,
    gross_amount: int,
    item_id: str,
    item_name: str,
    user: User,
    payment_method: str,
    payment_channel: Optional[str] = None,
) -> Dict[str, Any]:
    """Buat transaksi in-app langsung lewat Midtrans Core API (/v2/charge)."""
    method = payment_method.strip().lower()
    channel = (payment_channel or "").strip().lower()

    payload: Dict[str, Any] = {
        "transaction_details": {
            "order_id": order_id,
            "gross_amount": int(gross_amount),
        },
        "item_details": [
            {
                "id": str(item_id)[:50],
                "price": int(gross_amount),
                "quantity": 1,
                "name": item_name[:50],
            }
        ],
        "customer_details": {
            "first_name": user.name[:50],
            "email": user.email,
        },
    }

    if method == "qris":
        payload["payment_type"] = "qris"
        payload["qris"] = {"acquirer": "gopay"}
    elif method == "bank_transfer":
        bank = channel or "bca"
        if bank in ("bca", "bni", "bri"):
            payload["payment_type"] = "bank_transfer"
            payload["bank_transfer"] = {"bank": bank}
        elif bank == "permata":
            payload["payment_type"] = "permata"
        elif bank == "mandiri":
            payload["payment_type"] = "echannel"
            payload["echannel"] = {
                "bill_info1": "Pembayaran:",
                "bill_info2": item_name[:30],
            }
        else:
            raise HTTPException(400, f"Bank '{bank}' tidak didukung.")
    elif method == "ewallet":
        wallet = channel or "gopay"
        if wallet == "gopay":
            payload["payment_type"] = "gopay"
            payload["gopay"] = {"enable_callback": True}
        elif wallet == "shopeepay":
            payload["payment_type"] = "shopeepay"
            payload["shopeepay"] = {"callback_url": "audico://payment-finish"}
        elif wallet in ("dana", "ovo"):
            # Di Midtrans Core API Sandbox, DANA & OVO dibayar via QRIS
            payload["payment_type"] = "qris"
            payload["qris"] = {"acquirer": "gopay"}
        else:
            raise HTTPException(400, f"E-Wallet '{wallet}' tidak didukung.")
    elif method == "cstore":
        store = channel or "indomaret"
        if store not in ("indomaret", "alfamart"):
            raise HTTPException(400, f"Gerai retail '{store}' tidak didukung.")
        payload["payment_type"] = "cstore"
        payload["cstore"] = {
            "store": store,
            "message": f"AudiCo - {item_name[:25]}",
        }
    else:
        # Fallback jika klien lama mengirim "QRIS" / "Transfer bank" / "E-Wallet"
        payload["payment_type"] = "qris"
        payload["qris"] = {"acquirer": "gopay"}

    res = midtrans_request(midtrans_charge_url(), method="POST", payload=payload)
    sc = str(res.get("status_code", ""))
    if sc not in ("200", "201"):
        msg = res.get("status_message") or "Gagal membuat transaksi Midtrans Core API"
        raise HTTPException(status_code=502, detail=f"Midtrans ({sc}): {msg}")

    # Ekstrak detail respons Core API
    details: Dict[str, Any] = {
        "payment_type": res.get("payment_type") or method,
        "payment_channel": channel or method,
        "transaction_status": res.get("transaction_status") or "pending",
        "expiry_time": res.get("expiry_time"),
        "qr_string": res.get("qr_string"),
    }

    # Actions (QR URL & Deep Link untuk QRIS / GoPay / ShopeePay)
    for act in res.get("actions") or []:
        act_name = str(act.get("name", ""))
        act_url = str(act.get("url", ""))
        if act_name in ("generate-qr-code", "generate-qr-code-v2") and not details.get("qr_url"):
            details["qr_url"] = act_url
        elif act_name == "deeplink-redirect" and not details.get("deeplink_url"):
            details["deeplink_url"] = act_url

    # Virtual Account (BCA / BNI / BRI)
    va_numbers = res.get("va_numbers") or []
    if va_numbers and isinstance(va_numbers, list):
        details["bank"] = va_numbers[0].get("bank")
        details["va_number"] = va_numbers[0].get("va_number")

    # Permata VA
    if res.get("permata_va_number"):
        details["bank"] = "permata"
        details["va_number"] = res.get("permata_va_number")

    # Mandiri Bill Payment (echannel)
    if res.get("bill_key"):
        details["bank"] = "mandiri"
        details["biller_code"] = res.get("biller_code")
        details["bill_key"] = res.get("bill_key")

    # Gerai Retail (Indomaret / Alfamart)
    if res.get("payment_code"):
        details["payment_code"] = res.get("payment_code")
        details["store"] = res.get("store") or channel

    details["instructions"] = build_payment_instructions(method, channel, details)
    return details


def extract_pack_id_from_order(order_id: str) -> Optional[str]:
    """Ekstrak UUID sound_pack_id dari order_id berformat SP-<32hex>-<ts>."""
    if not order_id.startswith("SP-"):
        return None
    parts = order_id.split("-")
    if len(parts) >= 3 and len(parts[1]) == 32:
        h = parts[1].lower()
        return f"{h[:8]}-{h[8:12]}-{h[12:16]}-{h[16:20]}-{h[20:]}"
    return None


def resolve_payment_title(p: Payment, session: Session) -> str:
    if p.plan_id:
        plan = session.get(SubscriptionPlan, p.plan_id)
        return plan.name if plan else "AudiCo PRO • 1 bulan"
    usp = session.scalar(select(UserSoundPack).where(UserSoundPack.payment_id == p.id))
    if usp:
        sp = session.get(SoundPack, usp.sound_pack_id)
        if sp:
            return sp.title
    pack_id = extract_pack_id_from_order(p.order_id)
    if pack_id:
        sp = session.get(SoundPack, pack_id)
        if sp:
            return sp.title
    return "Pembayaran"


def activate_payment_benefits(payment: Payment, session: Session) -> None:
    """Aktifkan PRO atau kepemilikan Sound Pack secara idempoten bila transaksi lunas."""
    if payment.transaction_status not in ("settlement", "capture"):
        return
    now = payment.paid_at or datetime.utcnow()
    if payment.plan_id:
        existing_sub = session.scalar(
            select(Subscription).where(Subscription.payment_id == payment.id)
        )
        if not existing_sub:
            plan = session.get(SubscriptionPlan, payment.plan_id)
            duration = plan.duration_days if plan else 30
            plan_name = plan.name if plan else "PRO"
            session.add(
                Subscription(
                    id=str(uuid4()),
                    user_id=payment.user_id,
                    plan_id=payment.plan_id,
                    payment_id=payment.id,
                    starts_at=now,
                    ends_at=now + timedelta(days=duration),
                )
            )
            log_activity(
                session,
                actor_type="user",
                actor_id=str(payment.user_id),
                target_user_id=str(payment.user_id),
                action="user.pro.activated",
                details=f"Langganan {plan_name} ({duration} hari) aktif via {payment.payment_type or 'Midtrans'} (Order: {payment.order_id}, Rp{payment.gross_amount}).",
            )
    else:
        pack_id = extract_pack_id_from_order(payment.order_id)
        if pack_id:
            existing_own = session.scalar(
                select(UserSoundPack).where(
                    UserSoundPack.user_id == payment.user_id,
                    UserSoundPack.sound_pack_id == pack_id,
                )
            )
            if not existing_own:
                sp = session.get(SoundPack, pack_id)
                pack_title = sp.title if sp else pack_id
                session.add(
                    UserSoundPack(
                        id=str(uuid4()),
                        user_id=payment.user_id,
                        sound_pack_id=pack_id,
                        payment_id=payment.id,
                        purchased_at=now,
                    )
                )
                log_activity(
                    session,
                    actor_type="user",
                    actor_id=str(payment.user_id),
                    target_user_id=str(payment.user_id),
                    action="user.pack.purchased",
                    details=f"Pembelian Soundpack '{pack_title}' lunas via {payment.payment_type or 'Midtrans'} (Order: {payment.order_id}, Rp{payment.gross_amount}).",
                )


def payment_to_out(
    p: Payment,
    session: Session,
    details: Optional[Dict[str, Any]] = None,
) -> PaymentOut:
    d = details or {}
    return PaymentOut(
        id=str(p.id),
        order_id=p.order_id,
        gross_amount=p.gross_amount,
        payment_type=p.payment_type,
        payment_channel=d.get("payment_channel"),
        transaction_status=p.transaction_status,
        paid_at=p.paid_at,
        created_at=p.created_at,
        title=resolve_payment_title(p, session),
        va_number=d.get("va_number"),
        bank=d.get("bank"),
        biller_code=d.get("biller_code"),
        bill_key=d.get("bill_key"),
        qr_url=d.get("qr_url"),
        qr_string=d.get("qr_string"),
        deeplink_url=d.get("deeplink_url"),
        payment_code=d.get("payment_code"),
        store=d.get("store"),
        expiry_time=d.get("expiry_time"),
        instructions=d.get("instructions"),
    )


# ---------------------------------------------------------------------------
# Health
# ---------------------------------------------------------------------------

@app.get("/health", tags=["System"])
def health():
    return {"status": "ok", "timestamp": datetime.utcnow().isoformat()}


@app.get("/api/auth/config", tags=["Auth"])
def auth_public_config():
    """Konfigurasi autentikasi publik untuk klien Flutter (Web Client ID dari .env)."""
    cids = parse_google_client_ids(settings.google_client_id)
    return {
        "google_client_id": cids[0] if cids else "",
        "google_enabled": bool(cids),
    }


# ---------------------------------------------------------------------------
# Auth (Email + Password dengan OTP Email & Login Google OAuth)
# ---------------------------------------------------------------------------

def _generate_unique_user_id(session: Session) -> str:
    """Generate UserID acak 7 digit berkombinasi dan pastikan unik di tabel `users`."""
    for _ in range(50):
        candidate = generate_user_id_candidate()
        if not session.scalar(select(User.id).where(User.id == candidate)):
            return candidate
    raise HTTPException(500, "Gagal menghasilkan User ID unik. Silakan coba lagi.")


def _issue_and_send_otp(user: User, session: Session) -> RegisterOtpOut:
    """Nonaktifkan OTP lama, buat OTP 6 digit baru, simpan hash ke DB, lalu kirim via email/SMTP."""
    now = datetime.utcnow()
    expire_minutes = max(1, settings.otp_expire_minutes)
    otp_code = generate_otp_code(6)
    otp_hashed = hash_otp_code(user.email, otp_code, settings.jwt_secret)

    # Nonaktifkan seluruh OTP sebelumnya milik user ini
    session.execute(
        update(EmailOtp)
        .where(EmailOtp.user_id == user.id, EmailOtp.is_used == False)
        .values(is_used=True)
    )
    session.add(
        EmailOtp(
            id=str(uuid4()),
            user_id=user.id,
            email=user.email,
            otp_hash=otp_hashed,
            expires_at=now + timedelta(minutes=expire_minutes),
            attempts=0,
            is_used=False,
        )
    )
    session.commit()

    try:
        delivery_mode, _ = send_otp_email(
            to_email=user.email,
            user_name=user.name,
            otp_code=otp_code,
            expire_minutes=expire_minutes,
            email_api_key=settings.email_api_key,
            email_sender=settings.email_sender,
            email_provider=settings.email_provider,
            purpose="register",
        )
    except RuntimeError as exc:
        raise HTTPException(status_code=502, detail=str(exc))

    msg = (
        f"Kode OTP 6 digit telah dikirim ke {user.email}. Berlaku {expire_minutes} menit."
        if delivery_mode != "dev_console"
        else f"Kode OTP 6 digit siap diverifikasi (Mode Dev: EMAIL_API_KEY belum diisi, cek console log). Berlaku {expire_minutes} menit."
    )
    return RegisterOtpOut(
        requires_otp=True,
        email=user.email,
        expires_in_seconds=expire_minutes * 60,
        delivery_mode=delivery_mode,
        message=msg,
    )


@app.post("/api/auth/register", response_model=RegisterOtpOut, status_code=201, tags=["Auth"])
def register(data: RegisterIn, session: Session = Depends(get_db)):
    """
    Daftar akun baru menggunakan Email + Password.
    Wajib konfirmasi kode OTP 6 digit yang dikirim ke email sebelum bisa login.
    Jika email sudah ada tetapi belum terverifikasi, perbarui data dan kirim ulang OTP.
    """
    normalized_email = data.email.strip().lower()
    existing = session.scalar(select(User).where(User.email == normalized_email))
    if existing:
        if existing.is_email_verified:
            raise HTTPException(409, "Email sudah terdaftar dan terverifikasi. Silakan login.")
        # Akun belum terverifikasi -> izinkan pembaruan data & kirim ulang OTP
        existing.name = data.name.strip()
        existing.password_hash = hash_password(data.password)
        existing.auth_provider = "email"
        session.flush()
        return _issue_and_send_otp(existing, session)

    user = User(
        id=_generate_unique_user_id(session),
        name=data.name.strip(),
        email=normalized_email,
        password_hash=hash_password(data.password),
        is_email_verified=False,
        auth_provider="email",
    )
    session.add(user)
    session.flush()
    return _issue_and_send_otp(user, session)


@app.post("/api/auth/verify-otp", response_model=AuthOut, tags=["Auth"])
def verify_email_otp(data: VerifyOtpIn, session: Session = Depends(get_db)):
    """Verifikasi kode OTP 6 digit pendaftaran, aktifkan akun, lalu terbitkan JWT."""
    normalized_email = data.email.strip().lower()
    user = session.scalar(select(User).where(User.email == normalized_email))
    if not user:
        raise HTTPException(404, "Akun dengan email tersebut tidak ditemukan.")
    if user.is_email_verified:
        raise HTTPException(400, "Email sudah terverifikasi. Silakan langsung login.")

    otp_row = session.scalar(
        select(EmailOtp)
        .where(EmailOtp.user_id == user.id, EmailOtp.is_used == False)
        .order_by(EmailOtp.created_at.desc())
    )
    if not otp_row:
        raise HTTPException(400, "Kode OTP tidak ditemukan atau sudah tidak berlaku. Silakan kirim ulang OTP.")

    now = datetime.utcnow()
    if now > otp_row.expires_at:
        otp_row.is_used = True
        session.commit()
        raise HTTPException(400, "Kode OTP sudah kedaluwarsa. Silakan kirim ulang kode OTP baru.")

    if otp_row.attempts >= settings.otp_max_attempts:
        otp_row.is_used = True
        session.commit()
        raise HTTPException(429, "Batas percobaan OTP terlampaui. Silakan kirim ulang kode OTP baru.")

    if not verify_otp_hash(normalized_email, data.otp, otp_row.otp_hash, settings.jwt_secret):
        otp_row.attempts += 1
        remaining = max(0, settings.otp_max_attempts - otp_row.attempts)
        if remaining == 0:
            otp_row.is_used = True
        session.commit()
        if remaining == 0:
            raise HTTPException(429, "Kode OTP salah dan batas percobaan habis. Silakan kirim ulang OTP baru.")
        raise HTTPException(400, f"Kode OTP tidak cocok. Sisa percobaan: {remaining}.")

    # OTP valid -> verifikasi email, nonaktifkan seluruh OTP user, terbitkan JWT
    user.is_email_verified = True
    session.execute(
        update(EmailOtp)
        .where(EmailOtp.user_id == user.id, EmailOtp.is_used == False)
        .values(is_used=True)
    )
    session.commit()
    session.refresh(user)
    log_activity(
        session,
        actor_type="user",
        actor_id=user.id,
        target_user_id=user.id,
        action="user.login",
        details=f"User {user.email} login menggunakan Email & Kata Sandi.",
    )
    session.commit()
    return AuthOut(access_token=make_token(user), user=user)


@app.post("/api/auth/resend-otp", response_model=RegisterOtpOut, tags=["Auth"])
def resend_email_otp(data: ResendOtpIn, session: Session = Depends(get_db)):
    """Kirim ulang kode OTP 6 digit untuk akun yang belum terverifikasi."""
    normalized_email = data.email.strip().lower()
    user = session.scalar(select(User).where(User.email == normalized_email))
    if not user:
        raise HTTPException(404, "Akun dengan email tersebut tidak ditemukan.")
    if user.is_email_verified:
        raise HTTPException(400, "Email sudah terverifikasi. Silakan langsung login.")

    latest = session.scalar(
        select(EmailOtp)
        .where(EmailOtp.user_id == user.id)
        .order_by(EmailOtp.created_at.desc())
    )
    if latest:
        elapsed = (datetime.utcnow() - latest.created_at).total_seconds()
        cooldown = max(5, settings.otp_resend_cooldown_seconds)
        if elapsed < cooldown:
            wait_sec = int(cooldown - elapsed) + 1
            raise HTTPException(
                429,
                f"Tunggu {wait_sec} detik sebelum mengirim ulang kode OTP.",
            )

    return _issue_and_send_otp(user, session)


@app.post("/api/auth/login", response_model=AuthOut, tags=["Auth"])
def login(data: AuthIn, session: Session = Depends(get_db)):
    """Login menggunakan Email + Password (hanya untuk akun yang sudah konfirmasi OTP)."""
    normalized_email = data.email.strip().lower()
    user = session.scalar(select(User).where(User.email == normalized_email))
    if not user:
        raise HTTPException(401, "Email atau password salah")
    if not user.password_hash:
        raise HTTPException(
            400,
            "Akun ini terdaftar menggunakan Google. Silakan masuk dengan tombol Login Google.",
        )
    if not verify_password(data.password, user.password_hash):
        raise HTTPException(401, "Email atau password salah")
    if not user.is_email_verified:
        raise HTTPException(
            status_code=403,
            detail={
                "code": "EMAIL_NOT_VERIFIED",
                "email": user.email,
                "message": "Email belum diverifikasi. Silakan masukkan kode OTP atau kirim ulang OTP.",
            },
        )
    log_activity(
        session,
        actor_type="user",
        actor_id=user.id,
        target_user_id=user.id,
        action="user.login",
        details=f"User {user.email} login menggunakan Email & Kata Sandi.",
    )
    session.commit()
    return AuthOut(access_token=make_token(user), user=user)


@app.post("/api/auth/google", response_model=AuthOut, tags=["Auth"])
def google_login(data: GoogleAuthIn, session: Session = Depends(get_db)):
    """
    Login / Daftar instan menggunakan Google ID Token dari klien Flutter (`google_sign_in`).
    Menautkan akun berdasarkan `google_sub` atau `email` agar riwayat pembelian & soundpack
    tetap konsisten dalam satu profil user.
    """
    allowed_ids = parse_google_client_ids(settings.google_client_id)
    try:
        if data.id_token:
            info = verify_google_id_token(data.id_token, allowed_ids)
        elif data.access_token:
            info = verify_google_access_token(data.access_token, allowed_ids)
        else:
            raise ValueError("Token Google (id_token atau access_token) wajib dikirim.")
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc))
    except ValueError as exc:
        raise HTTPException(status_code=401, detail=str(exc))

    google_sub = info["google_sub"]
    email = info["email"]
    name = info["name"]
    avatar_url = info["avatar_url"] or None

    # 1. Cari berdasarkan google_sub lebih dulu
    user = session.scalar(select(User).where(User.google_sub == google_sub))

    # 2. Jika belum tertaut, cari berdasarkan email agar akun & riwayat soundpack menyatu
    if not user:
        user = session.scalar(select(User).where(User.email == email))
        if user:
            user.google_sub = google_sub
            user.is_email_verified = True
            if avatar_url and not user.avatar_url:
                user.avatar_url = avatar_url
            if user.auth_provider == "email":
                user.auth_provider = "email,google"
        else:
            user = User(
                id=_generate_unique_user_id(session),
                name=name,
                email=email,
                password_hash=None,
                is_email_verified=True,
                google_sub=google_sub,
                auth_provider="google",
                avatar_url=avatar_url,
            )
            session.add(user)
    else:
        if avatar_url and user.avatar_url != avatar_url:
            user.avatar_url = avatar_url

    session.commit()
    session.refresh(user)
    log_activity(
        session,
        actor_type="user",
        actor_id=user.id,
        target_user_id=user.id,
        action="user.login",
        details=f"User {user.email} login menggunakan Email & Kata Sandi.",
    )
    session.commit()
    return AuthOut(access_token=make_token(user), user=user)


@app.get("/api/auth/me", response_model=UserOut, tags=["Auth"])
def me(user: User = Depends(get_current_user)):
    """Ambil profil pengguna yang sedang login."""
    return user


@app.put("/api/auth/profile", response_model=UserOut, tags=["Auth"])
def update_profile(
    data: ProfileIn,
    user: User = Depends(get_current_user),
    session: Session = Depends(get_db),
):
    """
    Update nama tampilan pengguna.
    Perubahan email tidak dilakukan langsung di sini:
    - Akun tertaut Google tidak dapat mengubah email.
    - Akun non-Google wajib lewat alur OTP (/api/auth/email-change/request & /confirm).
    """
    if data.email is not None and data.email.strip().lower() != user.email.lower():
        if user.is_google_linked:
            raise HTTPException(
                400,
                "Email akun yang terhubung dengan Google tidak dapat diubah.",
            )
        raise HTTPException(
            400,
            "Perubahan email memerlukan verifikasi OTP ke email baru melalui /api/auth/email-change/request.",
        )
    user.name = data.name.strip()
    session.commit()
    session.refresh(user)
    return user


@app.post("/api/auth/email-change/request", response_model=RegisterOtpOut, tags=["Auth"])
def request_email_change(
    data: EmailChangeRequestIn,
    user: User = Depends(get_current_user),
    session: Session = Depends(get_db),
):
    """Kirim kode OTP 6 digit ke alamat email baru (khusus akun yang belum tertaut Google)."""
    if user.is_google_linked:
        raise HTTPException(
            400,
            "Email akun yang terhubung dengan Google tidak dapat diubah.",
        )

    new_email = data.new_email.strip().lower()
    if new_email == user.email.lower():
        raise HTTPException(400, "Email baru harus berbeda dari email saat ini.")

    duplicate = session.scalar(
        select(User).where(User.email == new_email, User.id != user.id)
    )
    if duplicate:
        raise HTTPException(409, "Email baru sudah digunakan oleh akun lain.")

    latest = session.scalar(
        select(EmailOtp)
        .where(EmailOtp.user_id == user.id, EmailOtp.email == new_email)
        .order_by(EmailOtp.created_at.desc())
    )
    if latest:
        elapsed = (datetime.utcnow() - latest.created_at).total_seconds()
        cooldown = max(5, settings.otp_resend_cooldown_seconds)
        if elapsed < cooldown:
            wait_sec = int(cooldown - elapsed) + 1
            raise HTTPException(
                429,
                f"Tunggu {wait_sec} detik sebelum mengirim ulang kode OTP.",
            )

    now = datetime.utcnow()
    expire_minutes = max(1, settings.otp_expire_minutes)
    otp_code = generate_otp_code(6)
    otp_hashed = hash_otp_code(new_email, otp_code, settings.jwt_secret)

    session.execute(
        update(EmailOtp)
        .where(EmailOtp.user_id == user.id, EmailOtp.is_used == False)
        .values(is_used=True)
    )
    session.add(
        EmailOtp(
            id=str(uuid4()),
            user_id=user.id,
            email=new_email,
            otp_hash=otp_hashed,
            expires_at=now + timedelta(minutes=expire_minutes),
            attempts=0,
            is_used=False,
        )
    )
    session.commit()

    try:
        delivery_mode, _ = send_otp_email(
            to_email=new_email,
            user_name=user.name,
            otp_code=otp_code,
            expire_minutes=expire_minutes,
            email_api_key=settings.email_api_key,
            email_sender=settings.email_sender,
            email_provider=settings.email_provider,
            purpose="email_change",
        )
    except RuntimeError as exc:
        raise HTTPException(status_code=502, detail=str(exc))

    msg = (
        f"Kode OTP 6 digit telah dikirim ke {new_email}. Berlaku {expire_minutes} menit."
        if delivery_mode != "dev_console"
        else f"Kode OTP 6 digit siap diverifikasi (Mode Dev: cek console log). Berlaku {expire_minutes} menit."
    )
    return RegisterOtpOut(
        requires_otp=True,
        email=new_email,
        expires_in_seconds=expire_minutes * 60,
        delivery_mode=delivery_mode,
        message=msg,
    )


@app.post("/api/auth/email-change/confirm", response_model=UserOut, tags=["Auth"])
def confirm_email_change(
    data: VerifyOtpIn,
    user: User = Depends(get_current_user),
    session: Session = Depends(get_db),
):
    """Konfirmasi OTP email baru lalu perbarui email pada user_id yang sama."""
    if user.is_google_linked:
        raise HTTPException(
            400,
            "Email akun yang terhubung dengan Google tidak dapat diubah.",
        )

    new_email = data.email.strip().lower()
    duplicate = session.scalar(
        select(User).where(User.email == new_email, User.id != user.id)
    )
    if duplicate:
        raise HTTPException(409, "Email baru sudah digunakan oleh akun lain.")

    otp_row = session.scalar(
        select(EmailOtp)
        .where(
            EmailOtp.user_id == user.id,
            EmailOtp.email == new_email,
            EmailOtp.is_used == False,
        )
        .order_by(EmailOtp.created_at.desc())
    )
    if not otp_row:
        raise HTTPException(400, "Kode OTP tidak ditemukan atau sudah tidak berlaku. Silakan kirim ulang OTP.")

    now = datetime.utcnow()
    if now > otp_row.expires_at:
        otp_row.is_used = True
        session.commit()
        raise HTTPException(400, "Kode OTP sudah kedaluwarsa. Silakan kirim ulang kode OTP baru.")

    if otp_row.attempts >= settings.otp_max_attempts:
        otp_row.is_used = True
        session.commit()
        raise HTTPException(429, "Batas percobaan OTP terlampaui. Silakan kirim ulang kode OTP baru.")

    if not verify_otp_hash(new_email, data.otp, otp_row.otp_hash, settings.jwt_secret):
        otp_row.attempts += 1
        remaining = max(0, settings.otp_max_attempts - otp_row.attempts)
        if remaining == 0:
            otp_row.is_used = True
        session.commit()
        if remaining == 0:
            raise HTTPException(429, "Kode OTP salah dan batas percobaan habis. Silakan kirim ulang OTP baru.")
        raise HTTPException(400, f"Kode OTP tidak cocok. Sisa percobaan: {remaining}.")

    user.email = new_email
    user.is_email_verified = True
    session.execute(
        update(EmailOtp)
        .where(EmailOtp.user_id == user.id, EmailOtp.is_used == False)
        .values(is_used=True)
    )
    session.commit()
    session.refresh(user)
    return user


@app.post("/api/auth/password/set", response_model=UserOut, tags=["Auth"])
def set_initial_password(
    data: SetPasswordIn,
    user: User = Depends(get_current_user),
    session: Session = Depends(get_db),
):
    """
    Buat kata sandi pertama kali untuk akun murni Google (`has_password == False`)
    tanpa memerlukan sandi lama, agar pengguna juga bisa login via Email + Kata Sandi.
    """
    if user.has_password:
        raise HTTPException(400, "Akun sudah memiliki kata sandi. Gunakan menu Ubah Kata Sandi.")
    if data.new_password != data.confirm_password:
        raise HTTPException(400, "Konfirmasi kata sandi tidak cocok.")

    user.password_hash = hash_password(data.new_password)
    user.auth_provider = "email,google" if user.is_google_linked else "email"
    session.commit()
    session.refresh(user)
    return user


@app.put("/api/auth/password", tags=["Auth"])
def change_password(
    data: ChangePasswordIn,
    user: User = Depends(get_current_user),
    session: Session = Depends(get_db),
):
    """Ubah password pengguna yang sudah memiliki kata sandi. Butuh password lama yang benar."""
    if not user.has_password:
        raise HTTPException(
            400,
            "Akun belum memiliki kata sandi. Gunakan menu Buat Kata Sandi terlebih dahulu.",
        )
    if not verify_password(data.old_password, user.password_hash):
        raise HTTPException(400, "Password lama tidak cocok")
    if data.old_password == data.new_password:
        raise HTTPException(400, "Password baru harus berbeda dari password lama")
    user.password_hash = hash_password(data.new_password)
    session.commit()
    session.refresh(user)
    return {
        "message": "Password berhasil diubah",
        "user": UserOut.model_validate(user).model_dump(mode="json"),
    }


@app.post("/api/auth/password/reset/request", response_model=RegisterOtpOut, tags=["Auth"])
def request_password_reset_otp(
    user: User = Depends(get_current_user),
    session: Session = Depends(get_db),
):
    """Kirim kode OTP 6 digit ke email aktif pengguna untuk Reset Kata Sandi."""
    if not user.has_password:
        raise HTTPException(
            400,
            "Akun belum memiliki kata sandi. Gunakan menu Buat Kata Sandi terlebih dahulu.",
        )

    target_email = user.email.strip().lower()
    latest = session.scalar(
        select(EmailOtp)
        .where(EmailOtp.user_id == user.id, EmailOtp.email == target_email)
        .order_by(EmailOtp.created_at.desc())
    )
    if latest:
        elapsed = (datetime.utcnow() - latest.created_at).total_seconds()
        cooldown = max(5, settings.otp_resend_cooldown_seconds)
        if elapsed < cooldown:
            wait_sec = int(cooldown - elapsed) + 1
            raise HTTPException(
                429,
                f"Tunggu {wait_sec} detik sebelum mengirim ulang kode verifikasi.",
            )

    now = datetime.utcnow()
    expire_minutes = max(1, settings.otp_expire_minutes)
    otp_code = generate_otp_code(6)
    otp_hashed = hash_otp_code(f"pwdreset:{target_email}", otp_code, settings.jwt_secret)

    session.execute(
        update(EmailOtp)
        .where(EmailOtp.user_id == user.id, EmailOtp.is_used == False)
        .values(is_used=True)
    )
    session.add(
        EmailOtp(
            id=str(uuid4()),
            user_id=user.id,
            email=target_email,
            otp_hash=otp_hashed,
            expires_at=now + timedelta(minutes=expire_minutes),
            attempts=0,
            is_used=False,
        )
    )
    session.commit()

    try:
        delivery_mode, _ = send_otp_email(
            to_email=target_email,
            user_name=user.name,
            otp_code=otp_code,
            expire_minutes=expire_minutes,
            email_api_key=settings.email_api_key,
            email_sender=settings.email_sender,
            email_provider=settings.email_provider,
            purpose="password_reset",
        )
    except RuntimeError as exc:
        raise HTTPException(status_code=502, detail=str(exc))

    msg = (
        f"Kode verifikasi reset sandi telah dikirim ke {target_email}. Berlaku {expire_minutes} menit."
        if delivery_mode != "dev_console"
        else f"Kode reset sandi siap diverifikasi (Mode Dev: cek console log). Berlaku {expire_minutes} menit."
    )
    return RegisterOtpOut(
        requires_otp=True,
        email=target_email,
        expires_in_seconds=expire_minutes * 60,
        delivery_mode=delivery_mode,
        message=msg,
    )


@app.post("/api/auth/password/reset/confirm", response_model=UserOut, tags=["Auth"])
def confirm_password_reset(
    data: ResetPasswordConfirmIn,
    user: User = Depends(get_current_user),
    session: Session = Depends(get_db),
):
    """Verifikasi kode OTP email lalu simpan kata sandi baru (Reset Kata Sandi)."""
    if not user.has_password:
        raise HTTPException(
            400,
            "Akun belum memiliki kata sandi. Gunakan menu Buat Kata Sandi terlebih dahulu.",
        )
    if data.new_password != data.confirm_password:
        raise HTTPException(400, "Konfirmasi kata sandi tidak cocok.")

    target_email = user.email.strip().lower()
    otp_row = session.scalar(
        select(EmailOtp)
        .where(
            EmailOtp.user_id == user.id,
            EmailOtp.email == target_email,
            EmailOtp.is_used == False,
        )
        .order_by(EmailOtp.created_at.desc())
    )
    if not otp_row:
        raise HTTPException(400, "Kode verifikasi tidak ditemukan atau sudah tidak berlaku. Silakan kirim ulang kode.")

    now = datetime.utcnow()
    if now > otp_row.expires_at:
        otp_row.is_used = True
        session.commit()
        raise HTTPException(400, "Kode verifikasi sudah kedaluwarsa. Silakan kirim ulang kode baru.")

    if otp_row.attempts >= settings.otp_max_attempts:
        otp_row.is_used = True
        session.commit()
        raise HTTPException(429, "Batas percobaan kode verifikasi terlampaui. Silakan kirim ulang kode baru.")

    if not verify_otp_hash(f"pwdreset:{target_email}", data.otp, otp_row.otp_hash, settings.jwt_secret):
        otp_row.attempts += 1
        remaining = max(0, settings.otp_max_attempts - otp_row.attempts)
        if remaining == 0:
            otp_row.is_used = True
        session.commit()
        if remaining == 0:
            raise HTTPException(429, "Kode verifikasi salah dan batas percobaan habis. Silakan kirim ulang kode baru.")
        raise HTTPException(400, f"Kode verifikasi tidak cocok. Sisa percobaan: {remaining}.")

    user.password_hash = hash_password(data.new_password)
    session.execute(
        update(EmailOtp)
        .where(EmailOtp.user_id == user.id, EmailOtp.is_used == False)
        .values(is_used=True)
    )
    session.commit()
    session.refresh(user)
    return user


@app.post("/api/auth/logout", tags=["Auth"])
def logout(user: User = Depends(get_current_user)):
    """Logout — token dibuang oleh klien."""
    return {"message": "Logout berhasil. Hapus token di sisi klien.", "user_id": user.id}


# ---------------------------------------------------------------------------
# Subscription
# ---------------------------------------------------------------------------

@app.get("/api/subscription/plans", response_model=List[SubscriptionPlanOut], tags=["Subscription"])
def get_plans(session: Session = Depends(get_db)):
    """Daftar paket langganan yang aktif."""
    return list(session.scalars(select(SubscriptionPlan).where(SubscriptionPlan.is_active == True)))


@app.get("/api/subscription/status", response_model=SubscriptionStatusOut, tags=["Subscription"])
def subscription_status(
    user: User = Depends(get_current_user),
    session: Session = Depends(get_db),
):
    """Status langganan PRO pengguna (aktif / tidak, kapan berakhir)."""
    sub = get_active_subscription(user, session)
    if not sub:
        return SubscriptionStatusOut(is_pro=False, ends_at=None, plan=None)
    plan = session.get(SubscriptionPlan, sub.plan_id)
    return SubscriptionStatusOut(is_pro=True, ends_at=sub.ends_at, plan=plan)


@app.post("/api/subscription/upgrade", response_model=PaymentOut, status_code=201, tags=["Subscription"])
def upgrade_to_pro(
    data: UpgradeIn,
    user: User = Depends(get_current_user),
    session: Session = Depends(get_db),
):
    """Proses upgrade langganan ke PRO (via Midtrans Snap Sandbox jika aktif)."""
    plan = session.get(SubscriptionPlan, data.plan_id)
    if not plan or not plan.is_active:
        raise HTTPException(404, "Paket langganan tidak ditemukan atau tidak aktif")

    now = datetime.utcnow()
    order_id = f"SUB-{str(user.id)[:8].upper()}-{int(now.timestamp())}"

    if midtrans_enabled():
        details = charge_midtrans_core(
            order_id=order_id,
            gross_amount=plan.price,
            item_id=str(plan.id),
            item_name=f"AudiCo {plan.name}",
            user=user,
            payment_method=data.payment_method,
            payment_channel=data.payment_channel,
        )
        payment = Payment(
            id=str(uuid4()),
            user_id=user.id,
            plan_id=plan.id,
            order_id=order_id,
            gross_amount=plan.price,
            payment_type=details.get("payment_type") or data.payment_method,
            transaction_status=details.get("transaction_status") or "pending",
            paid_at=None,
        )
        session.add(payment)
        log_activity(
            session,
            actor_type="user",
            actor_id=str(user.id),
            target_user_id=str(user.id),
            action="user.pro.checkout",
            details=f"Membuat pesanan langganan {plan.name} (Rp{plan.price}) via {payment.payment_type} (Order: {order_id}).",
        )
        session.commit()
        session.refresh(payment)
        return payment_to_out(payment, session, details=details)

    payment = Payment(
        id=str(uuid4()),
        user_id=user.id,
        plan_id=plan.id,
        order_id=order_id,
        gross_amount=plan.price,
        payment_type=data.payment_method,
        transaction_status="settlement",
        paid_at=now,
    )
    session.add(payment)
    session.flush()
    activate_payment_benefits(payment, session)
    session.commit()
    session.refresh(payment)
    return payment_to_out(payment, session)


# ---------------------------------------------------------------------------
# Sound Packs
# ---------------------------------------------------------------------------

@app.get("/api/sound-packs", response_model=List[SoundPackOut], tags=["Sound Packs"])
def list_sound_packs(
    q: Optional[str] = Query(None, description="Cari berdasarkan judul"),
    session: Session = Depends(get_db),
):
    """Katalog Sound Pack di Marketplace (tidak termasuk soundpack bawaan Original)."""
    stmt = (
        select(SoundPack)
        .where(SoundPack.is_origin == False)
        .order_by(SoundPack.created_at.desc())
    )
    packs = list(session.scalars(stmt))
    if q:
        q_lower = q.lower()
        packs = [p for p in packs if q_lower in p.title.lower()]
    return packs


@app.get("/api/sound-packs/owned", response_model=List[OwnedSoundPackOut], tags=["Sound Packs"])
def owned_sound_packs(
    user: User = Depends(get_current_user),
    session: Session = Depends(get_db),
):
    """Daftar Sound Pack yang sudah dimiliki pengguna."""
    rows = session.execute(
        select(UserSoundPack, SoundPack)
        .join(SoundPack, UserSoundPack.sound_pack_id == SoundPack.id)
        .where(UserSoundPack.user_id == user.id)
        .order_by(UserSoundPack.purchased_at.desc())
    ).all()
    return [
        OwnedSoundPackOut(
            sound_pack_id=str(usp.sound_pack_id),
            title=sp.title,
            purchased_at=usp.purchased_at,
        )
        for usp, sp in rows
    ]


@app.get("/api/sound-packs/{pack_key}/download-track", tags=["Sound Packs"])
def download_soundpack_track(
    pack_key: str = Path(description="ID atau slug soundpack"),
    asset_path: str = Query(..., description="Path relatif track dari manifest soundpack"),
    user: User = Depends(get_current_user),
    session: Session = Depends(get_db),
):
    """
    Unduh satu file audio milik soundpack ke penyimpanan lokal perangkat klien
    setelah memvalidasi entitlement kepemilikan berdasarkan `user_id`.
    """
    pack = session.scalar(
        select(SoundPack).where(
            (SoundPack.id == pack_key) | (SoundPack.slug == pack_key.strip().lower())
        )
    )
    if not pack:
        raise HTTPException(404, "Soundpack tidak ditemukan.")

    if not pack.is_origin:
        owned = session.scalar(
            select(UserSoundPack).where(
                UserSoundPack.user_id == user.id,
                UserSoundPack.sound_pack_id == pack.id,
            )
        )
        if not owned:
            raise HTTPException(
                403,
                "Anda belum memiliki akses ke soundpack ini. Silakan beli di Marketplace terlebih dahulu.",
            )

    raw_path = asset_path.strip()
    is_remote_url = raw_path.startswith(("https://", "http://"))
    cleaned = raw_path if is_remote_url else raw_path.lstrip("/")
    if not is_remote_url and (".." in cleaned or cleaned.startswith(("/", "\\"))):
        raise HTTPException(400, "Path file audio tidak valid.")

    # Validasi track benar-benar terdaftar pada soundpack tersebut
    sc = session.scalar(
        select(SceneClass).where(
            SceneClass.sound_pack_id == pack.id,
            SceneClass.default_audio_path == cleaned,
        )
    )
    if not sc:
        raise HTTPException(404, "Track audio tidak terdaftar pada soundpack ini.")

    # Jika file tersimpan di Cloudflare R2 (`https://*.r2.dev/...`), langsung arahkan klien ke URL R2
    if is_remote_url:
        return RedirectResponse(url=cleaned, status_code=302)

    if cleaned.startswith("uploads/"):
        file_path = (_BACKEND_DIR / cleaned).resolve()
        base_allowed = _UPLOADS_DIR.resolve()
    elif cleaned.startswith("assets/audio/"):
        file_path = (_PROJECT_DIR / cleaned).resolve()
        base_allowed = _ASSETS_AUDIO_DIR.resolve()
    else:
        raise HTTPException(400, "Lokasi file audio tidak didukung.")

    if not str(file_path).startswith(str(base_allowed)) or not file_path.is_file():
        raise HTTPException(404, "File fisik audio tidak ditemukan di server.")

    return FileResponse(str(file_path), filename=file_path.name)


@app.post("/api/sound-packs/{pack_id}/buy", response_model=PaymentOut, status_code=201, tags=["Sound Packs"])
def buy_sound_pack(
    pack_id: str = Path(description="ID Sound Pack yang akan dibeli"),
    data: BuySoundPackIn = Body(default=BuySoundPackIn()),
    user: User = Depends(get_current_user),
    session: Session = Depends(get_db),
):
    """Beli Sound Pack."""
    pack = session.get(SoundPack, pack_id)
    if not pack:
        raise HTTPException(404, "Sound Pack tidak ditemukan")

    if pack.is_premium_only:
        sub = get_active_subscription(user, session)
        if not sub:
            raise HTTPException(403, "Sound Pack ini hanya tersedia untuk pengguna PRO")

    already_owned = session.scalar(
        select(UserSoundPack).where(
            UserSoundPack.user_id == user.id,
            UserSoundPack.sound_pack_id == pack_id,
        )
    )
    if already_owned:
        raise HTTPException(409, "Sound Pack sudah dimiliki")

    now = datetime.utcnow()
    pack_hex = str(pack_id).replace("-", "").upper()
    order_id = f"SP-{pack_hex}-{int(now.timestamp())}"

    if midtrans_enabled():
        details = charge_midtrans_core(
            order_id=order_id,
            gross_amount=pack.price,
            item_id=str(pack.id),
            item_name=pack.title,
            user=user,
            payment_method=data.payment_method,
            payment_channel=data.payment_channel,
        )
        payment = Payment(
            id=str(uuid4()),
            user_id=user.id,
            plan_id=None,
            order_id=order_id,
            gross_amount=pack.price,
            payment_type=details.get("payment_type") or data.payment_method,
            transaction_status=details.get("transaction_status") or "pending",
            paid_at=None,
        )
        session.add(payment)
        log_activity(
            session,
            actor_type="user",
            actor_id=str(user.id),
            target_user_id=str(user.id),
            action="user.pack.checkout",
            details=f"Membuat pesanan Soundpack '{pack.title}' (Rp{pack.price}) via {payment.payment_type} (Order: {order_id}).",
        )
        session.commit()
        session.refresh(payment)
        return payment_to_out(payment, session, details=details)

    payment = Payment(
        id=str(uuid4()),
        user_id=user.id,
        plan_id=None,
        order_id=order_id,
        gross_amount=pack.price,
        payment_type=data.payment_method,
        transaction_status="settlement",
        paid_at=now,
    )
    session.add(payment)
    session.flush()
    activate_payment_benefits(payment, session)
    session.commit()
    session.refresh(payment)
    return payment_to_out(payment, session)


# ---------------------------------------------------------------------------
# Payments
# ---------------------------------------------------------------------------

@app.get("/api/payments", response_model=List[PaymentOut], tags=["Payments"])
def list_payments(
    user: User = Depends(get_current_user),
    session: Session = Depends(get_db),
):
    """Riwayat semua transaksi pengguna (urut terbaru)."""
    payments = list(
        session.scalars(
            select(Payment)
            .where(Payment.user_id == user.id)
            .order_by(Payment.created_at.desc())
        )
    )
    return [payment_to_out(p, session) for p in payments]


@app.post("/api/payments/webhook", tags=["Payments"])
def midtrans_webhook(
    payload: Dict[str, Any] = Body(...),
    session: Session = Depends(get_db),
):
    """Webhook HTTP Notification dari Midtrans (verifikasi signature SHA-512)."""
    order_id = str(payload.get("order_id", ""))
    status_code = str(payload.get("status_code", ""))
    gross_amount = str(payload.get("gross_amount", ""))
    signature_key = str(payload.get("signature_key", ""))

    if midtrans_enabled():
        expected = hashlib.sha512(
            f"{order_id}{status_code}{gross_amount}{settings.midtrans_server_key.strip()}".encode("utf-8")
        ).hexdigest()
        if signature_key != expected:
            raise HTTPException(403, "Signature Midtrans tidak valid")

    payment = session.scalar(select(Payment).where(Payment.order_id == order_id))
    if not payment:
        raise HTTPException(404, "Transaksi tidak ditemukan")

    tx_status = str(payload.get("transaction_status", payment.transaction_status))
    pay_type = payload.get("payment_type")
    payment.transaction_status = tx_status
    if pay_type:
        payment.payment_type = str(pay_type)
    if tx_status in ("settlement", "capture") and not payment.paid_at:
        payment.paid_at = datetime.utcnow()

    activate_payment_benefits(payment, session)
    session.commit()
    return {"status": "ok", "order_id": order_id, "transaction_status": tx_status}


@app.post("/api/payments/{order_id}/sync", response_model=PaymentOut, tags=["Payments"])
def sync_payment_status(
    order_id: str = Path(description="Order ID transaksi Midtrans"),
    user: User = Depends(get_current_user),
    session: Session = Depends(get_db),
):
    """Cek status transaksi langsung ke Midtrans API & aktifkan PRO/Sound Pack jika lunas."""
    payment = session.scalar(
        select(Payment).where(Payment.order_id == order_id, Payment.user_id == user.id)
    )
    if not payment:
        raise HTTPException(404, "Transaksi tidak ditemukan")

    if not midtrans_enabled():
        return payment_to_out(payment, session)

    res = midtrans_request(midtrans_status_url(order_id), method="GET")
    tx_status = str(res.get("transaction_status", "")).lower()
    status_code = str(res.get("status_code", ""))

    # Jika belum memilih metode pembayaran di Snap, Midtrans mengembalikan 404 (transaction doesn't exist yet)
    if status_code == "404" or not tx_status:
        return payment_to_out(payment, session)

    payment.transaction_status = tx_status
    if res.get("payment_type"):
        payment.payment_type = str(res.get("payment_type"))
    if tx_status in ("settlement", "capture") and not payment.paid_at:
        payment.paid_at = datetime.utcnow()

    activate_payment_benefits(payment, session)
    session.commit()
    session.refresh(payment)
    return payment_to_out(payment, session)


@app.get("/api/media/proxy", tags=["System"])
def proxy_r2_media(url: str = Query(..., description="URL publik media dari Cloudflare R2")):
    """Proxy aman khusus file milik bucket Cloudflare R2 (fallback bila ISP/browser memblokir *.r2.dev)."""
    r2_pub = settings.r2_public_url.strip().rstrip("/")
    if not r2_pub or not url.startswith(r2_pub + "/"):
        raise HTTPException(400, "URL media tidak valid.")
    try:
        with httpx.Client(timeout=15.0) as client:
            resp = client.get(url)
            if resp.status_code != 200:
                raise HTTPException(resp.status_code, "Gagal memuat media dari R2.")
            ctype = resp.headers.get("content-type", "application/octet-stream")
            return Response(
                content=resp.content,
                media_type=ctype,
                headers={"Cache-Control": "public, max-age=86400"},
            )
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(502, f"Gagal memuat media R2: {exc}")


@app.get("/api/payments/qr-proxy", tags=["Payments"])
def proxy_midtrans_qr(url: str = Query(..., description="URL gambar QR resmi dari Midtrans")):
    """Proxy gambar QR Midtrans agar tampil mulus di Flutter Web & Mobile tanpa kendala CORS."""
    if not (
        url.startswith("https://api.sandbox.midtrans.com/")
        or url.startswith("https://api.midtrans.com/")
    ):
        raise HTTPException(400, "URL QR tidak valid")
    try:
        with httpx.Client(timeout=15.0) as client:
            resp = client.get(url, headers={"Accept": "image/png,image/*"})
            if resp.status_code != 200:
                raise HTTPException(502, f"Gagal memuat gambar QR (HTTP {resp.status_code})")
            ctype = resp.headers.get("content-type", "image/png")
            return Response(content=resp.content, media_type=ctype)
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(502, f"Gagal memuat gambar QR: {e}")


@app.get("/api/payments/{payment_id}", response_model=PaymentOut, tags=["Payments"])
def get_payment(
    payment_id: str = Path(description="ID transaksi"),
    user: User = Depends(get_current_user),
    session: Session = Depends(get_db),
):
    """Detail satu transaksi."""
    p = session.scalar(
        select(Payment).where(Payment.id == payment_id, Payment.user_id == user.id)
    )
    if not p:
        raise HTTPException(404, "Transaksi tidak ditemukan")
    return payment_to_out(p, session)


# ---------------------------------------------------------------------------
# AI Quota & Scan
# ---------------------------------------------------------------------------

@app.get("/api/ai/quota", response_model=AiQuotaOut, tags=["AI"])
def ai_quota(
    user: User = Depends(get_current_user),
    session: Session = Depends(get_db),
):
    """Kuota harian AI pengguna."""
    sub = get_active_subscription(user, session)
    free_limit = get_free_limit(session)
    usage = get_today_usage(user, session)
    session.commit()

    if sub:
        return AiQuotaOut(
            is_pro=True,
            free_limit_minutes=free_limit,
            used_today_minutes=usage.duration_minutes,
            remaining_minutes=None,
        )
    remaining = max(0, free_limit - usage.duration_minutes)
    return AiQuotaOut(
        is_pro=False,
        free_limit_minutes=free_limit,
        used_today_minutes=usage.duration_minutes,
        remaining_minutes=remaining,
    )


@app.post("/api/ai/scan", response_model=AiScanOut, tags=["AI"])
def ai_scan(
    data: AiScanIn,
    user: User = Depends(get_current_user),
    session: Session = Depends(get_db),
):
    """Catat hasil scan AI dan perbarui kuota harian."""
    sub = get_active_subscription(user, session)
    free_limit = get_free_limit(session)
    usage = get_today_usage(user, session)

    added_minutes = max(1, round(data.duration_seconds / 60))
    if not sub:
        if usage.duration_minutes >= free_limit:
            raise HTTPException(403, "Kuota AI harian habis. Upgrade ke PRO untuk scan tanpa batas.")

    usage.duration_minutes = min(usage.duration_minutes + added_minutes, free_limit if not sub else 9999)
    session.flush()

    scene = session.scalar(select(SceneClass).where(SceneClass.code == data.scene_code, SceneClass.is_active == True))
    if not scene:
        raise HTTPException(404, f"Kode suasana '{data.scene_code}' tidak dikenal")

    session.commit()
    session.refresh(usage)

    remaining = None if sub else max(0, free_limit - usage.duration_minutes)
    return AiScanOut(
        scene_code=scene.code,
        scene_name=scene.name,
        audio_path=scene.default_audio_path,
        quota=AiQuotaOut(
            is_pro=bool(sub),
            free_limit_minutes=free_limit,
            used_today_minutes=usage.duration_minutes,
            remaining_minutes=remaining,
        ),
    )


# ---------------------------------------------------------------------------
# Scene Classes
# ---------------------------------------------------------------------------

@app.get("/api/scenes", response_model=List[SceneClassOut], tags=["Scenes"])
def list_scenes(session: Session = Depends(get_db)):
    """Daftar kelas suasana/cuaca yang dikenali model AI."""
    return list(session.scalars(select(SceneClass).where(SceneClass.is_active == True).order_by(SceneClass.code)))


# ---------------------------------------------------------------------------
# App Settings
# ---------------------------------------------------------------------------

@app.get("/api/settings", response_model=List[AppSettingOut], tags=["Settings"])
def list_settings(session: Session = Depends(get_db)):
    """Konfigurasi global aplikasi."""
    return list(session.scalars(select(AppSetting).order_by(AppSetting.key)))


@app.get("/api/settings/{key}", response_model=AppSettingOut, tags=["Settings"])
def get_setting(key: str = Path(description="Kunci pengaturan"), session: Session = Depends(get_db)):
    setting = session.get(AppSetting, key)
    if not setting:
        raise HTTPException(404, f"Pengaturan '{key}' tidak ditemukan")
    return setting


# ---------------------------------------------------------------------------
# Admin Panel Router, Uploaded Audio Static Files, & Standalone Web Admin UI
# ---------------------------------------------------------------------------

from pathlib import Path as _Path

_BACKEND_DIR = _Path(__file__).resolve().parent.parent
_PROJECT_DIR = _BACKEND_DIR.parent
_UPLOADS_DIR = _BACKEND_DIR / "uploads"
_ASSETS_AUDIO_DIR = _PROJECT_DIR / "assets" / "audio"
_ADMIN_WEB_DIR = _PROJECT_DIR / "admin_web"
_IS_WORKERS = os.getenv("CLOUDFLARE_WORKERS", "").lower() == "true"

if not _IS_WORKERS:
    try:
        _UPLOADS_DIR.mkdir(parents=True, exist_ok=True)
    except OSError:
        pass

admin_router = build_admin_router(
    get_db=get_db,
    get_current_user=get_current_user,
    make_token=make_token,
    verify_password=verify_password,
    log_activity=log_activity,
    sync_all_packs_to_manifest=sync_all_packs_to_manifest,
    User=User,
    SoundPack=SoundPack,
    UserSoundPack=UserSoundPack,
    SceneClass=SceneClass,
    SubscriptionPlan=SubscriptionPlan,
    Subscription=Subscription,
    Payment=Payment,
    ActivityLog=ActivityLog,
    UserOut=UserOut,
)
app.include_router(admin_router)
if not _IS_WORKERS and _UPLOADS_DIR.is_dir():
    app.mount("/uploads", StaticFiles(directory=str(_UPLOADS_DIR)), name="uploads")
if not _IS_WORKERS and _ASSETS_AUDIO_DIR.is_dir():
    app.mount("/assets/audio", StaticFiles(directory=str(_ASSETS_AUDIO_DIR)), name="assets_audio")
if not _IS_WORKERS and _ADMIN_WEB_DIR.is_dir():
    app.mount("/admin", StaticFiles(directory=str(_ADMIN_WEB_DIR), html=True), name="admin_web")
