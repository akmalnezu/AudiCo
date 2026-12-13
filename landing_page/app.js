(() => {
  const cfg = window.AUDICO_LANDING_CONFIG || {
    APK_DOWNLOAD_URL: "#",
    APP_VERSION: "v1.0.0",
    APK_FILE_SIZE: "~85 MB",
    MIN_ANDROID: "Android 8.0+",
    PRO_PRICE_TEXT: "Rp 29.000",
    PRO_PRICE_PERIOD: "/ bulan",
    PRO_PRICE_NOTE: "Atau Rp 79.000 / Lifetime • Pembayaran via QRIS, VA Bank, E-Wallet, & Gerai Retail",
    CONTACT_EMAIL: "support@audico.app",
  };

  // 1. Terapkan variabel konfigurasi dari config.js ke elemen DOM
  document.querySelectorAll("[data-config]").forEach((el) => {
    const key = el.getAttribute("data-config");
    if (key && cfg[key] !== undefined) {
      el.textContent = cfg[key];
    }
  });

  const apkBtn = document.getElementById("apk-download-btn");
  if (apkBtn && cfg.APK_DOWNLOAD_URL) {
    apkBtn.setAttribute("href", cfg.APK_DOWNLOAD_URL);
  }

  const emailLink = document.getElementById("contact-email-link");
  if (emailLink && cfg.CONTACT_EMAIL) {
    emailLink.textContent = cfg.CONTACT_EMAIL;
    emailLink.setAttribute("href", `mailto:${cfg.CONTACT_EMAIL}`);
  }

  const yearEl = document.getElementById("footer-year");
  if (yearEl) {
    yearEl.textContent = String(new Date().getFullYear());
  }

  // 2. Menu navigasi mobile
  const mobileBtn = document.getElementById("mobile-menu-btn");
  const mobileMenu = document.getElementById("mobile-menu");
  if (mobileBtn && mobileMenu) {
    mobileBtn.addEventListener("click", () => {
      mobileMenu.classList.toggle("hidden");
    });
    mobileMenu.querySelectorAll(".mobile-nav-link").forEach((link) => {
      link.addEventListener("click", () => mobileMenu.classList.add("hidden"));
    });
  }

  // 3. Interaktivitas Mockup Hero (Play/Pause + Ganti Adegan & Soundpack)
  const SCENES = {
    rain: {
      title: "Detected: Rain / Tense Scene",
      pack: "Soundpack: Original • 3 Layer Aktif",
      setting: "Rain",
      mood: "Heartbeat",
      sfx: "Sword Fight",
    },
    fantasy: {
      title: "Detected: Castle / Heroic Battle",
      pack: "Soundpack: Fantasy & Medieval",
      setting: "Castle Ambience",
      mood: "Heroic Theme",
      sfx: "Arcane Blast",
    },
    romance: {
      title: "Detected: Cafe / Warm Romantic",
      pack: "Soundpack: Romance & Slice of Life",
      setting: "Cafe Chill",
      mood: "Warm Romantic",
      sfx: "Door Bell",
    },
  };

  let isPlaying = true;
  const playBtn = document.getElementById("mockup-play-btn");
  const pauseIcon = document.getElementById("mockup-pause-icon");
  const playIcon = document.getElementById("mockup-play-icon");
  const eqWrap = document.getElementById("hero-equalizer");

  function syncPlayState() {
    if (!eqWrap || !pauseIcon || !playIcon) return;
    eqWrap.classList.toggle("eq-paused", !isPlaying);
    pauseIcon.classList.toggle("hidden", !isPlaying);
    playIcon.classList.toggle("hidden", isPlaying);
  }

  if (playBtn) {
    playBtn.addEventListener("click", () => {
      isPlaying = !isPlaying;
      syncPlayState();
    });
  }

  document.querySelectorAll(".scene-chip").forEach((chip) => {
    chip.addEventListener("click", () => {
      const key = chip.getAttribute("data-scene");
      const sc = SCENES[key];
      if (!sc) return;

      document.getElementById("mockup-scene-title").textContent = sc.title;
      document.getElementById("mockup-pack-label").textContent = sc.pack;
      document.getElementById("layer-setting").textContent = sc.setting;
      document.getElementById("layer-mood").textContent = sc.mood;
      document.getElementById("layer-sfx").textContent = sc.sfx;

      document.querySelectorAll(".scene-chip").forEach((c) => {
        const active = c === chip;
        c.className = active
          ? "scene-chip rounded-lg bg-[#D7F858] px-2.5 py-1 text-[10px] font-bold text-[#133A27]"
          : "scene-chip rounded-lg bg-white/10 px-2.5 py-1 text-[10px] font-semibold text-[#B8C9C0] hover:bg-white/15";
      });

      if (!isPlaying) {
        isPlaying = true;
        syncPlayState();
      }
    });
  });

  // 4. FAQ Accordion Interaktif
  document.querySelectorAll(".faq-trigger").forEach((trigger) => {
    trigger.addEventListener("click", () => {
      const item = trigger.closest(".faq-item");
      if (!item) return;
      const wasOpen = item.classList.contains("open");
      document.querySelectorAll(".faq-item").forEach((el) => el.classList.remove("open"));
      if (!wasOpen) {
        item.classList.add("open");
      }
    });
  });

  // 5. Modal Kebijakan Privasi & Syarat Ketentuan
  const LEGAL_CONTENT = {
    privacy: {
      title: "Kebijakan Privasi AudiCo",
      html: `
        <p><strong class="text-white">1. Privasi Tangkapan Layar:</strong> Frame panel komik yang dipindai oleh AudiCo hanya diproses sementara di memori (RAM) untuk mengenali suasana adegan dan langsung dibuang. AudiCo tidak pernah merekam video layar maupun menyimpan gambar komik Anda ke penyimpanan atau database.</p>
        <p><strong class="text-white">2. Data Akun &amp; Transaksi:</strong> Kami hanya menyimpan informasi identitas akun dasar (nama, email, dan UID 7 digit), status langganan Pro, serta riwayat kepemilikan soundpack agar dapat dipulihkan kapan saja saat Anda login di perangkat lain.</p>
        <p><strong class="text-white">3. Keamanan Pembayaran:</strong> Seluruh transaksi pembayaran diproses melalui gateway resmi Midtrans. AudiCo tidak menyimpan informasi kartu atau kredensial perbankan Anda.</p>
        <p><strong class="text-white">4. Kontak Privasi:</strong> Untuk permintaan penghapusan data akun atau pertanyaan privasi, hubungi kami di <strong class="text-[#D7F858]">${cfg.CONTACT_EMAIL}</strong>.</p>
      `,
    },
    terms: {
      title: "Syarat & Ketentuan AudiCo",
      html: `
        <p><strong class="text-white">1. Penggunaan Aplikasi:</strong> AudiCo adalah aplikasi pendamping audio adaptif untuk membaca komik digital. Pengguna bertanggung jawab penuh atas konten yang dibaca pada perangkat masing-masing.</p>
        <p><strong class="text-white">2. Soundpack &amp; Langganan Pro:</strong> Soundpack Original tersedia gratis untuk seluruh pengguna. Soundpack Marketplace yang dibeli terikat permanen pada UID akun Anda dan dapat diunduh ulang kapan saja. Manfaat AudiCo Pro berlaku aktif sesuai durasi paket yang dipilih.</p>
        <p><strong class="text-white">3. Pembaruan Layanan:</strong> Kami dapat memperbarui katalog soundpack, peningkatan model AI deteksi adegan, dan keamanan sistem secara berkala demi kenyamanan pengguna.</p>
      `,
    },
  };

  const modal = document.getElementById("legal-modal");
  const modalTitle = document.getElementById("legal-modal-title");
  const modalBody = document.getElementById("legal-modal-body");
  const closeModal = () => {
    if (!modal) return;
    modal.classList.add("hidden");
    modal.classList.remove("flex");
  };

  document.querySelectorAll("[data-modal]").forEach((btn) => {
    btn.addEventListener("click", () => {
      const type = btn.getAttribute("data-modal");
      const content = LEGAL_CONTENT[type];
      if (!content || !modal) return;
      modalTitle.textContent = content.title;
      modalBody.innerHTML = content.html;
      modal.classList.remove("hidden");
      modal.classList.add("flex");
    });
  });

  const closeBtn = document.getElementById("legal-modal-close");
  const okBtn = document.getElementById("legal-modal-ok");
  if (closeBtn) closeBtn.addEventListener("click", closeModal);
  if (okBtn) okBtn.addEventListener("click", closeModal);
  if (modal) {
    modal.addEventListener("click", (e) => {
      if (e.target === modal) closeModal();
    });
  }
  document.addEventListener("keydown", (e) => {
    if (e.key === "Escape") closeModal();
  });
})();
