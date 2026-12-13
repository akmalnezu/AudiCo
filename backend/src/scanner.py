"""
AI Comic Panel Scanner — AudiCo Backend Module
Menganalisis gambar panel komik secara real-time menggunakan Google Gen AI SDK
(`google-genai`) dengan Structured Output JSON, lalu memetakan hasil klasifikasi
ke **Merged Pool Soundpack** (Origin + soundpack premium yang sedang diaktifkan user).

Catatan Privasi (sesuai SDD AudiCo):
- Gambar panel hanya diproses sementara di memori (RAM) dan TIDAK pernah
  disimpan ke disk maupun database.
"""

import asyncio
import base64
import json
import logging
import os
from pathlib import Path
import time
from typing import Dict, List, Literal, Optional, Tuple

import httpx
from dotenv import load_dotenv
from fastapi import APIRouter, File, Form, HTTPException, UploadFile
from pydantic import BaseModel, Field

from soundpack_manifest import (
    MOOD_FALLBACK_CHAIN,
    ORIGIN_MANIFEST,
    ORIGIN_PACK_ID,
    SETTING_FALLBACK_CHAIN,
    SFX_FALLBACK_CHAIN,
    SOUNDPACK_REGISTRY,
    STANDBY_TRACK,
    SoundPackManifest,
    SoundSlotSpec,
    normalize_active_pack_ids,
)

load_dotenv()

logger = logging.getLogger("audico.scanner")

# ---------------------------------------------------------------------------
# Konfigurasi Model & Scanner
# ---------------------------------------------------------------------------

GEMINI_MODEL = os.getenv("GEMINI_MODEL", "gemini-3.8-flash")
_working_model: Optional[str] = None
_discovered_models: Optional[List[str]] = None

MAX_IMAGE_BYTES = 8 * 1024 * 1024  # 8 MB
DEFAULT_FADE_DURATION_MS = 700
STANDBY_ASSET_PATH = ORIGIN_MANIFEST.ambient_mood_slots["neutral"].asset_path
BACKEND_ROOT = Path(__file__).resolve().parent.parent
PROJECT_ROOT = BACKEND_ROOT.parent
_ASSETS_AUDIO_ROOT = PROJECT_ROOT / "assets" / "audio"


def build_dynamic_system_instruction() -> str:
    """
    Bangun instruksi sistem Gemini secara dinamis dari `SOUNDPACK_REGISTRY`
    (termasuk soundpack & scene_classes baru yang ditambahkan lewat Admin Panel).
    """
    setting_lines: List[str] = []
    mood_keys: List[str] = []
    sfx_keys: List[str] = []

    for pack in SOUNDPACK_REGISTRY.values():
        if pack.ambient_setting_slots:
            keys_str = ", ".join(f"'{k}'" for k in pack.ambient_setting_slots.keys())
            setting_lines.append(f"   - {pack.title}: {keys_str}")
        for mk in pack.ambient_mood_slots.keys():
            if mk not in mood_keys:
                mood_keys.append(mk)
        for sk in pack.sfx_slots.keys():
            if sk not in sfx_keys:
                sfx_keys.append(sk)

    if "neutral" not in mood_keys:
        mood_keys.append("neutral")

    return (
        "You are an AI comic panel scene & atmosphere analyzer for AudiCo, an immersive "
        "real-time audio companion for digital comics (manga/webtoon). "
        "Analyze the comic panel image carefully and return ONLY valid JSON matching the schema.\n"
        "Rules:\n"
        "1. weather_or_setting: Pick the most prominent setting or weather visible from:\n"
        + "\n".join(setting_lines)
        + "\n   - Use 'none' if there is no clear weather or specific setting (ordinary indoor/dialogue).\n"
        "2. mood: Pick dominant emotional atmosphere from:\n"
        f"   [{', '.join(repr(k) for k in mood_keys)}].\n"
        "   Use 'neutral' if the panel has no strong emotional mood.\n"
        "3. sfx_triggers: Return zero or more triggers ONLY when clearly depicted in the panel:\n"
        f"   [{', '.join(repr(k) for k in sfx_keys)}].\n"
        "   Return [] if no clear action/event SFX is visible.\n"
        "4. confidence: Float between 0.0 and 1.0 reflecting overall certainty."
    )


# ---------------------------------------------------------------------------
# Pydantic Schemas (Structured Output + API Response)
# Mendukung key dinamis dari Admin Panel tanpa mengunci pada Literal statis.
# ---------------------------------------------------------------------------

TransitionType = Literal["none", "crossfade", "overlay_sfx"]


class PanelAnalysisResult(BaseModel):
    """Structured Output JSON Schema untuk respons AI Deteksi Panel."""

    weather_or_setting: str = Field(
        default="none",
        description="Cuaca atau latar tempat utama pada panel komik, atau 'none' jika tidak spesifik.",
    )
    mood: str = Field(
        default="neutral",
        description="Nuansa emosi dominan pada panel komik, atau 'neutral' jika netral.",
    )
    sfx_triggers: List[str] = Field(
        default_factory=list,
        description="Daftar efek suara aksi/kejadian yang jelas terlihat di panel.",
    )
    confidence: float = Field(
        description="Tingkat keyakinan analisis antara 0.0 hingga 1.0.",
    )


class PanelAnalyzeResponse(BaseModel):
    """Respons akhir endpoint POST /api/scanner/analyze-panel."""

    soundpack: str = "Origin"
    active_pack_ids: List[str] = Field(default_factory=lambda: [ORIGIN_PACK_ID])
    resolved_pack_id: str = ORIGIN_PACK_ID
    analysis: PanelAnalysisResult
    ambient_track: str
    ambient_asset_path: str
    sfx_tracks: List[str] = Field(default_factory=list)
    sfx_asset_paths: List[str] = Field(default_factory=list)
    should_switch: bool
    transition_type: TransitionType
    fade_duration_ms: int = DEFAULT_FADE_DURATION_MS
    fallback: bool = False
    message: Optional[str] = None


# ---------------------------------------------------------------------------
# Merged Pool Resolver & Anti-Flicker Transition Logic
# ---------------------------------------------------------------------------

def _asset_available(asset_path: str) -> bool:
    """
    Pastikan file audio fisik tersedia:
    - URL publik Cloudflare R2 (`https://...`) dianggap selalu tersedia.
    - File lokal `uploads/` atau `assets/audio/` dicek saat berjalan non-Workers.
    """
    if asset_path.startswith(("http://", "https://")):
        return True
    cleaned = asset_path.lstrip("/")
    if cleaned.startswith("uploads/"):
        return (BACKEND_ROOT / cleaned).is_file()
    if not _ASSETS_AUDIO_ROOT.is_dir():
        return True
    return (PROJECT_ROOT / cleaned).is_file()


def _lookup_slot(
    slot_key: str,
    pack_ids: List[str],
    slot_kind: Literal["setting", "mood", "sfx"],
    fallback_chain: Dict[str, List[str]],
) -> Optional[Tuple[str, SoundSlotSpec]]:
    """
    Cari slot audio di dalam merged pool `pack_ids` (pack premium aktif lebih dulu,
    lalu Origin bila aktif). Jika slot spesifik tidak ditemukan di pack aktif atau
    file fisiknya belum ada, coba fallback lintas-slot (`fallback_chain`) di pack aktif
    + Origin sebagai jaring pengaman.
    """
    keys_to_try = [slot_key] + fallback_chain.get(slot_key, [])
    # Pastikan Origin selalu dicek sebagai jaring pengaman terakhir jika belum masuk
    search_packs = list(pack_ids)
    if ORIGIN_PACK_ID not in search_packs:
        search_packs.append(ORIGIN_PACK_ID)

    for candidate_key in keys_to_try:
        for pid in search_packs:
            manifest = SOUNDPACK_REGISTRY.get(pid)
            if not manifest:
                continue
            table = (
                manifest.ambient_setting_slots
                if slot_kind == "setting"
                else (manifest.ambient_mood_slots if slot_kind == "mood" else manifest.sfx_slots)
            )
            slot = table.get(candidate_key)
            if slot is not None and _asset_available(slot.asset_path):
                return (pid, slot)
    return None


def resolve_audio_track(
    analysis: PanelAnalysisResult,
    current_track: Optional[str] = None,
    active_pack_ids: Optional[List[str]] = None,
) -> Tuple[str, str, str, List[str], List[str], bool, TransitionType, int]:
    """
    Memetakan hasil analisis AI ke track ambient + one-shot SFX dari **Merged Pool**
    (`active_pack_ids`: Origin + pack premium yang sedang diaktifkan user).

    Aturan prioritas:
    1) Jika confidence < 0.55 -> ambient "Chill_Standby_Neutral" (Origin) dan sfx_tracks kosong.
    2) Jika mood intens/tematik (tense, melancholic, heroic, magic_mystery, warm_romantic,
       soft_melancholic) dengan confidence >= 0.7 -> prioritaskan ambient dari mood di pack aktif.
    3) Jika weather_or_setting != "none" -> cari ambient setting di pack aktif (fallback ke Origin).
    4) Selain itu -> cari ambient dari mood di pack aktif (default "Chill_Standby_Neutral").

    Catatan Implementasi Klien Android/Flutter (Dual-Player Smooth Transition + Debounce):
    - Terapkan scroll-idle debounce (~550 ms) sebelum mengirim frame ke endpoint ini
      agar perpindahan sound tetap stabil saat pengguna scroll cepat.
    - Gunakan dual-player untuk perpindahan halus (fade-out -> swap -> fade-in selama
      `fade_duration_ms`) saat `should_switch == True`, dan jangan me-restart track jika
      `current_track == ambient_track`.
    - Gunakan player SFX terpisah untuk memutar `sfx_tracks` singkat tanpa memutus ambient utama.
    """
    packs = normalize_active_pack_ids(active_pack_ids)
    conf = max(0.0, min(1.0, float(analysis.confidence)))

    resolved_pack_id = ORIGIN_PACK_ID
    ambient_track = STANDBY_TRACK
    ambient_asset_path = STANDBY_ASSET_PATH
    sfx_tracks: List[str] = []
    sfx_asset_paths: List[str] = []

    if conf >= 0.55:
        # 1. Resolve one-shot SFX dari merged pool
        seen_sfx = set()
        for trigger in analysis.sfx_triggers:
            matched_sfx = _lookup_slot(trigger, packs, "sfx", SFX_FALLBACK_CHAIN)
            if matched_sfx is not None:
                _, sfx_slot = matched_sfx
                if sfx_slot.track_name not in seen_sfx:
                    seen_sfx.add(sfx_slot.track_name)
                    sfx_tracks.append(sfx_slot.track_name)
                    sfx_asset_paths.append(sfx_slot.asset_path)

        # 2. Resolve ambient loop berdasarkan prioritas
        intense_moods = {
            "tense",
            "melancholic",
            "heroic",
            "magic_mystery",
            "mood_royal_grandeur",
            "mood_dark_intrigue",
            "warm_romantic",
            "soft_melancholic",
        }
        matched_ambient: Optional[Tuple[str, SoundSlotSpec]] = None

        if analysis.mood in intense_moods and conf >= 0.7:
            matched_ambient = _lookup_slot(analysis.mood, packs, "mood", MOOD_FALLBACK_CHAIN)

        if matched_ambient is None and analysis.weather_or_setting != "none":
            matched_ambient = _lookup_slot(
                analysis.weather_or_setting, packs, "setting", SETTING_FALLBACK_CHAIN
            )

        if matched_ambient is None:
            matched_ambient = _lookup_slot(analysis.mood, packs, "mood", MOOD_FALLBACK_CHAIN)

        if matched_ambient is not None:
            resolved_pack_id, amb_slot = matched_ambient
            ambient_track = amb_slot.track_name
            ambient_asset_path = amb_slot.asset_path

    # Logika anti-flicker & cegah restart track yang sama
    normalized_current = current_track.strip() if current_track else None
    if normalized_current == ambient_track:
        should_switch = False
    elif (
        0.55 <= conf <= 0.65
        and normalized_current
        and normalized_current != STANDBY_TRACK
    ):
        should_switch = False
    else:
        should_switch = True

    if should_switch:
        transition_type: TransitionType = "crossfade"
    elif sfx_tracks:
        transition_type = "overlay_sfx"
    else:
        transition_type = "none"

    return (
        ambient_track,
        ambient_asset_path,
        resolved_pack_id,
        sfx_tracks,
        sfx_asset_paths,
        should_switch,
        transition_type,
        DEFAULT_FADE_DURATION_MS,
    )


# ---------------------------------------------------------------------------
# Gemini Service (Google Gen AI SDK + Auto-Discovery)
# ---------------------------------------------------------------------------

_gemini_client = None


def _get_gemini_client():
    global _gemini_client
    if _gemini_client is not None:
        return _gemini_client

    api_key = os.getenv("GEMINI_API_KEY", "").strip()
    if not api_key:
        raise RuntimeError("GEMINI_API_KEY belum dikonfigurasi pada environment variable.")

    try:
        from google import genai
        from google.genai import types
    except ImportError as exc:
        raise RuntimeError(
            "Library 'google-genai' belum terpasang. Jalankan: pip install google-genai"
        ) from exc

    retry_opts = (
        types.HttpRetryOptions(attempts=1)
        if hasattr(types, "HttpRetryOptions")
        else None
    )
    http_opts = types.HttpOptions(timeout=15000, retry_options=retry_opts)
    _gemini_client = genai.Client(api_key=api_key, http_options=http_opts)
    return _gemini_client


def _call_single_model(
    client,
    model_name: str,
    image_bytes: bytes,
    mime_type: str,
) -> PanelAnalysisResult:
    from google.genai import types

    contents = [
        types.Part.from_bytes(data=image_bytes, mime_type=mime_type),
        "Classify this comic panel JSON.",
    ]
    thinking_cfg = (
        types.ThinkingConfig(thinking_level=types.ThinkingLevel.MINIMAL)
        if hasattr(types, "ThinkingLevel")
        else types.ThinkingConfig(thinking_budget=0)
    )
    media_res = (
        types.MediaResolution.MEDIA_RESOLUTION_LOW
        if hasattr(types, "MediaResolution")
        else None
    )

    sys_instruction = build_dynamic_system_instruction()
    try:
        response = client.models.generate_content(
            model=model_name,
            contents=contents,
            config=types.GenerateContentConfig(
                temperature=0.1,
                max_output_tokens=160,
                system_instruction=sys_instruction,
                response_mime_type="application/json",
                response_schema=PanelAnalysisResult,
                thinking_config=thinking_cfg,
                media_resolution=media_res,
            ),
        )
    except Exception as first_err:
        err_l = str(first_err).lower()
        if "thinking" in err_l or "media_resolution" in err_l:
            response = client.models.generate_content(
                model=model_name,
                contents=contents,
                config=types.GenerateContentConfig(
                    temperature=0.1,
                    max_output_tokens=160,
                    system_instruction=sys_instruction,
                    response_mime_type="application/json",
                    response_schema=PanelAnalysisResult,
                ),
            )
        else:
            raise

    if getattr(response, "parsed", None) is not None:
        if isinstance(response.parsed, PanelAnalysisResult):
            return response.parsed
        return PanelAnalysisResult.model_validate(response.parsed)

    raw_text = (response.text or "").strip()
    if not raw_text:
        raise ValueError("Respons kosong dari Gemini API.")
    return PanelAnalysisResult.model_validate_json(raw_text)


def _discover_available_models(client) -> List[str]:
    global _discovered_models
    if _discovered_models is not None:
        return _discovered_models

    found: List[str] = []
    try:
        for m in client.models.list():
            name = (m.name or "").replace("models/", "")
            low = name.lower()
            if "gemini" not in low:
                continue
            if any(
                skip in low
                for skip in ("embedding", "imagen", "veo", "tts", "audio", "live", "aqa", "bison", "gecko")
            ):
                continue
            actions = getattr(m, "supported_actions", None) or []
            if actions and "generateContent" not in actions:
                continue
            found.append(name)
    except Exception as exc:
        print(f"[AudiCo Scanner] Gagal list models: {exc}", flush=True)

    def _rank(model_name: str):
        low = model_name.lower()
        tier = 0 if "flash-lite" in low else (1 if "flash" in low else (2 if "pro" in low else 3))
        is_preview = 1 if "preview" in low or "exp" in low else 0
        return (tier, is_preview, -len(model_name))

    found.sort(key=_rank)
    _discovered_models = found
    print(f"[AudiCo Scanner] Discovered models on your key: {found[:8]}", flush=True)
    return found


def _call_gemini_rest_httpx(
    api_key: str,
    model_name: str,
    image_bytes: bytes,
    mime_type: str,
) -> PanelAnalysisResult:
    """
    Panggil Gemini GenerateContent REST API langsung via `httpx` (100% pure-Python,
    kompatibel penuh dengan Cloudflare Python Workers / Pyodide tanpa `google-genai`).
    """
    sys_instruction = build_dynamic_system_instruction()
    url = (
        f"https://generativelanguage.googleapis.com/v1beta/models/"
        f"{model_name}:generateContent?key={api_key}"
    )
    payload = {
        "system_instruction": {"parts": [{"text": sys_instruction}]},
        "contents": [
            {
                "parts": [
                    {
                        "inline_data": {
                            "mime_type": mime_type,
                            "data": base64.b64encode(image_bytes).decode("ascii"),
                        }
                    },
                    {"text": "Classify this comic panel JSON."},
                ]
            }
        ],
        "generationConfig": {
            "temperature": 0.1,
            "maxOutputTokens": 180,
            "responseMimeType": "application/json",
            "responseSchema": {
                "type": "OBJECT",
                "properties": {
                    "weather_or_setting": {"type": "STRING"},
                    "mood": {"type": "STRING"},
                    "sfx_triggers": {"type": "ARRAY", "items": {"type": "STRING"}},
                    "confidence": {"type": "NUMBER"},
                },
                "required": ["weather_or_setting", "mood", "sfx_triggers", "confidence"],
            },
        },
    }
    with httpx.Client(timeout=20.0) as client:
        resp = client.post(url, json=payload)
    if resp.status_code != 200:
        raise RuntimeError(f"Gemini REST HTTP {resp.status_code}: {resp.text[:300]}")
    body = resp.json()
    candidates = body.get("candidates") or []
    if not candidates:
        raise ValueError("Respons Gemini tidak memiliki kandidat.")
    parts = (candidates[0].get("content") or {}).get("parts") or []
    raw_text = "".join(str(p.get("text") or "") for p in parts).strip()
    if not raw_text:
        raise ValueError("Respons teks Gemini kosong.")
    return PanelAnalysisResult.model_validate_json(raw_text)


def analyze_panel_with_gemini(image_bytes: bytes, mime_type: str) -> PanelAnalysisResult:
    """Kirim frame gambar panel komik ke Gemini (REST httpx di Workers / SDK jika tersedia lokal)."""
    global _working_model
    api_key = os.getenv("GEMINI_API_KEY", "").strip()
    if not api_key:
        raise RuntimeError("GEMINI_API_KEY belum dikonfigurasi pada environment variable.")

    use_rest_only = os.getenv("CLOUDFLARE_WORKERS", "").lower() == "true"
    if not use_rest_only:
        try:
            client = _get_gemini_client()
            discovered = _discover_available_models(client)
            candidates: List[str] = []
            for m in [_working_model, os.getenv("GEMINI_MODEL", GEMINI_MODEL), *discovered]:
                if m and m not in candidates:
                    candidates.append(m)
            last_err: Optional[Exception] = None
            for model_name in candidates:
                try:
                    res = _call_single_model(client, model_name, image_bytes, mime_type)
                    _working_model = model_name
                    return res
                except Exception as exc:
                    last_err = exc
                    continue
            if last_err:
                raise last_err
        except RuntimeError as exc:
            if "google-genai" not in str(exc):
                raise

    # Pure-Python REST path (Cloudflare Python Workers atau fallback tanpa SDK)
    rest_candidates: List[str] = []
    for m in [_working_model, os.getenv("GEMINI_MODEL", GEMINI_MODEL), "gemini-2.5-flash", "gemini-2.0-flash"]:
        if m and m not in rest_candidates:
            rest_candidates.append(m)
    last_err = None
    for model_name in rest_candidates:
        try:
            res = _call_gemini_rest_httpx(api_key, model_name, image_bytes, mime_type)
            _working_model = model_name
            return res
        except Exception as exc:
            last_err = exc
            continue
    raise last_err or RuntimeError("Semua model Gemini gagal merespons.")


def _safe_fallback_response(reason: str, active_packs: List[str]) -> PanelAnalyzeResponse:
    """Kembalikan respons fallback aman agar aplikasi klien tidak crash saat AI gagal."""
    return PanelAnalyzeResponse(
        soundpack="Origin",
        active_pack_ids=active_packs,
        resolved_pack_id=ORIGIN_PACK_ID,
        analysis=PanelAnalysisResult(
            weather_or_setting="none",
            mood="neutral",
            sfx_triggers=[],
            confidence=0.0,
        ),
        ambient_track=STANDBY_TRACK,
        ambient_asset_path=STANDBY_ASSET_PATH,
        sfx_tracks=[],
        sfx_asset_paths=[],
        should_switch=False,
        transition_type="none",
        fade_duration_ms=DEFAULT_FADE_DURATION_MS,
        fallback=True,
        message=reason,
    )


# ---------------------------------------------------------------------------
# FastAPI Router
# ---------------------------------------------------------------------------

router = APIRouter(prefix="/api/scanner", tags=["AI Comic Scanner"])


@router.get("/soundpacks", response_model=List[SoundPackManifest])
def get_soundpack_manifests():
    """Daftar lengkap manifest soundpack (Origin + Premium) beserta slot & path asetnya."""
    return list(SOUNDPACK_REGISTRY.values())


@router.get("/models")
async def list_available_gemini_models():
    """Tampilkan daftar model Gemini yang tersedia untuk GEMINI_API_KEY saat ini."""
    def _fetch():
        client = _get_gemini_client()
        return [m.name for m in client.models.list() if "gemini" in (m.name or "").lower()]

    try:
        models = await asyncio.to_thread(_fetch)
        return {"active_model": _working_model or GEMINI_MODEL, "models": models}
    except Exception as exc:
        raise HTTPException(status_code=502, detail=f"Gagal memuat daftar model: {exc}")


@router.post("/analyze-panel", response_model=PanelAnalyzeResponse)
async def analyze_panel(
    image: UploadFile = File(..., description="File gambar panel komik (image/*, maks 8 MB)"),
    current_track: Optional[str] = Form(
        default=None,
        description="Nama track ambient yang sedang diputar klien (opsional, untuk anti-flicker)",
    ),
    active_pack_ids: Optional[str] = Form(
        default=None,
        description="Daftar ID soundpack aktif dipisah koma (mis. 'origin,fantasy_medieval')",
    ),
):
    """
    Analisis panel komik menggunakan Gemini Flash dan kembalikan rekomendasi audio
    dari Merged Pool Soundpack aktif (ambient loop + one-shot SFX + metadata transisi).
    """
    content_type = (image.content_type or "").lower()
    if content_type in ("", "application/octet-stream") and image.filename:
        lower_name = image.filename.lower()
        if lower_name.endswith((".jpg", ".jpeg")):
            content_type = "image/jpeg"
        elif lower_name.endswith(".png"):
            content_type = "image/png"
        elif lower_name.endswith(".webp"):
            content_type = "image/webp"
        elif lower_name.endswith(".gif"):
            content_type = "image/gif"
    if not content_type.startswith("image/"):
        raise HTTPException(
            status_code=400,
            detail="Format file tidak valid. Harus berupa gambar (image/*).",
        )

    image_bytes = await image.read(MAX_IMAGE_BYTES + 1)
    await image.close()

    if not image_bytes:
        raise HTTPException(status_code=400, detail="File gambar kosong.")
    if len(image_bytes) > MAX_IMAGE_BYTES:
        raise HTTPException(
            status_code=413,
            detail="Ukuran gambar melebihi batas maksimal 8 MB.",
        )

    raw_pack_list = [p.strip() for p in active_pack_ids.split(",") if p.strip()] if active_pack_ids else None
    normalized_packs = normalize_active_pack_ids(raw_pack_list)

    t0 = time.perf_counter()
    print(
        f"[AudiCo Scanner] Received {len(image_bytes) / 1024:.1f} KB ({content_type}) "
        f"| packs={normalized_packs} | calling {GEMINI_MODEL}...",
        flush=True,
    )
    try:
        analysis = await asyncio.to_thread(
            analyze_panel_with_gemini, image_bytes, content_type
        )
    except Exception as exc:
        elapsed = time.perf_counter() - t0
        logger.warning("Gagal menganalisis panel via Gemini API: %s", exc)
        print(f"[AudiCo Scanner] FALLBACK ERROR ({elapsed:.2f}s): {exc}", flush=True)
        return _safe_fallback_response(
            f"Analisis AI sementara tidak tersedia (menggunakan fallback aman): {exc}",
            active_packs=normalized_packs,
        )

    elapsed = time.perf_counter() - t0
    (
        ambient_track,
        ambient_asset_path,
        resolved_pack_id,
        sfx_tracks,
        sfx_asset_paths,
        should_switch,
        transition_type,
        fade_duration_ms,
    ) = resolve_audio_track(
        analysis,
        current_track=current_track,
        active_pack_ids=normalized_packs,
    )

    resolved_manifest = SOUNDPACK_REGISTRY.get(resolved_pack_id, ORIGIN_MANIFEST)
    print(
        f"[AudiCo Scanner] Done in {elapsed:.2f}s | pack={resolved_pack_id} "
        f"setting={analysis.weather_or_setting} mood={analysis.mood} "
        f"conf={analysis.confidence:.2f} sfx={sfx_tracks} "
        f"-> track={ambient_track} (switch={should_switch}, type={transition_type})",
        flush=True,
    )

    return PanelAnalyzeResponse(
        soundpack=resolved_manifest.title,
        active_pack_ids=normalized_packs,
        resolved_pack_id=resolved_pack_id,
        analysis=analysis,
        ambient_track=ambient_track,
        ambient_asset_path=ambient_asset_path,
        sfx_tracks=sfx_tracks,
        sfx_asset_paths=sfx_asset_paths,
        should_switch=should_switch,
        transition_type=transition_type,
        fade_duration_ms=fade_duration_ms,
        fallback=False,
        message="Analisis panel komik berhasil.",
    )
