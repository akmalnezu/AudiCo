"""
Authentication Utilities (Pure-Python / Cloudflare Workers Compatible) — AudiCo
Menyediakan helper tanpa C-extension agar berjalan mulus di Cloudflare Python Workers:
1. Generasi & verifikasi kode OTP 6 digit (HMAC-SHA256).
2. Pengiriman email OTP via HTTP REST API (`httpx`) mendukung **Resend** & **Brevo**
   (menggantikan `smtplib` yang port-nya diblokir oleh Cloudflare Workers),
   dengan fallback aman ke log console saat `EMAIL_API_KEY` belum diisi (mode dev).
3. Password hashing PBKDF2-HMAC-SHA256 pure-Python (dengan fallback verifikasi
   hash `$2a$`/`$2b$` legacy bila `bcrypt` terpasang di mesin lokal).
4. Encode & decode JWT HS256 (RFC 7519) pure-Python tanpa `python-jose`/`cryptography`.
5. Verifikasi Google `id_token` dan `access_token` via HTTP `httpx` (tanpa `google-auth`).
"""

import base64
import hashlib
import hmac
import json
import logging
import os
import secrets
import time
import urllib.parse
from typing import Any, Dict, List, Optional, Tuple

import httpx

logger = logging.getLogger("audico.auth")

_PBKDF2_PREFIX = "pbkdf2_sha256"
_PBKDF2_ITERATIONS = 120_000


# ---------------------------------------------------------------------------
# Pure-Python Password Hashing (PBKDF2-HMAC-SHA256 + Legacy bcrypt Fallback)
# ---------------------------------------------------------------------------

def hash_password_pure(password: str) -> str:
    """Hash kata sandi dengan PBKDF2-HMAC-SHA256 (100% pure-Python, aman di Workers)."""
    salt = secrets.token_hex(16)
    dk = hashlib.pbkdf2_hmac(
        "sha256",
        password.encode("utf-8"),
        salt.encode("utf-8"),
        _PBKDF2_ITERATIONS,
    )
    digest = base64.urlsafe_b64encode(dk).decode("ascii")
    return f"{_PBKDF2_PREFIX}${_PBKDF2_ITERATIONS}${salt}${digest}"


def verify_password_pure(plain_password: str, hashed_password: Optional[str]) -> bool:
    """Verifikasi kata sandi (mendukung PBKDF2 pure-Python maupun hash bcrypt lama)."""
    if not hashed_password:
        return False
    if hashed_password.startswith(f"{_PBKDF2_PREFIX}$"):
        try:
            _, iter_str, salt, expected_digest = hashed_password.split("$", 3)
            iterations = int(iter_str)
            dk = hashlib.pbkdf2_hmac(
                "sha256",
                plain_password.encode("utf-8"),
                salt.encode("utf-8"),
                iterations,
            )
            actual_digest = base64.urlsafe_b64encode(dk).decode("ascii")
            return hmac.compare_digest(actual_digest, expected_digest)
        except Exception:
            return False

    # Backward-compatibility untuk akun lama berformat bcrypt ($2a$/$2b$/$2y$)
    if hashed_password.startswith(("$2a$", "$2b$", "$2y$")):
        try:
            import bcrypt  # type: ignore[import-not-found]
            pwd_bytes = plain_password.encode("utf-8")[:72]
            return bool(bcrypt.checkpw(pwd_bytes, hashed_password.encode("utf-8")))
        except Exception:
            return False
    return False


# ---------------------------------------------------------------------------
# Pure-Python HS256 JWT (RFC 7519) — Zero Native Dependencies
# ---------------------------------------------------------------------------

class JwtDecodeError(ValueError):
    """Error saat token JWT tidak valid, signature salah, atau sudah kedaluwarsa."""


def _b64url_encode(raw: bytes) -> str:
    return base64.urlsafe_b64encode(raw).rstrip(b"=").decode("ascii")


def _b64url_decode(data: str) -> bytes:
    padding = "=" * (-len(data) % 4)
    return base64.urlsafe_b64decode(data + padding)


def encode_jwt_hs256(payload: Dict[str, Any], secret: str) -> str:
    header_b64 = _b64url_encode(
        json.dumps({"alg": "HS256", "typ": "JWT"}, separators=(",", ":")).encode("utf-8")
    )
    payload_b64 = _b64url_encode(
        json.dumps(payload, separators=(",", ":"), default=str).encode("utf-8")
    )
    signing_input = f"{header_b64}.{payload_b64}".encode("ascii")
    sig = hmac.new(secret.encode("utf-8"), signing_input, hashlib.sha256).digest()
    return f"{header_b64}.{payload_b64}.{_b64url_encode(sig)}"


def decode_jwt_hs256(token: str, secret: str) -> Dict[str, Any]:
    parts = token.strip().split(".")
    if len(parts) != 3:
        raise JwtDecodeError("Format JWT tidak valid.")
    header_b64, payload_b64, sig_b64 = parts
    signing_input = f"{header_b64}.{payload_b64}".encode("ascii")
    expected_sig = _b64url_encode(
        hmac.new(secret.encode("utf-8"), signing_input, hashlib.sha256).digest()
    )
    if not hmac.compare_digest(expected_sig, sig_b64):
        raise JwtDecodeError("Signature JWT tidak valid.")
    try:
        payload = json.loads(_b64url_decode(payload_b64).decode("utf-8"))
    except Exception as exc:
        raise JwtDecodeError("Payload JWT rusak.") from exc

    exp = payload.get("exp")
    if exp is not None:
        try:
            if float(exp) < time.time():
                raise JwtDecodeError("Token JWT sudah kedaluwarsa.")
        except (TypeError, ValueError) as exc:
            raise JwtDecodeError("Nilai exp JWT tidak valid.") from exc
    return payload


# ---------------------------------------------------------------------------
# OTP & UserID Generators
# ---------------------------------------------------------------------------

def generate_otp_code(digits: int = 6) -> str:
    """Hasilkan kode OTP numerik acak secara kriptografis (default 6 digit)."""
    upper = 10 ** digits
    return f"{secrets.randbelow(upper):0{digits}d}"


def _is_valid_combined_uid(uid: str) -> bool:
    if len(uid) != 7 or not uid.isdigit() or uid[0] == "0":
        return False
    if len(set(uid)) < 3:
        return False
    diffs = [int(uid[i + 1]) - int(uid[i]) for i in range(6)]
    if len(set(diffs)) == 1:
        return False
    inc_run = dec_run = 1
    for d in diffs:
        inc_run = inc_run + 1 if d == 1 else 1
        dec_run = dec_run + 1 if d == -1 else 1
        if inc_run >= 5 or dec_run >= 5:
            return False
    return True


def generate_user_id_candidate() -> str:
    """Hasilkan kandidat UserID acak 7 digit angka berkombinasi (1000000–9999999)."""
    for _ in range(100):
        candidate = str(1_000_000 + secrets.randbelow(9_000_000))
        if _is_valid_combined_uid(candidate):
            return candidate
    return str(1_000_000 + secrets.randbelow(9_000_000))


def hash_otp_code(email: str, otp_code: str, secret_key: str) -> str:
    msg = f"{email.strip().lower()}:{otp_code.strip()}".encode("utf-8")
    return hmac.new(secret_key.encode("utf-8"), msg, hashlib.sha256).hexdigest()


def verify_otp_hash(email: str, otp_code: str, stored_hash: str, secret_key: str) -> bool:
    expected = hash_otp_code(email, otp_code, secret_key)
    return hmac.compare_digest(expected, stored_hash)


# ---------------------------------------------------------------------------
# Email OTP via HTTP REST API (Resend / Brevo) — Cloudflare Workers Safe
# ---------------------------------------------------------------------------

def _build_otp_template(
    *,
    purpose: str,
    user_name: str,
    otp_code: str,
    expire_minutes: int,
) -> Dict[str, str]:
    p = (purpose or "register").strip().lower()
    if p == "password_reset":
        purpose_label = "Reset Kata Sandi"
        subject = f"{otp_code} — Kode Reset Kata Sandi Akun AudiCo"
        heading = "Reset Kata Sandi AudiCo"
        intro = (
            f"Halo {user_name}, kami menerima permintaan untuk mereset kata sandi akun AudiCo Anda. "
            "Masukkan kode verifikasi berikut di aplikasi untuk melanjutkan penggantian kata sandi:"
        )
        warning = (
            f"Kode ini berlaku selama {expire_minutes} menit. "
            "PERINGATAN KEAMANAN: Jika Anda tidak merasa meminta reset kata sandi, JANGAN bagikan kode ini "
            "kepada siapa pun dan segera periksa keamanan akun Anda."
        )
        accent_bg = "#3b1d1d"
        accent_fg = "#ffd580"
    elif p == "email_change":
        purpose_label = "Perubahan Alamat Email"
        subject = f"{otp_code} — Kode Konfirmasi Perubahan Email AudiCo"
        heading = "Konfirmasi Perubahan Email"
        intro = (
            f"Halo {user_name}, gunakan kode verifikasi berikut untuk mengonfirmasi alamat email baru "
            "pada akun AudiCo Anda:"
        )
        warning = (
            f"Kode ini berlaku selama {expire_minutes} menit. "
            "Jika Anda tidak merasa mengajukan perubahan alamat email, abaikan email ini dan jangan bagikan kode ini."
        )
        accent_bg = "#123f32"
        accent_fg = "#d7f56a"
    else:
        purpose_label = "Verifikasi Akun Baru"
        subject = f"{otp_code} — Kode Verifikasi Pendaftaran Akun AudiCo"
        heading = "Verifikasi Akun Baru AudiCo"
        intro = (
            f"Halo {user_name}, terima kasih telah mendaftar di AudiCo! "
            "Masukkan kode OTP berikut di aplikasi untuk mengonfirmasi pendaftaran dan mengaktifkan akun baru Anda:"
        )
        warning = (
            f"Kode ini berlaku selama {expire_minutes} menit. "
            "Abaikan email ini jika Anda tidak merasa mendaftar akun baru di AudiCo."
        )
        accent_bg = "#123f32"
        accent_fg = "#d7f56a"

    text_body = (
        f"{heading}\n"
        f"{'-' * len(heading)}\n\n"
        f"{intro}\n\n"
        f"    {otp_code}\n\n"
        f"{warning}\n\n"
        f"Salam,\nTim AudiCo"
    )
    html_body = f"""
    <div style="font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; max-width: 480px; margin: 0 auto; padding: 24px; color: #123f32; background: #f7f9f6; border-radius: 14px; border: 1px solid #dde5de;">
      <div style="font-size: 11px; font-weight: 700; letter-spacing: 1px; text-transform: uppercase; color: #687a70; margin-bottom: 6px;">AudiCo • {purpose_label}</div>
      <h2 style="margin: 0 0 10px; color: #123f32;">{heading}</h2>
      <p style="margin: 0 0 18px; color: #4a5d52; font-size: 14px; line-height: 1.5;">{intro}</p>
      <div style="background: {accent_bg}; color: {accent_fg}; font-size: 30px; font-weight: 800; letter-spacing: 8px; text-align: center; padding: 16px 20px; border-radius: 12px; margin-bottom: 18px;">
        {otp_code}
      </div>
      <p style="margin: 0; color: #5b6d62; font-size: 12px; line-height: 1.5;">{warning}</p>
    </div>
    """
    return {
        "purpose_label": purpose_label,
        "subject": subject,
        "heading": heading,
        "text_body": text_body,
        "html_body": html_body,
    }


def _parse_sender(sender: str) -> Tuple[str, str]:
    """Pisahkan 'AudiCo <no-reply@domain.com>' menjadi (name, email)."""
    s = sender.strip()
    if "<" in s and s.endswith(">"):
        name_part, email_part = s.rsplit("<", 1)
        return (name_part.strip().strip('"') or "AudiCo", email_part[:-1].strip())
    return ("AudiCo", s or "no-reply@audico.app")


def send_otp_email(
    *,
    to_email: str,
    user_name: str,
    otp_code: str,
    expire_minutes: int,
    email_api_key: str = "",
    email_sender: str = "",
    email_provider: str = "resend",
    purpose: str = "register",
    # Parameter legacy agar pemanggil lama tidak langsung rusak bila masih ada
    **_legacy_kwargs: Any,
) -> Tuple[str, Optional[str]]:
    """
    Kirim kode OTP melalui HTTP Email REST API (`httpx`):
    - Mendukung `EMAIL_PROVIDER=resend` (https://api.resend.com/emails)
    - Mendukung `EMAIL_PROVIDER=brevo`  (https://api.brevo.com/v3/smtp/email)
    - Jika `EMAIL_API_KEY` kosong -> fallback aman ke console log (`dev_console`).
    """
    api_key = (email_api_key or os.getenv("EMAIL_API_KEY", "")).strip()
    sender_raw = (email_sender or os.getenv("EMAIL_SENDER", "AudiCo <no-reply@audico.app>")).strip()
    provider = (email_provider or os.getenv("EMAIL_PROVIDER", "resend")).strip().lower()

    tpl = _build_otp_template(
        purpose=purpose,
        user_name=user_name,
        otp_code=otp_code,
        expire_minutes=expire_minutes,
    )

    if not api_key:
        print(
            f"\n{'=' * 66}\n"
            f"[AudiCo Auth][DEV MODE - EMAIL_API_KEY BELUM DIKONFIGURASI]\n"
            f"Tujuan   : {tpl['purpose_label']}\n"
            f"Subjek   : {tpl['subject']}\n"
            f"Penerima : {user_name} <{to_email}>\n"
            f"Kode OTP : {otp_code} (berlaku {expire_minutes} menit)\n"
            f"{'=' * 66}\n",
            flush=True,
        )
        return ("dev_console", None)

    try:
        with httpx.Client(timeout=15.0) as client:
            if provider == "brevo":
                sender_name, sender_email = _parse_sender(sender_raw)
                resp = client.post(
                    "https://api.brevo.com/v3/smtp/email",
                    headers={
                        "api-key": api_key,
                        "Content-Type": "application/json",
                        "Accept": "application/json",
                    },
                    json={
                        "sender": {"name": sender_name, "email": sender_email},
                        "to": [{"email": to_email, "name": user_name}],
                        "subject": tpl["subject"],
                        "textContent": tpl["text_body"],
                        "htmlContent": tpl["html_body"],
                    },
                )
            else:
                # Default: Resend REST API
                resp = client.post(
                    "https://api.resend.com/emails",
                    headers={
                        "Authorization": f"Bearer {api_key}",
                        "Content-Type": "application/json",
                    },
                    json={
                        "from": sender_raw,
                        "to": [to_email],
                        "subject": tpl["subject"],
                        "text": tpl["text_body"],
                        "html": tpl["html_body"],
                    },
                )
        if resp.status_code not in (200, 201, 202):
            raise RuntimeError(f"HTTP {resp.status_code}: {resp.text[:300]}")
        logger.info("OTP email (%s) sent via %s HTTP API to %s", purpose, provider, to_email)
        return (f"http_{provider}", None)
    except Exception as exc:
        logger.error("Gagal mengirim email OTP (%s) via %s ke %s: %s", purpose, provider, to_email, exc)
        raise RuntimeError(f"Gagal mengirim email OTP melalui {provider.upper()} API: {exc}") from exc


# ---------------------------------------------------------------------------
# Google OAuth Verification (Pure-Python httpx — Workers Compatible)
# ---------------------------------------------------------------------------

def parse_google_client_ids(raw_client_ids: str) -> List[str]:
    """Dukung satu atau beberapa GOOGLE_CLIENT_ID yang dipisah koma."""
    return [cid.strip() for cid in raw_client_ids.split(",") if cid.strip()]


def verify_google_id_token(token: str, allowed_client_ids: List[str]) -> Dict[str, str]:
    """
    Verifikasi Google `id_token` melalui endpoint resmi Google `tokeninfo`
    menggunakan `httpx` (pure-Python, kompatibel penuh di Cloudflare Workers).
    """
    if not allowed_client_ids:
        raise RuntimeError(
            "GOOGLE_CLIENT_ID belum dikonfigurasi pada environment variable backend."
        )

    url = (
        "https://oauth2.googleapis.com/tokeninfo?id_token="
        + urllib.parse.quote(token, safe="")
    )
    try:
        with httpx.Client(timeout=10.0) as client:
            resp = client.get(url)
        if resp.status_code != 200:
            raise ValueError(f"Token Google ditolak (HTTP {resp.status_code}).")
        idinfo = resp.json()
    except ValueError:
        raise
    except Exception as exc:
        raise ValueError(f"Gagal memverifikasi Google id_token: {exc}") from exc

    aud = str(idinfo.get("aud") or "")
    if aud not in allowed_client_ids:
        raise ValueError("Token Google tidak cocok dengan GOOGLE_CLIENT_ID.")

    issuer = str(idinfo.get("iss") or "")
    if issuer not in ("accounts.google.com", "https://accounts.google.com"):
        raise ValueError("Issuer token Google tidak valid.")

    exp_raw = idinfo.get("exp")
    if exp_raw is not None and float(exp_raw) < time.time():
        raise ValueError("Token Google sudah kedaluwarsa.")

    email = str(idinfo.get("email") or "").strip().lower()
    if not email:
        raise ValueError("Akun Google tidak menyertakan alamat email.")
    email_verified = idinfo.get("email_verified")
    if email_verified not in (True, "true", "True", 1, "1"):
        raise ValueError("Email pada akun Google belum terverifikasi.")

    google_sub = str(idinfo.get("sub") or "").strip()
    if not google_sub:
        raise ValueError("Identitas akun Google (sub) tidak ditemukan.")

    name = str(idinfo.get("name") or email.split("@")[0]).strip()[:100]
    avatar_url = str(idinfo.get("picture") or "").strip()[:500] or ""

    return {
        "google_sub": google_sub,
        "email": email,
        "name": name,
        "avatar_url": avatar_url,
    }


def verify_google_access_token(access_token: str, allowed_client_ids: List[str]) -> Dict[str, str]:
    """Verifikasi Google `access_token` (Flutter Web) via `httpx` ke tokeninfo + userinfo."""
    if not allowed_client_ids:
        raise RuntimeError(
            "GOOGLE_CLIENT_ID belum dikonfigurasi pada environment variable backend."
        )

    token_url = (
        "https://oauth2.googleapis.com/tokeninfo?access_token="
        + urllib.parse.quote(access_token, safe="")
    )
    try:
        with httpx.Client(timeout=10.0) as client:
            t_resp = client.get(token_url)
            if t_resp.status_code != 200:
                raise ValueError(f"HTTP {t_resp.status_code}")
            tinfo = t_resp.json()

            aud = str(tinfo.get("aud") or tinfo.get("azp") or "")
            if aud not in allowed_client_ids:
                raise ValueError("Google access_token tidak cocok dengan GOOGLE_CLIENT_ID.")

            u_resp = client.get(
                "https://www.googleapis.com/oauth2/v3/userinfo",
                headers={"Authorization": f"Bearer {access_token}"},
            )
            if u_resp.status_code != 200:
                raise ValueError(f"userinfo HTTP {u_resp.status_code}")
            uinfo = u_resp.json()
    except ValueError:
        raise
    except Exception as exc:
        raise ValueError(f"Google access_token tidak valid: {exc}") from exc

    email = str(uinfo.get("email") or "").strip().lower()
    if not email:
        raise ValueError("Akun Google tidak menyertakan alamat email.")
    if not uinfo.get("email_verified", False):
        raise ValueError("Email pada akun Google belum terverifikasi.")

    google_sub = str(uinfo.get("sub") or "").strip()
    if not google_sub:
        raise ValueError("Identitas akun Google (sub) tidak ditemukan.")

    name = str(uinfo.get("name") or email.split("@")[0]).strip()[:100]
    avatar_url = str(uinfo.get("picture") or "").strip()[:500] or ""

    return {
        "google_sub": google_sub,
        "email": email,
        "name": name,
        "avatar_url": avatar_url,
    }
