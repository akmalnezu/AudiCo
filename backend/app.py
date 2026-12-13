"""Local dev compatibility shim so `uvicorn app:app --reload` keeps working from `backend/`."""
import sys
from pathlib import Path

_SRC_DIR = str(Path(__file__).resolve().parent / "src")
if _SRC_DIR not in sys.path:
    sys.path.insert(0, _SRC_DIR)

from src.app import *  # noqa: F401, F403
