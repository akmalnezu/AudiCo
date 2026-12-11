"""
AI Soundpack Generator — AudiCo
Meng-generate 26 file audio MP3 untuk soundpack:
  1. Fantasy & Medieval (18 file -> assets/audio/Fantasy_Medieval/)
  2. Romance & Slice of Life (8 file -> assets/audio/Romance_SliceOfLife/)

Cara pakai (menggunakan ElevenLabs Sound Effects API — ada tier gratis):
  1. Daftar di https://elevenlabs.io lalu ambil API Key.
  2. Tambahkan ke backend/.env:
       ELEVENLABS_API_KEY=sk_xxxxxxxxxxxx
  3. Jalankan dari folder backend:
       python generate_soundpacks_ai.py

Atau tampilkan daftar prompt siap copy-paste (untuk ElevenLabs Web / Udio / Suno):
       python generate_soundpacks_ai.py --prompts
"""

import argparse
import json
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path
from typing import Dict, List

from dotenv import load_dotenv

load_dotenv()

PROJECT_ROOT = Path(__file__).resolve().parent.parent

# (folder_relatif, nama_file, durasi_detik, prompt_ai)
SOUNDPACK_PROMPTS: List[Dict] = [
    # =========================================================================
    # 1. FANTASY & MEDIEVAL (18 file)
    # =========================================================================
    {
        "dir": "assets/audio/Fantasy_Medieval",
        "filename": "Castle_Ambience.mp3",
        "duration": 15.0,
        "prompt": "Seamless medieval stone castle hall ambience, distant echoing footsteps, crackling wall torches, subtle deep wind through stone corridors, atmospheric fantasy loop, no speech",
    },
    {
        "dir": "assets/audio/Fantasy_Medieval",
        "filename": "Dungeon_Cave.mp3",
        "duration": 15.0,
        "prompt": "Dark underground fantasy dungeon cave ambience, slow water droplets echoing in cavern, low eerie draft wind, mysterious subterranean rumble, seamless ambient loop",
    },
    {
        "dir": "assets/audio/Fantasy_Medieval",
        "filename": "Magic_Forest.mp3",
        "duration": 15.0,
        "prompt": "Enchanted magical fantasy forest ambience, gentle rustling leaves, soft ethereal crystalline chimes and fairy sparkles, mystical warm breeze, seamless loop",
    },
    {
        "dir": "assets/audio/Fantasy_Medieval",
        "filename": "Tavern_Ambience.mp3",
        "duration": 15.0,
        "prompt": "Cozy medieval fantasy tavern ambience, warm hearth fireplace crackling, soft wooden clinking mugs, distant warm murmur, subtle lute resonance, seamless loop, no clear words",
    },
    {
        "dir": "assets/audio/Fantasy_Medieval",
        "filename": "Heroic_Theme.mp3",
        "duration": 15.0,
        "prompt": "Epic heroic fantasy orchestral ambient pad, soaring warm brass and strings swell, inspiring adventure atmosphere for comic reading, subtle and loopable, no drums",
    },
    {
        "dir": "assets/audio/Fantasy_Medieval",
        "filename": "Magic_Mystery.mp3",
        "duration": 15.0,
        "prompt": "Mysterious arcane magic ambient drone, shimmering mystical pad, ancient fantasy secrets atmosphere, soft celestial harmonic resonance, seamless loop",
    },
    {
        "dir": "assets/audio/Fantasy_Medieval",
        "filename": "Fantasy_Tense.mp3",
        "duration": 15.0,
        "prompt": "Dark tense fantasy boss battle anticipation ambience, low ominous cello tremolo, deep suspenseful sub pulse, looming danger atmosphere, seamless loop",
    },
    {
        "dir": "assets/audio/Fantasy_Medieval",
        "filename": "Magic_Cast.mp3",
        "duration": 2.0,
        "prompt": "Crisp fantasy magic spell cast sound effect, glowing arcane energy whoosh with sparkling crystalline burst, clean one-shot SFX",
    },
    {
        "dir": "assets/audio/Fantasy_Medieval",
        "filename": "Heavy_Sword_Slash.mp3",
        "duration": 1.8,
        "prompt": "Heavy medieval greatsword slash through air with sharp metallic ring and powerful impact whoosh, clean anime combat one-shot SFX",
    },
    {
        "dir": "assets/audio/Fantasy_Medieval",
        "filename": "Parry_Clang.mp3",
        "duration": 1.5,
        "prompt": "Sharp steel sword parry clash, bright metallic blade-on-blade clang with ringing resonance, clean combat one-shot SFX",
    },
    {
        "dir": "assets/audio/Fantasy_Medieval",
        "filename": "Royal_Market_Port.mp3",
        "duration": 20.0,
        "prompt": "Seamless ambient loop of a bustling medieval fantasy market square or harbor: soft distant crowd chatter, gentle water lap or light wooden cart movement far in the background, and warm open-air depth. Balanced, unobtrusive for reading comics, no vocals or melody.",
    },
    {
        "dir": "assets/audio/Fantasy_Medieval",
        "filename": "Ancient_Temple_Tower.mp3",
        "duration": 20.0,
        "prompt": "Seamless serene yet mystical ambient loop inside a high fantasy temple or mage tower: soft stone room tone, gentle high-altitude wind whisper, and subtle distant harmonic resonance. Calm, spacious, no harsh highs or vocals.",
    },
    {
        "dir": "assets/audio/Fantasy_Medieval",
        "filename": "Swamp_Mire_Ambient.mp3",
        "duration": 20.0,
        "prompt": "Seamless eerie fantasy swamp ambient loop: soft marsh water ripples, distant night insects and amphibians, and damp low air texture. Subtle and moody without sudden loud noises or vocals.",
    },
    {
        "dir": "assets/audio/Fantasy_Medieval",
        "filename": "Mood_Royal_Grandeur.mp3",
        "duration": 20.0,
        "prompt": "Seamless noble fantasy mood loop: warm regal string and low brass swells with a measured, dignified pace suitable for royal courts or grand introductions, soft enough not to distract from comic dialogue, no vocals.",
    },
    {
        "dir": "assets/audio/Fantasy_Medieval",
        "filename": "Mood_Dark_Intrigue.mp3",
        "duration": 20.0,
        "prompt": "Seamless shadowy fantasy mood loop: low dark pad texture, subtle muted rhythmic pulse, and quiet suspense for conspiracies or hidden traps. Smooth and steady with no jumpscares or vocals.",
    },
    {
        "dir": "assets/audio/Fantasy_Medieval",
        "filename": "Sfx_Arcane_Blast.mp3",
        "duration": 2.0,
        "prompt": "Punchy 2-second one-shot sound effect of a fantasy arcane explosion: quick energy surge, deep low-end impact, and a brief shimmering magic tail, controlled and clean without harsh clipping.",
    },
    {
        "dir": "assets/audio/Fantasy_Medieval",
        "filename": "Sfx_Heavy_Chain_Clank.mp3",
        "duration": 1.4,
        "prompt": "Crisp 1.4-second one-shot sound effect of heavy iron chains or armor plates clanking once with solid metallic weight and natural decay.",
    },
    {
        "dir": "assets/audio/Fantasy_Medieval",
        "filename": "Sfx_Lightning_Crack.mp3",
        "duration": 1.5,
        "prompt": "Sharp 1.5-second one-shot sound effect of a magical lightning bolt or electric arc crack followed by a brief low thunder rumble, punchy and clean.",
    },

    # =========================================================================
    # 2. ROMANCE & SLICE OF LIFE (8 file)
    # =========================================================================
    {
        "dir": "assets/audio/Romance_SliceOfLife",
        "filename": "Cafe_Chill.mp3",
        "duration": 15.0,
        "prompt": "Cozy aesthetic coffee shop ambience, soft espresso steam hiss, gentle ceramic cup clinks, warm mellow lo-fi room tone, relaxing slice of life loop, no speech",
    },
    {
        "dir": "assets/audio/Romance_SliceOfLife",
        "filename": "Evening_Breeze.mp3",
        "duration": 15.0,
        "prompt": "Peaceful golden hour evening breeze along a quiet Japanese suburban street, soft rustling trees, distant gentle cicadas and faint passing breeze, nostalgic anime slice of life loop",
    },
    {
        "dir": "assets/audio/Romance_SliceOfLife",
        "filename": "Classroom_Hallway.mp3",
        "duration": 15.0,
        "prompt": "Quiet afternoon high school classroom and hallway ambience, gentle breeze through open window curtains, distant soft school courtyard air, nostalgic anime slice of life loop",
    },
    {
        "dir": "assets/audio/Romance_SliceOfLife",
        "filename": "Warm_Romantic.mp3",
        "duration": 15.0,
        "prompt": "Tender warm romantic ambient pad, soft delicate felt piano chords with airy strings, heartwarming gentle anime romance mood, seamless loop",
    },
    {
        "dir": "assets/audio/Romance_SliceOfLife",
        "filename": "Soft_Melancholic.mp3",
        "duration": 15.0,
        "prompt": "Gentle bittersweet melancholic ambient pad, soft solo piano notes with warm reverb, delicate emotional slice of life reflection, seamless loop",
    },
    {
        "dir": "assets/audio/Romance_SliceOfLife",
        "filename": "Slice_Of_Life_Calm.mp3",
        "duration": 15.0,
        "prompt": "Lighthearted relaxing slice of life ambient background, soft acoustic warmth and airy pad, peaceful sunny afternoon vibe, seamless loop",
    },
    {
        "dir": "assets/audio/Romance_SliceOfLife",
        "filename": "Door_Bell.mp3",
        "duration": 2.0,
        "prompt": "Charming small cafe shop entrance door chime bell ringing gently as door opens, crisp clean one-shot SFX",
    },
    {
        "dir": "assets/audio/Romance_SliceOfLife",
        "filename": "Soft_Heartbeat_Flutter.mp3",
        "duration": 2.2,
        "prompt": "Soft warm romantic heartbeat doki-doki flutter sound effect, gentle intimate double thump with subtle airy shimmer, clean one-shot SFX",
    },
]


def generate_with_elevenlabs(api_key: str, overwrite: bool = False) -> None:
    url = "https://api.elevenlabs.io/v1/sound-generation"
    headers = {
        "xi-api-key": api_key,
        "Content-Type": "application/json",
        "Accept": "audio/mpeg",
    }

    total = len(SOUNDPACK_PROMPTS)
    for idx, item in enumerate(SOUNDPACK_PROMPTS, start=1):
        out_dir = PROJECT_ROOT / item["dir"]
        out_dir.mkdir(parents=True, exist_ok=True)
        out_path = out_dir / item["filename"]

        if out_path.exists() and not overwrite:
            print(f"[{idx}/{total}] SKIP (sudah ada): {out_path.relative_to(PROJECT_ROOT)}")
            continue

        payload = {
            "text": item["prompt"],
            "duration_seconds": item["duration"],
            "prompt_influence": 0.45,
        }
        req = urllib.request.Request(
            url,
            data=json.dumps(payload).encode("utf-8"),
            headers=headers,
            method="POST",
        )
        print(f"[{idx}/{total}] Generating {out_path.relative_to(PROJECT_ROOT)} ({item['duration']}s)...")
        try:
            with urllib.request.urlopen(req, timeout=60) as resp:
                audio_bytes = resp.read()
            out_path.write_bytes(audio_bytes)
            print(f"       OK ({len(audio_bytes) / 1024:.1f} KB)")
        except urllib.error.HTTPError as e:
            err_msg = e.read().decode("utf-8", errors="ignore")
            print(f"       GAGAL HTTP {e.code}: {err_msg}", file=sys.stderr)
        except Exception as e:
            print(f"       GAGAL: {e}", file=sys.stderr)


def print_prompts() -> None:
    for item in SOUNDPACK_PROMPTS:
        print(f"\nFile   : {item['dir']}/{item['filename']} ({item['duration']}s)")
        print(f"Prompt : {item['prompt']}")


def main() -> None:
    parser = argparse.ArgumentParser(description="AudiCo AI Soundpack Generator")
    parser.add_argument(
        "--prompts",
        action="store_true",
        help="Hanya tampilkan daftar 18 prompt AI tanpa memanggil API",
    )
    parser.add_argument(
        "--overwrite",
        action="store_true",
        help="Timpa file MP3 yang sudah ada",
    )
    args = parser.parse_args()

    if args.prompts:
        print_prompts()
        return

    api_key = os.getenv("ELEVENLABS_API_KEY", "").strip()
    if not api_key:
        print(
            "ERROR: ELEVENLABS_API_KEY belum diisi di backend/.env.\n"
            "Isi ELEVENLABS_API_KEY=... lalu jalankan ulang script ini,\n"
            "atau jalankan `python generate_soundpacks_ai.py --prompts` untuk melihat daftar prompt.",
            file=sys.stderr,
        )
        sys.exit(1)

    generate_with_elevenlabs(api_key, overwrite=args.overwrite)
    print("\nSelesai! Semua file MP3 sudah siap dibundel oleh Flutter.")


if __name__ == "__main__":
    main()
