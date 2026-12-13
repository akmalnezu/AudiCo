"""
Cloudflare R2 Object Storage Client (Pure-Python AWS SigV4 + httpx) — AudiCo
Digunakan untuk mengunggah dan menghapus file audio Soundpack (Ambient Latar,
Ambient Mood, Oneshot SFX) langsung ke Cloudflare R2 tanpa dependency native/C
(kompatibel penuh dengan Cloudflare Python Workers / Pyodide maupun lokal).

Environment Variables:
- R2_ACCOUNT_ID        : Cloudflare Account ID
- R2_ACCESS_KEY_ID     : R2 S3 Access Key ID
- R2_SECRET_ACCESS_KEY : R2 S3 Secret Access Key
- R2_BUCKET_NAME       : Nama bucket R2 (mis. audico-soundpacks)
- R2_PUBLIC_URL        : Public URL bucket R2 (mis. https://pub-xxxx.r2.dev)
"""

import datetime
import hashlib
import hmac
import logging
import mimetypes
import os
import urllib.parse
from typing import Dict, Optional, Tuple

import httpx

logger = logging.getLogger("audico.r2")

_AUDIO_CONTENT_TYPES: Dict[str, str] = {
    ".mp3": "audio/mpeg",
    ".ogg": "audio/ogg",
    ".wav": "audio/wav",
    ".m4a": "audio/mp4",
}


def _r2_config() -> Tuple[str, str, str, str, str]:
    return (
        os.getenv("R2_ACCOUNT_ID", "").strip(),
        os.getenv("R2_ACCESS_KEY_ID", "").strip(),
        os.getenv("R2_SECRET_ACCESS_KEY", "").strip(),
        os.getenv("R2_BUCKET_NAME", "").strip(),
        os.getenv("R2_PUBLIC_URL", "").strip().rstrip("/"),
    )


def r2_is_configured() -> bool:
    """True jika seluruh kredensial R2 dan R2_PUBLIC_URL sudah dikonfigurasi."""
    account_id, access_key, secret_key, bucket, public_url = _r2_config()
    return all([account_id, access_key, secret_key, bucket, public_url])


def guess_audio_content_type(filename: str) -> str:
    low = filename.lower()
    for ext, ctype in _AUDIO_CONTENT_TYPES.items():
        if low.endswith(ext):
            return ctype
    guessed, _ = mimetypes.guess_type(filename)
    return guessed or "application/octet-stream"


def _hmac_sha256(key: bytes, msg: str) -> bytes:
    return hmac.new(key, msg.encode("utf-8"), hashlib.sha256).digest()


def _sign_s3_request(
    *,
    method: str,
    host: str,
    canonical_uri: str,
    payload: bytes,
    access_key: str,
    secret_key: str,
    content_type: Optional[str] = None,
    region: str = "auto",
    service: str = "s3",
) -> Dict[str, str]:
    """Hasilkan header AWS Signature Version 4 untuk Cloudflare R2 S3 API."""
    now = datetime.datetime.now(datetime.timezone.utc)
    amz_date = now.strftime("%Y%m%dT%H%M%SZ")
    date_stamp = now.strftime("%Y%m%d")
    payload_hash = hashlib.sha256(payload).hexdigest()

    headers: Dict[str, str] = {
        "host": host,
        "x-amz-content-sha256": payload_hash,
        "x-amz-date": amz_date,
    }
    if content_type:
        headers["content-type"] = content_type

    sorted_keys = sorted(headers.keys())
    canonical_headers = "".join(f"{k}:{headers[k]}\n" for k in sorted_keys)
    signed_headers = ";".join(sorted_keys)

    canonical_request = "\n".join(
        [
            method.upper(),
            canonical_uri,
            "",  # canonical query string
            canonical_headers,
            signed_headers,
            payload_hash,
        ]
    )
    credential_scope = f"{date_stamp}/{region}/{service}/aws4_request"
    string_to_sign = "\n".join(
        [
            "AWS4-HMAC-SHA256",
            amz_date,
            credential_scope,
            hashlib.sha256(canonical_request.encode("utf-8")).hexdigest(),
        ]
    )

    k_date = _hmac_sha256(("AWS4" + secret_key).encode("utf-8"), date_stamp)
    k_region = _hmac_sha256(k_date, region)
    k_service = _hmac_sha256(k_region, service)
    k_signing = _hmac_sha256(k_service, "aws4_request")
    signature = hmac.new(k_signing, string_to_sign.encode("utf-8"), hashlib.sha256).hexdigest()

    authorization = (
        f"AWS4-HMAC-SHA256 Credential={access_key}/{credential_scope}, "
        f"SignedHeaders={signed_headers}, Signature={signature}"
    )

    out_headers = {
        "Authorization": authorization,
        "x-amz-date": amz_date,
        "x-amz-content-sha256": payload_hash,
    }
    if content_type:
        out_headers["Content-Type"] = content_type
    return out_headers


def extract_r2_key(path_or_url: Optional[str]) -> Optional[str]:
    """
    Ekstrak object key R2 dari URL publik (`{R2_PUBLIC_URL}/{key}`) atau URL `*.r2.dev`.
    Mengembalikan None jika path bukan merupakan objek R2.
    """
    if not path_or_url:
        return None
    val = path_or_url.strip()
    if not val.startswith(("http://", "https://")):
        return None
    _, _, _, _, public_url = _r2_config()
    if public_url and val.startswith(public_url + "/"):
        return urllib.parse.unquote(val[len(public_url) + 1 :]).lstrip("/")
    parsed = urllib.parse.urlparse(val)
    if parsed.netloc.endswith(".r2.dev"):
        return urllib.parse.unquote(parsed.path).lstrip("/")
    return None


def upload_audio_to_r2(
    *,
    object_key: str,
    data_bytes: bytes,
    content_type: Optional[str] = None,
) -> str:
    """
    Unggah file audio ke Cloudflare R2 via S3 PUT dan kembalikan URL publik:
    `{R2_PUBLIC_URL}/{object_key}`.
    """
    account_id, access_key, secret_key, bucket, public_url = _r2_config()
    if not all([account_id, access_key, secret_key, bucket, public_url]):
        raise RuntimeError(
            "Konfigurasi Cloudflare R2 belum lengkap "
            "(R2_ACCOUNT_ID, R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY, R2_BUCKET_NAME, R2_PUBLIC_URL)."
        )

    clean_key = object_key.lstrip("/")
    encoded_key = urllib.parse.quote(clean_key, safe="/-_.~")
    host = f"{account_id}.r2.cloudflarestorage.com"
    canonical_uri = f"/{bucket}/{encoded_key}"
    url = f"https://{host}{canonical_uri}"
    ctype = content_type or guess_audio_content_type(clean_key)

    headers = _sign_s3_request(
        method="PUT",
        host=host,
        canonical_uri=canonical_uri,
        payload=data_bytes,
        access_key=access_key,
        secret_key=secret_key,
        content_type=ctype,
    )
    headers["Cache-Control"] = "public, max-age=31536000, immutable"

    try:
        with httpx.Client(timeout=30.0) as client:
            resp = client.put(url, content=data_bytes, headers=headers)
        if resp.status_code not in (200, 201, 204):
            raise RuntimeError(f"R2 upload gagal ({resp.status_code}): {resp.text[:300]}")
    except Exception as exc:
        logger.error("Gagal upload audio '%s' ke R2: %s", clean_key, exc)
        raise RuntimeError(f"Gagal mengunggah file audio ke Cloudflare R2: {exc}") from exc

    return f"{public_url}/{encoded_key}"


def delete_audio_from_r2(path_or_url: Optional[str]) -> bool:
    """
    Hapus file audio lama dari Cloudflare R2 (idempoten).
    Mengembalikan True jika objek berhasil dihapus, False jika bukan objek R2 atau dilewati.
    """
    if not r2_is_configured():
        return False
    object_key = extract_r2_key(path_or_url)
    if not object_key:
        return False

    account_id, access_key, secret_key, bucket, _ = _r2_config()
    encoded_key = urllib.parse.quote(object_key, safe="/-_.~")
    host = f"{account_id}.r2.cloudflarestorage.com"
    canonical_uri = f"/{bucket}/{encoded_key}"
    url = f"https://{host}{canonical_uri}"

    headers = _sign_s3_request(
        method="DELETE",
        host=host,
        canonical_uri=canonical_uri,
        payload=b"",
        access_key=access_key,
        secret_key=secret_key,
    )
    try:
        with httpx.Client(timeout=15.0) as client:
            resp = client.delete(url, headers=headers)
        if resp.status_code in (200, 204, 404):
            logger.info("R2 object cleaned up: %s (HTTP %s)", object_key, resp.status_code)
            return True
        logger.warning("R2 delete warning for %s: HTTP %s %s", object_key, resp.status_code, resp.text[:200])
        return False
    except Exception as exc:
        logger.warning("Gagal menghapus objek R2 '%s': %s", object_key, exc)
        return False
