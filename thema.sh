#!/bin/bash
# ============================================================
#  Glass Theme v4.7 untuk Pterodactyl Panel 1.x  (1 file)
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
  --g-fill: rgba(16,18,38,.62);
  --g-fill2: rgba(34,37,70,.72);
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
#glass-bg { position: fixed; top: 0; left: 0; width: 100%; height: 100vh; height: 100lvh; z-index: -1; overflow: hidden; background: var(--g-bgc); pointer-events: none; }
#glass-bg .glass-layer { position: absolute; inset: 0; }
#glass-bg video, #glass-bg .g-img { position: absolute; inset: 0; width: 100%; height: 100%; object-fit: cover; background-size: cover; background-position: center; }
#glass-bg .g-blob { position: absolute; width: 62vmax; height: 62vmax; border-radius: 50%; opacity: .75; will-change: transform; }
#glass-dim { position: absolute; inset: 0; }

/* ---------- Grain ---------- */
#glass-grain {
  position: fixed; inset: 0; z-index: 2147482000; pointer-events: none;
  opacity: calc(var(--g-grain) * .5); mix-blend-mode: overlay;
  background-image: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='220' height='220'%3E%3Cfilter id='n'%3E%3CfeTurbulence type='fractalNoise' baseFrequency='.85' numOctaves='3' stitchTiles='stitch'/%3E%3CfeColorMatrix values='0 0 0 0 1 0 0 0 0 1 0 0 0 0 1 0 0 0 .9 0'/%3E%3C/filter%3E%3Crect width='100%25' height='100%25' filter='url(%23n)'/%3E%3C/svg%3E");
}

/* ---------- Permukaan kaca (diberi tanda oleh glass.js) ---------- */
[data-glass] { background-image: none !important; }
[data-glass="outer"], [data-glass="bar"] {
  background-color: var(--g-fill) !important;
  border: 1px solid var(--g-line) !important;
  box-shadow: var(--g-shadow) !important;
}
[data-glass="outer"] { border-radius: var(--g-r) !important; }
[data-glass="bar"] { border-width: 0 0 1px 0 !important; border-radius: 0 !important; background-color: rgba(10,12,30,.72) !important; }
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

/* Navigasi atas & sub-navigasi */
[data-glass="bar"] a, [data-glass="bar"] button { transition: color .18s, background-color .18s; }
[data-glass="bar"] a:hover, [data-glass="bar"] button:hover { color: var(--g-text) !important; background-color: rgba(255,255,255,.06) !important; }
[data-glass="bar"] a.active, [data-glass="bar"] a[aria-current="page"] { color: #fff !important; box-shadow: inset 0 -2px var(--g-accent) !important; }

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

/* ============================================================
   v3.1 - perbaikan
   ============================================================ */
/* html/body tidak boleh punya efek, kalau ada, latar & elemen fixed jadi kepotong */
html body { min-height: 100vh; background: transparent !important; -webkit-backdrop-filter: none !important; backdrop-filter: none !important; filter: none !important; transform: none !important; }

/* Baris (daftar server, file, dll): tanpa blur supaya menu dropdown tidak tertimpa */
[data-glass="row"] {
  background-color: var(--g-fill) !important; border: 1px solid var(--g-line) !important;
  border-radius: var(--g-r) !important; transition: background-color .18s, border-color .18s;
}
a[data-glass="row"]:hover { background-color: var(--g-fill2) !important; }
#app .status-bar { top: 12px; bottom: 12px; right: 10px; height: auto; margin: 0; width: 4px; border-radius: 4px; opacity: .9; }

#app { text-shadow: 0 1px 3px rgba(0,0,0,.55); }
#app button, #app input, #app textarea { text-shadow: none; }
#app p.text-center, #app p[class] { color: #c9cde6; }

/* Login di tengah layar */
html.glass-auth #app { min-height: 100vh; min-height: 100svh; display: flex; flex-direction: column; justify-content: center; }
html.glass-auth #app > * { width: 100%; }

/* ============================================================
   v4 - teks netral, kartu login, dan admin
   ============================================================ */
/* Teks tidak ikut warna aksen */
a, a:hover, a:focus { color: #dfe6ff; }
.content a:not(.btn), .main-footer a { color: #dfe6ff !important; text-decoration: none; }
.content a:not(.btn):hover { text-decoration: underline; }
code, pre, #app code, #app pre { color: #e6e9ff !important; border: 1px solid rgba(255,255,255,.12) !important; }

/* Panel: kelas warna asli komponen (activity, statistik, dll) */
#app .bg-gray-700, #app .bg-neutral-700 { background-color: var(--g-fill) !important; }
#app .bg-gray-600, #app .bg-neutral-600 { background-color: var(--g-fill2) !important; }
#app .border-gray-800, #app .border-gray-900 { border-color: var(--g-line) !important; }

/* Tab: tanpa scrollbar yang kelihatan */
[data-glass="bar"], [data-glass="bar"] * { scrollbar-width: none; }
[data-glass="bar"] ::-webkit-scrollbar, [data-glass="bar"]::-webkit-scrollbar { display: none; }

/* Login: blur dipasang di ::before supaya badge reCAPTCHA tidak ikut terkurung */
html.glass-auth #app form > div {
  position: relative; z-index: 0; background: transparent !important;
  -webkit-backdrop-filter: none !important; backdrop-filter: none !important;
}
html.glass-auth #app form > div::before {
  content: ""; position: absolute; inset: 0; z-index: -1; border-radius: inherit; background: var(--g-fill);
  -webkit-backdrop-filter: blur(var(--g-blur)); backdrop-filter: blur(var(--g-blur));
}
html.glass-auth #app form::before { display: none !important; }
.g-avatar {
  width: 116px; height: 116px; margin: 4px auto 18px; padding: 4px; border-radius: 50%;
  background: linear-gradient(135deg, var(--g-accent2), var(--g-accent));
  box-shadow: 0 0 0 6px rgba(255,255,255,.08), 0 12px 36px color-mix(in srgb, var(--g-accent) 45%, transparent);
}
.g-avatar > * { display: block; width: 100%; height: 100%; border-radius: 50%; object-fit: cover; background: #12142b; }

/* ---------- Admin ---------- */
.box, .info-box, .small-box, .nav-tabs-custom, .callout, .panel, .well {
  -webkit-backdrop-filter: none !important; backdrop-filter: none !important;
}
.box, .nav-tabs-custom { overflow: visible; position: relative; }
.box.box-primary, .box.box-info, .box.box-danger, .box.box-success, .box.box-warning, .box { border-top: 1px solid var(--g-line) !important; }
.box > .box-header { padding: 15px 16px; }
.box-header .box-title { font-weight: 650; display: inline-flex; align-items: center; gap: 8px; }
.box-header .box-title::before { content: ""; width: 4px; height: 18px; border-radius: 4px; background: linear-gradient(var(--g-accent), var(--g-accent2)); }
.box.box-danger .box-title::before { background: #f87171; }
.box.box-success .box-title::before { background: #4ade80; }
.box.box-warning .box-title::before { background: #fbbf24; }
.content-header > h1 { font-weight: 700; }
.content-header > h1 > small { display: block; margin: 4px 0 0; padding: 0; font-size: 14px; font-weight: 400; }
.content-header > .breadcrumb {
  position: static; float: none; display: inline-block; margin: 10px 0 0; padding: 6px 14px;
  background: var(--g-fill) !important; border: 1px solid var(--g-line); border-radius: 30px;
}
.table > thead > tr, .table > thead > tr > th, .table > tbody > tr:first-child > th { background: rgba(255,255,255,.07) !important; }
.table > tbody > tr:first-child > th, .table > thead > tr > th { font-size: 11px; text-transform: uppercase; letter-spacing: .07em; color: var(--g-mute) !important; white-space: nowrap; }
.table > tbody > tr > td { padding: 12px 10px; vertical-align: middle !important; }
.table-responsive { border: 0 !important; }
.btn { font-weight: 600; transition: filter .15s, transform .15s; }
.btn:active { transform: scale(.97); }
.btn-success { background: linear-gradient(135deg, #34d399, #6ee7b7) !important; color: #052e1d !important; }
.btn-danger { background: linear-gradient(135deg, #ef4444, #f87171) !important; color: #fff !important; }
.btn-warning { background: linear-gradient(135deg, #f59e0b, #fcd34d) !important; color: #2b1a00 !important; }
.btn-info { background: linear-gradient(135deg, #38bdf8, #7dd3fc) !important; color: #05263a !important; }
.label, .badge { border-radius: 20px; padding: 4px 10px; font-weight: 600; }
.label-default { background: rgba(255,255,255,.16) !important; color: var(--g-text) !important; }
.pagination > li > a, .pagination > li > span { background: var(--g-fill) !important; border-color: var(--g-line) !important; color: var(--g-text) !important; }
.pagination > .active > a, .pagination > .active > span { background: linear-gradient(135deg, var(--g-accent2), var(--g-accent)) !important; color: #0b0d22 !important; }
.form-control { min-height: 38px; box-shadow: none; }
.input-group .form-control { border-radius: 10px 0 0 10px !important; }
.input-group-btn > .btn { border-radius: 0 10px 10px 0 !important; min-height: 38px; }
.select2-dropdown, .select2-container--default .select2-search--dropdown .select2-search__field { background: #171a36 !important; border-color: var(--g-line) !important; color: var(--g-text) !important; }
.select2-container--default .select2-results__option[aria-selected=true] { background: rgba(255,255,255,.12) !important; }
.select2-container--default .select2-selection--single .select2-selection__rendered { color: var(--g-text) !important; }
.checkbox label, .radio label { color: var(--g-text); }
.sidebar-menu > li > a { margin: 2px 8px; border-radius: 12px; border-left: 0 !important; }
.sidebar-menu > li.active > a { background: linear-gradient(90deg, color-mix(in srgb, var(--g-accent2) 35%, transparent), color-mix(in srgb, var(--g-accent) 12%, transparent)) !important; }
.sidebar-menu > li.header { font-size: 11px; letter-spacing: .1em; padding-top: 16px; }
@media (max-width: 767px) {
  .main-sidebar { background: rgba(13,15,34,.97) !important; }
  .box-header > .box-tools { position: static; float: none; display: flex; flex-wrap: wrap; align-items: center; gap: 8px; margin-top: 12px; }
  .box-header > .box-tools form { flex: 1 1 100%; margin: 0; }
  .box-header > .box-tools .input-group { width: 100% !important; }
}

/* ---------- Form login v4.1 ---------- */
html.glass-auth #app form { display: block !important; }
html.glass-auth #app form > div { width: 100% !important; box-sizing: border-box; padding: 30px 22px 22px !important; }
/* gambar dino bawaan (header buatan tema bukan <div>, jadi tidak ikut) */
html.glass-auth #app form > div > div:first-child:not(:only-child) { display: none !important; }
html.glass-auth #app form > div > div:nth-of-type(1):not(:only-of-type) { display: none !important; }
html.glass-login #app h2 { display: none !important; }
.g-head { display: block; text-align: center; margin: 0 0 22px; }
.g-head .g-avatar { width: 104px; height: 104px; margin: 0 auto 18px; padding: 3px; box-sizing: border-box; border-radius: 28px; }
.g-head .g-avatar > * { border-radius: 25px; }
.g-hello { display: block; font-size: 11px; letter-spacing: .28em; text-transform: uppercase; color: var(--g-mute); }
.g-name { display: block; margin-top: 6px; font-size: 24px; line-height: 1.2; font-weight: 800; color: #fff; overflow-wrap: anywhere; }
html.glass-auth #app .g-eye {
  position: absolute; right: 4px; width: 40px; height: 40px; padding: 0; border: 0; cursor: pointer; opacity: .6;
  background: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='20' height='20' viewBox='0 0 24 24' fill='none' stroke='white' stroke-width='2'%3E%3Cpath d='M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12z'/%3E%3Ccircle cx='12' cy='12' r='3'/%3E%3C/svg%3E") center no-repeat;
}
html.glass-auth #app .g-eye.on { opacity: 1; }
.grecaptcha-badge { visibility: hidden !important; }

/* ---------- Login mengikuti ukuran HP (tanpa kunci layar) ---------- */
html body { min-height: 100dvh; }
html.glass-auth body { margin: 0; min-height: 0; }
html.glass-auth #app { min-height: 100vh; min-height: 100svh; box-sizing: border-box; justify-content: center; }
html.glass-auth #app > *, html.glass-auth #app > * > * { margin-top: 0; margin-bottom: 0; }
html.glass-auth #app form {
  width: min(92vw, 420px) !important; max-width: none !important; padding: 0 !important;
  margin-left: calc(50% - min(46vw, 210px)) !important; margin-right: 0 !important;
}
html.glass-auth #app form > div { padding: clamp(16px, 3.4svh, 30px) clamp(16px, 6vw, 24px) !important; }
html.glass-auth #app .g-head { margin-bottom: clamp(10px, 2.6svh, 22px); }
html.glass-auth #app .g-head .g-avatar { width: clamp(60px, 13svh, 104px); height: clamp(60px, 13svh, 104px); margin-bottom: clamp(8px, 2svh, 18px); }
html.glass-auth #app .g-name { font-size: clamp(19px, 6vw, 25px); }
html.glass-auth #app input:not([type="checkbox"]), html.glass-auth #app button[type="submit"] { min-height: clamp(40px, 6.4svh, 48px); }

/* ---------- Login v4.4: judul, gambar, ikon, status tombol, pesan error ---------- */
html.glass-auth #app .g-title { display: block; font-size: clamp(18px, 5.6vw, 23px); font-weight: 800; letter-spacing: .08em; color: #fff; text-transform: uppercase; }
html.glass-auth #app .g-head .g-avatar { width: clamp(84px, 19svh, 148px); height: clamp(84px, 19svh, 148px); padding: 4px; border-radius: 34px; }
html.glass-auth #app .g-head .g-avatar > * { border-radius: 30px; }
html.glass-auth #app input[name="username"], html.glass-auth #app input[name="email"], html.glass-auth #app input[name="password"] { padding-left: 44px !important; }
html.glass-auth #app input[name="password"] { padding-right: 48px !important; }
.g-ico { position: absolute; left: 14px; width: 18px; height: 18px; pointer-events: none; background: center / contain no-repeat; }
.g-ico.user { background-image: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='%23cbd2f5' stroke-width='2' stroke-linecap='round'%3E%3Ccircle cx='12' cy='8' r='4'/%3E%3Cpath d='M4 21c0-4 4-6 8-6s8 2 8 6'/%3E%3C/svg%3E"); }
.g-ico.lock { background-image: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='%23cbd2f5' stroke-width='2' stroke-linecap='round'%3E%3Crect x='5' y='11' width='14' height='10' rx='2'/%3E%3Cpath d='M8 11V7a4 4 0 0 1 8 0v4'/%3E%3C/svg%3E"); }

/* spinner biru bawaan diganti tulisan PROSES */
html.glass-auth #app button[type="submit"] { position: relative; }
html.glass-auth #app button[type="submit"] > div { display: none !important; }
html.glass-auth #app button[type="submit"][data-state] { opacity: 1 !important; pointer-events: none; }
html.glass-auth #app button[type="submit"][data-state] > span { visibility: hidden; }
html.glass-auth #app button[type="submit"][data-state]::after { position: absolute; inset: 0; display: flex; align-items: center; justify-content: center; letter-spacing: .14em; }
html.glass-auth #app button[data-state="proses"]::after { content: "PROSES..."; animation: g-pulse 1s ease-in-out infinite; }
html.glass-auth #app button[data-state="ok"]::after { content: "BERHASIL, MASUK..."; }
html.glass-auth #app button[data-state="gagal"]::after { content: "GAGAL"; }
html.glass-auth #app button[data-state="gagal"] { background: linear-gradient(135deg, #ef4444, #f87171) !important; color: #fff !important; }
@keyframes g-pulse { 50% { opacity: .45; } }

html.glass-auth #app [role="alert"] {
  width: min(92vw, 420px); box-sizing: border-box; margin: 0 auto 12px; padding: 12px 14px;
  background: rgba(127,29,29,.78) !important; border: 1px solid rgba(248,113,113,.6) !important; border-radius: 16px;
}
html.glass-auth #app .input-help { margin: 6px 2px 0; font-size: 12px; text-align: left; color: #fca5a5 !important; }

/* bar loading biru bawaan: disembunyikan di halaman login */
html.glass-auth #app div[style*="height: 2px"], html.glass-auth #app [data-glass-progress] { display: none !important; }

/* jarak teks Username / Password */
html.glass-auth #app form label { display: block; margin: 0 0 10px 2px; line-height: 1.4; letter-spacing: .04em; }
html.glass-auth #app form input[name="username"] { margin-bottom: 6px; }
__GLASS_CSS__

say "Menulis glass.js ..."
cat > "$PUB/glass.js" <<'__GLASS_JS__'
/* ============================================================
   Glass Theme v2 untuk Pterodactyl 1.x  (JS)
   Butuh: GSAP, Lenis (dimuat dari CDN). Tanpa library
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
  var G = window.gsap;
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

  /* ---------- Video selalu jalan, tanpa suara ---------- */
  var videos = [];
  function playAll() {
    if (document.hidden) return;
    videos = videos.filter(function (v) { return v.isConnected; });
    videos.forEach(function (v) {
      v.muted = true;
      if (v.error || v.networkState === 3) v.load();
      if (v.paused || v.ended) { var p = v.play(); if (p && p.catch) p.catch(function () {}); }
    });
  }
  function keepPlaying(v) {
    videos.push(v);
    v.addEventListener('volumechange', function () { if (!v.muted) v.muted = true; });
    v.addEventListener('pause', function () { setTimeout(playAll, 150); });
    v.addEventListener('canplay', playAll);
    setTimeout(playAll, 0);
  }
  ['visibilitychange', 'pageshow', 'focus', 'online', 'touchstart', 'click'].forEach(function (ev) {
    (ev === 'visibilitychange' ? document : window).addEventListener(ev, playAll, { passive: true, capture: true });
  });
  setInterval(playAll, 1500);

  /* ---------- Latar belakang ---------- */
  function background() {
    var wrap = h('div', 'glass-bg'), layer = h('div', '', 'glass-layer');
    if (C.bg_zoom > 100) layer.style.transform = 'scale(' + C.bg_zoom / 100 + ')';
    var t = C.bg_type;

    if (t === 'video' && C.bg_video) {
      var v = h('video');
      v.src = C.bg_video; v.muted = true; v.defaultMuted = true; v.loop = true; v.autoplay = true;
      v.playsInline = true; v.volume = 0; v.preload = 'auto';
      v.setAttribute('muted', ''); v.setAttribute('playsinline', '');
      layer.appendChild(v);
      keepPlaying(v);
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
    document.documentElement.appendChild(wrap);
    document.documentElement.appendChild(h('div', 'glass-grain'));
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
      if (t === 'outer' || t === 'bar' || t === 'row') return true;
    }
    return false;
  }

  function scan(nodes, parents) {
    var list = (parents || []).slice();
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
      if (root.classList.contains('glass-auth') && el.closest('#app form')) return;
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
      if (r.width >= vw * .95 && r.height <= 130 && el.querySelectorAll('a').length >= 3) { decisions.set(el, 'bar'); order.push(el); return; }
      decisions.set(el, ancestorGlass(el, decisions) ? 'inner' : (r.height < 90 ? 'row' : 'outer'));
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
    var q = isAdmin ? '.content .box, .content .small-box, .content .info-box' : '#app [data-glass="outer"], #app [data-glass="row"]';
    var t = [].slice.call(document.querySelectorAll(q)).filter(function (e) {
      return !animated.has(e) && e.getBoundingClientRect().top < innerHeight * 1.15;
    }).slice(0, 28);
    t.forEach(function (e) { animated.add(e); });
    if (t.length) G.fromTo(t, { opacity: 0, y: 20, scale: .985 },
      { opacity: 1, y: 0, scale: 1, duration: .65, ease: 'power3.out', stagger: { each: .045 }, clearProps: 'opacity,transform' });
  }

  /* ---------- Lenis (scroll halus) ---------- */
  function lenis() {
    if (!C.smooth || reduce || !window.Lenis || /^\/auth\//.test(location.pathname)) return;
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

  /* ---------- Susunan form login ---------- */
  function loginAvatar() {
    if (!root.classList.contains('glass-auth')) return;
    var form = document.querySelector('#app form');
    var card = form && form.querySelector(':scope > div');
    if (!card) return;
    var isLogin = /^\/auth\/login/.test(location.pathname);
    root.classList.toggle('glass-login', isLogin);

    if (!card.querySelector(':scope > .g-head')) {
      var head = h('header', '', 'g-head');
      if (C.login_show) {
        var src = C.login_media || '/assets/svgs/pterodactyl.svg';
        var box = h('div', '', 'g-avatar'), el = h(/\.(mp4|webm)$/i.test(src) ? 'video' : 'img');
        if (el.tagName === 'VIDEO') {
          el.muted = true; el.loop = true; el.autoplay = true; el.playsInline = true;
          el.setAttribute('muted', ''); el.setAttribute('playsinline', '');
        } else { el.alt = ''; }
        el.src = src;
        box.appendChild(el);
        if (el.tagName === 'VIDEO') keepPlaying(el);
        head.appendChild(box);
      }
      if (isLogin) {
        var title = h('strong', '', 'g-title');
        title.textContent = C.login_title || 'Login to Continue';
        head.appendChild(title);
      }
      card.insertBefore(head, card.firstChild);
    }

    [].forEach.call(card.querySelectorAll('input[name="username"], input[name="email"], input[name="password"]'), function (input) {
      if (input.hasAttribute('data-ico')) return;
      input.setAttribute('data-ico', '');
      var ico = h('span', '', 'g-ico ' + (input.name === 'password' ? 'lock' : 'user'));
      input.parentNode.style.position = 'relative';
      input.insertAdjacentElement('afterend', ico);
      ico.style.top = (input.offsetTop + (input.offsetHeight - 18) / 2) + 'px';
    });

    var pw = card.querySelector('input[type="password"]');
    if (pw && !pw.hasAttribute('data-eye')) {
      pw.setAttribute('data-eye', '');
      var eye = h('button', '', 'g-eye');
      eye.type = 'button';
      eye.setAttribute('aria-label', 'Lihat password');
      pw.parentNode.style.position = 'relative';
      pw.insertAdjacentElement('afterend', eye);
      eye.style.top = (pw.offsetTop + (pw.offsetHeight - 40) / 2) + 'px';
      eye.addEventListener('click', function () {
        var show = pw.type === 'password';
        pw.type = show ? 'text' : 'password';
        eye.classList.toggle('on', show);
      });
    }

  }

  /* ---------- Status tombol login: PROSES -> BERHASIL / GAGAL ---------- */
  var loginTimer = null;
  function loginState(state, ms) {
    var btn = document.querySelector('#app form button[type="submit"]');
    clearTimeout(loginTimer);
    if (!btn) return;
    if (state) btn.setAttribute('data-state', state); else btn.removeAttribute('data-state');
    if (ms) loginTimer = setTimeout(function () { loginState(''); }, ms);
  }
  function watchLogin() {
    document.addEventListener('submit', function (e) {
      if (!root.classList.contains('glass-auth') || !/^\/auth\/login/.test(location.pathname)) return;
      var inputs = e.target.querySelectorAll('input[name="username"], input[name="password"], input[name="code"]');
      for (var i = 0; i < inputs.length; i++) if (!inputs[i].value) return;
      loginState('proses', 25000);
    }, true);
    var open = XMLHttpRequest.prototype.open;
    XMLHttpRequest.prototype.open = function (method, url) {
      if (String(method).toUpperCase() === 'POST' && /\/auth\/login(\/checkpoint)?$/.test(String(url))) {
        var xhr = this;
        xhr.addEventListener('loadstart', function () { loginState('proses', 25000); });
        xhr.addEventListener('loadend', function () {
          if (xhr.status < 200 || xhr.status >= 300) return loginState('gagal', 1800);
          var done = false;
          try {
            var body = typeof xhr.response === 'object' ? xhr.response : JSON.parse(xhr.responseText);
            done = !!(body && body.data && body.data.complete);
          } catch (err) {}
          if (done) loginState('ok', 8000); else loginState('');
        });
      }
      return open.apply(this, arguments);
    };
  }

  /* ---------- Cadangan: cari bar loading tipis yang melayang ---------- */
  function hideProgress() {
    if (!root.classList.contains('glass-auth')) return;
    [].forEach.call(document.querySelectorAll('#app div'), function (el) {
      if (el.offsetHeight > 0 && el.offsetHeight <= 4 && getComputedStyle(el).position === 'fixed') el.setAttribute('data-glass-progress', '');
    });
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
    safe(function () {
      var parents = [];
      q.forEach(function (n) {
        for (var p = n.parentElement; p && p.id !== 'app' && p !== document.body; p = p.parentElement) {
          if (parents.indexOf(p) < 0) parents.unshift(p);
        }
      });
      scan(q, parents);
    });
    safe(loginAvatar);
    safe(hideProgress);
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

  function authClass() {
    root.classList.toggle('glass-auth', !isAdmin && /^\/auth\//.test(location.pathname));
    if (!/^\/auth\/login/.test(location.pathname)) root.classList.remove('glass-login');
  }
  function afterRoute() {
    authClass();
    safe(function () { scan([document.getElementById('app') || document.body]); });
    safe(bento); safe(entrance); safe(loginAvatar);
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
    safe(observe);
    safe(patchHistory);
    safe(adminMenu);
    safe(watchLogin);
    authClass();

    var afterFirst = function () { safe(function () { scan([document.getElementById('app') || document.body]); }); safe(bento); safe(entrance); safe(loginAvatar); safe(hideProgress); };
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
use Symfony\Component\Process\Process;
use Pterodactyl\Http\Controllers\Controller;
use Symfony\Component\Process\ExecutableFinder;

class GlassThemeController extends Controller
{
    // Warna rekomendasi: [nama, warna 1, warna 2, latar bergerak 1, 2, 3]
    const PALETTES = [
        'langit' => ['Langit (disarankan)', '#38bdf8', '#818cf8', '#1e3a8a', '#0e7490', '#4c1d95'],
        'ungu' => ['Ungu', '#c4b5fd', '#f0abfc', '#4c1d95', '#86198f', '#1e1b4b'],
        'zamrud' => ['Zamrud', '#34d399', '#22d3ee', '#065f46', '#155e75', '#1e3a8a'],
        'senja' => ['Senja', '#fdba74', '#f9a8d4', '#9a3412', '#9d174d', '#4c1d95'],
    ];

    const DEFAULTS = [
        'admin_only' => false,
        'owner_id' => null,
        'palette' => 'langit',
        'bg_type' => 'gradient',
        'bg_color' => '#0b0d22',
        'bg_image' => '',
        'bg_video' => '',
        'bg_blur' => 0,
        'bg_dim' => 0.35,
        'bg_zoom' => 100,
        'login_show' => true,
        'login_title' => 'Login to Continue',
        'login_media' => '',
        'glass_blur' => 18,
        'grain' => 0.09,
        'radius' => 16,
        'bento' => true,
        'smooth' => true,
    ];

    // Jenis file ditentukan dari isi file, bukan dari nama yang dikirim browser.
    const IMAGES = [
        'image/jpeg' => 'jpg', 'image/png' => 'png', 'image/webp' => 'webp',
        'image/gif' => 'gif', 'image/avif' => 'avif', 'image/bmp' => 'bmp', 'image/x-ms-bmp' => 'bmp',
    ];

    // Bisa langsung diputar browser
    const VIDEOS = [
        'video/mp4' => 'mp4', 'video/x-m4v' => 'mp4', 'video/quicktime' => 'mp4', 'video/webm' => 'webm',
    ];

    public static function load(): array
    {
        $p = storage_path('app/glass-theme.json');
        $d = file_exists($p) ? json_decode(file_get_contents($p), true) : [];
        $cfg = array_merge(self::DEFAULTS, array_intersect_key(is_array($d) ? $d : [], self::DEFAULTS));
        if (!isset(self::PALETTES[$cfg['palette']])) {
            $cfg['palette'] = 'langit';
        }

        return $cfg;
    }

    public static function publicJson(): string
    {
        $cfg = array_diff_key(self::load(), ['admin_only' => 1, 'owner_id' => 1]);
        [, $cfg['accent'], $cfg['accent2'], $cfg['c1'], $cfg['c2'], $cfg['c3']] = self::PALETTES[$cfg['palette']];

        return json_encode($cfg, JSON_HEX_TAG | JSON_HEX_AMP | JSON_HEX_APOS | JSON_HEX_QUOT);
    }

    public function index(Request $request)
    {
        $cfg = self::load();

        return view('admin.theme.index', [
            'cfg' => $cfg,
            'palettes' => self::PALETTES,
            'locked' => $cfg['admin_only'] && (int) $cfg['owner_id'] !== (int) $request->user()->id,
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

        $v = $request->validate([
            'palette' => 'required|in:' . implode(',', array_keys(self::PALETTES)),
            'bg_mode' => 'required|in:gradient,media',
            'bg_url' => ['nullable', 'string', 'max:500', 'regex:/^(\/|https?:\/\/)[^\s"\'<>]*$/'],
            'bg_file' => 'nullable|file|max:92160',
            'login_file' => 'nullable|file|max:20480',
            'login_title' => 'nullable|string|max:40',
            'bg_dim' => 'required|numeric|min:0|max:0.9',
            'bg_zoom' => 'required|numeric|min:100|max:200',
        ]);

        $new = $cfg;
        $new['palette'] = $v['palette'];
        $new['bg_dim'] = (float) $v['bg_dim'];
        $new['bg_zoom'] = (int) $v['bg_zoom'];
        $new['grain'] = $request->boolean('grain') ? 0.09 : 0;
        $new['bento'] = $request->boolean('bento');
        $new['smooth'] = $request->boolean('smooth');
        $new['login_show'] = $request->boolean('login_show');
        $new['login_title'] = trim((string) ($v['login_title'] ?? '')) ?: self::DEFAULTS['login_title'];

        if ($v['bg_mode'] === 'gradient') {
            $new['bg_type'] = 'gradient';
        } elseif ($new['bg_type'] !== 'image' && $new['bg_type'] !== 'video') {
            $new['bg_type'] = $new['bg_video'] ? 'video' : ($new['bg_image'] ? 'image' : 'gradient');
        }

        $url = (string) ($v['bg_url'] ?? '');
        if ($url !== '') {
            $isVideo = $this->isVideo($url);
            $new[$isVideo ? 'bg_video' : 'bg_image'] = $url;
            $new['bg_type'] = $isVideo ? 'video' : 'image';
        }

        if ($request->hasFile('bg_file')) {
            $path = $this->store($request->file('bg_file'), 'bg');
            if (!$path) {
                return $this->unsupported('bg_file');
            }
            $isVideo = $this->isVideo($path);
            $new[$isVideo ? 'bg_video' : 'bg_image'] = $path;
            $new['bg_type'] = $isVideo ? 'video' : 'image';
        }

        if ($request->boolean('login_reset')) {
            $new['login_media'] = '';
        }
        if ($request->hasFile('login_file')) {
            $path = $this->store($request->file('login_file'), 'login');
            if (!$path) {
                return $this->unsupported('login_file');
            }
            $new['login_media'] = $path;
        }

        $new['admin_only'] = $request->boolean('admin_only');
        $new['owner_id'] = $new['admin_only'] ? $uid : null;
        $this->persist($new);

        return redirect()->route('admin.theme')->with('glass_ok', 'Tema disimpan.');
    }

    private function isVideo(string $path): bool
    {
        return (bool) preg_match('/\.(mp4|webm|m4v|mov)(\?.*)?$/i', $path);
    }

    private function unsupported(string $field)
    {
        return redirect()->route('admin.theme')->withErrors([
            $field => 'Format file ini tidak bisa diputar browser. Pakai JPG, PNG, GIF, WEBP, MP4 atau WEBM (format video lain butuh ffmpeg di server).',
        ]);
    }

    // Simpan upload. Mengembalikan URL, atau null kalau formatnya tidak didukung.
    private function store($file, string $prefix): ?string
    {
        $mime = (string) $file->getMimeType();
        $ext = self::IMAGES[$mime] ?? self::VIDEOS[$mime] ?? null;
        $isVideo = strpos($mime, 'video/') === 0;
        $ffmpeg = $isVideo ? (new ExecutableFinder())->find('ffmpeg') : null;
        if (!$ext && !$ffmpeg) {
            return null;
        }

        $dir = public_path('themes/glass/uploads');
        if (!is_dir($dir)) {
            @mkdir($dir, 0755, true);
        }
        $base = $prefix . '-' . time() . '-' . bin2hex(random_bytes(3));
        $raw = $base . ($ext ? '.' . $ext : '.src');
        $file->move($dir, $raw);

        if (!$ffmpeg) {
            return '/themes/glass/uploads/' . $raw;
        }

        // Ada ffmpeg: buang suara, dan ubah format lain (mkv, avi, dll) jadi MP4.
        $out = $base . '-v.' . ($ext === 'webm' ? 'webm' : 'mp4');
        $codec = $ext ? ['-c:v', 'copy'] : ['-c:v', 'libx264', '-preset', 'veryfast', '-pix_fmt', 'yuv420p', '-vf', 'scale=trunc(iw/2)*2:trunc(ih/2)*2'];
        try {
            $p = new Process(array_merge([$ffmpeg, '-y', '-i', "$dir/$raw", '-an'], $codec, ["$dir/$out"]));
            $p->setTimeout(240);
            $p->run();
            $ok = $p->isSuccessful();
        } catch (\Throwable $e) {
            $ok = false;
        }
        if ($ok) {
            @unlink("$dir/$raw");

            return '/themes/glass/uploads/' . $out;
        }
        @unlink("$dir/$out");
        if ($ext) {
            return '/themes/glass/uploads/' . $raw;
        }
        @unlink("$dir/$raw");

        return null;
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
        .g-row { display:flex !important; justify-content:space-between; align-items:center; gap:12px; padding:11px 0; margin:0; font-weight:400 !important; }
        .g-sw { position:relative; flex:none; width:46px; height:26px; }
        .g-sw input { position:absolute; inset:0; width:100%; height:100%; margin:0; opacity:0; z-index:1; cursor:pointer; }
        .g-sw i { position:absolute; inset:0; border-radius:26px; background:rgba(128,128,128,.55); transition:background .2s; }
        .g-sw i::after { content:""; position:absolute; top:3px; left:3px; width:20px; height:20px; border-radius:50%; background:#fff; transition:transform .2s; }
        .g-sw input:checked + i { background:#22c55e; }
        .g-sw input:checked + i::after { transform:translateX(20px); }
        .g-sw input:focus-visible + i { outline:2px solid #7dd3fc; outline-offset:2px; }

        .g-prev { position:relative; overflow:hidden; height:340px; border-radius:16px; border:1px solid rgba(255,255,255,.18); background:#0b0d22; margin-bottom:14px; }
        .g-prev > .m { position:absolute; inset:0; width:100%; height:100%; object-fit:cover; }
        .g-prev > .d { position:absolute; inset:0; background:#05060f; pointer-events:none; }
        .g-prev > span { position:absolute; left:12px; bottom:10px; font-size:12px; padding:3px 10px; border-radius:20px; background:rgba(0,0,0,.55); }

        .g-pick { display:grid; grid-template-columns:repeat(2,1fr); gap:10px; margin-bottom:14px; }
        .g-pick label { position:relative; margin:0; }
        .g-pick input { position:absolute; opacity:0; width:100%; height:100%; margin:0; cursor:pointer; }
        .g-pick span { display:flex; flex-direction:column; align-items:center; justify-content:center; gap:7px; min-height:64px; padding:10px; border-radius:14px; text-align:center; font-weight:600; background:rgba(255,255,255,.05); border:2px solid rgba(255,255,255,.12); }
        .g-pick input:checked + span { border-color:var(--g-accent,#38bdf8); background:rgba(255,255,255,.12); }
        .g-pick input:focus-visible + span { outline:2px solid #fff; }
        .g-dot { width:100%; height:22px; border-radius:8px; }

        .g-drop { display:flex !important; flex-direction:column; align-items:center; gap:6px; padding:22px 14px; margin-bottom:14px; text-align:center; cursor:pointer; border:2px dashed rgba(255,255,255,.3); border-radius:16px; background:rgba(255,255,255,.04); position:relative; }
        .g-drop:hover, .g-drop:focus-within { border-color:var(--g-accent,#38bdf8); background:rgba(255,255,255,.08); }
        .g-drop input { position:absolute; inset:0; width:100%; height:100%; opacity:0; cursor:pointer; }
        .g-drop i { font-size:30px; color:var(--g-accent,#38bdf8); }
        .g-drop small { word-break:break-all; font-weight:400; }
        .g-range { width:100%; margin:4px 0 14px; accent-color:var(--g-accent,#38bdf8); }
        .g-ava { width:96px; height:96px; margin:0 auto 12px; padding:4px; border-radius:50%; background:linear-gradient(135deg,var(--g-accent2,#818cf8),var(--g-accent,#38bdf8)); }
        .g-ava > * { width:100%; height:100%; border-radius:50%; object-fit:cover; background:#12142b; }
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
                <div class="col-xs-12 col-md-7">
                    <div class="box box-primary">
                        <div class="box-header with-border"><h3 class="box-title"><i class="fa fa-picture-o"></i> Latar belakang</h3></div>
                        <div class="box-body">
                            <div class="g-prev" id="g-prev">
                                @if($cfg['bg_type'] === 'video' && $cfg['bg_video'])
                                    <video class="m" src="{{ $cfg['bg_video'] }}" muted autoplay loop playsinline></video>
                                @elseif($cfg['bg_type'] === 'image' && $cfg['bg_image'])
                                    <img class="m" src="{{ $cfg['bg_image'] }}" alt="">
                                @endif
                                <div class="d" id="g-dim"></div>
                                <span>Pratinjau</span>
                            </div>
                            <div class="g-pick">
                                <label><input type="radio" name="bg_mode" value="media" @if($cfg['bg_type'] !== 'gradient') checked @endif><span><i class="fa fa-film"></i> Gambar / Video</span></label>
                                <label><input type="radio" name="bg_mode" value="gradient" @if($cfg['bg_type'] === 'gradient') checked @endif><span><i class="fa fa-magic"></i> Warna bergerak</span></label>
                            </div>
                            <label class="g-drop">
                                <i class="fa fa-cloud-upload"></i>
                                <b>Pilih gambar atau video</b>
                                <small class="text-muted">Video tanpa suara, maksimal 90 MB</small>
                                <input type="file" name="bg_file" accept="image/*,video/*">
                            </label>
                            <input type="text" name="bg_url" class="form-control" placeholder="Atau tempel link https://..." style="margin-bottom:14px;">
                            <label>Perbesar latar: <span id="g-zv"></span>%</label>
                            <input type="range" class="g-range" name="bg_zoom" min="100" max="200" step="5" value="{{ $cfg['bg_zoom'] }}">
                            <label>Gelapkan latar</label>
                            <input type="range" class="g-range" name="bg_dim" min="0" max="0.9" step="0.05" value="{{ $cfg['bg_dim'] }}">
                        </div>
                    </div>
                </div>
                <div class="col-xs-12 col-md-5">
                    <div class="box box-primary">
                        <div class="box-header with-border"><h3 class="box-title"><i class="fa fa-tint"></i> Warna</h3></div>
                        <div class="box-body">
                            <div class="g-pick" style="margin:0;">
                                @foreach($palettes as $key => $p)
                                    <label><input type="radio" name="palette" value="{{ $key }}" @if($cfg['palette'] === $key) checked @endif><span><b class="g-dot" style="background:linear-gradient(90deg,{{ $p[2] }},{{ $p[1] }})"></b>{{ $p[0] }}</span></label>
                                @endforeach
                            </div>
                        </div>
                    </div>
                    <div class="box box-primary">
                        <div class="box-header with-border"><h3 class="box-title"><i class="fa fa-user-circle"></i> Halaman login</h3></div>
                        <div class="box-body">
                            <label>Judul login</label>
                            <input type="text" name="login_title" maxlength="40" value="{{ $cfg['login_title'] }}" class="form-control" placeholder="Login to Continue" style="margin-bottom:16px;">
                            <div class="g-ava">
                                @if(preg_match('/\.(mp4|webm)$/i', $cfg['login_media']))
                                    <video src="{{ $cfg['login_media'] }}" muted autoplay loop playsinline></video>
                                @else
                                    <img src="{{ $cfg['login_media'] ?: '/assets/svgs/pterodactyl.svg' }}" alt="">
                                @endif
                            </div>
                            <label class="g-drop">
                                <i class="fa fa-upload"></i>
                                <b>Ganti gambar / video</b>
                                <small class="text-muted">Maksimal 20 MB</small>
                                <input type="file" name="login_file" accept="image/*,video/*">
                            </label>
                            <label class="g-row"><span>Tampilkan di login</span>
                                <span class="g-sw"><input type="checkbox" name="login_show" value="1" @if($cfg['login_show']) checked @endif><i></i></span></label>
                            <label class="g-row"><span>Kembali ke gambar bawaan</span>
                                <span class="g-sw"><input type="checkbox" name="login_reset" value="1"><i></i></span></label>
                        </div>
                    </div>
                    <div class="box box-primary">
                        <div class="box-header with-border"><h3 class="box-title"><i class="fa fa-sliders"></i> Fitur</h3></div>
                        <div class="box-body">
                            <label class="g-row"><span>Daftar server model kotak</span>
                                <span class="g-sw"><input type="checkbox" name="bento" value="1" @if($cfg['bento']) checked @endif><i></i></span></label>
                            <label class="g-row"><span>Scroll halus</span>
                                <span class="g-sw"><input type="checkbox" name="smooth" value="1" @if($cfg['smooth']) checked @endif><i></i></span></label>
                            <label class="g-row"><span>Efek bintik</span>
                                <span class="g-sw"><input type="checkbox" name="grain" value="1" @if($cfg['grain'] > 0) checked @endif><i></i></span></label>
                            <label class="g-row"><span>Kunci tema (hanya saya)</span>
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

@section('footer-scripts')
    @parent
    <script>
        (function () {
            var prev = document.getElementById('g-prev'), dim = document.getElementById('g-dim');
            var zoom = document.querySelector('[name="bg_zoom"]'), dark = document.querySelector('[name="bg_dim"]');
            function sync() {
                var m = prev.querySelector('.m');
                if (m) m.style.transform = 'scale(' + zoom.value / 100 + ')';
                dim.style.opacity = dark.value;
                document.getElementById('g-zv').textContent = zoom.value;
            }
            function media(file) {
                var el = document.createElement(file.type.indexOf('video/') === 0 ? 'video' : 'img');
                if (el.tagName === 'VIDEO') { el.muted = true; el.autoplay = true; el.loop = true; el.playsInline = true; }
                el.src = URL.createObjectURL(file);
                return el;
            }
            zoom.addEventListener('input', sync);
            dark.addEventListener('input', sync);
            [].forEach.call(document.querySelectorAll('.g-drop input'), function (input) {
                input.addEventListener('change', function () {
                    var f = input.files[0];
                    if (!f) return;
                    input.parentNode.querySelector('small').textContent = f.name + ' (' + (f.size / 1048576).toFixed(1) + ' MB)';
                    var el = media(f);
                    if (input.name === 'bg_file') {
                        var old = prev.querySelector('.m');
                        if (old) old.remove();
                        el.className = 'm';
                        prev.insertBefore(el, prev.firstChild);
                        document.querySelector('[name="bg_mode"][value="media"]').checked = true;
                    } else {
                        var ava = document.querySelector('.g-ava');
                        ava.innerHTML = '';
                        ava.appendChild(el);
                    }
                    sync();
                });
            });
            sync();
        })();
    </script>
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
