"""
Admin Panel REST API Router — AudiCo Backend
Semua endpoint (kecuali /api/admin/login) dilindungi hak akses admin (`is_admin == True`)
dan mencatat setiap aksi administratif ke tabel `activity_logs`.
"""

import os
import re
from datetime import datetime, timedelta
from pathlib import Path
from typing import Any, Callable, Dict, List, Optional
from uuid import uuid4

from fastapi import APIRouter, Depends, File, Form, HTTPException, Query, UploadFile
from pydantic import BaseModel, EmailStr, Field
from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session

from r2_storage import (
    delete_audio_from_r2,
    guess_audio_content_type,
    r2_is_configured,
    upload_audio_to_r2,
)
from soundpack_manifest import (
    ORIGIN_PACK_ID,
    STANDBY_TRACK,
    remove_pack_from_registry,
    sync_dynamic_pack_to_registry,
)

BACKEND_ROOT = Path(__file__).resolve().parent.parent
UPLOADS_ROOT = BACKEND_ROOT / "uploads" / "soundpacks"
MAX_AUDIO_BYTES = 15 * 1024 * 1024  # 15 MB
ALLOWED_AUDIO_EXTS = {".mp3", ".ogg", ".wav", ".m4a"}
MAX_IMAGE_BYTES = 5 * 1024 * 1024  # 5 MB
ALLOWED_IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".webp"}
IMAGE_CONTENT_TYPES = {
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".webp": "image/webp",
}
VALID_CATEGORIES = {"ambient_setting", "ambient_mood", "sfx"}


def _slugify(value: str) -> str:
    cleaned = re.sub(r"[^a-z0-9]+", "_", value.strip().lower()).strip("_")
    return cleaned[:64] or f"pack_{uuid4().hex[:8]}"


class AdminLoginIn(BaseModel):
    email: EmailStr
    password: str = Field(min_length=6, max_length=128)


class AdminSoundPackIn(BaseModel):
    title: str = Field(min_length=2, max_length=100)
    description: str = Field(default="", max_length=1000)
    genres: List[str] = Field(default_factory=list)
    price: int = Field(ge=0, le=10_000_000)


class AdminSceneClassUpdateIn(BaseModel):
    code: Optional[str] = Field(default=None, min_length=1, max_length=60)
    name: Optional[str] = Field(default=None, min_length=1, max_length=100)
    audio_category: Optional[str] = Field(default=None)
    is_active: Optional[bool] = None


class AdminGrantProIn(BaseModel):
    duration_days: Optional[int] = Field(default=30, ge=1, le=3650)
    ends_at: Optional[datetime] = None


class AdminGrantPackIn(BaseModel):
    sound_pack_id: str


class AdminRenameUserIn(BaseModel):
    name: str = Field(min_length=1, max_length=100)


def build_admin_router(
    *,
    get_db: Callable,
    get_current_user: Callable,
    make_token: Callable,
    verify_password: Callable,
    log_activity: Callable,
    sync_all_packs_to_manifest: Callable,
    User: Any,
    SoundPack: Any,
    UserSoundPack: Any,
    SceneClass: Any,
    SubscriptionPlan: Any,
    Subscription: Any,
    Payment: Any,
    ActivityLog: Any,
    UserOut: Any,
) -> APIRouter:
    router = APIRouter(prefix="/api/admin", tags=["Admin Panel"])

    def get_current_admin(user=Depends(get_current_user)):
        if not getattr(user, "is_admin", False):
            raise HTTPException(
                status_code=403,
                detail="Akses ditolak. Endpoint ini khusus Administrator AudiCo.",
            )
        return user

    def _serialize_pack(pack, session: Session) -> Dict[str, Any]:
        rows = list(
            session.scalars(
                select(SceneClass)
                .where(SceneClass.sound_pack_id == pack.id)
                .order_by(SceneClass.audio_category, SceneClass.code)
            )
        )
        grouped: Dict[str, List[Dict[str, Any]]] = {
            "ambient_setting": [],
            "ambient_mood": [],
            "sfx": [],
        }
        for sc in rows:
            cat = sc.audio_category if sc.audio_category in grouped else "ambient_setting"
            raw_path = (sc.default_audio_path or "").strip()
            if raw_path.startswith(("https://", "http://")):
                preview_url = raw_path
            elif raw_path.lstrip("/").startswith(("uploads/", "assets/")):
                preview_url = f"/{raw_path.lstrip('/')}"
            else:
                preview_url = ""
            grouped[cat].append(
                {
                    "id": sc.id,
                    "sound_pack_id": sc.sound_pack_id,
                    "audio_category": cat,
                    "code": sc.code,
                    "name": sc.name,
                    "track_name": sc.track_name or sc.code,
                    "default_audio_path": raw_path,
                    "preview_url": preview_url,
                    "is_active": bool(sc.is_active),
                }
            )
        genres_list = [g.strip() for g in (pack.genres or "").split(",") if g.strip()]
        raw_cover = (getattr(pack, "cover_image_url", None) or "").strip()
        if raw_cover.startswith(("https://", "http://")):
            cover_url = raw_cover
        elif raw_cover.lstrip("/").startswith("uploads/"):
            cover_url = f"/{raw_cover.lstrip('/')}"
        else:
            cover_url = ""
        return {
            "id": pack.id,
            "slug": pack.slug or _slugify(pack.title),
            "title": pack.title,
            "description": pack.description or "",
            "genres": genres_list,
            "price": int(pack.price),
            "is_origin": bool(pack.is_origin),
            "asset_dir": pack.asset_dir or "",
            "cover_image_url": cover_url,
            "created_at": pack.created_at.isoformat() if pack.created_at else None,
            "total_tracks": len(rows),
            "tracks": grouped,
        }

    # -------------------------------------------------------------------------
    # 1. Admin Auth & Dashboard Stats
    # -------------------------------------------------------------------------

    @router.post("/login")
    def admin_login(data: AdminLoginIn, session: Session = Depends(get_db)):
        email = data.email.strip().lower()
        user = session.scalar(select(User).where(User.email == email))
        if not user or not verify_password(data.password, user.password_hash):
            raise HTTPException(status_code=401, detail="Email atau kata sandi admin salah.")
        if not user.is_admin:
            raise HTTPException(status_code=403, detail="Akun ini tidak memiliki hak akses Administrator.")

        log_activity(
            session,
            actor_type="admin",
            actor_id=user.id,
            action="admin.login",
            details=f"Admin {user.email} berhasil login ke Admin Panel.",
        )
        session.commit()
        return {
            "access_token": make_token(user),
            "token_type": "bearer",
            "user": UserOut.model_validate(user).model_dump(mode="json"),
        }

    @router.get("/stats")
    def admin_stats(admin=Depends(get_current_admin), session: Session = Depends(get_db)):
        now = datetime.utcnow()
        total_users = session.scalar(select(func.count(User.id))) or 0
        active_pro_users = (
            session.scalar(
                select(func.count(func.distinct(Subscription.user_id))).where(
                    Subscription.ends_at > now
                )
            )
            or 0
        )
        total_soundpacks = session.scalar(select(func.count(SoundPack.id))) or 0
        total_tracks = session.scalar(select(func.count(SceneClass.id))) or 0
        total_logs = session.scalar(select(func.count(ActivityLog.id))) or 0
        return {
            "total_users": int(total_users),
            "active_pro_users": int(active_pro_users),
            "total_soundpacks": int(total_soundpacks),
            "total_tracks": int(total_tracks),
            "total_logs": int(total_logs),
        }

    # -------------------------------------------------------------------------
    # 2. Manajemen Soundpack & Scene Classes (3 Kategori Audio)
    # -------------------------------------------------------------------------

    @router.get("/soundpacks")
    def list_admin_soundpacks(admin=Depends(get_current_admin), session: Session = Depends(get_db)):
        packs = list(
            session.scalars(
                select(SoundPack).order_by(SoundPack.is_origin.desc(), SoundPack.created_at.asc())
            )
        )
        return [_serialize_pack(p, session) for p in packs]

    @router.post("/soundpacks", status_code=201)
    def create_soundpack(
        data: AdminSoundPackIn,
        admin=Depends(get_current_admin),
        session: Session = Depends(get_db),
    ):
        title = data.title.strip()
        if session.scalar(select(SoundPack).where(func.lower(SoundPack.title) == title.lower())):
            raise HTTPException(409, f"Soundpack dengan nama '{title}' sudah ada.")

        base_slug = _slugify(title)
        slug = base_slug
        suffix = 2
        while session.scalar(select(SoundPack).where(SoundPack.slug == slug)):
            slug = f"{base_slug}_{suffix}"
            suffix += 1

        asset_dir = f"uploads/soundpacks/{slug}"
        (BACKEND_ROOT / asset_dir).mkdir(parents=True, exist_ok=True)

        pack = SoundPack(
            id=str(uuid4()),
            slug=slug,
            title=title,
            description=data.description.strip(),
            genres=", ".join(g.strip() for g in data.genres if g.strip()),
            price=int(data.price),
            is_origin=False,
            is_premium_only=False,
            asset_dir=asset_dir,
        )
        session.add(pack)
        log_activity(
            session,
            actor_type="admin",
            actor_id=admin.id,
            action="admin.pack.create",
            details=f"Menambahkan soundpack baru '{title}' (slug={slug}, harga=Rp{pack.price}).",
        )
        session.commit()
        session.refresh(pack)
        sync_all_packs_to_manifest(session)
        return _serialize_pack(pack, session)

    @router.put("/soundpacks/{pack_id}")
    def update_soundpack(
        pack_id: str,
        data: AdminSoundPackIn,
        admin=Depends(get_current_admin),
        session: Session = Depends(get_db),
    ):
        pack = session.get(SoundPack, pack_id)
        if not pack:
            raise HTTPException(404, "Soundpack tidak ditemukan.")

        new_title = data.title.strip()
        dup = session.scalar(
            select(SoundPack).where(
                func.lower(SoundPack.title) == new_title.lower(),
                SoundPack.id != pack.id,
            )
        )
        if dup:
            raise HTTPException(409, f"Nama soundpack '{new_title}' sudah digunakan.")

        pack.title = new_title
        pack.description = data.description.strip()
        pack.genres = ", ".join(g.strip() for g in data.genres if g.strip())
        pack.price = 0 if pack.is_origin else int(data.price)

        log_activity(
            session,
            actor_type="admin",
            actor_id=admin.id,
            action="admin.pack.update",
            details=f"Memperbarui soundpack '{pack.title}' (harga=Rp{pack.price}).",
        )
        session.commit()
        session.refresh(pack)
        sync_all_packs_to_manifest(session)
        return _serialize_pack(pack, session)

    @router.delete("/soundpacks/{pack_id}")
    def delete_soundpack(
        pack_id: str,
        admin=Depends(get_current_admin),
        session: Session = Depends(get_db),
    ):
        pack = session.get(SoundPack, pack_id)
        if not pack:
            raise HTTPException(404, "Soundpack tidak ditemukan.")
        if pack.is_origin or (pack.slug or "").lower() == ORIGIN_PACK_ID or pack.title.lower() == "origin":
            raise HTTPException(400, "Soundpack Original bawaan tidak dapat dihapus.")

        title = pack.title
        slug = pack.slug or ""
        audio_paths_to_clean: List[str] = []
        if getattr(pack, "cover_image_url", None):
            audio_paths_to_clean.append(str(pack.cover_image_url))

        # Hapus relasi kepemilikan & scene_classes terkait
        for usp in session.scalars(select(UserSoundPack).where(UserSoundPack.sound_pack_id == pack.id)):
            session.delete(usp)
        for sc in session.scalars(select(SceneClass).where(SceneClass.sound_pack_id == pack.id)):
            if sc.default_audio_path:
                audio_paths_to_clean.append(str(sc.default_audio_path))
            session.delete(sc)
        session.delete(pack)

        log_activity(
            session,
            actor_type="admin",
            actor_id=admin.id,
            action="admin.pack.delete",
            details=f"Menghapus soundpack '{title}' (id={pack_id}).",
        )
        session.commit()

        # Bersihkan file audio lama di Cloudflare R2 agar tidak ada file yatim
        for old_path in audio_paths_to_clean:
            delete_audio_from_r2(old_path)

        remove_pack_from_registry(slug)
        sync_all_packs_to_manifest(session)
        return {"message": f"Soundpack '{title}' berhasil dihapus."}

    @router.post("/soundpacks/{pack_id}/cover")
    async def upload_soundpack_cover(
        pack_id: str,
        file: UploadFile = File(...),
        admin=Depends(get_current_admin),
        session: Session = Depends(get_db),
    ):
        """Upload atau ganti gambar cover/thumbnail soundpack langsung ke Cloudflare R2."""
        pack = session.get(SoundPack, pack_id)
        if not pack:
            raise HTTPException(404, "Soundpack tidak ditemukan.")

        orig_name = file.filename or "cover.png"
        ext = Path(orig_name).suffix.lower()
        if ext not in ALLOWED_IMAGE_EXTS:
            raise HTTPException(
                400,
                f"Format gambar tidak didukung ({ext or 'kosong'}). Gunakan .png, .jpg, .jpeg, atau .webp.",
            )

        data_bytes = await file.read(MAX_IMAGE_BYTES + 1)
        await file.close()
        if not data_bytes:
            raise HTTPException(400, "File gambar kosong.")
        if len(data_bytes) > MAX_IMAGE_BYTES:
            raise HTTPException(413, "Ukuran gambar maksimal 5 MB.")

        slug = pack.slug or _slugify(pack.title)
        filename = f"cover_{uuid4().hex[:8]}{ext}"
        content_type = file.content_type or IMAGE_CONTENT_TYPES.get(ext, "image/png")

        if r2_is_configured():
            object_key = f"soundpacks/{slug}/covers/{filename}"
            try:
                stored_url = upload_audio_to_r2(
                    object_key=object_key,
                    data_bytes=data_bytes,
                    content_type=content_type,
                )
            except RuntimeError as exc:
                raise HTTPException(502, str(exc))
        elif os.getenv("CLOUDFLARE_WORKERS", "").lower() == "true":
            raise HTTPException(500, "Cloudflare R2 belum dikonfigurasi untuk upload gambar cover.")
        else:
            dest_dir = UPLOADS_ROOT / slug / "covers"
            dest_dir.mkdir(parents=True, exist_ok=True)
            (dest_dir / filename).write_bytes(data_bytes)
            stored_url = f"uploads/soundpacks/{slug}/covers/{filename}"

        old_cover = getattr(pack, "cover_image_url", None)
        pack.cover_image_url = stored_url

        log_activity(
            session,
            actor_type="admin",
            actor_id=admin.id,
            action="admin.pack.cover_upload",
            details=f"Upload gambar cover soundpack '{pack.title}' -> {stored_url}.",
        )
        session.commit()
        if old_cover and old_cover != stored_url:
            delete_audio_from_r2(str(old_cover))
        sync_all_packs_to_manifest(session)
        return _serialize_pack(pack, session)

    @router.post("/soundpacks/{pack_id}/tracks", status_code=201)
    async def upload_soundpack_track(
        pack_id: str,
        audio_category: str = Form(..., description="ambient_setting | ambient_mood | sfx"),
        code: str = Form(..., description="Kode scene class / trigger AI, mis. neon_alley"),
        name: str = Form(..., description="Label deskriptif bahasa Indonesia"),
        file: UploadFile = File(...),
        admin=Depends(get_current_admin),
        session: Session = Depends(get_db),
    ):
        pack = session.get(SoundPack, pack_id)
        if not pack:
            raise HTTPException(404, "Soundpack tidak ditemukan.")

        cat = audio_category.strip().lower()
        if cat not in VALID_CATEGORIES:
            raise HTTPException(400, "Kategori audio harus 'ambient_setting', 'ambient_mood', atau 'sfx'.")

        clean_code = _slugify(code)
        clean_name = name.strip() or clean_code
        orig_name = file.filename or f"{clean_code}.mp3"
        ext = Path(orig_name).suffix.lower() or ".mp3"
        if ext not in ALLOWED_AUDIO_EXTS:
            raise HTTPException(400, f"Format audio tidak didukung ({ext}). Gunakan .mp3, .ogg, .wav, atau .m4a.")

        data_bytes = await file.read(MAX_AUDIO_BYTES + 1)
        await file.close()
        if not data_bytes:
            raise HTTPException(400, "File audio kosong.")
        if len(data_bytes) > MAX_AUDIO_BYTES:
            raise HTTPException(413, "Ukuran file audio maksimal 15 MB.")

        slug = pack.slug or _slugify(pack.title)
        safe_stem = re.sub(r"[^A-Za-z0-9_\-]+", "_", Path(orig_name).stem).strip("_") or clean_code
        filename = f"{safe_stem}{ext}"

        if r2_is_configured():
            # Upload langsung ke Cloudflare R2 -> simpan URL publik ({R2_PUBLIC_URL}/{object_key})
            object_key = f"soundpacks/{slug}/{cat}/{filename}"
            try:
                stored_audio_path = upload_audio_to_r2(
                    object_key=object_key,
                    data_bytes=data_bytes,
                    content_type=file.content_type or guess_audio_content_type(filename),
                )
            except RuntimeError as exc:
                raise HTTPException(502, str(exc))
        elif os.getenv("CLOUDFLARE_WORKERS", "").lower() == "true":
            raise HTTPException(
                500,
                "Cloudflare R2 belum dikonfigurasi (R2_ACCOUNT_ID, R2_ACCESS_KEY_ID, "
                "R2_SECRET_ACCESS_KEY, R2_BUCKET_NAME, R2_PUBLIC_URL).",
            )
        else:
            # Fallback penyimpanan lokal khusus pengembangan di laptop (non-Workers)
            dest_dir = UPLOADS_ROOT / slug
            dest_dir.mkdir(parents=True, exist_ok=True)
            dest_file = dest_dir / filename
            dest_file.write_bytes(data_bytes)
            stored_audio_path = f"uploads/soundpacks/{slug}/{filename}"

        existing = session.scalar(
            select(SceneClass).where(
                SceneClass.sound_pack_id == pack.id,
                SceneClass.audio_category == cat,
                SceneClass.code == clean_code,
            )
        )
        old_audio_path: Optional[str] = None
        if existing:
            if existing.default_audio_path and existing.default_audio_path != stored_audio_path:
                old_audio_path = str(existing.default_audio_path)
            existing.name = clean_name
            existing.track_name = safe_stem
            existing.default_audio_path = stored_audio_path
            existing.is_active = True
        else:
            session.add(
                SceneClass(
                    id=str(uuid4()),
                    sound_pack_id=pack.id,
                    audio_category=cat,
                    code=clean_code,
                    name=clean_name,
                    track_name=safe_stem,
                    default_audio_path=stored_audio_path,
                    is_active=True,
                )
            )

        log_activity(
            session,
            actor_type="admin",
            actor_id=admin.id,
            action="admin.track.upload",
            details=f"Upload audio '{filename}' ({cat}) kode '{clean_code}' ke pack '{pack.title}' -> {stored_audio_path}.",
        )
        session.commit()
        if old_audio_path:
            delete_audio_from_r2(old_audio_path)
        sync_all_packs_to_manifest(session)
        return _serialize_pack(pack, session)

    @router.put("/scene-classes/{scene_id}")
    def update_scene_class(
        scene_id: str,
        data: AdminSceneClassUpdateIn,
        admin=Depends(get_current_admin),
        session: Session = Depends(get_db),
    ):
        sc = session.get(SceneClass, scene_id)
        if not sc:
            raise HTTPException(404, "Scene class / track tidak ditemukan.")

        if data.audio_category is not None:
            cat = data.audio_category.strip().lower()
            if cat not in VALID_CATEGORIES:
                raise HTTPException(400, "Kategori audio tidak valid.")
            sc.audio_category = cat
        if data.code is not None:
            sc.code = _slugify(data.code)
        if data.name is not None:
            sc.name = data.name.strip()
        if data.is_active is not None:
            sc.is_active = data.is_active

        log_activity(
            session,
            actor_type="admin",
            actor_id=admin.id,
            action="admin.scene.update",
            details=f"Memperbarui scene class '{sc.code}' ({sc.audio_category}, active={sc.is_active}).",
        )
        session.commit()
        sync_all_packs_to_manifest(session)
        return {
            "id": sc.id,
            "code": sc.code,
            "name": sc.name,
            "audio_category": sc.audio_category,
            "is_active": sc.is_active,
        }

    @router.delete("/scene-classes/{scene_id}")
    def delete_scene_class(
        scene_id: str,
        admin=Depends(get_current_admin),
        session: Session = Depends(get_db),
    ):
        sc = session.get(SceneClass, scene_id)
        if not sc:
            raise HTTPException(404, "Scene class / track tidak ditemukan.")
        if sc.track_name == STANDBY_TRACK:
            raise HTTPException(400, "Audio standby utama (Chill_Standby_Neutral) tidak dapat dihapus.")

        code = sc.code
        old_audio_path = str(sc.default_audio_path or "")
        session.delete(sc)
        log_activity(
            session,
            actor_type="admin",
            actor_id=admin.id,
            action="admin.scene.delete",
            details=f"Menghapus scene class/track '{code}' (id={scene_id}).",
        )
        session.commit()
        if old_audio_path:
            delete_audio_from_r2(old_audio_path)
        sync_all_packs_to_manifest(session)
        return {"message": f"Track '{code}' berhasil dihapus."}

    # -------------------------------------------------------------------------
    # 3. Manajemen Akun, Status PRO & Entitlement Soundpack
    # -------------------------------------------------------------------------

    def _serialize_user_detail(u, session: Session) -> Dict[str, Any]:
        now = datetime.utcnow()
        sub = session.scalar(
            select(Subscription)
            .where(Subscription.user_id == u.id, Subscription.ends_at > now)
            .order_by(Subscription.ends_at.desc())
        )
        owned_rows = session.execute(
            select(UserSoundPack, SoundPack)
            .join(SoundPack, SoundPack.id == UserSoundPack.sound_pack_id)
            .where(UserSoundPack.user_id == u.id)
            .order_by(UserSoundPack.purchased_at.desc())
        ).all()
        pay_count = (
            session.scalar(select(func.count(Payment.id)).where(Payment.user_id == u.id)) or 0
        )
        return {
            "user_id": str(u.id),
            "name": u.name,
            "email": u.email,
            "is_admin": bool(u.is_admin),
            "is_email_verified": bool(u.is_email_verified),
            "is_google_linked": bool(u.google_sub),
            "has_password": bool(u.password_hash),
            "auth_provider": u.auth_provider,
            "is_pro": sub is not None,
            "pro_ends_at": sub.ends_at.isoformat() if sub else None,
            "owned_soundpacks": [
                {
                    "sound_pack_id": sp.id,
                    "title": sp.title,
                    "purchased_at": usp.purchased_at.isoformat() if usp.purchased_at else None,
                }
                for usp, sp in owned_rows
            ],
            "payment_count": int(pay_count),
            "created_at": u.created_at.isoformat() if u.created_at else None,
        }

    @router.get("/users")
    def search_admin_users(
        q: Optional[str] = Query(default=None, description="Cari berdasarkan UID 7 digit, email, atau nama"),
        limit: int = Query(default=50, ge=1, le=200),
        admin=Depends(get_current_admin),
        session: Session = Depends(get_db),
    ):
        stmt = select(User).order_by(User.created_at.desc())
        if q and q.strip():
            term = q.strip()
            like = f"%{term}%"
            stmt = stmt.where(
                or_(User.id == term, User.id.ilike(like), User.email.ilike(like), User.name.ilike(like))
            )
        users = list(session.scalars(stmt.limit(limit)))
        return [_serialize_user_detail(u, session) for u in users]

    @router.delete("/users/{user_id}")
    def admin_delete_user(
        user_id: str,
        admin=Depends(get_current_admin),
        session: Session = Depends(get_db),
    ):
        if str(admin.id) == str(user_id):
            raise HTTPException(400, "Admin tidak dapat menghapus akunnya sendiri.")
        target = session.get(User, user_id)
        if not target:
            raise HTTPException(404, "Akun pengguna tidak ditemukan.")

        target_email = target.email
        target_name = target.name
        session.delete(target)
        log_activity(
            session,
            actor_type="admin",
            actor_id=admin.id,
            target_user_id=user_id,
            action="admin.user.delete",
            details=f"Menghapus akun user UID {user_id} ({target_name} / {target_email}).",
        )
        session.commit()
        return {"message": f"Akun {target_email} (UID {user_id}) beserta data relasinya berhasil dihapus."}

    @router.put("/users/{user_id}/name")
    def admin_rename_user(
        user_id: str,
        data: AdminRenameUserIn,
        admin=Depends(get_current_admin),
        session: Session = Depends(get_db),
    ):
        """Ubah nama tampilan pengguna berdasarkan UID (user_id 7 digit)."""
        clean_uid = user_id.strip()
        target = session.get(User, clean_uid)
        if not target:
            raise HTTPException(404, f"Akun pengguna dengan UID '{clean_uid}' tidak ditemukan.")
        new_name = data.name.strip()
        if not new_name:
            raise HTTPException(400, "Nama baru tidak boleh kosong.")
        old_name = target.name
        target.name = new_name
        log_activity(
            session,
            actor_type="admin",
            actor_id=admin.id,
            target_user_id=clean_uid,
            action="admin.user.rename",
            details=f"Mengubah nama user UID {clean_uid} dari '{old_name}' menjadi '{new_name}'.",
        )
        session.commit()
        session.refresh(target)
        return _serialize_user_detail(target, session)

    @router.post("/users/{user_id}/pro")
    def admin_grant_pro(
        user_id: str,
        data: AdminGrantProIn,
        admin=Depends(get_current_admin),
        session: Session = Depends(get_db),
    ):
        target = session.get(User, user_id)
        if not target:
            raise HTTPException(404, "Akun pengguna tidak ditemukan.")

        now = datetime.utcnow()
        if data.ends_at is not None:
            ends_at = data.ends_at.replace(tzinfo=None)
            if ends_at <= now:
                raise HTTPException(400, "Tanggal berakhir PRO harus di masa depan.")
        else:
            days = data.duration_days or 30
            ends_at = now + timedelta(days=days)

        plan = session.scalar(select(SubscriptionPlan).where(SubscriptionPlan.is_active == True))
        if not plan:
            plan = SubscriptionPlan(
                id=str(uuid4()),
                name="PRO Bulanan",
                duration_days=30,
                price=29000,
                is_active=True,
            )
            session.add(plan)
            session.flush()

        # Jika user sudah punya subscription aktif, perbarui tanggal berakhirnya; jika belum, buat baru
        active_sub = session.scalar(
            select(Subscription)
            .where(Subscription.user_id == target.id, Subscription.ends_at > now)
            .order_by(Subscription.ends_at.desc())
        )
        if active_sub:
            active_sub.ends_at = ends_at
        else:
            grant_payment = Payment(
                id=str(uuid4()),
                user_id=target.id,
                plan_id=plan.id,
                order_id=f"ADMIN-PRO-{str(target.id)[:8].upper()}-{int(now.timestamp())}-{uuid4().hex[:4]}",
                gross_amount=0,
                payment_type="admin_grant",
                transaction_status="settlement",
                paid_at=now,
            )
            session.add(grant_payment)
            session.flush()
            session.add(
                Subscription(
                    id=str(uuid4()),
                    user_id=target.id,
                    plan_id=plan.id,
                    payment_id=grant_payment.id,
                    starts_at=now,
                    ends_at=ends_at,
                )
            )

        log_activity(
            session,
            actor_type="admin",
            actor_id=admin.id,
            target_user_id=target.id,
            action="admin.pro.grant",
            details=f"Mengaktifkan fitur PRO untuk UID {target.id} ({target.email}) hingga {ends_at.isoformat()}.",
        )
        session.commit()
        return _serialize_user_detail(target, session)

    @router.delete("/users/{user_id}/pro")
    def admin_revoke_pro(
        user_id: str,
        admin=Depends(get_current_admin),
        session: Session = Depends(get_db),
    ):
        target = session.get(User, user_id)
        if not target:
            raise HTTPException(404, "Akun pengguna tidak ditemukan.")

        now = datetime.utcnow()
        active_subs = list(
            session.scalars(
                select(Subscription).where(
                    Subscription.user_id == target.id,
                    Subscription.ends_at > now,
                )
            )
        )
        for sub in active_subs:
            sub.ends_at = now - timedelta(seconds=1)

        log_activity(
            session,
            actor_type="admin",
            actor_id=admin.id,
            target_user_id=target.id,
            action="admin.pro.revoke",
            details=f"Mencabut status PRO untuk UID {target.id} ({target.email}).",
        )
        session.commit()
        return _serialize_user_detail(target, session)

    @router.post("/users/{user_id}/soundpacks")
    def admin_grant_soundpack(
        user_id: str,
        data: AdminGrantPackIn,
        admin=Depends(get_current_admin),
        session: Session = Depends(get_db),
    ):
        target = session.get(User, user_id)
        if not target:
            raise HTTPException(404, "Akun pengguna tidak ditemukan.")
        pack = session.get(SoundPack, data.sound_pack_id)
        if not pack:
            raise HTTPException(404, "Soundpack tidak ditemukan.")
        if pack.is_origin:
            raise HTTPException(400, "Soundpack Original sudah otomatis dimiliki semua user.")

        existing = session.scalar(
            select(UserSoundPack).where(
                UserSoundPack.user_id == target.id,
                UserSoundPack.sound_pack_id == pack.id,
            )
        )
        if not existing:
            session.add(
                UserSoundPack(
                    id=str(uuid4()),
                    user_id=target.id,
                    sound_pack_id=pack.id,
                    payment_id=None,
                    purchased_at=datetime.utcnow(),
                )
            )
            log_activity(
                session,
                actor_type="admin",
                actor_id=admin.id,
                target_user_id=target.id,
                action="admin.pack.grant",
                details=f"Memberikan soundpack '{pack.title}' ke UID {target.id} ({target.email}).",
            )
            session.commit()
        return _serialize_user_detail(target, session)

    @router.delete("/users/{user_id}/soundpacks/{sound_pack_id}")
    def admin_revoke_soundpack(
        user_id: str,
        sound_pack_id: str,
        admin=Depends(get_current_admin),
        session: Session = Depends(get_db),
    ):
        target = session.get(User, user_id)
        if not target:
            raise HTTPException(404, "Akun pengguna tidak ditemukan.")
        usp = session.scalar(
            select(UserSoundPack).where(
                UserSoundPack.user_id == target.id,
                UserSoundPack.sound_pack_id == sound_pack_id,
            )
        )
        if usp:
            pack = session.get(SoundPack, sound_pack_id)
            pack_title = pack.title if pack else sound_pack_id
            session.delete(usp)
            log_activity(
                session,
                actor_type="admin",
                actor_id=admin.id,
                target_user_id=target.id,
                action="admin.pack.revoke",
                details=f"Mencabut soundpack '{pack_title}' dari UID {target.id} ({target.email}).",
            )
            session.commit()
        return _serialize_user_detail(target, session)

    # -------------------------------------------------------------------------
    # 4. Log Aktivitas User & Admin
    # -------------------------------------------------------------------------

    @router.get("/logs")
    def list_activity_logs(
        actor_type: Optional[str] = Query(default=None, description="admin | user"),
        user_id: Optional[str] = Query(default=None, description="Filter UID (actor_id atau target_user_id)"),
        action: Optional[str] = Query(default=None, description="Filter kata kunci aksi"),
        limit: int = Query(default=100, ge=1, le=500),
        admin=Depends(get_current_admin),
        session: Session = Depends(get_db),
    ):
        stmt = select(ActivityLog).order_by(ActivityLog.created_at.desc())
        if actor_type and actor_type.strip().lower() in ("admin", "user"):
            stmt = stmt.where(ActivityLog.actor_type == actor_type.strip().lower())
        if user_id and user_id.strip():
            uid = user_id.strip()
            stmt = stmt.where(
                or_(ActivityLog.actor_id == uid, ActivityLog.target_user_id == uid)
            )
        if action and action.strip():
            stmt = stmt.where(ActivityLog.action.ilike(f"%{action.strip()}%"))
        rows = list(session.scalars(stmt.limit(limit)))
        return [
            {
                "id": r.id,
                "actor_type": r.actor_type,
                "actor_id": r.actor_id,
                "target_user_id": r.target_user_id,
                "action": r.action,
                "details": r.details or "",
                "created_at": r.created_at.isoformat() if r.created_at else None,
            }
            for r in rows
        ]

    return router
