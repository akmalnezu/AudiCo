# AudiCo — Audio Imersif AI untuk Komik

**AudiCo** adalah aplikasi mobile Android (*screen overlay*) pemutar audio ambient adaptif berbasis AI yang menghadirkan suasana suara secara *real-time* saat membaca komik, webtoon, manga, atau novel di layar HP.

AudiCo memadukan **3 lapisan audio dinamis**—**Ambient Latar**, **Ambient Mood**, dan **Oneshot SFX**—yang otomatis menyesuaikan adegan pada panel komik, lengkap dengan kontrol praktis langsung dari panel notifikasi Android tanpa mengganggu layar baca.

---

## Layanan & URL Produksi

| Layanan | URL | Platform |
|---|---|---|
| **Landing Page & Download APK** | https://audico.art | Cloudflare Pages (`audico-web`) |
| **Web Admin Panel** | https://admin.audico.art | Cloudflare Pages (`audico-admin`) |
| **Backend REST API** | https://api.audico.art | Cloudflare Python Workers (`audico-api`) |
| **Object Storage (Audio & Cover)** | https://cdn.audico.art | Cloudflare R2 (`audico-soundpacks`) |
| **Database** | TiDB Cloud Serverless (MySQL-compatible + HTTPS SQL Gateway) | TiDB Cloud |

---

## Arsitektur & Fitur Utama

- **Screen Overlay Universal:** Bekerja di atas aplikasi baca komik atau browser apa saja (Webtoon, Manga Plus, Mihon/Tachiyomi, PDF, Chrome/Brave/Edge) tanpa perlu mengimpor file komik.
- **AI Deteksi Panel Real-Time:** Memindai cuplikan frame sementara di memori (RAM) menggunakan **Gemini AI** (tanpa pernah merekam atau menyimpan layar komik ke disk/database).
- **Sistem Gabungan Soundpack (*Merged Pool*):** Soundpack bawaan **Original** selalu tersedia di dalam APK; soundpack Marketplace (*Fantasy & Medieval*, *Romance & Slice of Life*, maupun pack baru dari Admin Panel) dapat di-preview secara *streaming* dari Cloudflare R2, diunduh ke penyimpanan lokal HP setelah dibeli, dan dihapus kembali untuk menghemat ruang tanpa kehilangan hak kepemilikan akun.
- **Autentikasi Ganda & UID 7 Digit:** Mendukung Email + Kata Sandi (wajib verifikasi kode OTP 6 digit via Brevo HTTP API) dan **Google Sign-In**, diikat oleh `user_id` 7 digit angka berkombinasi.
- **Pembayaran In-App Midtrans Core API:** Mendukung QRIS, Transfer Bank Virtual Account (BCA, BNI, BRI, Mandiri, Permata), E-Wallet (GoPay, ShopeePay, DANA, OVO), dan Gerai Retail (Indomaret & Alfamart).
- **Fitur AudiCo Pro:** Sesi AI tanpa batas (*unlimited*), **Haptic Feedback** saat adegan aksi terdeteksi, dan **3D Spatial Audio**.
- **Web Admin Panel Terpisah:** Tambah/edit/hapus soundpack, upload cover & file audio 3 kategori langsung ke Cloudflare R2 tanpa update aplikasi, kelola status PRO, berikan soundpack manual, serta pantau log aktivitas user & admin.

---

## Struktur Direktori Proyek

```text
AudiCo/
├── lib/                        # Kode sumber aplikasi Flutter (Android & Web)
│   ├── models/                 # Model SoundPack dinamis & manifest
│   ├── screens/                # Beranda, Marketplace, Riwayat, Profil, Detail Akun, Pengaturan Soundpack
│   ├── services/               # ApiService, AudioService, SoundpackStorage, ScreenScannerService, GoogleAuthService
│   ├── theme/                  # Tema resmi AudiCo (#133A27 & #D7F858)
│   └── widgets/                # Komponen UI & logo SVG/CustomPaint
├── android/                    # Konfigurasi Android native (Screen Capture, Overlay, Launcher Icon)
├── assets/
│   ├── images/                 # Logo & aset gambar aplikasi
│   └── audio/Original/         # 14 file audio bawaan Soundpack Original (ter-bundle di APK)
├── backend/                    # Backend FastAPI (Cloudflare Python Workers + lokal)
│   ├── src/
│   │   ├── entry.py            # Entrypoint ASGI Cloudflare Python Workers + R2 APK streaming (/download/apk)
│   │   ├── app.py              # Aplikasi utama FastAPI, ORM SQLAlchemy, Auth, Payment, Soundpack
│   │   ├── admin_router.py     # Endpoint REST API Admin Panel
│   │   ├── scanner.py          # Modul AI Deteksi Panel (Gemini REST + Merged Pool Resolver)
│   │   ├── soundpack_manifest.py # Registry dinamis soundpack & fallback chain
│   │   ├── r2_storage.py       # Klien pure-Python AWS SigV4 untuk Cloudflare R2
│   │   ├── tidb_http_dbapi.py  # Driver DB-API 2.0 HTTPS untuk TiDB Cloud Serverless
│   │   └── auth_utils.py       # Pure-Python PBKDF2, HS256 JWT, Brevo/Resend HTTP OTP, Google OAuth
│   ├── pyproject.toml          # Dependensi pure-Python untuk pywrangler
│   ├── wrangler.jsonc          # Konfigurasi Cloudflare Worker, R2 binding, & vars
│   ├── upload_assets_to_r2.ps1 # Skrip unggah 40 file MP3 ke Cloudflare R2
│   └── .env.example            # Template environment variables
├── admin_web/                  # Web Admin Panel statis (Cloudflare Pages: audico-admin)
└── landing_page/               # Website Landing Page & Download APK (Cloudflare Pages: audico-web)
```

---

## Tutorial Penggunaan Aplikasi (Untuk Pengguna)

### 1. Unduh & Instal APK di Android
1. Buka **https://audico.art** dari browser HP Android Anda.
2. Klik tombol **Download APK (Android)** — file `AudiCo-v1.0.0.apk` akan langsung terunduh.
3. Buka file APK dari notifikasi atau folder *Downloads*.
4. Jika muncul peringatan keamanan Android, ketuk **Setelan → Izinkan dari sumber ini** (*Install from Unknown Sources*), lalu ketuk **Instal**.

### 2. Daftar atau Masuk Akun
- **Dengan Google:** Ketuk **Sign in with Google** untuk masuk instan (nama & foto profil otomatis terisi).
- **Dengan Email & Kata Sandi:**
  1. Pilih tab **Daftar**, masukkan Nama Lengkap, Email, dan Kata Sandi, lalu ketuk **Daftar**.
  2. Cek kotak masuk email Anda untuk **kode OTP 6 digit**, masukkan ke halaman verifikasi OTP, dan akun otomatis aktif.
- Sesi login tersimpan otomatis sehingga Anda tidak perlu login ulang saat membuka aplikasi kembali.

### 3. Aktifkan Izin Screen Overlay & Mulai Membaca Komik
1. Setelah masuk, berikan izin **Tampil di atas aplikasi lain** (*Display over other apps*) dan izin **Tangkapan Layar** (*Screen Capture*) saat diminta.
2. Di menu **Beranda**, ketuk **Mulai Scan Layar**.
3. Buka aplikasi baca komik atau browser favorit Anda (Webtoon, Manga Plus, Mihon, PDF, dll.).
4. **AI Deteksi Panel** akan membaca suasana panel secara otomatis dan memutar audio ambient + SFX dengan transisi *fade* mulus.
5. Tarik panel notifikasi Android untuk mengontrol pemutaran, atau ketuk **Hentikan Scan Layar** di aplikasi untuk langsung mematikan scan beserta seluruh audio.

### 4. Menggunakan Marketplace & Pengaturan Soundpack
1. Buka tab **Marketplace** untuk melihat daftar soundpack tematik (*Fantasy & Medieval*, *Romance & Slice of Life*, atau pack baru lainnya).
2. Ketuk salah satu soundpack untuk **mendengarkan preview audio** (berjalan *streaming* langsung dari Cloudflare R2 tanpa memakan memori HP).
3. Untuk membeli, ketuk **Beli**, pilih metode pembayaran (**QRIS / VA Bank / E-Wallet / Gerai Retail**), lalu selesaikan pembayaran langsung di dalam aplikasi.
4. Setelah lunas, ketuk **Unduh Soundpack** agar file MP3 tersimpan di HP dan siap digunakan AI Deteksi Panel.
5. Buka **Profil → Pengaturan Soundpack** untuk mengaktifkan/menonaktifkan pack mana saja yang ingin digabungkan (*Merged Pool*), atau **Hapus dari Perangkat** untuk menghemat ruang penyimpanan HP (hak kepemilikan tetap aman dan bisa diunduh ulang kapan saja; **Soundpack Original** terlindungi dan tidak dapat dihapus).

### 5. Mengelola Profil, Detail Akun & Fitur Pro
- **Profil:** Melihat ringkasan akun, **UID 7 digit** (tap untuk salin), Audio Mixer, status Pro, dan Riwayat Transaksi (tap item riwayat untuk melihat detail pembelian).
- **Detail Akun:** Ubah nama tampilan, cek metode masuk aktif, buat/ubah kata sandi, atau **Reset Kata Sandi** (wajib konfirmasi kode OTP email).
- **Audio Mixer & Fitur Pro:** Atur volume Ambient & SFX secara terpisah, serta aktifkan **Haptic Feedback** dan **3D Spatial Audio** (khusus pengguna Pro).

---

## Tutorial Penggunaan Web Admin Panel

1. Buka **https://admin.audico.art** di browser.
2. Login menggunakan email dan kata sandi administrator (`ADMIN_EMAIL` & `ADMIN_PASSWORD`).
3. **Tab Dashboard:** Melihat statistik total akun, user PRO aktif, total soundpack, jumlah track AI, dan aktivitas terbaru.
4. **Tab Soundpack & AI:**
   - Klik **+ Tambah Soundpack** untuk membuat pack baru (Nama, Deskripsi, Genre, Harga).
   - Pilih pack di sebelah kiri, lalu klik **Upload Cover / Ganti Cover** untuk mengunggah gambar banner (PNG/JPG/WEBP, maks 5 MB) ke Cloudflare R2.
   - Pilih sub-tab **Ambient Latar**, **Ambient Mood**, atau **Oneshot SFX**, isi Kode Scene / Trigger AI, Label Deskriptif, pilih file audio (`.mp3`/`.ogg`/`.wav`/`.m4a`), lalu klik **Upload Audio** — langsung tersinkronisasi ke AI Deteksi Panel tanpa update aplikasi!
5. **Tab Akun, PRO & Akses:** Cari pengguna berdasarkan **UID 7 digit**, email, atau nama untuk mengaktifkan/mencabut status PRO, memberikan soundpack secara manual, atau menghapus akun.
6. **Tab Log Aktivitas:** Pantau seluruh aktivitas transaksi user (`user.pro.checkout`, `user.pro.activated`, `user.pack.checkout`, `user.pack.purchased`), login, dan aksi administratif.

---

## Panduan Developer (Lokal & Deploy Cloud)

### Prasyarat
- **Flutter SDK** (`>= 3.24`)
- **Python** (`>= 3.12`)
- **Node.js** (`>= 20`) & `npx wrangler`
- Akun **Cloudflare** (Workers, Pages, R2), **TiDB Cloud Serverless**, **Brevo** (Email OTP), **Gemini API**, **Midtrans**, dan **Google Cloud OAuth**.

### 1. Menjalankan Backend Secara Lokal
```powershell
cd C:\Project\AudiCo\backend
python -m venv .venv
.venv\Scripts\activate
pip install fastapi sqlalchemy pymysql httpx pydantic-settings email-validator python-multipart python-dotenv uvicorn[standard]

# Salin template env dan isi kredensial lokal Anda
copy .env.example .env

# Jalankan server lokal
uvicorn app:app --reload --host 0.0.0.0 --port 8000
```

### 2. Deploy Backend ke Cloudflare Python Workers
```powershell
cd C:\Project\AudiCo\backend
.venv\Scripts\activate
pip install uv workers-py
npx wrangler login

# Daftarkan seluruh secret produksi (sekali saja)
npx wrangler secret put DB_HOST
npx wrangler secret put DB_USER
npx wrangler secret put DB_PASSWORD
npx wrangler secret put JWT_SECRET
npx wrangler secret put GOOGLE_CLIENT_ID
npx wrangler secret put GEMINI_API_KEY
npx wrangler secret put MIDTRANS_SERVER_KEY
npx wrangler secret put EMAIL_API_KEY
npx wrangler secret put ADMIN_EMAIL
npx wrangler secret put ADMIN_PASSWORD
npx wrangler secret put R2_ACCESS_KEY_ID
npx wrangler secret put R2_SECRET_ACCESS_KEY

# Deploy Worker
uv run pywrangler deploy
```

### 3. Upload Aset Audio & APK ke Cloudflare R2
```powershell
cd C:\Project\AudiCo\backend

# Upload 40 file MP3 soundpack bawaan ke R2
powershell -ExecutionPolicy Bypass -File .\upload_assets_to_r2.ps1

# Upload file APK rilis untuk tombol Download di Landing Page
npx wrangler r2 object put audico-soundpacks/releases/audico-v1.0.0.apk --file C:\Project\AudiCo\build\app\outputs\flutter-apk\app-release.apk --content-type application/vnd.android.package-archive --remote
```

### 4. Deploy Web Admin Panel & Landing Page ke Cloudflare Pages
```powershell
# Deploy Web Admin Panel (admin.audico.art)
cd C:\Project\AudiCo\admin_web
npx wrangler pages deploy . --project-name=audico-admin --branch=main

# Deploy Landing Page (audico.art)
cd C:\Project\AudiCo\landing_page
npx wrangler pages deploy . --project-name=audico-web --branch=main
```

### 5. Menjalankan & Build Aplikasi Flutter
```powershell
cd C:\Project\AudiCo

# Jalankan langsung di HP Android terhubung ke Backend Cloud
flutter run --dart-define=AUDICO_API_URL=https://api.audico.art

# Build APK Rilis (hanya membawa Soundpack Original, pack Marketplace diunduh dari R2)
flutter build apk --release --dart-define=AUDICO_API_URL=https://api.audico.art
```

---

## Lisensi & Kontak
Dikembangkan untuk proyek **AudiCo — Audio Imersif untuk Komik**.  
Dukungan & pertanyaan: `support@audico.app`
