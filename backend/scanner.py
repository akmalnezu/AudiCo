"""
AI Comic Panel Scanner — AudiCo Backend Module
Menganalisis gambar panel komik secara real-time menggunakan Google Gen AI SDK
(`google-genai`) dengan model `gemini-2.5-flash` (Structured Output JSON),
lalu memetakan hasil klasifikasi ke soundpack bawaan aplikasi (Original).

Catatan Privasi (sesuai SDD AudiCo):
- Gambar panel hanya diproses sementara di memori (RAM) dan TIDAK pernah
  disimpan ke disk maupun database.
"""

import asyncio
import logging
import os
import time
from typing import Dict, List, Literal, Optional, Tuple

from dotenv import load_dotenv
from fastapi import APIRouter, File, Form, HTTPException, UploadFile
from pydantic import BaseModel, Field

load_dotenv()

logger = logging.getLogger("audico.scanner")

# ---------------------------------------------------------------------------
# Konfigurasi & Konstanta Soundpack Original (di luar Marketplace)
# ---------------------------------------------------------------------------

GEMINI_MODEL = os.getenv("GEMINI_MODEL", "gemini-3.8-flash")
_working_model: Optional[str] = None
_discovered_models: Optional[List[str]] = None
MAX_IMAGE_BYTES = 8 * 1024 * 1024  # 8 MB
DEFAULT_FADE_DURATION_MS = 700
STANDBY_TRACK = "WarmPad_Standby"

# Catatan mapping file aset audio:
# Soundpack bawaan berada di folder `assets/audio/Original/` dengan ekstensi `.mp3`.
# Jika di masa depan ekstensi diseragamkan (mis. `.ogg`) atau struktur folder
# soundpack diperluas (mis. per-theme / downloaded pack), cukup ubah konstanta
# `ORIGINAL_SOUNDPACK_DIR` dan `AUDIO_FILE_EXT` atau fungsi `build_asset_path()`.
ORIGINAL_SOUNDPACK_DIR = "assets/audio/Original"
AUDIO_FILE_EXT = ".mp3"

AMBIENT_TRACK_MAP: Dict[str, str] = {
    "rain": "Rain",
    "snow": "Snow_Wind",
    "night": "Night_Ambience",
    "city": "City_Ambience",
    "forest": "Forest_Sound",
    "nature_general": "Nature Ambience",
    "calm": "Deep_Calm",
    "melancholic": "Melancholic_Sad",
    "tense": "Heartbeat",
    "neutral": STANDBY_TRACK,
}

SFX_TRACK_MAP: Dict[str, str] = {
    "sword_fight": "Sword_Fight",
    "fist_fight": "Fist_Fight",
    "swosh_fight": "Swosh_Fight",
    "fall_fight": "Fall_Fight",
}

SYSTEM_INSTRUCTION = (
    "You are an AI comic panel scene & atmosphere analyzer for AudiCo, an immersive "
    "real-time audio companion for digital comics (manga/webtoon). "
    "Analyze the provided comic panel image carefully and return ONLY valid JSON matching the schema.\n"
    "Rules:\n"
    "1. weather_or_setting: Choose the most prominent environmental setting or weather visible "
    "in the panel from ['rain', 'snow', 'night', 'city', 'forest', 'nature_general', 'none']. "
    "Use 'none' if there is no clear weather or outdoor/specific setting (e.g., ordinary indoor "
    "scenes, close-up character faces, or plain dialogue panels).\n"
    "2. mood: Choose the dominant emotional atmosphere from ['calm', 'melancholic', 'tense', 'neutral']. "
    "Use 'neutral' if the panel has no strong emotional mood.\n"
    "3. sfx_triggers: Return a list containing zero or more of "
    "['sword_fight', 'fist_fight', 'swosh_fight', 'fall_fight']. "
    "ONLY include triggers when that specific combat/action event is clearly depicted in the panel "
    "(e.g., clashing blades, punching impact, fast weapon/motion slash, or falling/crashing impact). "
    "Return an empty list [] if no combat action is clearly visible.\n"
    "4. confidence: A float between 0.0 and 1.0 reflecting your overall certainty about the "
    "detected scene/mood from the visual cues."
)

# ---------------------------------------------------------------------------
# Pydantic Schemas (Structured Output + API Response)
# ---------------------------------------------------------------------------

WeatherOrSetting = Literal[
    "rain", "snow", "night", "city", "forest", "nature_general", "none"
]
MoodType = Literal["calm", "melancholic", "tense", "neutral"]
SfxTrigger = Literal["sword_fight", "fist_fight", "swosh_fight", "fall_fight"]
TransitionType = Literal["none", "crossfade", "overlay_sfx"]


class PanelAnalysisResult(BaseModel):
    """Structured Output JSON Schema untuk respons Gemini 2.5 Flash."""

    weather_or_setting: WeatherOrSetting = Field(
        description="Cuaca atau latar tempat utama pada panel komik, atau 'none' jika tidak spesifik."
    )
    mood: MoodType = Field(
        description="Nuansa emosi dominan pada panel komik, atau 'neutral' jika netral."
    )
    sfx_triggers: List[SfxTrigger] = Field(
        default_factory=list,
        description="Daftar efek suara aksi/pertarungan yang jelas terlihat di panel.",
    )
    confidence: float = Field(
        description="Tingkat keyakinan analisis antara 0.0 hingga 1.0.",
    )


class PanelAnalyzeResponse(BaseModel):
    """Respons akhir endpoint POST /api/scanner/analyze-panel."""

    soundpack: str = "Original"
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
# Audio Resolver & Transition Logic
# ---------------------------------------------------------------------------

def build_asset_path(track_name: str) -> str:
    """Bangun path aset lokal Flutter untuk track soundpack Original."""
    return f"{ORIGINAL_SOUNDPACK_DIR}/{track_name}{AUDIO_FILE_EXT}"


def resolve_audio_track(
    analysis: PanelAnalysisResult,
    current_track: Optional[str] = None,
) -> Tuple[str, List[str], bool, TransitionType, int]:
    """
    Memetakan hasil analisis AI menjadi track ambient (loop), daftar one-shot SFX,
    dan metadata transisi anti-flicker.

    Aturan prioritas:
    1) Jika confidence < 0.55 -> ambient "WarmPad_Standby" dan sfx_tracks kosong.
    2) Jika mood in ("tense", "melancholic") dan confidence >= 0.7 -> prioritaskan ambient dari mood.
    3) Jika weather_or_setting != "none" -> ambient dari weather_or_setting.
    4) Selain itu -> ambient dari mood (default "WarmPad_Standby").

    Catatan Implementasi Klien Android/Flutter (Dual-Player Crossfade + Debounce):
    - Terapkan scroll-idle debounce (mis. 500 ms setelah pengguna berhenti menggulir)
      sebelum mengirim frame ke endpoint ini agar tidak memicu swap beruntun saat scroll cepat.
    - Gunakan dua instance AudioPlayer (Player A & Player B) untuk ambient loop:
      saat `should_switch == True` dan `transition_type == "crossfade"`, mulai track baru
      di player cadangan dari volume 0.0 -> 1.0 sambil menurunkan player aktif 1.0 -> 0.0
      selama `fade_duration_ms` (700 ms), lalu hentikan player lama.
    - Gunakan player terpisah (SFX pool / low-latency mode) untuk memutar setiap item pada
      `sfx_tracks` secara one-shot menumpuk di atas ambient (terutama saat `transition_type == "overlay_sfx"`
      maupun bersamaan dengan `crossfade`) tanpa memutus loop ambient utama.
    """
    conf = max(0.0, min(1.0, float(analysis.confidence)))

    # Prioritas 1: confidence terlalu rendah -> fallback standby & tanpa SFX
    if conf < 0.55:
        ambient_track = STANDBY_TRACK
        sfx_tracks: List[str] = []
    else:
        # Pemetaan one-shot SFX (deduplikasi sambil mempertahankan urutan)
        seen = set()
        sfx_tracks = []
        for trigger in analysis.sfx_triggers:
            mapped_sfx = SFX_TRACK_MAP.get(trigger)
            if mapped_sfx and mapped_sfx not in seen:
                seen.add(mapped_sfx)
                sfx_tracks.append(mapped_sfx)

        # Prioritas 2: mood intens (tense / melancholic) dengan confidence >= 0.7
        if analysis.mood in ("tense", "melancholic") and conf >= 0.7:
            ambient_track = AMBIENT_TRACK_MAP[analysis.mood]
        # Prioritas 3: cuaca atau latar tempat spesifik
        elif analysis.weather_or_setting != "none":
            ambient_track = AMBIENT_TRACK_MAP.get(
                analysis.weather_or_setting, STANDBY_TRACK
            )
        # Prioritas 4: ambient dari mood (default WarmPad_Standby)
        else:
            ambient_track = AMBIENT_TRACK_MAP.get(analysis.mood, STANDBY_TRACK)

    # Logika anti-flicker untuk transisi swap sound
    normalized_current = current_track.strip() if current_track else None
    if normalized_current == ambient_track:
        should_switch = False
    elif (
        0.55 <= conf <= 0.65
        and normalized_current
        and normalized_current != STANDBY_TRACK
    ):
        # Zona ragu-ragu (0.55 - 0.65): pertahankan ambient yang sudah aktif agar tidak berkedip/flicker
        should_switch = False
    else:
        should_switch = True

    # Tentukan tipe transisi
    if should_switch:
        transition_type: TransitionType = "crossfade"
    elif sfx_tracks:
        transition_type = "overlay_sfx"
    else:
        transition_type = "none"

    return (
        ambient_track,
        sfx_tracks,
        should_switch,
        transition_type,
        DEFAULT_FADE_DURATION_MS,
    )


# ---------------------------------------------------------------------------
# Gemini Service (Google Gen AI SDK — gemini-2.5-flash)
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

    try:
        response = client.models.generate_content(
            model=model_name,
            contents=contents,
            config=types.GenerateContentConfig(
                temperature=0.1,
                max_output_tokens=160,
                system_instruction=SYSTEM_INSTRUCTION,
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
                    system_instruction=SYSTEM_INSTRUCTION,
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
    """Ambil daftar model Gemini nyata yang mendukung generateContent dari API key aktif."""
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
            # Lewati model non-vision/non-text (embedding, imagen, audio, tts, robotics, dll)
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

    # Urutkan dari yang tercepat untuk real-time: flash-lite -> flash -> pro (versi terbaru dulu)
    def _rank(model_name: str):
        low = model_name.lower()
        tier = 0 if "flash-lite" in low else (1 if "flash" in low else (2 if "pro" in low else 3))
        is_preview = 1 if "preview" in low or "exp" in low else 0
        return (tier, is_preview, -len(model_name))

    found.sort(key=_rank)
    _discovered_models = found
    print(f"[AudiCo Scanner] Discovered models on your key: {found[:8]}", flush=True)
    return found


def analyze_panel_with_gemini(image_bytes: bytes, mime_type: str) -> PanelAnalysisResult:
    """Kirim frame gambar panel komik ke Gemini dengan auto-discovery & fallback antar model."""
    global _working_model
    client = _get_gemini_client()

    discovered = _discover_available_models(client)
    candidates: List[str] = []
    for m in [_working_model, GEMINI_MODEL, *discovered]:
        if m and m not in candidates:
            candidates.append(m)

    # Batasi maksimal 5 kandidat per request agar respons tetap cepat
    candidates = candidates[:5]
    last_error: Optional[Exception] = None
    for model_name in candidates:
        try:
            print(f"[AudiCo Scanner] Trying model: {model_name}...", flush=True)
            result = _call_single_model(client, model_name, image_bytes, mime_type)
            _working_model = model_name
            return result
        except Exception as exc:
            last_error = exc
            err_s = str(exc)
            print(f"[AudiCo Scanner] Model {model_name} failed: {err_s[:140]}", flush=True)
            if any(code in err_s for code in ("404", "504", "503", "429", "DEADLINE_EXCEEDED", "NOT_FOUND", "UNAVAILABLE")):
                continue
            raise

    raise last_error or RuntimeError("Semua model Gemini gagal merespons.")


def _safe_fallback_response(reason: str) -> PanelAnalyzeResponse:
    """Kembalikan respons fallback aman agar aplikasi klien tidak crash saat AI gagal."""
    return PanelAnalyzeResponse(
        soundpack="Original",
        analysis=PanelAnalysisResult(
            weather_or_setting="none",
            mood="neutral",
            sfx_triggers=[],
            confidence=0.0,
        ),
        ambient_track=STANDBY_TRACK,
        ambient_asset_path=build_asset_path(STANDBY_TRACK),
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
):
    """
    Analisis panel komik menggunakan Gemini 2.5 Flash dan kembalikan rekomendasi
    audio soundpack Original (ambient loop + one-shot SFX + metadata transisi).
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

    # Baca maksimal MAX_IMAGE_BYTES + 1 byte untuk validasi ukuran aman di RAM
    image_bytes = await image.read(MAX_IMAGE_BYTES + 1)
    await image.close()

    if not image_bytes:
        raise HTTPException(status_code=400, detail="File gambar kosong.")
    if len(image_bytes) > MAX_IMAGE_BYTES:
        raise HTTPException(
            status_code=413,
            detail="Ukuran gambar melebihi batas maksimal 8 MB.",
        )

    t0 = time.perf_counter()
    print(
        f"[AudiCo Scanner] Received {len(image_bytes) / 1024:.1f} KB ({content_type}), calling {GEMINI_MODEL}...",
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
            f"Analisis AI sementara tidak tersedia (menggunakan fallback aman): {exc}"
        )

    elapsed = time.perf_counter() - t0
    (
        ambient_track,
        sfx_tracks,
        should_switch,
        transition_type,
        fade_duration_ms,
    ) = resolve_audio_track(analysis, current_track=current_track)

    print(
        f"[AudiCo Scanner] Done in {elapsed:.2f}s | setting={analysis.weather_or_setting} "
        f"mood={analysis.mood} conf={analysis.confidence:.2f} sfx={sfx_tracks} "
        f"-> track={ambient_track} (switch={should_switch}, type={transition_type})",
        flush=True,
    )

    return PanelAnalyzeResponse(
        soundpack="Original",
        analysis=analysis,
        ambient_track=ambient_track,
        ambient_asset_path=build_asset_path(ambient_track),
        sfx_tracks=sfx_tracks,
        sfx_asset_paths=[build_asset_path(t) for t in sfx_tracks],
        should_switch=should_switch,
        transition_type=transition_type,
        fade_duration_ms=fade_duration_ms,
        fallback=False,
        message="Analisis panel komik berhasil.",
    )
