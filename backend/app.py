"""
AudiCo Backend API  —  FastAPI + SQLAlchemy + MySQL
Semua endpoint yang dibutuhkan oleh aplikasi Flutter AudiCo sesuai SRS.
Kompatibel penuh dengan Python 3.10 s/d 3.14+.
"""

import os
from datetime import date, datetime, timedelta, timezone
from typing import Generator, List, Optional
from uuid import uuid4

from dotenv import load_dotenv
from fastapi import Body, Depends, FastAPI, HTTPException, Path, Query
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
)
from sqlalchemy.orm import declarative_base, sessionmaker, Session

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
    password_hash = Column(String(255), nullable=False)
    created_at = Column(DateTime, default=datetime.utcnow, nullable=False)
    updated_at = Column(DateTime, default=datetime.utcnow, onupdate=datetime.utcnow, nullable=False)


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
    created_at: datetime


class AuthIn(BaseModel):
    email: EmailStr
    password: str = Field(min_length=8, max_length=128)


class RegisterIn(AuthIn):
    name: str = Field(min_length=1, max_length=100)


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
    payment_method: str = Field(default="QRIS", max_length=50)


class PaymentOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: str
    order_id: str
    gross_amount: int
    payment_type: Optional[str] = None
    transaction_status: str
    paid_at: Optional[datetime] = None
    created_at: datetime
    title: Optional[str] = None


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
    payment_method: str = Field(default="QRIS", max_length=50)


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

def verify_password(plain_password: str, hashed_password: str) -> bool:
    try:
        pwd_bytes = plain_password.encode('utf-8')[:72]
        return bcrypt.checkpw(pwd_bytes, hashed_password.encode('utf-8'))
    except Exception:
        return False

app = FastAPI(title="AudiCo API", version="1.0.0", description="Backend REST API aplikasi AudiCo")
app.add_middleware(
    CORSMiddleware,
    allow_origins=[x.strip() for x in settings.cors_origins.split(",")],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)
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
# Health
# ---------------------------------------------------------------------------

@app.get("/health", tags=["System"])
def health():
    return {"status": "ok", "timestamp": datetime.utcnow().isoformat()}


# ---------------------------------------------------------------------------
# Auth
# ---------------------------------------------------------------------------

@app.post("/api/auth/register", response_model=AuthOut, status_code=201, tags=["Auth"])
def register(data: RegisterIn, session: Session = Depends(get_db)):
    """Daftar akun baru."""
    if session.scalar(select(User).where(User.email == data.email.lower())):
        raise HTTPException(409, "Email sudah terdaftar")
    user = User(
        name=data.name.strip(),
        email=data.email.lower(),
        password_hash=hash_password(data.password),
    )
    session.add(user)
    session.commit()
    session.refresh(user)
    return AuthOut(access_token=make_token(user), user=user)


@app.post("/api/auth/login", response_model=AuthOut, tags=["Auth"])
def login(data: AuthIn, session: Session = Depends(get_db)):
    """Login dan dapatkan JWT."""
    user = session.scalar(select(User).where(User.email == data.email.lower()))
    if not user or not verify_password(data.password, user.password_hash):
        raise HTTPException(401, "Email atau password salah")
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
    """Proses upgrade langganan ke PRO."""
    plan = session.get(SubscriptionPlan, data.plan_id)
    if not plan or not plan.is_active:
        raise HTTPException(404, "Paket langganan tidak ditemukan atau tidak aktif")

    now = datetime.utcnow()
    order_id = f"SUB-{str(user.id)[:8].upper()}-{int(now.timestamp())}"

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

    subscription = Subscription(
        id=str(uuid4()),
        user_id=user.id,
        plan_id=plan.id,
        payment_id=payment.id,
        starts_at=now,
        ends_at=now + timedelta(days=plan.duration_days),
    )
    session.add(subscription)
    session.commit()
    session.refresh(payment)
    return payment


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
    order_id = f"SP-{str(pack_id)[:8].upper()}-{str(user.id)[:8].upper()}-{int(now.timestamp())}"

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

    ownership = UserSoundPack(
        id=str(uuid4()),
        user_id=user.id,
        sound_pack_id=pack_id,
        payment_id=payment.id,
        purchased_at=now,
    )
    session.add(ownership)
    session.commit()
    session.refresh(payment)
    return payment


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
    results = []
    for p in payments:
        item_title = "Pembayaran"
        if p.plan_id:
            plan = session.get(SubscriptionPlan, p.plan_id)
            item_title = plan.name if plan else "AudiCo PRO • 1 bulan"
        else:
            usp = session.scalar(select(UserSoundPack).where(UserSoundPack.payment_id == p.id))
            if usp:
                sp = session.get(SoundPack, usp.sound_pack_id)
                if sp:
                    item_title = sp.title
        results.append(
            PaymentOut(
                id=str(p.id),
                order_id=p.order_id,
                gross_amount=p.gross_amount,
                payment_type=p.payment_type,
                transaction_status=p.transaction_status,
                paid_at=p.paid_at,
                created_at=p.created_at,
                title=item_title,
            )
        )
    return results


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
    item_title = "Pembayaran"
    if p.plan_id:
        plan = session.get(SubscriptionPlan, p.plan_id)
        item_title = plan.name if plan else "AudiCo PRO • 1 bulan"
    else:
        usp = session.scalar(select(UserSoundPack).where(UserSoundPack.payment_id == p.id))
        if usp:
            sp = session.get(SoundPack, usp.sound_pack_id)
            if sp:
                item_title = sp.title
    return PaymentOut(
        id=str(p.id),
        order_id=p.order_id,
        gross_amount=p.gross_amount,
        payment_type=p.payment_type,
        transaction_status=p.transaction_status,
        paid_at=p.paid_at,
        created_at=p.created_at,
        title=item_title,
    )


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
