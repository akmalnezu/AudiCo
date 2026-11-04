# AudiCo API

Backend REST API untuk aplikasi AudiCo — dibangun dengan **FastAPI + SQLAlchemy + MySQL**.

---

## Prasyarat

- Python 3.11+
- MySQL 8.0+

---

## Setup

### 1. Database

```bash
mysql -u root -p < schema.sql
mysql -u root -p audico < seed.sql
```

### 2. Environment

```bash
# Windows
copy .env.example .env

# macOS / Linux
cp .env.example .env
```

Edit `.env` dan isi nilai berikut:

| Variabel | Keterangan |
|----------|-----------|
| `DB_HOST` | Host MySQL (default `127.0.0.1`) |
| `DB_PORT` | Port MySQL (default `3306`) |
| `DB_NAME` | Nama database (default `audico`) |
| `DB_USER` | Username MySQL |
| `DB_PASSWORD` | Password MySQL |
| `JWT_SECRET` | String acak panjang untuk signing JWT |
| `JWT_EXPIRE_MINUTES` | Masa berlaku token (default 1440 = 24 jam) |
| `CORS_ORIGINS` | Origin yang diizinkan, pisah koma |

### 3. Virtual Environment & Dependensi

```bash
python -m venv .venv

# Windows
.venv\Scripts\activate

# macOS / Linux
source .venv/bin/activate

pip install -r requirements.txt
```

---

## Menjalankan Server

```bash
uvicorn app:app --reload --port 8000
```

- **Health check:** `GET http://localhost:8000/health`
- **Dokumentasi interaktif (Swagger):** `http://localhost:8000/docs`
- **ReDoc:** `http://localhost:8000/redoc`

---

## Endpoint API

### Auth

| Method | Path | Deskripsi |
|--------|------|-----------|
| `POST` | `/api/auth/register` | Daftar akun baru |
| `POST` | `/api/auth/login` | Login, dapatkan JWT |
| `GET` | `/api/auth/me` | Profil pengguna aktif |
| `PUT` | `/api/auth/profile` | Update nama & email |
| `PUT` | `/api/auth/password` | Ubah password |
| `POST` | `/api/auth/logout` | Logout (invalidasi di klien) |

### Subscription

| Method | Path | Deskripsi |
|--------|------|-----------|
| `GET` | `/api/subscription/plans` | Daftar paket langganan aktif |
| `GET` | `/api/subscription/status` | Status PRO pengguna (aktif/kapan berakhir) |
| `POST` | `/api/subscription/upgrade` | Upgrade ke PRO |

### Sound Packs

| Method | Path | Deskripsi |
|--------|------|-----------|
| `GET` | `/api/sound-packs` | Katalog Marketplace (opsional query `?q=`) |
| `GET` | `/api/sound-packs/owned` | Daftar pack milik pengguna |
| `POST` | `/api/sound-packs/{id}/buy` | Beli Sound Pack |

### Payments

| Method | Path | Deskripsi |
|--------|------|-----------|
| `GET` | `/api/payments` | Riwayat transaksi pengguna |
| `GET` | `/api/payments/{id}` | Detail satu transaksi |

### AI & Quota

| Method | Path | Deskripsi |
|--------|------|-----------|
| `GET` | `/api/ai/quota` | Sisa kuota AI harian |
| `POST` | `/api/ai/scan` | Catat hasil scan & perbarui kuota |

### Scenes & Settings

| Method | Path | Deskripsi |
|--------|------|-----------|
| `GET` | `/api/scenes` | Daftar kelas suasana/cuaca AI |
| `GET` | `/api/settings` | Semua pengaturan aplikasi |
| `GET` | `/api/settings/{key}` | Satu pengaturan berdasarkan kunci |

---

## Catatan Klien Flutter

- Gunakan base URL `http://10.0.2.2:8000` pada Android Emulator.
- Simpan JWT di memori saja (atau `flutter_secure_storage` untuk produksi).
- Jika API tidak dapat dijangkau, aplikasi tetap berjalan dalam mode demo/offline.

---

## Produksi

1. Ganti `JWT_SECRET` dengan string acak ≥ 32 karakter.
2. Jalankan di belakang reverse proxy (Nginx/Caddy) dengan HTTPS.
3. Set `CORS_ORIGINS` hanya ke domain yang sah.
4. Gunakan user MySQL dengan hak akses terbatas (bukan `root`).
