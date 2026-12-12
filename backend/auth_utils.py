"""
Authentication Utilities — AudiCo Backend
Menyediakan helper untuk:
1. Generasi & verifikasi kode OTP 6 digit (HMAC-SHA256, tanpa menyimpan OTP plaintext di DB).
2. Pengiriman email OTP via SMTP (dengan fallback aman ke log terminal saat mode dev).
3. Verifikasi Google ID Token (`google-auth`) menggunakan GOOGLE_CLIENT_ID dari env.

=============================================================================
KONFIGURASI ENVIRONMENT VARIABLE (.env):
1. SMTP / Email OTP:
   - SMTP_HOST       : Host SMTP (mis. smtp.gmail.com / smtp.mailtrap.io / smtp-relay.brevo.com)
   - SMTP_PORT       : Port SMTP (587 untuk STARTTLS, 465 untuk SSL)
   - SMTP_USER       : Username/email SMTP
   - SMTP_PASSWORD   : Password / App Password SMTP
   - SMTP_FROM_EMAIL : Alamat pengirim (default = SMTP_USER)
   - SMTP_FROM_NAME  : Nama pengirim (default = AudiCo)
   - SMTP_USE_TLS    : true/false (default = true)
   - OTP_EXPIRE_MINUTES : Masa berlaku OTP dalam menit (default = 10)
   - OTP_MAX_ATTEMPTS   : Batas salah input OTP (default = 5)

2. Google OAuth (Google Cloud Console):
   - GOOGLE_CLIENT_ID : Web Application OAuth 2.0 Client ID
     (format: xxxxxxxx.apps.googleusercontent.com).
     Boleh diisi lebih dari satu ID dipisah koma jika diperlukan.
   - Pastikan di Google Cloud Console > APIs & Services > Credentials:
     a) Buat OAuth Client ID tipe "Web application" -> pakai sebagai GOOGLE_CLIENT_ID
        di backend/.env DAN sebagai `serverClientId` (GOOGLE_WEB_CLIENT_ID) di Flutter.
     b) Buat OAuth Client ID tipe "Android" dengan Package Name `com.nezu.audico`
        dan SHA-1 debug/release keystore Android.
=============================================================================
"""

import hashlib
import hmac
import json
import logging
import secrets
import smtplib
import urllib.error
import urllib.parse
import urllib.request
from email.mime.multipart import MIMEMultipart
from email.mime.text import MIMEText
from typing import Dict, List, Optional, Tuple

logger = logging.getLogger("audico.auth")


def generate_otp_code(digits: int = 6) -> str:
    """Hasilkan kode OTP numerik acak secara kriptografis (default 6 digit)."""
    upper = 10 ** digits
    return f"{secrets.randbelow(upper):0{digits}d}"


def hash_otp_code(email: str, otp_code: str, secret_key: str) -> str:
    """Hash OTP dengan HMAC-SHA256 terikat ke email & secret aplikasi."""
    msg = f"{email.strip().lower()}:{otp_code.strip()}".encode("utf-8")
    return hmac.new(secret_key.encode("utf-8"), msg, hashlib.sha256).hexdigest()


def verify_otp_hash(email: str, otp_code: str, stored_hash: str, secret_key: str) -> bool:
    """Verifikasi kecocokan OTP secara constant-time."""
    expected = hash_otp_code(email, otp_code, secret_key)
    return hmac.compare_digest(expected, stored_hash)


def send_otp_email(
    *,
    to_email: str,
    user_name: str,
    otp_code: str,
    expire_minutes: int,
    smtp_host: str,
    smtp_port: int,
    smtp_user: str,
    smtp_password: str,
    smtp_from_email: str,
    smtp_from_name: str = "AudiCo",
    smtp_use_tls: bool = True,
) -> Tuple[str, Optional[str]]:
    """
    Kirim kode OTP ke email pengguna melalui SMTP.
    Mengembalikan tuple `(delivery_mode, error_note)`:
      - `("smtp", None)` jika berhasil dikirim lewat SMTP.
      - `("dev_console", None)` jika SMTP belum dikonfigurasi (mode pengujian lokal).
    """
    host = smtp_host.strip()
    user = smtp_user.strip()
    password = smtp_password.strip()
    sender_email = (smtp_from_email.strip() or user or "no-reply@audico.local")

    # Fallback aman mode development jika SMTP belum diisi di .env
    if not host or not user or not password:
        print(
            f"\n{'=' * 62}\n"
            f"[AudiCo Auth][DEV MODE - SMTP BELUM DIKONFIGURASI]\n"
            f"Penerima : {user_name} <{to_email}>\n"
            f"Kode OTP : {otp_code} (berlaku {expire_minutes} menit)\n"
            f"{'=' * 62}\n",
            flush=True,
        )
        return ("dev_console", None)

    subject = f"{otp_code} — Kode Verifikasi Akun AudiCo"
    text_body = (
        f"Halo {user_name},\n\n"
        f"Gunakan kode OTP berikut untuk mengonfirmasi pendaftaran akun AudiCo Anda:\n\n"
        f"    {otp_code}\n\n"
        f"Kode ini berlaku selama {expire_minutes} menit. Jangan bagikan kode ini kepada siapa pun.\n\n"
        f"Salam,\nTim AudiCo"
    )
    html_body = f"""
    <div style="font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; max-width: 480px; margin: 0 auto; padding: 24px; color: #163020; background: #f7faf5; border-radius: 14px;">
      <h2 style="margin: 0 0 8px; color: #163020;">Verifikasi Email AudiCo</h2>
      <p style="margin: 0 0 18px; color: #4a5d52; font-size: 14px;">Halo <strong>{user_name}</strong>, masukkan kode OTP di bawah ini di aplikasi AudiCo untuk mengaktifkan akun Anda:</p>
      <div style="background: #163020; color: #c7f266; font-size: 30px; font-weight: 800; letter-spacing: 8px; text-align: center; padding: 16px 20px; border-radius: 12px; margin-bottom: 18px;">
        {otp_code}
      </div>
      <p style="margin: 0; color: #5b6d62; font-size: 12px;">Kode ini berlaku selama <strong>{expire_minutes} menit</strong>. Abaikan email ini jika Anda tidak merasa mendaftar di AudiCo.</p>
    </div>
    """

    msg = MIMEMultipart("alternative")
    msg["Subject"] = subject
    msg["From"] = f"{smtp_from_name} <{sender_email}>"
    msg["To"] = to_email
    msg.attach(MIMEText(text_body, "plain", "utf-8"))
    msg.attach(MIMEText(html_body, "html", "utf-8"))

    try:
        if smtp_port == 465:
            with smtplib.SMTP_SSL(host, smtp_port, timeout=15) as server:
                server.login(user, password)
                server.sendmail(sender_email, [to_email], msg.as_string())
        else:
            with smtplib.SMTP(host, smtp_port, timeout=15) as server:
                server.ehlo()
                if smtp_use_tls:
                    server.starttls()
                    server.ehlo()
                server.login(user, password)
                server.sendmail(sender_email, [to_email], msg.as_string())
        logger.info("OTP email sent via SMTP to %s", to_email)
        return ("smtp", None)
    except Exception as exc:
        logger.error("Gagal mengirim email OTP via SMTP ke %s: %s", to_email, exc)
        raise RuntimeError(f"Gagal mengirim email OTP melalui SMTP: {exc}") from exc


def parse_google_client_ids(raw_client_ids: str) -> List[str]:
    """Dukung satu atau beberapa GOOGLE_CLIENT_ID yang dipisah koma."""
    return [cid.strip() for cid in raw_client_ids.split(",") if cid.strip()]


def verify_google_id_token(token: str, allowed_client_ids: List[str]) -> Dict[str, str]:
    """
    Verifikasi Google `id_token` memakai `google-auth` (`id_token.verify_oauth2_token`).
    Memastikan issuer valid, audience cocok dengan GOOGLE_CLIENT_ID, dan email terverifikasi.
    """
    if not allowed_client_ids:
        raise RuntimeError(
            "GOOGLE_CLIENT_ID belum dikonfigurasi pada environment variable backend (.env)."
        )

    try:
        from google.auth.transport import requests as google_requests
        from google.oauth2 import id_token as google_id_token
    except ImportError as exc:
        raise RuntimeError(
            "Library 'google-auth' belum terpasang. Jalankan: pip install google-auth requests"
        ) from exc

    request_adapter = google_requests.Request()
    last_err: Optional[Exception] = None
    idinfo = None

    for cid in allowed_client_ids:
        try:
            idinfo = google_id_token.verify_oauth2_token(token, request_adapter, audience=cid)
            break
        except ValueError as exc:
            last_err = exc

    if idinfo is None:
        raise ValueError(f"Token Google tidak valid atau tidak cocok dengan GOOGLE_CLIENT_ID: {last_err}")

    issuer = str(idinfo.get("iss") or "")
    if issuer not in ("accounts.google.com", "https://accounts.google.com"):
        raise ValueError("Issuer token Google tidak valid.")

    email = str(idinfo.get("email") or "").strip().lower()
    if not email:
        raise ValueError("Akun Google tidak menyertakan alamat email.")
    if not idinfo.get("email_verified", False):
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
    """
    Verifikasi Google `access_token` (khusus fallback Flutter Web `google_sign_in_web`)
    via endpoint resmi Google `tokeninfo` + `userinfo`, memastikan `aud`/`azp` cocok
    dengan `GOOGLE_CLIENT_ID` dan email terverifikasi.
    """
    if not allowed_client_ids:
        raise RuntimeError(
            "GOOGLE_CLIENT_ID belum dikonfigurasi pada environment variable backend (.env)."
        )

    token_url = (
        "https://oauth2.googleapis.com/tokeninfo?access_token="
        + urllib.parse.quote(access_token, safe="")
    )
    try:
        with urllib.request.urlopen(token_url, timeout=10) as resp:
            tinfo = json.loads(resp.read().decode("utf-8"))
    except Exception as exc:
        raise ValueError(f"Google access_token tidak valid: {exc}") from exc

    aud = str(tinfo.get("aud") or tinfo.get("azp") or "")
    if aud not in allowed_client_ids:
        raise ValueError("Google access_token tidak cocok dengan GOOGLE_CLIENT_ID.")

    req = urllib.request.Request(
        "https://www.googleapis.com/oauth2/v3/userinfo",
        headers={"Authorization": f"Bearer {access_token}"},
    )
    try:
        with urllib.request.urlopen(req, timeout=10) as resp:
            uinfo = json.loads(resp.read().decode("utf-8"))
    except Exception as exc:
        raise ValueError(f"Gagal membaca profil Google userinfo: {exc}") from exc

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
