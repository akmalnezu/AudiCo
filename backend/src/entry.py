"""
Cloudflare Python Workers ASGI Entrypoint — AudiCo Backend
Menjalankan aplikasi FastAPI (`src/app.py`) secara native di Cloudflare Workers
menggunakan `workers.WorkerEntrypoint` + `asgi.fetch` tanpa `uvicorn`.
"""

import os
import sys
from pathlib import Path

# Pastikan direktori `src/` berada di sys.path untuk lokal & Pyodide Workers
_SRC_ROOT = str(Path(__file__).resolve().parent)
if _SRC_ROOT not in sys.path:
    sys.path.insert(0, _SRC_ROOT)

# Pyodide / Cloudflare Python Workers adalah single-threaded (tidak mendukung OS thread).
# Patch `anyio.to_thread.run_sync` dan `starlette.concurrency.run_in_threadpool`
# SEBELUM import FastAPI agar semua sync `def` route & `Depends(get_db)` berjalan inline
# tanpa error `RuntimeError: can't start new thread`.
import anyio.to_thread
import starlette.concurrency


async def _pyodide_run_sync(func, *args, **kwargs):
    return func(*args)


async def _pyodide_run_in_threadpool(func, *args, **kwargs):
    return func(*args, **kwargs)


anyio.to_thread.run_sync = _pyodide_run_sync
starlette.concurrency.run_in_threadpool = _pyodide_run_in_threadpool

try:
    from workers import Response as WorkerResponse, WorkerEntrypoint, asgi  # type: ignore[import-not-found]
except ImportError:
    import asgi  # type: ignore[import-not-found]
    from workers import Response as WorkerResponse, WorkerEntrypoint  # type: ignore[import-not-found]

from app import app, configure_runtime_env

# Daftar nama environment variable / secrets yang diteruskan dari `self.env` ke `os.environ`
_ENV_KEYS = (
    "CLOUDFLARE_WORKERS",
    "DB_HOST",
    "DB_PORT",
    "DB_NAME",
    "DB_USER",
    "DB_PASSWORD",
    "DB_SSL",
    "DB_USE_NULL_POOL",
    "DB_SKIP_STARTUP_MIGRATION",
    "JWT_SECRET",
    "JWT_EXPIRE_MINUTES",
    "CORS_ORIGINS",
    "ADMIN_ORIGIN_URL",
    "MIDTRANS_SERVER_KEY",
    "MIDTRANS_IS_PRODUCTION",
    "EMAIL_PROVIDER",
    "EMAIL_API_KEY",
    "EMAIL_SENDER",
    "OTP_EXPIRE_MINUTES",
    "OTP_MAX_ATTEMPTS",
    "OTP_RESEND_COOLDOWN_SECONDS",
    "GOOGLE_CLIENT_ID",
    "GEMINI_API_KEY",
    "GEMINI_MODEL",
    "ADMIN_EMAIL",
    "ADMIN_PASSWORD",
    "R2_ACCOUNT_ID",
    "R2_ACCESS_KEY_ID",
    "R2_SECRET_ACCESS_KEY",
    "R2_BUCKET_NAME",
    "R2_PUBLIC_URL",
)


def _sync_worker_env(env) -> None:
    """Salin secrets & vars dari binding `self.env` Cloudflare Workers ke `os.environ`."""
    os.environ["CLOUDFLARE_WORKERS"] = "true"
    changed = False
    for key in _ENV_KEYS:
        val = getattr(env, key, None)
        if val is not None:
            str_val = str(val)
            if os.environ.get(key) != str_val:
                os.environ[key] = str_val
                changed = True
    if changed:
        configure_runtime_env()


class Default(WorkerEntrypoint):
    async def fetch(self, request):
        _sync_worker_env(self.env)
        req_obj = getattr(request, "js_object", request)

        # Streaming langsung file APK dari binding R2 (`GET /download/apk`)
        # agar bebas blokir SSL ISP pada *.r2.dev, hemat RAM (zero-buffer stream),
        # dan langsung memicu unduhan file di browser dengan Content-Disposition: attachment.
        req_url = str(getattr(req_obj, "url", "") or "")
        if req_url.endswith("/download/apk") or "/download/apk?" in req_url:
            bucket = getattr(self.env, "R2_BUCKET", None)
            if bucket is not None:
                apk_key = "releases/audico-v1.0.0.apk"
                obj = await bucket.get(apk_key)
                if obj is None:
                    return WorkerResponse("File APK belum diunggah ke R2.", status=404)
                headers = {
                    "Content-Type": "application/vnd.android.package-archive",
                    "Content-Disposition": 'attachment; filename="AudiCo-v1.0.0.apk"',
                    "Cache-Control": "public, max-age=3600",
                    "Access-Control-Allow-Origin": "*",
                }
                size = getattr(obj, "size", None)
                if size is not None:
                    headers["Content-Length"] = str(size)
                return WorkerResponse(obj.body, status=200, headers=headers)

        return await asgi.fetch(app, req_obj, self.env)
