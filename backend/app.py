"""
AudiCo Backend API  —  FastAPI + SQLAlchemy + MySQL
Semua endpoint yang dibutuhkan oleh aplikasi Flutter AudiCo sesuai SRS.
Kompatibel penuh dengan Python 3.10 s/d 3.14+.
"""

import base64
import hashlib
import json
import os
import urllib.error
import urllib.parse
import urllib.request
from datetime import date, datetime, timedelta, timezone
from typing import Any, Dict, Generator, List, Optional
from uuid import uuid4

from dotenv import load_dotenv
from fastapi import Body, Depends, FastAPI, HTTPException, Path, Query, Response
from fastapi.middleware.cors import CORSMiddleware
from fastapi.security import OAuth2PasswordBearer
from jose import JWTError, jwt
import bcrypt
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

from auth_utils import (
    generate_otp_code,
    hash_otp_code,
    parse_google_client_ids,
    send_otp_email,
    verify_google_access_token,
    verify_google_id_token,
    verify_otp_hash,
)
from scanner import router as scanner_router

load_dotenv()

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------

class Settings(BaseSettings):
    db_host: str = os.getenv("DB_HOST", "127.0.0.1")
    db_port: int = int(os.getenv("DB_PORT", "3306"))
    db_name: str = os.getenv("DB_NAME", "audico")
    db_user: str = os.getenv("DB_USER", "root")
    db_password: str = os.getenv("DB_PASSWORD", "")
    jwt_secret: str = os.getenv("JWT_SECRET", "dev-only-change-this")
    jwt_expire_minutes: int = int(os.getenv("JWT_EXPIRE_MINUTES", "1440"))
    cors_origins: str = os.getenv("CORS_ORIGINS", "*")
    midtrans_server_key: str = os.getenv("MIDTRANS_SERVER_KEY", "")
    midtrans_is_production: bool = os.getenv("MIDTRANS_IS_PRODUCTION", "false").lower() == "true"

    # Konfigurasi Email OTP (SMTP) — diambil dari environment variable (.env)
    smtp_host: str = os.getenv("SMTP_HOST", "")
    smtp_port: int = int(os.getenv("SMTP_PORT", "587"))
    smtp_user: str = os.getenv("SMTP_USER", "")
    smtp_password: str = os.getenv("SMTP_PASSWORD", "")
    smtp_from_email: str = os.getenv("SMTP_FROM_EMAIL", "")
    smtp_from_name: str = os.getenv("SMTP_FROM_NAME", "AudiCo")
    smtp_use_tls: bool = os.getenv("SMTP_USE_TLS", "true").lower() == "true"
    otp_expire_minutes: int = int(os.getenv("OTP_EXPIRE_MINUTES", "10"))
    otp_max_attempts: int = int(os.getenv("OTP_MAX_ATTEMPTS", "5"))
    otp_resend_cooldown_seconds: int = int(os.getenv("OTP_RESEND_COOLDOWN_SECONDS", "30"))

    # Konfigurasi Google OAuth — Web Client ID dari Google Cloud Console
    google_client_id: str = os.getenv("GOOGLE_CLIENT_ID", "")


settings = Settings()
DATABASE_URL = (
    f"mysql+pymysql://{settings.db_user}:{settings.db_password}"
    f"@{settings.db_host}:{settings.db_port}/{settings.db_name}?charset=utf8mb4"
)
engine = create_engine(DATABASE_URL, pool_pre_ping=True)
SessionLocal = sessionmaker(bind=engine, autoflush=False)
Base = declarative_base()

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
    google_sub = Column(String(128), unique=True, index=True, nullable=True)
    auth_provider = Column(String(30), default="email", nullable=False)
    avatar_url = Column(String(500), nullable=True)
    created_at = Column(DateTime, default=datetime.utcnow, nullable=False)
    updated_at = Column(DateTime, default=datetime.utcnow, onupdate=datetime.utcnow, nullable=False)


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
    title = Column(String(100), nullable=False)
    price = Column(Integer, nullable=False)
    is_premium_only = Column(Boolean, default=False, nullable=False)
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
    code = Column(String(50), unique=True, nullable=False)
    name = Column(String(100), nullable=False)
    default_audio_path = Column(String(255), nullable=True)
    is_active = Column(Boolean, default=True, nullable=False)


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
    name: str
    email: EmailStr
    is_email_verified: bool = True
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
    email: EmailStr


class ChangePasswordIn(BaseModel):
    old_password: str = Field(min_length=8, max_length=128)
    new_password: str = Field(min_length=8, max_length=128)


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
    # bcrypt maksimal 72 byte
    pwd_bytes = password.encode('utf-8')[:72]
    salt = bcrypt.gensalt()
    return bcrypt.hashpw(pwd_bytes, salt).decode('utf-8')

def verify_password(plain_password: str, hashed_password: Optional[str]) -> bool:
    if not hashed_password:
        return False
    try:
        pwd_bytes = plain_password.encode('utf-8')[:72]
        return bcrypt.checkpw(pwd_bytes, hashed_password.encode('utf-8'))
    except Exception:
        return False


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


app = FastAPI(title="AudiCo API", version="1.0.0", description="Backend REST API aplikasi AudiCo")


@app.on_event("startup")
def _startup_auth_schema():
    ensure_auth_schema()
app.add_middleware(
    CORSMiddleware,
    allow_origins=[x.strip() for x in settings.cors_origins.split(",")],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)
app.include_router(scanner_router)
oauth2 = OAuth2PasswordBearer(tokenUrl="/api/auth/login")


def get_db() -> Generator[Session, None, None]:
    session = SessionLocal()
    try:
        yield session
    finally:
        session.close()


def make_token(user: User) -> str:
    exp = datetime.now(timezone.utc) + timedelta(minutes=settings.jwt_expire_minutes)
    return jwt.encode({"sub": str(user.id), "exp": exp}, settings.jwt_secret, algorithm="HS256")


def get_current_user(
    token: str = Depends(oauth2),
    session: Session = Depends(get_db),
) -> User:
    try:
        payload = jwt.decode(token, settings.jwt_secret, algorithms=["HS256"])
        user_id = payload.get("sub")
    except JWTError:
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
    data_bytes = json.dumps(payload).encode("utf-8") if payload is not None else None
    req = urllib.request.Request(url, data=data_bytes, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=15) as resp:
            return json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        err_body = e.read().decode("utf-8", errors="ignore")
        raise HTTPException(
            status_code=502,
            detail=f"Midtrans API error ({e.code}): {err_body}",
        )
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
                session.add(
                    UserSoundPack(
                        id=str(uuid4()),
                        user_id=payment.user_id,
                        sound_pack_id=pack_id,
                        payment_id=payment.id,
                        purchased_at=now,
                    )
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
            smtp_host=settings.smtp_host,
            smtp_port=settings.smtp_port,
            smtp_user=settings.smtp_user,
            smtp_password=settings.smtp_password,
            smtp_from_email=settings.smtp_from_email,
            smtp_from_name=settings.smtp_from_name,
            smtp_use_tls=settings.smtp_use_tls,
        )
    except RuntimeError as exc:
        raise HTTPException(status_code=502, detail=str(exc))

    msg = (
        f"Kode OTP 6 digit telah dikirim ke {user.email}. Berlaku {expire_minutes} menit."
        if delivery_mode == "smtp"
        else f"Kode OTP 6 digit siap diverifikasi (Mode Dev: SMTP belum diisi, cek terminal backend). Berlaku {expire_minutes} menit."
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
    """Update nama dan email pengguna."""
    duplicate = session.scalar(
        select(User).where(User.email == data.email.lower(), User.id != user.id)
    )
    if duplicate:
        raise HTTPException(409, "Email sudah digunakan akun lain")
    user.name = data.name.strip()
    user.email = data.email.lower()
    session.commit()
    session.refresh(user)
    return user


@app.put("/api/auth/password", tags=["Auth"])
def change_password(
    data: ChangePasswordIn,
    user: User = Depends(get_current_user),
    session: Session = Depends(get_db),
):
    """Ubah password pengguna. Butuh password lama yang benar."""
    if not user.password_hash:
        raise HTTPException(400, "Akun Google tidak memiliki kata sandi email untuk diubah.")
    if not verify_password(data.old_password, user.password_hash):
        raise HTTPException(400, "Password lama tidak cocok")
    if data.old_password == data.new_password:
        raise HTTPException(400, "Password baru harus berbeda dari password lama")
    user.password_hash = hash_password(data.new_password)
    session.commit()
    return {"message": "Password berhasil diubah"}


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
    """Katalog Sound Pack di Marketplace."""
    stmt = select(SoundPack).order_by(SoundPack.created_at.desc())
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
            sound_pack_id=str(usp.id),
            title=sp.title,
            purchased_at=usp.purchased_at,
        )
        for usp, sp in rows
    ]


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


@app.get("/api/payments/qr-proxy", tags=["Payments"])
def proxy_midtrans_qr(url: str = Query(..., description="URL gambar QR resmi dari Midtrans")):
    """Proxy gambar QR Midtrans agar tampil mulus di Flutter Web & Mobile tanpa kendala CORS."""
    if not (
        url.startswith("https://api.sandbox.midtrans.com/")
        or url.startswith("https://api.midtrans.com/")
    ):
        raise HTTPException(400, "URL QR tidak valid")
    try:
        req = urllib.request.Request(url, headers={"Accept": "image/png,image/*"})
        with urllib.request.urlopen(req, timeout=15) as resp:
            content = resp.read()
            ctype = resp.headers.get("Content-Type", "image/png")
            return Response(content=content, media_type=ctype)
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
