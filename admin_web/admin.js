const STORAGE_TOKEN = "audico_admin_token";
const STORAGE_API = "audico_admin_api_url";

const CONFIG_API = ((window.AUDICO_CONFIG && window.AUDICO_CONFIG.API_BASE_URL) || "").trim().replace(/\/+$/, "");
const DEFAULT_API = CONFIG_API || (window.location.hostname === "localhost" || window.location.hostname === "127.0.0.1"
  ? window.location.origin
  : "");

let apiBase = (localStorage.getItem(STORAGE_API) || DEFAULT_API).replace(/\/+$/, "");
let token = localStorage.getItem(STORAGE_TOKEN) || "";
let allPacks = [];
let selectedPackId = null;
let selectedCategory = "ambient_setting";

function resolvePreviewUrl(url) {
  if (!url) return "";
  if (url.startsWith("http://") || url.startsWith("https://")) return url;
  return `${apiBase}${url.startsWith("/") ? url : "/" + url}`;
}

function handleCoverError(img, rawUrl) {
  if (img.dataset.proxied) return;
  img.dataset.proxied = "1";
  if (rawUrl && (rawUrl.startsWith("http://") || rawUrl.startsWith("https://"))) {
    img.src = `${apiBase}/api/media/proxy?url=${encodeURIComponent(rawUrl)}`;
  }
}

const CATEGORY_LABELS = {
  ambient_setting: "Ambient Latar",
  ambient_mood: "Ambient Mood",
  sfx: "Oneshot SFX",
};

function showToast(msg, isError = false) {
  const el = document.getElementById("toast");
  el.textContent = msg;
  el.style.background = isError ? "#b42318" : "#123f32";
  el.classList.remove("hidden");
  clearTimeout(window._toastTimer);
  window._toastTimer = setTimeout(() => el.classList.add("hidden"), 3400);
}

function rupiah(n) {
  return "Rp" + Number(n || 0).toLocaleString("id-ID");
}

function fmtDate(iso) {
  if (!iso) return "-";
  const d = new Date(iso.endsWith("Z") ? iso : iso + "Z");
  return d.toLocaleString("id-ID", { dateStyle: "medium", timeStyle: "short" });
}

async function apiFetch(path, opts = {}) {
  const headers = Object.assign({}, opts.headers || {});
  if (token) headers["Authorization"] = `Bearer ${token}`;
  if (opts.json !== undefined) {
    headers["Content-Type"] = "application/json";
    opts.body = JSON.stringify(opts.json);
    delete opts.json;
  }
  const res = await fetch(`${apiBase}${path}`, { ...opts, headers });
  const text = await res.text();
  let data = {};
  try { data = text ? JSON.parse(text) : {}; } catch (_) {}
  if (!res.ok) {
    if (res.status === 401 || res.status === 403) {
      if (path !== "/api/admin/login") doLogout();
    }
    const detail = typeof data.detail === "object" ? (data.detail.message || JSON.stringify(data.detail)) : (data.detail || `HTTP ${res.status}`);
    throw new Error(detail);
  }
  return data;
}

// ---------------------------------------------------------------------------
// Auth & Navigation
// ---------------------------------------------------------------------------

document.getElementById("login-api-url").value = apiBase;

document.getElementById("login-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  const errEl = document.getElementById("login-error");
  errEl.classList.add("hidden");
  apiBase = (document.getElementById("login-api-url").value.trim() || window.location.origin).replace(/\/+$/, "");
  localStorage.setItem(STORAGE_API, apiBase);

  const btn = document.getElementById("login-btn");
  btn.disabled = true;
  btn.textContent = "Memeriksa...";
  try {
    const res = await apiFetch("/api/admin/login", {
      method: "POST",
      json: {
        email: document.getElementById("login-email").value.trim(),
        password: document.getElementById("login-password").value,
      },
    });
    token = res.access_token;
    localStorage.setItem(STORAGE_TOKEN, token);
    enterApp(res.user);
  } catch (err) {
    errEl.textContent = err.message;
    errEl.classList.remove("hidden");
  } finally {
    btn.disabled = false;
    btn.textContent = "Masuk ke Admin Panel";
  }
});

function doLogout() {
  token = "";
  localStorage.removeItem(STORAGE_TOKEN);
  document.getElementById("app-view").classList.add("hidden");
  document.getElementById("login-view").classList.remove("hidden");
}

document.getElementById("logout-btn").addEventListener("click", doLogout);

function enterApp(user) {
  document.getElementById("login-view").classList.add("hidden");
  document.getElementById("app-view").classList.remove("hidden");
  document.getElementById("admin-identity").textContent = `${user.name} (UID: ${user.user_id})\n${user.email}`;
  loadDashboard();
  loadSoundpacks();
  loadUsers();
  loadLogs();
}

document.querySelectorAll(".nav-item").forEach((btn) => {
  btn.addEventListener("click", () => {
    document.querySelectorAll(".nav-item").forEach((b) => b.classList.remove("active"));
    document.querySelectorAll(".tab-panel").forEach((p) => p.classList.add("hidden"));
    btn.classList.add("active");
    document.getElementById(`tab-${btn.dataset.tab}`).classList.remove("hidden");
    if (btn.dataset.tab === "dashboard") loadDashboard();
    if (btn.dataset.tab === "soundpacks") loadSoundpacks();
    if (btn.dataset.tab === "users") loadUsers();
    if (btn.dataset.tab === "logs") loadLogs();
  });
});

// Auto-restore session
(async function boot() {
  if (!token) return;
  try {
    const me = await apiFetch("/api/auth/me");
    if (me && me.is_admin) {
      enterApp(me);
    } else {
      doLogout();
    }
  } catch (_) {
    doLogout();
  }
})();

// ---------------------------------------------------------------------------
// Dashboard
// ---------------------------------------------------------------------------

async function loadDashboard() {
  try {
    const [stats, logs] = await Promise.all([
      apiFetch("/api/admin/stats"),
      apiFetch("/api/admin/logs?limit=10"),
    ]);
    document.getElementById("stat-users").textContent = stats.total_users;
    document.getElementById("stat-pro").textContent = stats.active_pro_users;
    document.getElementById("stat-packs").textContent = stats.total_soundpacks;
    document.getElementById("stat-tracks").textContent = stats.total_tracks;
    document.getElementById("dashboard-logs").innerHTML = renderLogsTable(logs);
  } catch (err) {
    showToast(err.message, true);
  }
}

// ---------------------------------------------------------------------------
// Soundpacks & Scene Classes (3 Audio Categories)
// ---------------------------------------------------------------------------

async function loadSoundpacks() {
  try {
    allPacks = await apiFetch("/api/admin/soundpacks");
    renderPackList();
    if (selectedPackId) {
      const found = allPacks.find((p) => p.id === selectedPackId);
      if (found) renderPackDetail(found);
      else selectedPackId = null;
    } else if (allPacks.length > 0) {
      selectedPackId = allPacks[0].id;
      renderPackDetail(allPacks[0]);
    }
  } catch (err) {
    showToast(err.message, true);
  }
}

function renderPackList() {
  const wrap = document.getElementById("pack-list");
  wrap.innerHTML = allPacks.map((p) => {
    const coverSrc = resolvePreviewUrl(p.cover_image_url);
    return `
    <div class="pack-item ${p.id === selectedPackId ? "selected" : ""}" onclick="selectPack('${p.id}')">
      <div style="display:flex;gap:10px;align-items:center">
        ${coverSrc
          ? `<img class="pack-thumb" src="${coverSrc}" alt="${p.title}" onerror="handleCoverError(this, '${coverSrc}')" />`
          : `<div class="pack-thumb placeholder">🎵</div>`}
        <div style="flex:1;min-width:0">
          <div class="pack-head">
            <span class="pack-title">${p.title}</span>
            <span class="badge ${p.is_origin ? "badge-origin" : "badge-premium"}">${p.is_origin ? "ORIGINAL" : rupiah(p.price)}</span>
          </div>
          <div class="muted" style="margin-top:4px">${p.total_tracks} track • ${p.genres.join(", ") || "Umum"}</div>
        </div>
      </div>
    </div>
  `;
  }).join("");
}

function selectPack(id) {
  selectedPackId = id;
  renderPackList();
  const pack = allPacks.find((p) => p.id === id);
  if (pack) renderPackDetail(pack);
}

function renderPackDetail(pack) {
  const card = document.getElementById("pack-detail-card");
  const tracks = pack.tracks[selectedCategory] || [];
  const coverSrc = resolvePreviewUrl(pack.cover_image_url);
  const primaryCat = pack.is_origin ? "BAWAAN" : ((pack.genres && pack.genres[0]) || "TEMA").toUpperCase();
  card.innerHTML = `
    <div class="pack-banner-wrap">
      ${coverSrc
        ? `<img class="pack-banner-img" src="${coverSrc}" alt="${pack.title}" onerror="handleCoverError(this, '${coverSrc}')" />
           <div class="pack-banner-scrim"></div>`
        : `<div class="pack-banner-placeholder">Belum ada gambar cover • Klik "Upload Cover" untuk pratinjau sesuai ukuran Marketplace</div>`}
      <span class="pack-banner-pill left">${primaryCat}</span>
      <span class="pack-banner-pill right">${pack.total_tracks} audio</span>
      <label class="pack-banner-upload-btn">
        ${coverSrc ? "Ganti Cover" : "Upload Cover"}
        <input type="file" id="pack-cover-input" accept="image/png,image/jpeg,image/webp,.png,.jpg,.jpeg,.webp" style="display:none" />
      </label>
    </div>

    <div class="pack-head" style="margin-bottom:12px;align-items:flex-start;gap:14px">
      <div style="flex:1;min-width:0">
        <h3 style="margin-bottom:4px">${pack.title} <span class="badge ${pack.is_origin ? "badge-origin" : "badge-premium"}">${pack.is_origin ? "ORIGINAL • TERLINDUNGI" : rupiah(pack.price)}</span></h3>
        <p class="muted">${pack.description || "Tanpa deskripsi"}</p>
        <p class="muted" style="margin-top:4px">Slug AI: <span class="mono">${pack.slug}</span> • Genre: ${pack.genres.join(", ") || "-"}</p>
      </div>
      <div style="display:flex;gap:8px;flex-wrap:wrap">
        <button class="btn-secondary btn-sm" onclick="openPackModal('${pack.id}')">Edit Info</button>
        ${pack.is_origin ? "" : `<button class="btn-danger btn-sm" onclick="deletePack('${pack.id}', '${pack.title.replace(/'/g, "\\'")}')">Hapus Pack</button>`}
      </div>
    </div>

    <div class="sub-tabs">
      ${Object.entries(CATEGORY_LABELS).map(([key, label]) => `
        <button class="sub-tab ${selectedCategory === key ? "active" : ""}" onclick="switchCategory('${key}')">
          ${label} (${(pack.tracks[key] || []).length})
        </button>
      `).join("")}
    </div>

    <div class="upload-box">
      <strong style="font-size:13px;color:#123f32">Upload Audio ke ${CATEGORY_LABELS[selectedCategory]} (Otomatis Sinkron ke AI Deteksi Panel)</strong>
      <form id="track-upload-form" class="upload-grid" style="margin-top:8px">
        <div>
          <label style="margin-top:0">Kode Scene / Trigger AI</label>
          <input type="text" id="tr-code" required placeholder="mis. neon_alley" />
        </div>
        <div>
          <label style="margin-top:0">Label Deskriptif</label>
          <input type="text" id="tr-name" required placeholder="mis. Gang Neon Kota" />
        </div>
        <div>
          <label style="margin-top:0">File Audio (.mp3/.ogg/.wav)</label>
          <input type="file" id="tr-file" accept=".mp3,.ogg,.wav,.m4a,audio/*" required />
        </div>
        <div>
          <button type="submit" class="btn-primary btn-sm" style="width:100%;height:39px">Upload Audio</button>
        </div>
      </form>
    </div>

    <div>
      ${tracks.length === 0
        ? `<div class="empty-state">Belum ada track pada kategori ${CATEGORY_LABELS[selectedCategory]}.</div>`
        : tracks.map((t) => `
          <div class="track-row">
            <div class="track-meta">
              <strong>${t.name} ${t.is_active ? "" : '<span class="badge badge-free">Nonaktif</span>'}</strong>
              <small>code: ${t.code} • file: ${t.default_audio_path}</small>
            </div>
            <div style="display:flex;align-items:center;gap:8px;flex-wrap:wrap">
              ${t.preview_url ? `<audio controls preload="none" src="${resolvePreviewUrl(t.preview_url)}"></audio>` : ""}
              <button class="btn-secondary btn-sm" onclick="toggleTrackActive('${t.id}', ${!t.is_active})">${t.is_active ? "Nonaktifkan" : "Aktifkan"}</button>
              <button class="btn-danger btn-sm" onclick="deleteTrack('${t.id}', '${t.code}')">Hapus</button>
            </div>
          </div>
        `).join("")}
    </div>
  `;

  document.getElementById("pack-cover-input").addEventListener("change", async (e) => {
    const file = e.target.files[0];
    if (!file) return;
    const fd = new FormData();
    fd.append("file", file);
    showToast("Mengunggah gambar cover ke Cloudflare R2...");
    try {
      const updated = await apiFetch(`/api/admin/soundpacks/${pack.id}/cover`, {
        method: "POST",
        body: fd,
      });
      const idx = allPacks.findIndex((p) => p.id === pack.id);
      if (idx >= 0) allPacks[idx] = updated;
      renderPackList();
      renderPackDetail(updated);
      showToast("Gambar cover soundpack berhasil diperbarui!");
    } catch (err) {
      showToast(err.message, true);
    } finally {
      e.target.value = "";
    }
  });

  document.getElementById("track-upload-form").addEventListener("submit", async (e) => {
    e.preventDefault();
    const fileInput = document.getElementById("tr-file");
    if (!fileInput.files.length) return;
    const fd = new FormData();
    fd.append("audio_category", selectedCategory);
    fd.append("code", document.getElementById("tr-code").value.trim());
    fd.append("name", document.getElementById("tr-name").value.trim());
    fd.append("file", fileInput.files[0]);
    try {
      const updated = await apiFetch(`/api/admin/soundpacks/${pack.id}/tracks`, {
        method: "POST",
        body: fd,
      });
      allPacks = allPacks.map((p) => (p.id === updated.id ? updated : p));
      renderPackList();
      renderPackDetail(updated);
      showToast("Audio berhasil diupload & disinkronkan ke AI Deteksi Panel!");
    } catch (err) {
      showToast(err.message, true);
    }
  });
}

function switchCategory(cat) {
  selectedCategory = cat;
  const pack = allPacks.find((p) => p.id === selectedPackId);
  if (pack) renderPackDetail(pack);
}

function openPackModal(editId = null) {
  const pack = editId ? allPacks.find((p) => p.id === editId) : null;
  document.getElementById("pack-modal-title").textContent = pack ? "Edit Soundpack" : "Tambah Soundpack Baru";
  document.getElementById("pack-id").value = pack ? pack.id : "";
  document.getElementById("pack-title").value = pack ? pack.title : "";
  document.getElementById("pack-desc").value = pack ? pack.description : "";
  document.getElementById("pack-genres").value = pack ? pack.genres.join(", ") : "";
  document.getElementById("pack-price").value = pack ? pack.price : 25000;
  document.getElementById("pack-price").disabled = Boolean(pack && pack.is_origin);
  document.getElementById("pack-modal").classList.remove("hidden");
}

function closeModal(id) {
  document.getElementById(id).classList.add("hidden");
}

document.getElementById("pack-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  const id = document.getElementById("pack-id").value;
  const payload = {
    title: document.getElementById("pack-title").value.trim(),
    description: document.getElementById("pack-desc").value.trim(),
    genres: document.getElementById("pack-genres").value.split(",").map((s) => s.trim()).filter(Boolean),
    price: parseInt(document.getElementById("pack-price").value, 10) || 0,
  };
  try {
    const saved = await apiFetch(id ? `/api/admin/soundpacks/${id}` : "/api/admin/soundpacks", {
      method: id ? "PUT" : "POST",
      json: payload,
    });
    closeModal("pack-modal");
    selectedPackId = saved.id;
    await loadSoundpacks();
    showToast(id ? "Soundpack diperbarui & disinkronkan ke AI!" : "Soundpack baru ditambahkan!");
  } catch (err) {
    showToast(err.message, true);
  }
});

async function deletePack(id, title) {
  if (!confirm(`Yakin ingin menghapus soundpack "${title}" beserta seluruh track audionya?`)) return;
  try {
    await apiFetch(`/api/admin/soundpacks/${id}`, { method: "DELETE" });
    if (selectedPackId === id) selectedPackId = null;
    await loadSoundpacks();
    showToast(`Soundpack "${title}" berhasil dihapus.`);
  } catch (err) {
    showToast(err.message, true);
  }
}

async function toggleTrackActive(sceneId, active) {
  try {
    await apiFetch(`/api/admin/scene-classes/${sceneId}`, {
      method: "PUT",
      json: { is_active: active },
    });
    await loadSoundpacks();
    showToast("Status track diperbarui di AI Deteksi Panel.");
  } catch (err) {
    showToast(err.message, true);
  }
}

async function deleteTrack(sceneId, code) {
  if (!confirm(`Hapus track/scene class "${code}"?`)) return;
  try {
    await apiFetch(`/api/admin/scene-classes/${sceneId}`, { method: "DELETE" });
    await loadSoundpacks();
    showToast(`Track "${code}" dihapus.`);
  } catch (err) {
    showToast(err.message, true);
  }
}

// ---------------------------------------------------------------------------
// Users, PRO & Soundpack Entitlements
// ---------------------------------------------------------------------------

async function loadUsers() {
  const q = document.getElementById("user-search").value.trim();
  try {
    const users = await apiFetch(`/api/admin/users${q ? `?q=${encodeURIComponent(q)}` : ""}`);
    const wrap = document.getElementById("users-list");
    if (!users.length) {
      wrap.innerHTML = `<div class="empty-state">Tidak ada akun yang cocok dengan pencarian.</div>`;
      return;
    }
    wrap.innerHTML = users.map((u) => `
      <div class="user-card">
        <div class="user-top">
          <div>
            <strong style="font-size:15.5px">${u.name}</strong>
            ${u.is_admin ? '<span class="badge badge-admin">ADMIN</span>' : ""}
            <span class="badge ${u.is_pro ? "badge-pro" : "badge-free"}">${u.is_pro ? `PRO s/d ${fmtDate(u.pro_ends_at)}` : "GRATIS"}</span>
            <div class="muted mono" style="margin-top:4px">UID: ${u.user_id} • ${u.email}</div>
            <div class="muted" style="margin-top:2px">Metode: ${u.auth_provider} • Transaksi: ${u.payment_count} • Daftar: ${fmtDate(u.created_at)}</div>
          </div>
        </div>
        <div class="chip-list">
          <span class="chip">Origin (Bawaan)</span>
          ${u.owned_soundpacks.map((sp) => `
            <span class="chip">
              ${sp.title}
              <button title="Cabut soundpack" onclick="revokeUserPack('${u.user_id}', '${sp.sound_pack_id}', '${sp.title.replace(/'/g, "\\'")}')">×</button>
            </span>
          `).join("")}
        </div>
        <div class="user-actions">
          <button class="btn-primary btn-sm" onclick="openProModal('${u.user_id}', '${u.name.replace(/'/g, "\\'")}')">${u.is_pro ? "Perpanjang PRO" : "Kasih PRO"}</button>
          ${u.is_pro ? `<button class="btn-secondary btn-sm" onclick="revokePro('${u.user_id}', '${u.email}')">Hapus PRO</button>` : ""}
          <button class="btn-secondary btn-sm" onclick="openGrantPackModal('${u.user_id}', '${u.name.replace(/'/g, "\\'")}')">+ Kasih Soundpack</button>
          <button class="btn-secondary btn-sm" onclick="filterLogsByUser('${u.user_id}')">Lihat Log</button>
          <button class="btn-secondary btn-sm" onclick="openRenameUserModal('${u.user_id}', '${u.name.replace(/'/g, "\\'")}')">Ganti Nama</button>
          ${u.is_admin ? "" : `<button class="btn-danger btn-sm" onclick="deleteUser('${u.user_id}', '${u.email}')">Hapus Akun</button>`}
        </div>
      </div>
    `).join("");
  } catch (err) {
    showToast(err.message, true);
  }
}

document.getElementById("user-search").addEventListener("keydown", (e) => {
  if (e.key === "Enter") loadUsers();
});

function openProModal(uid, name) {
  document.getElementById("pro-user-id").value = uid;
  document.getElementById("pro-modal-user").textContent = `${name} (UID: ${uid})`;
  document.getElementById("pro-days").value = 30;
  document.getElementById("pro-ends-at").value = "";
  document.getElementById("pro-modal").classList.remove("hidden");
}

function openRenameUserModal(uid, currentName) {
  document.getElementById("rename-user-uid").value = uid;
  const inputEl = document.getElementById("rename-user-name");
  inputEl.value = currentName || "";
  document.getElementById("rename-user-subtitle").textContent = `${currentName} (UID: ${uid})`;
  document.getElementById("rename-user-modal").classList.remove("hidden");
  setTimeout(() => inputEl.focus(), 50);
}

document.getElementById("rename-user-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  const uid = document.getElementById("rename-user-uid").value.trim();
  const name = document.getElementById("rename-user-name").value.trim();
  if (!uid || !name) return;
  try {
    await apiFetch(`/api/admin/users/${encodeURIComponent(uid)}/name`, {
      method: "PUT",
      json: { name },
    });
    closeModal("rename-user-modal");
    await loadUsers();
    showToast(`Nama user UID ${uid} berhasil diubah menjadi "${name}".`);
  } catch (err) {
    showToast(err.message, true);
  }
});

document.getElementById("pro-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  const uid = document.getElementById("pro-user-id").value;
  const endsAtVal = document.getElementById("pro-ends-at").value;
  const payload = endsAtVal
    ? { ends_at: new Date(endsAtVal).toISOString() }
    : { duration_days: parseInt(document.getElementById("pro-days").value, 10) || 30 };
  try {
    await apiFetch(`/api/admin/users/${uid}/pro`, { method: "POST", json: payload });
    closeModal("pro-modal");
    await loadUsers();
    showToast("Status PRO pengguna berhasil diaktifkan!");
  } catch (err) {
    showToast(err.message, true);
  }
});

async function revokePro(uid, email) {
  if (!confirm(`Cabut status PRO untuk ${email} (UID: ${uid})?`)) return;
  try {
    await apiFetch(`/api/admin/users/${uid}/pro`, { method: "DELETE" });
    await loadUsers();
    showToast("Status PRO berhasil dicabut.");
  } catch (err) {
    showToast(err.message, true);
  }
}

function openGrantPackModal(uid, name) {
  document.getElementById("grant-pack-user-id").value = uid;
  document.getElementById("grant-pack-user").textContent = `${name} (UID: ${uid})`;
  const sel = document.getElementById("grant-pack-select");
  const premium = allPacks.filter((p) => !p.is_origin);
  sel.innerHTML = premium.map((p) => `<option value="${p.id}">${p.title} (${rupiah(p.price)})</option>`).join("");
  document.getElementById("grant-pack-modal").classList.remove("hidden");
}

document.getElementById("grant-pack-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  const uid = document.getElementById("grant-pack-user-id").value;
  const packId = document.getElementById("grant-pack-select").value;
  try {
    await apiFetch(`/api/admin/users/${uid}/soundpacks`, {
      method: "POST",
      json: { sound_pack_id: packId },
    });
    closeModal("grant-pack-modal");
    await loadUsers();
    showToast("Akses soundpack berhasil diberikan ke user!");
  } catch (err) {
    showToast(err.message, true);
  }
});

async function revokeUserPack(uid, packId, title) {
  if (!confirm(`Cabut soundpack "${title}" dari UID ${uid}?`)) return;
  try {
    await apiFetch(`/api/admin/users/${uid}/soundpacks/${packId}`, { method: "DELETE" });
    await loadUsers();
    showToast(`Soundpack "${title}" dicabut dari user.`);
  } catch (err) {
    showToast(err.message, true);
  }
}

async function deleteUser(uid, email) {
  const typed = prompt(`KONFIRMASI HAPUS AKUN\nKetik UID "${uid}" untuk menghapus permanen akun ${email} beserta seluruh relasi datanya:`);
  if (typed !== uid) {
    if (typed !== null) showToast("UID konfirmasi tidak cocok. Penghapusan dibatalkan.", true);
    return;
  }
  try {
    await apiFetch(`/api/admin/users/${uid}`, { method: "DELETE" });
    await loadUsers();
    showToast(`Akun ${email} (UID ${uid}) berhasil dihapus.`);
  } catch (err) {
    showToast(err.message, true);
  }
}

// ---------------------------------------------------------------------------
// Activity Logs
// ---------------------------------------------------------------------------

function filterLogsByUser(uid) {
  document.getElementById("log-uid-filter").value = uid;
  document.querySelector('.nav-item[data-tab="logs"]').click();
}

async function loadLogs() {
  const params = new URLSearchParams();
  const actor = document.getElementById("log-actor-filter").value;
  const uid = document.getElementById("log-uid-filter").value.trim();
  const action = document.getElementById("log-action-filter").value.trim();
  if (actor) params.set("actor_type", actor);
  if (uid) params.set("user_id", uid);
  if (action) params.set("action", action);
  try {
    const rows = await apiFetch(`/api/admin/logs?${params.toString()}`);
    document.getElementById("logs-table").innerHTML = renderLogsTable(rows);
  } catch (err) {
    showToast(err.message, true);
  }
}

function renderLogsTable(rows) {
  if (!rows.length) return `<div class="empty-state">Belum ada log aktivitas.</div>`;
  return `
    <table>
      <thead>
        <tr><th>Waktu</th><th>Aktor</th><th>UID Aktor / Target</th><th>Aksi</th><th>Detail</th></tr>
      </thead>
      <tbody>
        ${rows.map((r) => `
          <tr>
            <td class="muted">${fmtDate(r.created_at)}</td>
            <td><span class="badge ${r.actor_type === "admin" ? "badge-admin" : "badge-user"}">${r.actor_type.toUpperCase()}</span></td>
            <td class="mono">${r.actor_id || "-"} ${r.target_user_id ? `→ ${r.target_user_id}` : ""}</td>
            <td class="mono">${r.action}</td>
            <td>${r.details}</td>
          </tr>
        `).join("")}
      </tbody>
    </table>
  `;
}
