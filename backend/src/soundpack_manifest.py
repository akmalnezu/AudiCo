"""
Soundpack Manifest & Schema — AudiCo
Mendefinisikan struktur data konsisten untuk soundpack bawaan (Origin) dan
soundpack premium Marketplace (Fantasy & Medieval, Romance & Slice of Life).

=============================================================================
TEMPAT MELETAKKAN FILE AUDIO HASIL GENERATE AI:
1. Soundpack Origin (bawaan, sudah terisi):
   -> C:\\Project\\AudiCo\\assets\\audio\\Original\\<track_name>.mp3
2. Soundpack Fantasy & Medieval (premium):
   -> C:\\Project\\AudiCo\\assets\\audio\\Fantasy_Medieval\\<track_name>.mp3
3. Soundpack Romance & Slice of Life (premium):
   -> C:\\Project\\AudiCo\\assets\\audio\\Romance_SliceOfLife\\<track_name>.mp3

Jika ekstensi audio hasil generate AI diseragamkan (mis. `.ogg` atau `.wav`),
cukup ubah konstanta `AUDIO_FILE_EXT` di bawah.
=============================================================================
"""

from typing import Dict, List, Literal, Optional
from pydantic import BaseModel, Field

AUDIO_FILE_EXT = ".mp3"
ORIGIN_PACK_ID = "origin"
STANDBY_TRACK = "Chill_Standby_Neutral"


class SoundSlotSpec(BaseModel):
    """Spesifikasi satu slot audio di dalam soundpack."""

    slot_key: str = Field(description="Label klasifikasi AI (mis. 'castle', 'heroic', 'magic_cast')")
    track_name: str = Field(description="Nama dasar file audio tanpa ekstensi")
    label_id: str = Field(description="Label deskriptif berbahasa Indonesia untuk UI")
    kind: Literal["ambient_setting", "ambient_mood", "sfx"]
    asset_path: str = Field(description="Path relatif aset Flutter (assets/audio/...)")


class SoundPackManifest(BaseModel):
    """Manifest lengkap satu soundpack (Origin atau Premium)."""

    id: str
    title: str
    description: str
    is_origin: bool = False
    is_premium: bool = True
    price: int = 0
    genres: List[str] = Field(default_factory=list)
    asset_dir: str
    cover_image_url: Optional[str] = None
    ambient_setting_slots: Dict[str, SoundSlotSpec] = Field(default_factory=dict)
    ambient_mood_slots: Dict[str, SoundSlotSpec] = Field(default_factory=dict)
    sfx_slots: Dict[str, SoundSlotSpec] = Field(default_factory=dict)


def _slot(
    asset_dir: str,
    slot_key: str,
    track_name: str,
    label_id: str,
    kind: Literal["ambient_setting", "ambient_mood", "sfx"],
) -> SoundSlotSpec:
    return SoundSlotSpec(
        slot_key=slot_key,
        track_name=track_name,
        label_id=label_id,
        kind=kind,
        asset_path=f"{asset_dir}/{track_name}{AUDIO_FILE_EXT}",
    )


# ---------------------------------------------------------------------------
# 1. Soundpack Bawaan: Origin (di luar Marketplace, selalu dimiliki user)
#    Folder aset: assets/audio/Original/
# ---------------------------------------------------------------------------
_ORIGIN_DIR = "assets/audio/Original"
ORIGIN_MANIFEST = SoundPackManifest(
    id=ORIGIN_PACK_ID,
    title="Origin",
    description="Soundpack bawaan AudiCo dengan 10 ambient latar/mood dan 4 SFX pertarungan.",
    is_origin=True,
    is_premium=False,
    price=0,
    genres=["Universal", "Action", "Drama", "Adventure"],
    asset_dir=_ORIGIN_DIR,
    ambient_setting_slots={
        "rain": _slot(_ORIGIN_DIR, "rain", "Rain", "Hujan", "ambient_setting"),
        "snow": _slot(_ORIGIN_DIR, "snow", "Snow_Wind", "Salju & Angin", "ambient_setting"),
        "night": _slot(_ORIGIN_DIR, "night", "Night_Ambience", "Suasana Malam", "ambient_setting"),
        "city": _slot(_ORIGIN_DIR, "city", "City_Ambience", "Suasana Kota", "ambient_setting"),
        "forest": _slot(_ORIGIN_DIR, "forest", "Forest_Sound", "Hutan", "ambient_setting"),
        "nature_general": _slot(
            _ORIGIN_DIR, "nature_general", "Nature Ambience", "Alam Terbuka", "ambient_setting"
        ),
    },
    ambient_mood_slots={
        "calm": _slot(_ORIGIN_DIR, "calm", "Deep_Calm", "Tenang & Santai", "ambient_mood"),
        "melancholic": _slot(_ORIGIN_DIR, "melancholic", "Melancholic_Sad", "Sedih / Sendu", "ambient_mood"),
        "tense": _slot(_ORIGIN_DIR, "tense", "Heartbeat", "Tegang / Mencekam", "ambient_mood"),
        "neutral": _slot(_ORIGIN_DIR, "neutral", STANDBY_TRACK, "Santai & Netral (Standby)", "ambient_mood"),
    },
    sfx_slots={
        "sword_fight": _slot(_ORIGIN_DIR, "sword_fight", "Sword_Fight", "Tebasan Pedang", "sfx"),
        "fist_fight": _slot(_ORIGIN_DIR, "fist_fight", "Fist_Fight", "Pukulan / Adu Fisik", "sfx"),
        "swosh_fight": _slot(_ORIGIN_DIR, "swosh_fight", "Swosh_Fight", "Ayunan Cepat", "sfx"),
        "fall_fight": _slot(_ORIGIN_DIR, "fall_fight", "Fall_Fight", "Jatuh / Benturan", "sfx"),
    },
)


# ---------------------------------------------------------------------------
# 2. Soundpack Premium: Fantasy & Medieval
#    Letakkan file hasil generate AI di: assets/audio/Fantasy_Medieval/
# ---------------------------------------------------------------------------
_FANTASY_DIR = "assets/audio/Fantasy_Medieval"
FANTASY_MEDIEVAL_MANIFEST = SoundPackManifest(
    id="fantasy_medieval",
    title="Fantasy & Medieval",
    description=(
        "Atmosfer lengkap dunia fantasi & kerajaan: kastil, pasar pelabuhan, kuil kuno, "
        "dungeon, hutan magis, rawa gelap, kedai, mood epik hingga intrik gelap, "
        "serta efek sihir, petir, rantai besi, dan pertarungan pedang berat."
    ),
    is_origin=False,
    is_premium=True,
    price=25000,
    genres=["Fantasy", "Isekai", "Kingdom", "Action-Adventure"],
    asset_dir=_FANTASY_DIR,
    ambient_setting_slots={
        "castle": _slot(_FANTASY_DIR, "castle", "Castle_Ambience", "Kastil / Kerajaan", "ambient_setting"),
        "dungeon_cave": _slot(_FANTASY_DIR, "dungeon_cave", "Dungeon_Cave", "Gua / Dungeon", "ambient_setting"),
        "magic_forest": _slot(_FANTASY_DIR, "magic_forest", "Magic_Forest", "Hutan Magis", "ambient_setting"),
        "tavern": _slot(_FANTASY_DIR, "tavern", "Tavern_Ambience", "Kedai / Tavern", "ambient_setting"),
        "royal_market_port": _slot(_FANTASY_DIR, "royal_market_port", "Royal_Market_Port", "Pasar / Pelabuhan", "ambient_setting"),
        "ancient_temple_tower": _slot(_FANTASY_DIR, "ancient_temple_tower", "Ancient_Temple_Tower", "Kuil / Menara Kuno", "ambient_setting"),
        "swamp_mire_ambient": _slot(_FANTASY_DIR, "swamp_mire_ambient", "Swamp_Mire_Ambient", "Rawa / Hutan Gelap", "ambient_setting"),
    },
    ambient_mood_slots={
        "heroic": _slot(_FANTASY_DIR, "heroic", "Heroic_Theme", "Heroik / Epik", "ambient_mood"),
        "magic_mystery": _slot(_FANTASY_DIR, "magic_mystery", "Magic_Mystery", "Misteri Sihir", "ambient_mood"),
        "tense": _slot(_FANTASY_DIR, "tense", "Fantasy_Tense", "Tegang (Fantasy)", "ambient_mood"),
        "mood_royal_grandeur": _slot(_FANTASY_DIR, "mood_royal_grandeur", "Mood_Royal_Grandeur", "Wibawa Kerajaan", "ambient_mood"),
        "mood_dark_intrigue": _slot(_FANTASY_DIR, "mood_dark_intrigue", "Mood_Dark_Intrigue", "Intrik Gelap", "ambient_mood"),
    },
    sfx_slots={
        "magic_cast": _slot(_FANTASY_DIR, "magic_cast", "Magic_Cast", "Efek Sihir", "sfx"),
        "heavy_sword_slash": _slot(_FANTASY_DIR, "heavy_sword_slash", "Heavy_Sword_Slash", "Tebasan Pedang Berat", "sfx"),
        "parry_clang": _slot(_FANTASY_DIR, "parry_clang", "Parry_Clang", "Tangkisan Pedang", "sfx"),
        "sfx_arcane_blast": _slot(_FANTASY_DIR, "sfx_arcane_blast", "Sfx_Arcane_Blast", "Ledakan Sihir", "sfx"),
        "sfx_heavy_chain_clank": _slot(_FANTASY_DIR, "sfx_heavy_chain_clank", "Sfx_Heavy_Chain_Clank", "Rantai / Besi Berat", "sfx"),
        "sfx_lightning_crack": _slot(_FANTASY_DIR, "sfx_lightning_crack", "Sfx_Lightning_Crack", "Kilat / Petir", "sfx"),
    },
)


# ---------------------------------------------------------------------------
# 3. Soundpack Premium: Romance & Slice of Life
#    Letakkan file hasil generate AI di: assets/audio/Romance_SliceOfLife/
# ---------------------------------------------------------------------------
_ROMANCE_DIR = "assets/audio/Romance_SliceOfLife"
ROMANCE_SOL_MANIFEST = SoundPackManifest(
    id="romance_slice_of_life",
    title="Romance & Slice of Life",
    description="Suasana hangat, kafe santai, angin sore, dan momen romantis sehari-hari.",
    is_origin=False,
    is_premium=True,
    price=22000,
    genres=["Romance", "Slice of Life", "School", "Drama"],
    asset_dir=_ROMANCE_DIR,
    ambient_setting_slots={
        "cafe": _slot(_ROMANCE_DIR, "cafe", "Cafe_Chill", "Kafe Santai", "ambient_setting"),
        "evening_breeze": _slot(_ROMANCE_DIR, "evening_breeze", "Evening_Breeze", "Angin Sore / Jalanan", "ambient_setting"),
        "classroom_hallway": _slot(_ROMANCE_DIR, "classroom_hallway", "Classroom_Hallway", "Kelas / Lorong Sekolah", "ambient_setting"),
    },
    ambient_mood_slots={
        "warm_romantic": _slot(_ROMANCE_DIR, "warm_romantic", "Warm_Romantic", "Hangat / Romantis", "ambient_mood"),
        "soft_melancholic": _slot(_ROMANCE_DIR, "soft_melancholic", "Soft_Melancholic", "Melankolis Lembut", "ambient_mood"),
        "calm": _slot(_ROMANCE_DIR, "calm", "Slice_Of_Life_Calm", "Santai (Slice of Life)", "ambient_mood"),
    },
    sfx_slots={
        "door_bell": _slot(_ROMANCE_DIR, "door_bell", "Door_Bell", "Lonceng Pintu / Bel", "sfx"),
        "soft_heartbeat_flutter": _slot(
            _ROMANCE_DIR, "soft_heartbeat_flutter", "Soft_Heartbeat_Flutter", "Efek Berdebar Halus", "sfx"
        ),
    },
)


# Registry seluruh soundpack (Origin + bawaan + soundpack dinamis dari Admin Panel)
BUILTIN_PACK_IDS = {
    ORIGIN_MANIFEST.id,
    FANTASY_MEDIEVAL_MANIFEST.id,
    ROMANCE_SOL_MANIFEST.id,
}
SOUNDPACK_REGISTRY: Dict[str, SoundPackManifest] = {
    ORIGIN_MANIFEST.id: ORIGIN_MANIFEST,
    FANTASY_MEDIEVAL_MANIFEST.id: FANTASY_MEDIEVAL_MANIFEST,
    ROMANCE_SOL_MANIFEST.id: ROMANCE_SOL_MANIFEST,
}


def sync_dynamic_pack_to_registry(
    *,
    slug: str,
    title: str,
    description: str,
    price: int,
    genres: List[str],
    is_origin: bool,
    asset_dir: str,
    tracks: List[Dict[str, str]],
    cover_image_url: Optional[str] = None,
) -> SoundPackManifest:
    """
    Daftarkan atau perbarui satu soundpack beserta seluruh track-nya (ambient_setting,
    ambient_mood, sfx) ke `SOUNDPACK_REGISTRY` secara real-time untuk AI Deteksi Panel.
    """
    setting_slots: Dict[str, SoundSlotSpec] = {}
    mood_slots: Dict[str, SoundSlotSpec] = {}
    sfx_slots: Dict[str, SoundSlotSpec] = {}

    for t in tracks:
        cat = (t.get("audio_category") or "ambient_setting").strip().lower()
        code = (t.get("code") or "").strip().lower()
        name = (t.get("name") or code).strip()
        track_name = (t.get("track_name") or code).strip()
        asset_path = (t.get("default_audio_path") or "").strip()
        if not code or not asset_path:
            continue
        spec = SoundSlotSpec(
            slot_key=code,
            track_name=track_name,
            label_id=name,
            kind=cat if cat in ("ambient_setting", "ambient_mood", "sfx") else "ambient_setting",
            asset_path=asset_path,
        )
        if spec.kind == "ambient_setting":
            setting_slots[code] = spec
        elif spec.kind == "ambient_mood":
            mood_slots[code] = spec
        else:
            sfx_slots[code] = spec

    manifest = SoundPackManifest(
        id=slug,
        title=title,
        description=description or "",
        is_origin=is_origin,
        is_premium=not is_origin,
        price=int(price),
        genres=genres,
        asset_dir=asset_dir,
        cover_image_url=cover_image_url,
        ambient_setting_slots=setting_slots,
        ambient_mood_slots=mood_slots,
        sfx_slots=sfx_slots,
    )
    SOUNDPACK_REGISTRY[slug] = manifest
    return manifest


def remove_pack_from_registry(slug: str) -> None:
    """Hapus soundpack non-Origin dari registry in-memory saat dihapus via Admin Panel."""
    if slug != ORIGIN_PACK_ID:
        SOUNDPACK_REGISTRY.pop(slug, None)

# Fallback lintas-slot jika slot spesifik (mis. 'magic_forest') tidak ada di pack yang sedang aktif
SETTING_FALLBACK_CHAIN: Dict[str, List[str]] = {
    "castle": ["night", "city"],
    "dungeon_cave": ["night"],
    "magic_forest": ["forest", "nature_general"],
    "tavern": ["city"],
    "royal_market_port": ["tavern", "city"],
    "ancient_temple_tower": ["castle", "night"],
    "swamp_mire_ambient": ["magic_forest", "forest", "night"],
    "cafe": ["city"],
    "evening_breeze": ["nature_general", "city"],
    "classroom_hallway": ["city"],
}

MOOD_FALLBACK_CHAIN: Dict[str, List[str]] = {
    "heroic": ["tense", "neutral"],
    "magic_mystery": ["tense", "calm"],
    "mood_royal_grandeur": ["heroic", "calm", "neutral"],
    "mood_dark_intrigue": ["magic_mystery", "tense"],
    "warm_romantic": ["calm", "neutral"],
    "soft_melancholic": ["melancholic", "calm"],
}

SFX_FALLBACK_CHAIN: Dict[str, List[str]] = {
    "magic_cast": ["swosh_fight"],
    "heavy_sword_slash": ["sword_fight"],
    "parry_clang": ["sword_fight"],
    "sfx_arcane_blast": ["magic_cast", "fall_fight", "swosh_fight"],
    "sfx_heavy_chain_clank": ["parry_clang", "sword_fight"],
    "sfx_lightning_crack": ["magic_cast", "swosh_fight"],
    "door_bell": [],
    "soft_heartbeat_flutter": [],
}


def normalize_active_pack_ids(raw_ids: Optional[List[str]]) -> List[str]:
    """
    Normalisasi daftar ID soundpack aktif:
    - Hanya mempertahankan ID yang terdaftar di `SOUNDPACK_REGISTRY`.
    - Urutkan pack premium lebih dulu agar prioritas tema mengungguli Origin,
      sementara Origin tetap di akhir (bila ikut diaktifkan) sebagai jaring pengaman.
    - Jika kosong, default ke ['origin'].
    """
    if not raw_ids:
        return [ORIGIN_PACK_ID]
    cleaned: List[str] = []
    for item in raw_ids:
        pid = item.strip().lower()
        if pid in SOUNDPACK_REGISTRY and pid not in cleaned:
            cleaned.append(pid)
    if not cleaned:
        return [ORIGIN_PACK_ID]
    # Pack premium diprioritaskan di depan Origin
    premium = [pid for pid in cleaned if pid != ORIGIN_PACK_ID]
    has_origin = ORIGIN_PACK_ID in cleaned
    return premium + ([ORIGIN_PACK_ID] if has_origin else [])
