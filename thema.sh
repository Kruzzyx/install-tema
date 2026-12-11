#!/bin/bash
# ============================================================
#  Glass Theme v3 untuk Pterodactyl Panel 1.x  (1 file)
#  Pasang   : sudo bash tema.sh
#  Hapus    : sudo bash tema.sh uninstall
#  Lokasi lain: PANEL_DIR=/path/panel sudo -E bash tema.sh
# ============================================================
set -e

PANEL_DIR="${PANEL_DIR:-/var/www/pterodactyl}"
PUB="$PANEL_DIR/public/themes/glass"
WRAPPER="$PANEL_DIR/resources/views/templates/wrapper.blade.php"
ADMIN_LAYOUT="$PANEL_DIR/resources/views/layouts/admin.blade.php"
ROUTES="$PANEL_DIR/routes/admin.php"
CTRL="$PANEL_DIR/app/Http/Controllers/Admin/GlassThemeController.php"
VIEW_DIR="$PANEL_DIR/resources/views/admin/theme"
JSON="$PANEL_DIR/storage/app/glass-theme.json"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

say() { echo "[*] $*"; }
die() { echo "[!] $*" >&2; exit 1; }

[ "$EUID" -eq 0 ] || die "Jalankan sebagai root: sudo bash $0"
for f in "$WRAPPER" "$ADMIN_LAYOUT" "$ROUTES"; do
  [ -f "$f" ] || die "File tidak ditemukan: $f  (set PANEL_DIR yang benar)"
done
command -v php >/dev/null 2>&1 || die "php tidak ditemukan"

clear_cache() {
  say "Membersihkan cache..."
  (cd "$PANEL_DIR" && php artisan view:clear >/dev/null 2>&1; php artisan route:clear >/dev/null 2>&1; php artisan config:clear >/dev/null 2>&1) \
    || echo "[!] Jalankan manual: php artisan view:clear && php artisan route:clear"
}

fix_owner() {
  OWNER="$(stat -c '%U:%G' "$PANEL_DIR/artisan" 2>/dev/null || echo 'www-data:www-data')"
  chown -R "$OWNER" "$PUB" "$VIEW_DIR" "$CTRL" "$WRAPPER" "$ADMIN_LAYOUT" "$ROUTES" 2>/dev/null || true
  [ -f "$JSON" ] && chown "$OWNER" "$JSON" 2>/dev/null || true
  chmod -R u+rwX,g+rX,o+rX "$PUB" 2>/dev/null || true
}

strip_markers() {
  sed -i '/<!-- glass-theme -->/,/<!-- \/glass-theme -->/d' "$WRAPPER" "$ADMIN_LAYOUT"
  sed -i '/^\/\/ glass-theme$/,/^\/\/ \/glass-theme$/d' "$ROUTES"
}

if [ "$1" = "uninstall" ]; then
  say "Menghapus Glass Theme..."
  strip_markers
  rm -rf "$PUB" "$VIEW_DIR" "$CTRL" "$JSON"
  clear_cache
  echo "[OK] Tema dihapus. Refresh panel dengan Ctrl+F5."
  exit 0
fi

# ---------- backup (sekali saja) ----------
for f in "$WRAPPER" "$ADMIN_LAYOUT" "$ROUTES"; do
  [ -f "$f.glass.bak" ] || cp "$f" "$f.glass.bak"
done
say "Backup dibuat (*.glass.bak)"

mkdir -p "$PUB/uploads" "$VIEW_DIR"

say "Menulis glass.css ..."
cat > "$PUB/glass.css" <<'__GLASS_CSS__'
/* ============================================================
   Glass Theme v2 untuk Pterodactyl 1.x  (CSS)
   Variabel diatur dari Admin -> Theme (lewat glass.js)
   ============================================================ */

:root {
  --g-accent: #7dd3fc;
  --g-accent2: #a78bfa;
  --g-a: .08;
  --g-blur: 18px;
  --g-r: 16px;
  --g-bgc: #0b0d22;
  --g-grain: .09;
  --g-fill: rgba(255,255,255,var(--g-a));
  --g-fill2: rgba(255,255,255,calc(var(--g-a) + .06));
  --g-line: rgba(255,255,255,.16);
  --g-text: #eef1ff;
  --g-mute: #aab1d4;
  --g-shadow: 0 10px 40px rgba(0,0,0,.35), inset 0 1px 0 rgba(255,255,255,.12);
  --g-font: Inter, "SF Pro Text", system-ui, -apple-system, "Segoe UI", Roboto, sans-serif;
}

/* ---------- Dasar ---------- */
html { background: var(--g-bgc) !important; }
body, #app, #app > div {
  background: transparent !important;
  color: var(--g-text);
  font-family: var(--g-font);
}
::selection { background: color-mix(in srgb, var(--g-accent) 40%, transparent); }

/* Lenis */
html.lenis, html.lenis body { height: auto; }
.lenis.lenis-smooth { scroll-behavior: auto !important; }
.lenis.lenis-smooth [data-lenis-prevent] { overscroll-behavior: contain; }
.lenis.lenis-stopped { overflow: hidden; }

/* ---------- Latar belakang ---------- */
#glass-bg { position: fixed; inset: 0; z-index: -1; overflow: hidden; background: var(--g-bgc); pointer-events: none; }
#glass-bg .glass-layer { position: absolute; inset: 0; }
#glass-bg video, #glass-bg .g-img { position: absolute; inset: 0; width: 100%; height: 100%; object-fit: cover; background-size: cover; background-position: center; }
#glass-bg .g-blob { position: absolute; width: 62vmax; height: 62vmax; border-radius: 50%; opacity: .75; will-change: transform; }
#glass-dim { position: absolute; inset: 0; }

/* ---------- Grain ---------- */
#glass-grain {
  position: fixed; inset: -50%; z-index: 2147482000; pointer-events: none;
  opacity: var(--g-grain); mix-blend-mode: overlay;
  background-image: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='220' height='220'%3E%3Cfilter id='n'%3E%3CfeTurbulence type='fractalNoise' baseFrequency='.85' numOctaves='3' stitchTiles='stitch'/%3E%3CfeColorMatrix values='0 0 0 0 1 0 0 0 0 1 0 0 0 0 1 0 0 0 .9 0'/%3E%3C/filter%3E%3Crect width='100%25' height='100%25' filter='url(%23n)'/%3E%3C/svg%3E");
  animation: g-grain 1s steps(6) infinite;
}
@keyframes g-grain {
  0% { transform: translate(0,0); } 20% { transform: translate(-3%,2%); } 40% { transform: translate(2%,-3%); }
  60% { transform: translate(-2%,-1%); } 80% { transform: translate(3%,3%); } 100% { transform: translate(0,0); }
}

/* ---------- Permukaan kaca (diberi tanda oleh glass.js) ---------- */
[data-glass] { background-image: none !important; }
[data-glass="outer"], [data-glass="bar"] {
  background-color: var(--g-fill) !important;
  -webkit-backdrop-filter: blur(var(--g-blur)) saturate(150%);
  backdrop-filter: blur(var(--g-blur)) saturate(150%);
  border: 1px solid var(--g-line) !important;
  box-shadow: var(--g-shadow) !important;
}
[data-glass="outer"] { border-radius: var(--g-r) !important; }
[data-glass="bar"] { border-width: 0 0 1px 0 !important; border-radius: 0 !important; background-color: rgba(10,12,30,.5) !important; }
[data-glass="inner"] { background-color: rgba(255,255,255,.05) !important; border-color: rgba(255,255,255,.1) !important; }
[data-glass="bare"] { background-color: transparent !important; box-shadow: none !important; }
[data-glass="mask"] { -webkit-backdrop-filter: blur(8px); backdrop-filter: blur(8px); background-color: rgba(5,6,18,.55) !important; }
a[data-glass="outer"]:hover, [data-glass="outer"][role="button"]:hover {
  background-color: var(--g-fill2) !important;
  border-color: color-mix(in srgb, var(--g-accent) 55%, transparent) !important;
}

/* ---------- Bento grid (dashboard) ---------- */
[data-bento] {
  display: grid !important;
  grid-template-columns: repeat(auto-fill, minmax(290px, 1fr));
  grid-auto-flow: dense; gap: 14px;
}
[data-bento] > * { margin: 0 !important; min-width: 0; }
[data-bento] > :not([data-bento-item]) { grid-column: 1 / -1; }
[data-bento-item] { flex-wrap: wrap; overflow: hidden; align-items: flex-start; height: 100%; }
[data-bento-item] > div { min-width: 0; }
[data-bento-hero] { grid-column: span 2; }
@media (max-width: 700px) { [data-bento-hero] { grid-column: auto; } }

/* ---------- Tombol & input ---------- */
button, .btn { transition: filter .15s ease; }
button:hover:not(:disabled) { filter: brightness(1.12); }
button[class*="bg-blue"], button[class*="primary"], .bg-blue-600, .bg-primary-500, .bg-primary-600 {
  background-image: linear-gradient(135deg, var(--g-accent2), var(--g-accent)) !important;
  color: #0b0d22 !important; border-color: transparent !important; font-weight: 600;
}
button, input, select, textarea { border-radius: 10px; }
input, select, textarea {
  background-color: rgba(255,255,255,.06) !important;
  border: 1px solid var(--g-line) !important;
  color: var(--g-text) !important;
}
input::placeholder, textarea::placeholder { color: var(--g-mute); }
input:focus, select:focus, textarea:focus {
  outline: none !important; border-color: var(--g-accent) !important;
  box-shadow: 0 0 0 3px color-mix(in srgb, var(--g-accent) 28%, transparent) !important;
}
select option { background: #15183a; color: var(--g-text); }
:focus-visible { outline: 2px solid var(--g-accent); outline-offset: 2px; }

/* ---------- Console & editor ---------- */
.xterm, .xterm .xterm-viewport, .xterm .xterm-screen { background: transparent !important; }
.ace_editor, .ace_editor .ace_gutter { background: rgba(8,10,24,.55) !important; }
.ace_editor .ace_marker-layer .ace_active-line { background: rgba(255,255,255,.06) !important; }
.cm-editor, .cm-editor .cm-gutters { background: rgba(8,10,24,.55) !important; }

/* ---------- Scrollbar ---------- */
::-webkit-scrollbar { width: 10px; height: 10px; }
::-webkit-scrollbar-track { background: transparent; }
::-webkit-scrollbar-thumb { background: rgba(255,255,255,.2); border-radius: 10px; border: 2px solid transparent; background-clip: content-box; }
::-webkit-scrollbar-thumb:hover { background: rgba(255,255,255,.34); background-clip: content-box; }

/* ============================================================
   ADMIN (AdminLTE)
   ============================================================ */
body.skin-blue, body.skin-blue .wrapper, .wrapper, .content-wrapper, .right-side, .main-footer {
  background: transparent !important; color: var(--g-text);
}
.main-footer { border-top: 1px solid var(--g-line) !important; color: var(--g-mute); }
.main-header .logo, .main-header .navbar {
  background: rgba(10,12,30,.55) !important;
  -webkit-backdrop-filter: blur(var(--g-blur)); backdrop-filter: blur(var(--g-blur));
  border-bottom: 1px solid var(--g-line);
}
.main-header .navbar .nav > li > a, .main-header .logo { color: var(--g-text) !important; }
.main-header .navbar .nav > li > a:hover { background: rgba(255,255,255,.08) !important; }
.main-sidebar, .left-side {
  background: rgba(10,12,30,.5) !important;
  -webkit-backdrop-filter: blur(var(--g-blur)); backdrop-filter: blur(var(--g-blur));
  border-right: 1px solid var(--g-line);
}
.sidebar-menu > li.header { background: transparent !important; color: var(--g-mute) !important; }
.sidebar-menu > li > a { color: var(--g-mute) !important; border-left: 3px solid transparent; transition: background .15s, color .15s; }
.sidebar-menu > li:hover > a, .sidebar-menu > li.active > a {
  color: var(--g-text) !important; background: rgba(255,255,255,.08) !important; border-left-color: var(--g-accent);
}
.sidebar-menu .treeview-menu { background: rgba(0,0,0,.18) !important; }
.sidebar-menu .treeview-menu > li > a { color: var(--g-mute) !important; }

.content-header > h1, .content-header > h1 > small, .content h1, .content h2, .content h3, .content h4, .content label, .content p, .content td, .content th { color: var(--g-text) !important; }
.content-header > h1 > small, .help-block, .text-muted, small { color: var(--g-mute) !important; }
.content-header > .breadcrumb > li > a { color: var(--g-mute) !important; }
.content-header > .breadcrumb > .active { color: var(--g-text) !important; }

.box, .info-box, .small-box, .nav-tabs-custom, .callout, .panel, .well, .modal-content, .dropdown-menu, .popover, .alert {
  background: var(--g-fill) !important;
  -webkit-backdrop-filter: blur(var(--g-blur)) saturate(150%);
  backdrop-filter: blur(var(--g-blur)) saturate(150%);
  border: 1px solid var(--g-line) !important;
  border-radius: var(--g-r) !important;
  box-shadow: var(--g-shadow) !important;
  color: var(--g-text) !important;
}
.small-box > .inner h3, .small-box > .inner p, .small-box .small-box-footer { color: var(--g-text) !important; }
.small-box .icon { color: rgba(255,255,255,.18) !important; }
.small-box > .small-box-footer { background: rgba(0,0,0,.18) !important; border-radius: 0 0 var(--g-r) var(--g-r); }
.box-header, .box-body, .box-footer, .box-header.with-border, .box-footer, .modal-header, .modal-footer, .nav-tabs-custom > .tab-content {
  background: transparent !important; border-color: var(--g-line) !important; color: var(--g-text);
}
.box.box-primary, .box.box-info, .box.box-danger, .box.box-success, .box.box-warning { border-top: 2px solid var(--g-accent) !important; }
.nav-tabs-custom > .nav-tabs { border-bottom-color: var(--g-line) !important; }
.nav-tabs-custom > .nav-tabs > li > a { color: var(--g-mute) !important; }
.nav-tabs-custom > .nav-tabs > li.active { border-top-color: var(--g-accent) !important; }
.nav-tabs-custom > .nav-tabs > li.active > a { background: rgba(255,255,255,.08) !important; color: var(--g-text) !important; }
.modal-backdrop.in { opacity: 1 !important; background: rgba(5,6,18,.55) !important; -webkit-backdrop-filter: blur(6px); backdrop-filter: blur(6px); }
.dropdown-menu > li > a { color: var(--g-text) !important; }
.dropdown-menu > li > a:hover { background: rgba(255,255,255,.1) !important; }
.alert-danger { border-left: 3px solid #f87171 !important; } .alert-success { border-left: 3px solid #4ade80 !important; }
.alert-warning { border-left: 3px solid #fbbf24 !important; } .alert-info { border-left: 3px solid var(--g-accent) !important; }

.table, .table > thead > tr > th, .table > tbody > tr > td, .table > tbody > tr > th, .table-bordered, .table-bordered > thead > tr > th, .table-bordered > tbody > tr > td {
  background: transparent !important; border-color: var(--g-line) !important; color: var(--g-text);
}
.table-hover > tbody > tr:hover > td, .table-striped > tbody > tr:nth-of-type(odd) > td { background: rgba(255,255,255,.05) !important; }
.form-control, .input-group-addon, .select2-container--default .select2-selection--single, .select2-container--default .select2-selection--multiple {
  background: rgba(255,255,255,.06) !important; border: 1px solid var(--g-line) !important; color: var(--g-text) !important; border-radius: 10px !important;
}
.form-control[disabled], .form-control[readonly] { opacity: .65; }
.btn { border-radius: 10px !important; border: 0; }
.btn-default { background: rgba(255,255,255,.1) !important; color: var(--g-text) !important; border: 1px solid var(--g-line) !important; }
.btn-primary { background-image: linear-gradient(135deg, var(--g-accent2), var(--g-accent)) !important; background-color: transparent !important; color: #0b0d22 !important; font-weight: 600; }
.login-box-body, .login-box { background: transparent !important; }
a { color: var(--g-accent); }
hr { border-color: var(--g-line) !important; }
code, pre { background: rgba(0,0,0,.3) !important; color: var(--g-accent) !important; border: 1px solid var(--g-line); border-radius: 8px; }

@media (prefers-reduced-motion: reduce) {
  *, *::before, *::after { animation-duration: .01ms !important; animation-iteration-count: 1 !important; transition-duration: .01ms !important; }
  #glass-grain { animation: none; }
}
@supports not ((backdrop-filter: blur(1px)) or (-webkit-backdrop-filter: blur(1px))) {
  [data-glass="outer"], [data-glass="bar"], .box, .modal-content, .main-sidebar { background: rgba(27,29,58,.94) !important; }
}

/* ============================================================
   v3 – penyamaan dengan preview + selector cadangan
   ============================================================ */

/* Cadangan: kelas Tailwind bawaan panel (jika dipakai langsung di className) */
.bg-neutral-900:not([data-glass]), .bg-neutral-800:not([data-glass]),
.bg-neutral-700:not([data-glass]), .bg-neutral-600:not([data-glass]) {
  background-color: var(--g-fill) !important;
  -webkit-backdrop-filter: blur(var(--g-blur)) saturate(150%);
  backdrop-filter: blur(var(--g-blur)) saturate(150%);
}
.bg-neutral-900:not([data-glass]) { background-color: rgba(10,12,30,.5) !important; }
.text-neutral-100, .text-neutral-200 { color: var(--g-text) !important; }
.text-neutral-300, .text-neutral-400, .text-neutral-500 { color: var(--g-mute) !important; }

/* Navigasi atas & sub-navigasi: tab seperti di preview */
[data-glass="bar"] { position: sticky; top: 0; z-index: 20; }
[data-glass="bar"] a, [data-glass="bar"] button {
  color: var(--g-mute) !important; border-radius: 10px !important; padding-left: 14px; padding-right: 14px;
  transition: color .18s, background .18s, box-shadow .18s; box-shadow: none !important; border-bottom: 0 !important;
}
[data-glass="bar"] a:hover, [data-glass="bar"] button:hover {
  color: var(--g-text) !important; background: rgba(255,255,255,.08) !important;
}
[data-glass="bar"] a.active, [data-glass="bar"] a[aria-current="page"] {
  color: var(--g-text) !important; background: rgba(255,255,255,.12) !important;
  box-shadow: inset 0 -2px var(--g-accent) !important;
}

/* ---------- Halaman login / lupa password ---------- */
html.glass-auth #app form { width: 100%; max-width: 420px; margin: 0 auto; padding: 0 16px; box-sizing: border-box; }
html.glass-auth #app h2 { text-align: center; }
html.glass-auth #app form > div {
  display: block !important; margin: 0 !important; padding: 26px 22px !important;
  background: var(--g-fill) !important;
  -webkit-backdrop-filter: blur(var(--g-blur)) saturate(150%); backdrop-filter: blur(var(--g-blur)) saturate(150%);
  border: 1px solid var(--g-line) !important; border-radius: calc(var(--g-r) + 6px) !important;
  box-shadow: 0 24px 70px rgba(0,0,0,.45), inset 0 1px 0 rgba(255,255,255,.14) !important;
}
html.glass-auth #app form > div > div:first-child:not(:only-child) { display: none !important; } /* gambar dino */
html.glass-auth #app label { color: var(--g-text) !important; }
html.glass-auth #app input:not([type="checkbox"]) {
  width: 100%; min-height: 46px; padding: 10px 14px; box-sizing: border-box;
  background: rgba(255,255,255,.1) !important; color: #fff !important;
  border: 1px solid rgba(255,255,255,.28) !important; border-radius: 12px !important;
}
html.glass-auth #app input:focus { border-color: var(--g-accent) !important; }
html.glass-auth #app input:-webkit-autofill { -webkit-text-fill-color: #fff; transition: background-color 99999s; }
html.glass-auth #app button[type="submit"] {
  width: 100%; min-height: 46px; border: 0 !important; border-radius: 12px !important; font-weight: 700;
  background: linear-gradient(135deg, var(--g-accent2), var(--g-accent)) !important; color: #0b0d22 !important;
}
html.glass-auth #app a, html.glass-auth #app p { color: var(--g-mute) !important; }

/* Judul & teks umum */
#app h1, #app h2, #app h3 { color: var(--g-text) !important; letter-spacing: .005em; }
#app label { color: var(--g-mute); }
#app code, #app pre { background: rgba(0,0,0,.28) !important; border-radius: 8px; }
#app hr { border-color: var(--g-line) !important; }

/* Kartu server: lift & aksen seperti preview */
[data-bento-item], a[data-glass="outer"] { transition: transform .18s cubic-bezier(.2,.8,.2,1), border-color .18s, background-color .18s; }
[data-bento-item]:hover { transform: translateY(-3px); }

/* Progress / bar sumber daya */
#app [role="progressbar"], #app progress { accent-color: var(--g-accent); }

/* Tabel & daftar file */
#app table { border-collapse: separate; border-spacing: 0; }
#app tr:hover > td, #app tr:hover > th { background: rgba(255,255,255,.05) !important; }

/* Modal & dropdown */
.ReactModal__Content, [class*="ModalMask"] > div {
  background: rgba(24,26,56,.72) !important;
  -webkit-backdrop-filter: blur(var(--g-blur)) saturate(150%); backdrop-filter: blur(var(--g-blur)) saturate(150%);
  border: 1px solid var(--g-line) !important; border-radius: calc(var(--g-r) + 4px) !important;
  box-shadow: 0 24px 80px rgba(0,0,0,.5) !important;
}

/* Vignette halus agar latar tidak datar */
#glass-bg::after { content: ""; position: absolute; inset: 0; pointer-events: none;
  background: radial-gradient(120% 90% at 50% 0%, transparent 55%, rgba(0,0,0,.35) 100%); }
__GLASS_CSS__

say "Menulis glass.js ..."
cat > "$PUB/glass.js" <<'__GLASS_JS__'
/* ============================================================
   Glass Theme v2 untuk Pterodactyl 1.x  (JS)
   Butuh: GSAP, Lenis, Motion (dimuat dari CDN). Tanpa library
   pun tema tetap jalan, hanya animasinya sederhana.
   ============================================================ */
(function () {
  'use strict';

  var C = {
    bg_type: 'gradient', bg_color: '#0b0d22', c1: '#4c1d95', c2: '#0e7490', c3: '#9d174d',
    bg_image: '', bg_video: '', bg_blur: 0, bg_dim: 0.35,
    glass_alpha: 0.08, glass_blur: 18, grain: 0.09, radius: 16,
    accent: '#7dd3fc', accent2: '#a78bfa',
    bento: true, smooth: true
  };
  var U = window.GlassTheme || {};
  for (var k in U) if (Object.prototype.hasOwnProperty.call(U, k)) C[k] = U[k];

  var root = document.documentElement;
  var G = window.gsap, M = window.Motion;
  var reduce = !!(window.matchMedia && matchMedia('(prefers-reduced-motion: reduce)').matches);
  var isAdmin = /^\/admin(\/|$)/.test(location.pathname);
  var seen = new WeakSet(), animated = new WeakSet();
  var lastPath = location.pathname;

  function h(tag, id, cls, html) {
    var e = document.createElement(tag);
    if (id) e.id = id;
    if (cls) e.className = cls;
    if (html != null) e.innerHTML = html;
    return e;
  }
  function safe(fn) { try { fn(); } catch (e) { if (window.console) console.warn('[glass]', e); } }

  /* ---------- Variabel CSS ---------- */
  function vars() {
    var s = root.style;
    s.setProperty('--g-accent', C.accent);
    s.setProperty('--g-accent2', C.accent2);
    s.setProperty('--g-a', C.glass_alpha);
    s.setProperty('--g-blur', C.glass_blur + 'px');
    s.setProperty('--g-r', C.radius + 'px');
    s.setProperty('--g-bgc', C.bg_color);
    s.setProperty('--g-grain', C.grain);
  }

  /* ---------- Latar belakang ---------- */
  function background() {
    var wrap = h('div', 'glass-bg'), layer = h('div', '', 'glass-layer');
    if (C.bg_blur > 0) { layer.style.filter = 'blur(' + C.bg_blur + 'px)'; layer.style.transform = 'scale(1.08)'; }
    var t = C.bg_type;

    if (t === 'video' && C.bg_video) {
      var v = h('video');
      v.src = C.bg_video; v.muted = true; v.defaultMuted = true; v.loop = true; v.autoplay = true;
      v.playsInline = true; v.volume = 0; v.preload = 'auto';
      v.setAttribute('muted', ''); v.setAttribute('playsinline', '');
      layer.appendChild(v);
      v.addEventListener('volumechange', function () { if (!v.muted) v.muted = true; });
      var play = function () { var p = v.play(); if (p && p.catch) p.catch(function () {}); };
      play();
      document.addEventListener('touchstart', play, { once: true, passive: true });
      document.addEventListener('visibilitychange', function () { if (!document.hidden) play(); });
    } else if (t === 'image' && C.bg_image) {
      var i = h('div', '', 'g-img');
      i.style.backgroundImage = 'url("' + String(C.bg_image).replace(/"/g, '%22') + '")';
      layer.appendChild(i);
      if (G && !reduce) G.fromTo(i, { scale: 1.04 }, { scale: 1.12, duration: 30, ease: 'sine.inOut', yoyo: true, repeat: -1 });
    } else if (t === 'gradient') {
      [C.c1, C.c2, C.c3].forEach(function (c, n) {
        var b = h('div', '', 'g-blob');
        b.style.background = 'radial-gradient(circle at 50% 50%,' + c + ' 0%,transparent 68%)';
        b.style.left = [-12, 42, 12][n] + 'vw';
        b.style.top = [-18, 6, 42][n] + 'vh';
        layer.appendChild(b);
        if (G && !reduce) {
          G.to(b, {
            x: function () { return G.utils.random(-.2, .2) * innerWidth; },
            y: function () { return G.utils.random(-.16, .16) * innerHeight; },
            scale: function () { return G.utils.random(.8, 1.25); },
            duration: G.utils.random(14, 24), ease: 'sine.inOut', repeat: -1, yoyo: true, repeatRefresh: true
          });
        }
      });
    }
    wrap.appendChild(layer);
    var dim = h('div', 'glass-dim');
    dim.style.background = 'rgba(5,6,18,' + C.bg_dim + ')';
    wrap.appendChild(dim);
    document.body.insertBefore(wrap, document.body.firstChild);
    document.body.appendChild(h('div', 'glass-grain'));
  }

    /* ---------- Pemindai: tandai permukaan gelap sebagai "kaca" ---------- */
  var SKIP = { INPUT: 1, SELECT: 1, TEXTAREA: 1, BUTTON: 1, TD: 1, TH: 1, TR: 1, THEAD: 1, TBODY: 1, TABLE: 1,
    SVG: 1, PATH: 1, CANVAS: 1, IMG: 1, VIDEO: 1, OPTION: 1, SCRIPT: 1, STYLE: 1, LINK: 1, LABEL: 1, I: 1, SPAN: 1 };

  function rgb(c) {
    var m = String(c).match(/[\d.]+/g);
    if (!m || m.length < 3) return null;
    return { r: +m[0], g: +m[1], b: +m[2], a: m.length > 3 ? +m[3] : 1 };
  }
  function ancestorGlass(el, map) {
    for (var p = el.parentElement; p; p = p.parentElement) {
      var t = map.get(p) || p.getAttribute('data-glass');
      if (t === 'outer' || t === 'bar') return true;
    }
    return false;
  }

  function scan(nodes) {
    var list = [];
    nodes.forEach(function (n) {
      if (!n || n.nodeType !== 1) return;
      list.push(n);
      var all = n.querySelectorAll('*');
      for (var i = 0; i < all.length; i++) list.push(all[i]);
    });
    var vw = innerWidth, vh = innerHeight, decisions = new Map(), order = [];

    list.forEach(function (el) {
      if (seen.has(el)) return;
      if (SKIP[el.tagName] || (el.id && el.id.indexOf('glass-') === 0)) { seen.add(el); return; }
      if (el.closest('#glass-bg,#glass-grain,.xterm,.ace_editor,.cm-editor,.sidebar-menu,.main-header')) { seen.add(el); return; }
      if (isAdmin) return; /* admin di-style lewat CSS AdminLTE */
      var cs = getComputedStyle(el), c = rgb(cs.backgroundColor);
      if (!c || c.a === 0) return;
      var r = el.getBoundingClientRect();
      if (r.width < 1 || r.height < 1) return;
      var big = r.width >= vw * .85 && r.height >= vh * .85;

      if (big && c.a < 1 && (cs.position === 'fixed' || cs.position === 'absolute')) { decisions.set(el, 'mask'); order.push(el); return; }
      if (c.a < .4) return;
      var mx = Math.max(c.r, c.g, c.b) / 255, mn = Math.min(c.r, c.g, c.b) / 255, l = (mx + mn) / 2;
      var s = mx === mn ? 0 : (mx - mn) / (1 - Math.abs(2 * l - 1));
      if (l > .52 || s > .6) return;
      if (big) { decisions.set(el, 'bare'); order.push(el); return; }
      if (r.width < 110 || r.height < 34) return;
      if (r.top <= 2 && r.width >= vw * .95 && r.height <= 130) { decisions.set(el, 'bar'); order.push(el); return; }
      decisions.set(el, ancestorGlass(el, decisions) ? 'inner' : 'outer');
      order.push(el);
    });

    order.forEach(function (el) { seen.add(el); el.setAttribute('data-glass', decisions.get(el)); });
    window.__glassCount = (window.__glassCount || 0) + order.length;
  }

  /* ---------- Bento grid (dashboard) ---------- */
  function bento() {
    if (!C.bento || isAdmin || location.pathname !== '/') return;
    var as = document.querySelectorAll('#app a[href^="/server/"]');
    var groups = new Map();
    for (var i = 0; i < as.length; i++) {
      var item = as[i], hops = 0;
      while (hops < 2 && item.parentElement && item.parentElement.children.length === 1 && item.parentElement.id !== 'app') { item = item.parentElement; hops++; }
      var p = item.parentElement;
      if (!p) continue;
      if (!groups.has(p)) groups.set(p, []);
      groups.get(p).push(item);
    }
    groups.forEach(function (items, p) {
      if (items.length < 2) return;
      p.setAttribute('data-bento', '');
      items.forEach(function (it, n) {
        it.setAttribute('data-bento-item', '');
        if (n === 0) it.setAttribute('data-bento-hero', '');
      });
    });
  }

  /* ---------- Entrance (GSAP) ---------- */
  function entrance() {
    if (!G || reduce) return;
    var q = isAdmin ? '.content .box, .content .small-box, .content .info-box' : '#app [data-glass="outer"]';
    var t = [].slice.call(document.querySelectorAll(q)).filter(function (e) {
      return !animated.has(e) && e.getBoundingClientRect().top < innerHeight * 1.15;
    }).slice(0, 28);
    t.forEach(function (e) { animated.add(e); });
    if (t.length) G.fromTo(t, { opacity: 0, y: 20, scale: .985 },
      { opacity: 1, y: 0, scale: 1, duration: .65, ease: 'power3.out', stagger: { each: .045 }, clearProps: 'opacity,transform' });
  }

  /* ---------- Lenis (scroll halus) ---------- */
  function lenis() {
    if (!C.smooth || reduce || !window.Lenis) return;
    var l = new Lenis({
      duration: 1.1, smoothWheel: true,
      easing: function (t) { return Math.min(1, 1.001 - Math.pow(2, -10 * t)); },
      prevent: function (n) {
        return !!(n && n.closest && n.closest('[data-lenis-prevent],.xterm,.ace_editor,.cm-editor,.ReactModal__Content,.modal,textarea,select'));
      }
    });
    window.__glassLenis = l;
    if (G) { G.ticker.add(function (t) { l.raf(t * 1000); }); G.ticker.lagSmoothing(0); }
    else { (function raf(t) { l.raf(t); requestAnimationFrame(raf); })(0); }
  }
  function markScrollables() {
    var n = document.querySelectorAll('.xterm,.ace_editor,.cm-editor,.ReactModal__Content,.modal,textarea');
    for (var i = 0; i < n.length; i++) n[i].setAttribute('data-lenis-prevent', '');
  }

  /* ---------- Micro-animation (Motion) ---------- */
  function micro() {
    if (!M || !M.animate || reduce) return;
    var sel = 'button, .btn, a[data-glass], [data-bento-item]';
    function find(e) { return e.target && e.target.closest ? e.target.closest(sel) : null; }
    document.addEventListener('pointerover', function (e) {
      var t = find(e); if (!t || (e.relatedTarget && t.contains(e.relatedTarget))) return;
      M.animate(t, { y: -2 }, { duration: .18 });
    }, true);
    document.addEventListener('pointerout', function (e) {
      var t = find(e); if (!t || (e.relatedTarget && t.contains(e.relatedTarget))) return;
      M.animate(t, { y: 0, scale: 1 }, { duration: .22 });
    }, true);
    document.addEventListener('pointerdown', function (e) { var t = find(e); if (t) M.animate(t, { scale: .97 }, { duration: .1 }); }, true);
    document.addEventListener('pointerup', function (e) { var t = find(e); if (t) M.animate(t, { scale: 1 }, { duration: .22 }); }, true);
  }

  /* ---------- Menu admin ---------- */
  function adminMenu() {
    var m = document.querySelector('.sidebar-menu');
    if (!m || m.querySelector('[data-glass-menu]')) return;
    var li = document.createElement('li');
    li.setAttribute('data-glass-menu', '');
    if (/^\/admin\/theme/.test(location.pathname)) li.className = 'active';
    li.innerHTML = '<a href="/admin/theme"><i class="fa fa-magic"></i> <span>Theme</span></a>';
    var st = m.querySelector('a[href$="/admin/api"]') || m.querySelector('a[href$="/admin/settings"]');
    if (st && st.parentElement) st.parentElement.insertAdjacentElement('afterend', li); else m.appendChild(li);
  }

  /* ---------- Observer & routing ---------- */
  var queue = [], scheduled = false, entTimer = null;
  function flush() {
    scheduled = false;
    var q = queue; queue = [];
    safe(function () { scan(q); });
    safe(markScrollables);
    safe(bento);
    clearTimeout(entTimer); entTimer = setTimeout(function () { safe(entrance); }, 140);
  }
  function observe() {
    new MutationObserver(function (ms) {
      ms.forEach(function (m) {
        for (var i = 0; i < m.addedNodes.length; i++) {
          var n = m.addedNodes[i];
          if (n.nodeType === 1 && !(n.id && n.id.indexOf('glass-') === 0)) queue.push(n);
        }
      });
      if (queue.length && !scheduled) { scheduled = true; requestAnimationFrame(flush); }
    }).observe(document.body, { childList: true, subtree: true });
  }

  function authClass() { root.classList.toggle('glass-auth', !isAdmin && /^\/auth\//.test(location.pathname)); }
  function afterRoute() {
    authClass();
    safe(function () { scan([document.getElementById('app') || document.body]); });
    safe(bento); safe(entrance);
  }
  function onRoute() {
    var p = location.pathname;
    if (p === lastPath) return;
    lastPath = p;
    authClass();
    if (!/^\/admin/.test(p)) setTimeout(afterRoute, 60);
  }
  function patchHistory() {
    ['pushState', 'replaceState'].forEach(function (f) {
      var o = history[f];
      history[f] = function () { var r = o.apply(this, arguments); window.dispatchEvent(new Event('glass:route')); return r; };
    });
    window.addEventListener('popstate', onRoute);
    window.addEventListener('glass:route', onRoute);
  }

  /* ---------- Start ---------- */
  function init() {
    safe(vars);
    safe(background);
    safe(lenis);
    safe(micro);
    safe(observe);
    safe(patchHistory);
    safe(adminMenu);
    authClass();

    var afterFirst = function () { safe(function () { scan([document.getElementById('app') || document.body]); }); safe(bento); safe(entrance); };
    afterFirst();
    [600, 1600, 3200, 6000].forEach(function (ms) { setTimeout(afterFirst, ms); });
  }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init); else init();
})();
__GLASS_JS__

say "Menulis controller & halaman Admin -> Theme ..."
cat > "$CTRL" <<'__GLASS_PHP__'
<?php

namespace Pterodactyl\Http\Controllers\Admin;

use Illuminate\Http\Request;
use Pterodactyl\Http\Controllers\Controller;

class GlassThemeController extends Controller
{
    const DEFAULTS = [
        'admin_only' => false,
        'owner_id' => null,
        'bg_type' => 'gradient',
        'bg_color' => '#0b0d22',
        'c1' => '#4c1d95',
        'c2' => '#0e7490',
        'c3' => '#9d174d',
        'bg_image' => '',
        'bg_video' => '',
        'bg_blur' => 0,
        'bg_dim' => 0.35,
        'glass_alpha' => 0.08,
        'glass_blur' => 18,
        'grain' => 0.09,
        'radius' => 16,
        'accent' => '#7dd3fc',
        'accent2' => '#a78bfa',
        'bento' => true,
        'smooth' => true,
    ];

    public static function load(): array
    {
        $p = storage_path('app/glass-theme.json');
        $d = file_exists($p) ? json_decode(file_get_contents($p), true) : [];

        return array_merge(self::DEFAULTS, array_intersect_key(is_array($d) ? $d : [], self::DEFAULTS));
    }

    // Dipakai langsung oleh layout, jadi semua halaman & semua user selalu dapat setting terbaru.
    public static function publicJson(): string
    {
        $cfg = array_diff_key(self::load(), ['admin_only' => 1, 'owner_id' => 1]);

        return json_encode($cfg, JSON_HEX_TAG | JSON_HEX_AMP | JSON_HEX_APOS | JSON_HEX_QUOT);
    }

    public function index(Request $request)
    {
        $cfg = self::load();
        $uid = (int) $request->user()->id;

        return view('admin.theme.index', [
            'cfg' => $cfg,
            'locked' => $cfg['admin_only'] && (int) $cfg['owner_id'] !== $uid,
        ]);
    }

    public function save(Request $request)
    {
        $cfg = self::load();
        $uid = (int) $request->user()->id;

        if ($cfg['admin_only'] && (int) $cfg['owner_id'] !== $uid) {
            return redirect()->route('admin.theme')->with('glass_err', 'Tema dikunci oleh admin lain.');
        }

        if ($request->has('reset')) {
            $new = self::DEFAULTS;
            $new['admin_only'] = $cfg['admin_only'];
            $new['owner_id'] = $cfg['owner_id'];
            $this->persist($new);

            return redirect()->route('admin.theme')->with('glass_ok', 'Tema dikembalikan ke bawaan.');
        }

        $hex = ['required', 'regex:/^#[0-9a-fA-F]{6}$/'];
        $v = $request->validate([
            'bg_type' => 'required|in:gradient,image,video',
            'bg_url' => ['nullable', 'string', 'max:500', 'regex:/^(\/|https?:\/\/)[^\s"\'<>]*$/'],
            'bg_file' => 'nullable|file|mimetypes:image/jpeg,image/png,image/webp,image/gif,image/avif,video/mp4,video/webm,video/x-m4v|max:51200',
            'bg_dim' => 'required|numeric|min:0|max:0.9',
            'accent' => $hex,
            'accent2' => $hex,
        ]);

        $new = $cfg;
        $new['bg_type'] = $v['bg_type'];
        $new['bg_dim'] = (float) $v['bg_dim'];
        $new['accent'] = $v['accent'];
        $new['accent2'] = $v['accent2'];
        $new['grain'] = $request->boolean('grain') ? 0.09 : 0;
        $new['bento'] = $request->boolean('bento');
        $new['smooth'] = $request->boolean('smooth');

        // Link: jenis ditebak dari akhiran file
        $url = (string) ($v['bg_url'] ?? '');
        if ($url !== '') {
            $isVideo = (bool) preg_match('/\.(mp4|webm|m4v)(\?.*)?$/i', $url);
            $new[$isVideo ? 'bg_video' : 'bg_image'] = $url;
            $new['bg_type'] = $isVideo ? 'video' : 'image';
        }

        // Upload: gambar atau video, jenisnya otomatis
        if ($request->hasFile('bg_file')) {
            $f = $request->file('bg_file');
            $isVideo = strpos((string) $f->getMimeType(), 'video/') === 0;
            $ext = strtolower((string) $f->guessExtension());
            if ($isVideo) {
                $ext = $ext === 'webm' ? 'webm' : 'mp4';
            }
            $name = 'bg-' . time() . '.' . ($ext ?: 'jpg');
            $f->move(public_path('themes/glass/uploads'), $name);
            $new[$isVideo ? 'bg_video' : 'bg_image'] = '/themes/glass/uploads/' . $name;
            $new['bg_type'] = $isVideo ? 'video' : 'image';
        }

        if ($request->boolean('admin_only')) {
            $new['admin_only'] = true;
            $new['owner_id'] = $uid;
        } else {
            $new['admin_only'] = false;
            $new['owner_id'] = null;
        }

        $this->persist($new);

        return redirect()->route('admin.theme')->with('glass_ok', 'Tema disimpan.');
    }

    private function persist(array $cfg): void
    {
        file_put_contents(storage_path('app/glass-theme.json'), json_encode($cfg, JSON_PRETTY_PRINT));
    }
}
__GLASS_PHP__

cat > "$VIEW_DIR/index.blade.php" <<'__GLASS_BLADE__'
@extends('layouts.admin')

@section('title')
    Theme
@endsection

@section('content-header')
    <h1>Theme<small>Atur tampilan panel.</small></h1>
    <ol class="breadcrumb">
        <li><a href="{{ route('admin.index') }}">Admin</a></li>
        <li class="active">Theme</li>
    </ol>
@endsection

@section('content')
    <style>
        .g-row { display:flex !important; justify-content:space-between; align-items:center; gap:12px; padding:10px 0; margin:0; font-weight:400 !important; }
        .g-sw { position:relative; flex:none; width:46px; height:26px; }
        .g-sw input { position:absolute; inset:0; width:100%; height:100%; margin:0; opacity:0; z-index:1; cursor:pointer; }
        .g-sw i { position:absolute; inset:0; border-radius:26px; background:rgba(128,128,128,.55); transition:background .2s; }
        .g-sw i::after { content:""; position:absolute; top:3px; left:3px; width:20px; height:20px; border-radius:50%; background:#fff; transition:transform .2s; }
        .g-sw input:checked + i { background:#22c55e; }
        .g-sw input:checked + i::after { transform:translateX(20px); }
        .g-sw input:focus-visible + i { outline:2px solid #7dd3fc; outline-offset:2px; }
        .g-prev { display:block; width:100%; height:160px; object-fit:cover; border-radius:10px; margin-bottom:10px; }
    </style>

    @if(session('glass_ok'))<div class="alert alert-success">{{ session('glass_ok') }}</div>@endif
    @if(session('glass_err'))<div class="alert alert-danger">{{ session('glass_err') }}</div>@endif
    @if($errors->any())
        <div class="alert alert-danger">@foreach($errors->all() as $e)<div>{{ $e }}</div>@endforeach</div>
    @endif
    @if($locked)
        <div class="alert alert-warning"><i class="fa fa-lock"></i> Tema dikunci oleh admin lain (ID #{{ $cfg['owner_id'] }}).</div>
    @endif

    <form action="{{ route('admin.theme.save') }}" method="POST" enctype="multipart/form-data">
        {!! csrf_field() !!}
        <fieldset @if($locked) disabled @endif style="border:0;margin:0;padding:0;min-width:0;">
            <div class="row">
                <div class="col-xs-12 col-md-6">
                    <div class="box box-primary">
                        <div class="box-header with-border"><h3 class="box-title">Latar belakang</h3></div>
                        <div class="box-body">
                            @if($cfg['bg_type'] === 'video' && $cfg['bg_video'])
                                <video class="g-prev" src="{{ $cfg['bg_video'] }}" muted autoplay loop playsinline></video>
                            @elseif($cfg['bg_type'] === 'image' && $cfg['bg_image'])
                                <img class="g-prev" src="{{ $cfg['bg_image'] }}" alt="Latar sekarang">
                            @endif
                            <div class="form-group">
                                <label>Pakai</label>
                                <select name="bg_type" class="form-control">
                                    @foreach(['gradient' => 'Warna bergerak', 'image' => 'Gambar', 'video' => 'Video (tanpa suara)'] as $k => $l)
                                        <option value="{{ $k }}" @if($cfg['bg_type'] === $k) selected @endif>{{ $l }}</option>
                                    @endforeach
                                </select>
                            </div>
                            <div class="form-group">
                                <label>Upload gambar / video baru</label>
                                <input type="file" name="bg_file" accept="image/*,video/mp4,video/webm" class="form-control">
                                <p class="help-block">Maksimal 50 MB. Video harus MP4 atau WEBM.</p>
                            </div>
                            <div class="form-group">
                                <label>Atau tempel link (boleh kosong)</label>
                                <input type="text" name="bg_url" class="form-control" placeholder="https://...">
                            </div>
                            <label>Gelapkan latar</label>
                            <input type="range" name="bg_dim" min="0" max="0.9" step="0.05" value="{{ $cfg['bg_dim'] }}" style="width:100%;">
                        </div>
                    </div>
                </div>
                <div class="col-xs-12 col-md-6">
                    <div class="box box-primary">
                        <div class="box-header with-border"><h3 class="box-title">Tampilan</h3></div>
                        <div class="box-body">
                            <div class="row">
                                <div class="col-xs-6"><label>Warna tombol 1</label><input type="color" name="accent" value="{{ $cfg['accent'] }}" class="form-control" style="height:38px;padding:3px;"></div>
                                <div class="col-xs-6"><label>Warna tombol 2</label><input type="color" name="accent2" value="{{ $cfg['accent2'] }}" class="form-control" style="height:38px;padding:3px;"></div>
                            </div>
                    <label class="g-row"><span>Daftar server model kotak</span>
                        <span class="g-sw"><input type="checkbox" name="bento" value="1" @if($cfg['bento']) checked @endif><i></i></span></label>
                    <label class="g-row"><span>Scroll halus</span>
                        <span class="g-sw"><input type="checkbox" name="smooth" value="1" @if($cfg['smooth']) checked @endif><i></i></span></label>
                    <label class="g-row"><span>Efek bintik (grain)</span>
                        <span class="g-sw"><input type="checkbox" name="grain" value="1" @if($cfg['grain'] > 0) checked @endif><i></i></span></label>
                    <label class="g-row"><span>Kunci tema (hanya saya yang bisa ubah)</span>
                        <span class="g-sw"><input type="checkbox" name="admin_only" value="1" @if($cfg['admin_only']) checked @endif><i></i></span></label>
                        </div>
                    </div>
                </div>
            </div>
            <div class="box" style="margin-bottom:0;">
                <div class="box-footer">
                    <button type="submit" class="btn btn-primary pull-right"><i class="fa fa-save"></i> Simpan</button>
                    <button type="submit" name="reset" value="1" class="btn btn-default" onclick="return confirm('Kembalikan ke bawaan?');"><i class="fa fa-undo"></i> Reset</button>
                </div>
            </div>
        </fieldset>
    </form>
@endsection
__GLASS_BLADE__

# Setting disimpan di storage/app/glass-theme.json (setting lama tetap dipakai)
rm -f "$PUB/config.js"

# ---------- sisipkan ke layout (bersihkan dulu agar tidak dobel) ----------
say "Memasang ke wrapper.blade.php & layouts/admin.blade.php ..."
strip_markers

cat > "$TMP/head.html" <<'__GLASS_HEAD__'
<!-- glass-theme -->
<script>if(/^\/auth\//.test(location.pathname))document.documentElement.classList.add('glass-auth');</script>
<script>window.GlassTheme={!! \Pterodactyl\Http\Controllers\Admin\GlassThemeController::publicJson() !!};</script>
<link rel="stylesheet" href="/themes/glass/glass.css?v={{ @filemtime(public_path('themes/glass/glass.css')) }}">
<!-- /glass-theme -->
__GLASS_HEAD__

cat > "$TMP/body.html" <<'__GLASS_BODY__'
<!-- glass-theme -->
<script src="https://cdn.jsdelivr.net/npm/gsap@3.12.5/dist/gsap.min.js"></script>
<script src="https://cdn.jsdelivr.net/npm/lenis@1.1.13/dist/lenis.min.js"></script>
<script src="https://cdn.jsdelivr.net/npm/motion@10.18.0/dist/motion.js"></script>
<script src="/themes/glass/glass.js?v={{ @filemtime(public_path('themes/glass/glass.js')) }}"></script>
<!-- /glass-theme -->
__GLASS_BODY__

for f in "$WRAPPER" "$ADMIN_LAYOUT"; do
  grep -q '</head>' "$f" || die "Tag </head> tidak ada di $f"
  grep -q '</body>' "$f" || die "Tag </body> tidak ada di $f"
  sed -i "/<\/head>/e cat $TMP/head.html" "$f"
  sed -i "/<\/body>/e cat $TMP/body.html" "$f"
  grep -q 'glass-theme' "$f" || { cp "$f.glass.bak" "$f"; die "Gagal menyisipkan ke $f (dikembalikan)"; }
done

# ---------- rute admin ----------
say "Menambah rute /admin/theme ..."
{
  echo ""
  echo "// glass-theme"
  echo "Route::get('/theme', [\\Pterodactyl\\Http\\Controllers\\Admin\\GlassThemeController::class, 'index'])->name('admin.theme');"
  echo "Route::post('/theme', [\\Pterodactyl\\Http\\Controllers\\Admin\\GlassThemeController::class, 'save'])->name('admin.theme.save');"
  echo "// /glass-theme"
} >> "$ROUTES"

php -l "$CTRL" >/dev/null || die "Controller error sintaks"
php -l "$ROUTES" >/dev/null || { cp "$ROUTES.glass.bak" "$ROUTES"; die "routes/admin.php error, dikembalikan"; }

fix_owner
clear_cache

echo
echo "[OK] Glass Theme terpasang."
echo "     - Refresh panel: Ctrl+F5"
echo "     - Pengaturan   : Admin -> Theme  (/admin/theme)"
echo "     - Hapus        : sudo bash $0 uninstall"
