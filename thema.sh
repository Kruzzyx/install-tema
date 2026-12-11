#!/bin/bash
# ============================================================
#  Glass Theme v2 untuk Pterodactyl Panel 1.x  (1 file)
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

/* ---------- Penutup awal (mencegah kilatan sebelum splash) ---------- */
html.glass-splashing:not(.glass-ready)::before {
  content: ""; position: fixed; inset: 0; z-index: 2147483000;
  background: var(--g-bgc);
  animation: g-failsafe 0s 5s forwards;
}
@keyframes g-failsafe { to { visibility: hidden; opacity: 0; } }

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

/* ---------- Skeleton screen ---------- */
#glass-skel {
  position: fixed; left: 0; right: 0; bottom: 0; top: 56px; z-index: 900;
  padding: 24px; display: grid; gap: 16px; pointer-events: none;
  grid-template-columns: repeat(4, 1fr); grid-auto-rows: 108px;
  background: rgba(8,10,28,.5);
  -webkit-backdrop-filter: blur(10px); backdrop-filter: blur(10px);
  overflow: hidden;
}
.g-sk {
  display: block; border-radius: var(--g-r); border: 1px solid var(--g-line);
  background: linear-gradient(100deg, rgba(255,255,255,.05) 30%, rgba(255,255,255,.15) 50%, rgba(255,255,255,.05) 70%);
  background-size: 220% 100%; animation: g-shimmer 1.3s linear infinite;
}
.g-sk.w2 { grid-column: span 2; } .g-sk.h2 { grid-row: span 2; }
@keyframes g-shimmer { from { background-position: 120% 0; } to { background-position: -120% 0; } }
@media (max-width: 800px) { #glass-skel { grid-template-columns: repeat(2, 1fr); } }

/* ---------- Splash ---------- */
#glass-splash {
  position: fixed; inset: 0; z-index: 2147483001; display: grid; place-items: center;
  background:
    radial-gradient(50rem 36rem at 15% 10%, color-mix(in srgb, var(--g-accent2) 35%, transparent), transparent 60%),
    radial-gradient(46rem 34rem at 90% 95%, color-mix(in srgb, var(--g-accent) 28%, transparent), transparent 60%),
    var(--g-bgc);
  font-family: var(--g-font); color: var(--g-text);
}
.gs-card {
  width: min(360px, 86vw); padding: 34px 30px 30px; text-align: center;
  background: var(--g-fill); border: 1px solid var(--g-line); border-radius: 24px;
  -webkit-backdrop-filter: blur(22px); backdrop-filter: blur(22px);
  box-shadow: 0 24px 80px rgba(0,0,0,.5), inset 0 1px 0 rgba(255,255,255,.14);
}
.gs-mark {
  width: 62px; height: 62px; margin: 0 auto 20px; border-radius: 20px; position: relative;
  background: linear-gradient(135deg, var(--g-accent2), var(--g-accent));
  box-shadow: 0 8px 30px color-mix(in srgb, var(--g-accent) 45%, transparent);
  animation: g-float 3.2s ease-in-out infinite;
}
.gs-mark i { position: absolute; inset: 14px; border-radius: 9px; border: 2px solid rgba(255,255,255,.85); border-top-color: transparent; animation: g-spin 1.1s linear infinite; }
.gs-title { font-size: 20px; font-weight: 650; letter-spacing: .01em; }
.gs-sub { margin-top: 6px; font-size: 13px; color: var(--g-mute); }
.gs-bar { margin-top: 22px; height: 4px; border-radius: 4px; background: rgba(255,255,255,.12); overflow: hidden; }
.gs-bar i { display: block; width: 0; height: 100%; border-radius: 4px; background: linear-gradient(90deg, var(--g-accent2), var(--g-accent)); }
@keyframes g-float { 50% { transform: translateY(-5px); } }
@keyframes g-spin { to { transform: rotate(360deg); } }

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
    splash: true, splash_text: '', bento: true, smooth: true
  };
  var U = window.GlassTheme || {};
  for (var k in U) if (Object.prototype.hasOwnProperty.call(U, k)) C[k] = U[k];

  var root = document.documentElement;
  var G = window.gsap, M = window.Motion;
  var reduce = !!(window.matchMedia && matchMedia('(prefers-reduced-motion: reduce)').matches);
  var isAdmin = /^\/admin(\/|$)/.test(location.pathname);
  var seen = new WeakSet(), animated = new WeakSet();
  var splashOn = false, lastMut = Date.now(), lastPath = location.pathname;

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
      var p = v.play && v.play(); if (p && p.catch) p.catch(function () {});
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

  /* ---------- Splash ---------- */
  function splash(sub, minMs, after) {
    if (splashOn) return;
    splashOn = true;
    var name = C.splash_text || (window.SiteConfiguration && SiteConfiguration.name) || 'Panel';
    var s = h('div', 'glass-splash', '',
      '<div class="gs-card"><div class="gs-mark"><i></i></div><div class="gs-title"></div><div class="gs-sub"></div><div class="gs-bar"><i></i></div></div>');
    s.querySelector('.gs-title').textContent = name;
    s.querySelector('.gs-sub').textContent = sub;
    document.body.appendChild(s);
    root.classList.add('glass-ready');
    var card = s.querySelector('.gs-card'), bar = s.querySelector('.gs-bar i'), t0 = Date.now();

    if (G && !reduce) {
      G.fromTo(card, { y: 18, opacity: 0, scale: .96 }, { y: 0, opacity: 1, scale: 1, duration: .6, ease: 'power3.out' });
      G.to(bar, { width: '84%', duration: Math.max(.4, minMs / 1000), ease: 'power2.out' });
    } else { bar.style.width = '84%'; }

    (function wait() {
      var app = document.getElementById('app');
      var ready = document.readyState === 'complete' && (!app || app.children.length > 0) && Date.now() - t0 >= minMs;
      if (ready || Date.now() - t0 > 7000) leave(); else setTimeout(wait, 80);
    })();

    function leave() {
      function done() { if (s.parentNode) s.parentNode.removeChild(s); splashOn = false; if (after) after(); }
      if (G && !reduce) {
        G.to(bar, { width: '100%', duration: .25, ease: 'power1.out' });
        G.to(card, { y: -10, scale: 1.04, opacity: 0, duration: .5, delay: .2, ease: 'power2.in' });
        G.to(s, { opacity: 0, duration: .55, delay: .3, ease: 'power1.inOut', onComplete: done });
      } else { bar.style.width = '100%'; setTimeout(done, 250); }
    }
  }

  /* ---------- Skeleton screen ---------- */
  function skeleton(after) {
    if (isAdmin || document.getElementById('glass-skel')) return;
    var bar = document.querySelector('[data-glass="bar"]');
    var top = bar ? Math.max(0, Math.round(bar.getBoundingClientRect().bottom)) : 56;
    var s = h('div', 'glass-skel', '',
      '<i class="g-sk w2 h2"></i><i class="g-sk"></i><i class="g-sk"></i><i class="g-sk w2"></i><i class="g-sk"></i><i class="g-sk"></i><i class="g-sk w2"></i><i class="g-sk"></i>');
    s.style.top = top + 'px';
    document.body.appendChild(s);
    if (G && !reduce) G.from(s, { opacity: 0, duration: .18 });
    var t0 = Date.now();
    (function poll() {
      var n = Date.now();
      if ((n - t0 >= 450 && n - lastMut >= 280) || n - t0 > 1800) end(); else setTimeout(poll, 70);
    })();
    function end() {
      function rm() { if (s.parentNode) s.parentNode.removeChild(s); if (after) after(); }
      if (G && !reduce) G.to(s, { opacity: 0, duration: .3, onComplete: rm }); else rm();
    }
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
      seen.add(el);
      if (SKIP[el.tagName] || (el.id && el.id.indexOf('glass-') === 0)) return;
      if (el.closest('#glass-splash,#glass-skel,#glass-bg,#glass-grain,.xterm,.ace_editor,.cm-editor,.sidebar-menu,.main-header')) return;
      if (isAdmin) return; /* admin di-style lewat CSS AdminLTE */
      var cs = getComputedStyle(el), c = rgb(cs.backgroundColor);
      if (!c || c.a === 0) return;
      var r = el.getBoundingClientRect();
      if (r.width < 1 || r.height < 1) return;
      var big = r.width >= vw * .85 && r.height >= vh * .85;

      if (big && c.a < 1 && (cs.position === 'fixed' || cs.position === 'absolute')) { decisions.set(el, 'mask'); order.push(el); return; }
      if (c.a < .5) return;
      var mx = Math.max(c.r, c.g, c.b) / 255, mn = Math.min(c.r, c.g, c.b) / 255, l = (mx + mn) / 2;
      var s = mx === mn ? 0 : (mx - mn) / (1 - Math.abs(2 * l - 1));
      if (l > .45 || s > .55) return;
      if (big) { decisions.set(el, 'bare'); order.push(el); return; }
      if (r.width < 110 || r.height < 34) return;
      if (r.top <= 2 && r.width >= vw * .95 && r.height <= 130) { decisions.set(el, 'bar'); order.push(el); return; }
      decisions.set(el, ancestorGlass(el, decisions) ? 'inner' : 'outer');
      order.push(el);
    });

    order.forEach(function (el) { el.setAttribute('data-glass', decisions.get(el)); });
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
    if (!G || reduce || splashOn) return;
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
    var st = m.querySelector('a[href$="/admin/settings"]');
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
    if (!splashOn) { clearTimeout(entTimer); entTimer = setTimeout(function () { safe(entrance); }, 140); }
  }
  function observe() {
    new MutationObserver(function (ms) {
      lastMut = Date.now();
      ms.forEach(function (m) {
        for (var i = 0; i < m.addedNodes.length; i++) {
          var n = m.addedNodes[i];
          if (n.nodeType === 1 && !(n.id && n.id.indexOf('glass-') === 0)) queue.push(n);
        }
      });
      if (queue.length && !scheduled) { scheduled = true; requestAnimationFrame(flush); }
    }).observe(document.body, { childList: true, subtree: true });
  }

  function afterRoute() {
    safe(function () { scan([document.getElementById('app') || document.body]); });
    safe(bento); safe(entrance);
  }
  function onRoute() {
    var p = location.pathname;
    if (p === lastPath) return;
    var prev = lastPath; lastPath = p;
    if (/^\/admin/.test(p)) return;
    var srv = /^\/server\//;
    if (C.splash && !splashOn && ((srv.test(p) && !srv.test(prev)) || (p === '/' && srv.test(prev)))) {
      splash(srv.test(p) ? 'Membuka server' : 'Kembali ke dashboard', 650, afterRoute);
    } else if (!splashOn) {
      skeleton(afterRoute);
    }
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

    var afterFirst = function () { safe(function () { scan([document.getElementById('app') || document.body]); }); safe(bento); safe(entrance); };
    afterFirst();
    if (!isAdmin && C.splash) {
      var login = /^\/auth\//.test(location.pathname);
      splash(login ? 'Selamat datang' : 'Menyiapkan dashboard', 1100, afterFirst);
    } else {
      root.classList.add('glass-ready');
      if (isAdmin) safe(entrance);
    }
    setTimeout(afterFirst, 600);
    setTimeout(afterFirst, 1600);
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
        'splash' => true,
        'splash_text' => '',
        'bento' => true,
        'smooth' => true,
    ];

    public static function load(): array
    {
        $p = storage_path('app/glass-theme.json');
        $d = file_exists($p) ? json_decode(file_get_contents($p), true) : [];

        return array_merge(self::DEFAULTS, is_array($d) ? $d : []);
    }

    public function index(Request $request)
    {
        $cfg = self::load();
        $uid = $request->user()->id;

        return view('admin.theme.index', [
            'cfg' => $cfg,
            'locked' => $cfg['admin_only'] && (int) $cfg['owner_id'] !== (int) $uid,
            'isOwner' => (int) $cfg['owner_id'] === (int) $uid,
        ]);
    }

    public function save(Request $request)
    {
        $cfg = self::load();
        $uid = $request->user()->id;

        // Kunci: kalau aktif, hanya admin pemilik kunci yang boleh mengubah.
        if ($cfg['admin_only'] && (int) $cfg['owner_id'] !== (int) $uid) {
            return redirect()->route('admin.theme')
                ->with('glass_err', 'Pengaturan tema dikunci oleh admin lain.');
        }

        if ($request->has('reset')) {
            $new = self::DEFAULTS;
            $new['admin_only'] = $cfg['admin_only'];
            $new['owner_id'] = $cfg['owner_id'];
            $this->persist($new);

            return redirect()->route('admin.theme')->with('glass_ok', 'Tema dikembalikan ke bawaan.');
        }

        $hex = ['required', 'regex:/^#[0-9a-fA-F]{6}$/'];
        $url = ['nullable', 'string', 'max:500', 'regex:/^(\/|https?:\/\/)[^\s"\'<>]*$/'];

        $v = $request->validate([
            'bg_type' => 'required|in:color,gradient,image,video',
            'bg_color' => $hex, 'c1' => $hex, 'c2' => $hex, 'c3' => $hex,
            'accent' => $hex, 'accent2' => $hex,
            'bg_image' => $url, 'bg_video' => $url,
            'bg_image_file' => 'nullable|file|mimes:jpg,jpeg,png,webp,gif,avif|max:10240',
            'bg_video_file' => 'nullable|file|mimes:mp4,webm|max:51200',
            'bg_blur' => 'required|numeric|min:0|max:40',
            'bg_dim' => 'required|numeric|min:0|max:0.9',
            'glass_alpha' => 'required|numeric|min:0.02|max:0.4',
            'glass_blur' => 'required|numeric|min:0|max:40',
            'grain' => 'required|numeric|min:0|max:0.3',
            'radius' => 'required|integer|min:0|max:32',
            'splash_text' => 'nullable|string|max:40',
        ]);

        $new = $cfg;
        foreach (['bg_type', 'bg_color', 'c1', 'c2', 'c3', 'accent', 'accent2'] as $f) {
            $new[$f] = $v[$f];
        }
        foreach (['bg_blur', 'bg_dim', 'glass_alpha', 'glass_blur', 'grain'] as $f) {
            $new[$f] = (float) $v[$f];
        }
        $new['radius'] = (int) $v['radius'];
        $new['splash_text'] = trim((string) ($v['splash_text'] ?? ''));
        $new['bg_image'] = (string) ($v['bg_image'] ?? '');
        $new['bg_video'] = (string) ($v['bg_video'] ?? '');
        $new['splash'] = $request->boolean('splash');
        $new['bento'] = $request->boolean('bento');
        $new['smooth'] = $request->boolean('smooth');

        // Upload file latar belakang
        $dir = public_path('themes/glass/uploads');
        if (!is_dir($dir)) {
            @mkdir($dir, 0755, true);
        }
        if ($request->hasFile('bg_image_file')) {
            $f = $request->file('bg_image_file');
            $name = 'bg-' . time() . '.' . strtolower($f->getClientOriginalExtension());
            $f->move($dir, $name);
            $new['bg_image'] = '/themes/glass/uploads/' . $name;
            $new['bg_type'] = 'image';
        }
        if ($request->hasFile('bg_video_file')) {
            $f = $request->file('bg_video_file');
            $name = 'bg-' . time() . '.' . strtolower($f->getClientOriginalExtension());
            $f->move($dir, $name);
            $new['bg_video'] = '/themes/glass/uploads/' . $name;
            $new['bg_type'] = 'video';
        }

        // Saklar "Theme admin only"
        $want = $request->boolean('admin_only');
        if ($want && !$cfg['admin_only']) {
            $new['admin_only'] = true;
            $new['owner_id'] = $uid;
        } elseif (!$want) {
            $new['admin_only'] = false;
            $new['owner_id'] = null;
        }

        $this->persist($new);

        return redirect()->route('admin.theme')->with('glass_ok', 'Tema disimpan. Tekan Ctrl+F5 jika belum berubah.');
    }

    private function persist(array $cfg): void
    {
        file_put_contents(storage_path('app/glass-theme.json'), json_encode($cfg, JSON_PRETTY_PRINT));

        $dir = public_path('themes/glass');
        if (!is_dir($dir)) {
            @mkdir($dir, 0755, true);
        }
        $pub = array_diff_key($cfg, ['admin_only' => 1, 'owner_id' => 1]);
        $js = 'window.GlassTheme=' . json_encode(
            $pub,
            JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE | JSON_HEX_TAG | JSON_HEX_AMP | JSON_HEX_APOS | JSON_HEX_QUOT
        ) . ";\n";
        file_put_contents($dir . '/config.js', $js);
    }
}
__GLASS_PHP__

cat > "$VIEW_DIR/index.blade.php" <<'__GLASS_BLADE__'
@extends('layouts.admin')

@section('title')
    Theme
@endsection

@section('content-header')
    <h1>Theme<small>Pengaturan tampilan glassmorphism.</small></h1>
    <ol class="breadcrumb">
        <li><a href="{{ route('admin.index') }}">Admin</a></li>
        <li class="active">Theme</li>
    </ol>
@endsection

@section('content')
    @if(session('glass_ok'))<div class="alert alert-success">{{ session('glass_ok') }}</div>@endif
    @if(session('glass_err'))<div class="alert alert-danger">{{ session('glass_err') }}</div>@endif
    @if($errors->any())
        <div class="alert alert-danger">@foreach($errors->all() as $e)<div>{{ $e }}</div>@endforeach</div>
    @endif
    @if($locked)
        <div class="alert alert-warning"><i class="fa fa-lock"></i> Pengaturan tema dikunci. Hanya admin pemilik kunci (ID #{{ $cfg['owner_id'] }}) yang bisa mengubahnya.</div>
    @endif

    <form action="{{ route('admin.theme.save') }}" method="POST" enctype="multipart/form-data">
        <fieldset @if($locked) disabled @endif style="border:0;margin:0;padding:0;min-width:0;">

            <div class="row">
                <div class="col-xs-12 col-md-6">
                    <div class="box box-primary">
                        <div class="box-header with-border"><h3 class="box-title">Akses</h3></div>
                        <div class="box-body">
                            <label style="display:flex;gap:10px;align-items:flex-start;font-weight:400;">
                                <input type="checkbox" name="admin_only" value="1" style="margin-top:4px;" @if($cfg['admin_only']) checked @endif>
                                <span><strong>Theme admin only</strong><br>
                                    <span class="text-muted">Jika ON, hanya admin yang menyalakan saklar ini yang boleh mengubah tema. Admin lain hanya bisa melihat. Matikan saklar ini (oleh pemilik kunci) untuk membuka akses ke semua admin.</span></span>
                            </label>
                        </div>
                    </div>

                    <div class="box box-primary">
                        <div class="box-header with-border"><h3 class="box-title">Latar belakang</h3></div>
                        <div class="box-body">
                            <div class="form-group">
                                <label>Jenis</label>
                                <select name="bg_type" id="bg_type" class="form-control">
                                    @foreach(['gradient' => 'Gradient bergerak', 'color' => 'Warna polos', 'image' => 'Gambar', 'video' => 'Video (tanpa suara)'] as $k => $l)
                                        <option value="{{ $k }}" @if($cfg['bg_type'] === $k) selected @endif>{{ $l }}</option>
                                    @endforeach
                                </select>
                            </div>
                            <div class="row">
                                <div class="col-xs-6"><label>Warna dasar</label><input type="color" name="bg_color" value="{{ $cfg['bg_color'] }}" class="form-control" style="height:38px;padding:3px;"></div>
                            </div>
                            <div class="row bg-grad" style="margin-top:10px;">
                                <div class="col-xs-4"><label>Warna 1</label><input type="color" name="c1" value="{{ $cfg['c1'] }}" class="form-control" style="height:38px;padding:3px;"></div>
                                <div class="col-xs-4"><label>Warna 2</label><input type="color" name="c2" value="{{ $cfg['c2'] }}" class="form-control" style="height:38px;padding:3px;"></div>
                                <div class="col-xs-4"><label>Warna 3</label><input type="color" name="c3" value="{{ $cfg['c3'] }}" class="form-control" style="height:38px;padding:3px;"></div>
                            </div>
                            <div class="form-group bg-image" style="margin-top:12px;">
                                <label>Gambar (URL atau upload)</label>
                                <input type="text" name="bg_image" value="{{ $cfg['bg_image'] }}" class="form-control" placeholder="https://... atau /themes/glass/uploads/x.jpg">
                                <input type="file" name="bg_image_file" accept="image/*" class="form-control" style="margin-top:6px;">
                                <p class="help-block">JPG/PNG/WEBP/GIF/AVIF, maks 10 MB.</p>
                            </div>
                            <div class="form-group bg-video" style="margin-top:12px;">
                                <label>Video (URL atau upload)</label>
                                <input type="text" name="bg_video" value="{{ $cfg['bg_video'] }}" class="form-control" placeholder="https://... atau /themes/glass/uploads/x.mp4">
                                <input type="file" name="bg_video_file" accept="video/mp4,video/webm" class="form-control" style="margin-top:6px;">
                                <p class="help-block">MP4/WEBM, maks 50 MB. Selalu dimute. Kalau upload gagal, naikkan upload_max_filesize (PHP) dan client_max_body_size (Nginx), atau pakai URL.</p>
                            </div>
                            <div class="row" style="margin-top:6px;">
                                <div class="col-xs-6"><label>Blur latar (px)</label><input type="number" step="1" min="0" max="40" name="bg_blur" value="{{ $cfg['bg_blur'] }}" class="form-control"></div>
                                <div class="col-xs-6"><label>Gelapkan (0 - 0.9)</label><input type="number" step="0.05" min="0" max="0.9" name="bg_dim" value="{{ $cfg['bg_dim'] }}" class="form-control"></div>
                            </div>
                        </div>
                    </div>
                </div>

                <div class="col-xs-12 col-md-6">
                    <div class="box box-primary">
                        <div class="box-header with-border"><h3 class="box-title">Kaca & warna aksen</h3></div>
                        <div class="box-body">
                            <div class="row">
                                <div class="col-xs-6"><label>Aksen 1</label><input type="color" name="accent" value="{{ $cfg['accent'] }}" class="form-control" style="height:38px;padding:3px;"></div>
                                <div class="col-xs-6"><label>Aksen 2</label><input type="color" name="accent2" value="{{ $cfg['accent2'] }}" class="form-control" style="height:38px;padding:3px;"></div>
                            </div>
                            <div class="row" style="margin-top:10px;">
                                <div class="col-xs-4"><label>Transparansi</label><input type="number" step="0.01" min="0.02" max="0.4" name="glass_alpha" value="{{ $cfg['glass_alpha'] }}" class="form-control"></div>
                                <div class="col-xs-4"><label>Blur kaca (px)</label><input type="number" step="1" min="0" max="40" name="glass_blur" value="{{ $cfg['glass_blur'] }}" class="form-control"></div>
                                <div class="col-xs-4"><label>Radius (px)</label><input type="number" step="1" min="0" max="32" name="radius" value="{{ $cfg['radius'] }}" class="form-control"></div>
                            </div>
                            <div class="row" style="margin-top:10px;">
                                <div class="col-xs-6"><label>Grain (0 - 0.3)</label><input type="number" step="0.01" min="0" max="0.3" name="grain" value="{{ $cfg['grain'] }}" class="form-control"></div>
                            </div>
                        </div>
                    </div>

                    <div class="box box-primary">
                        <div class="box-header with-border"><h3 class="box-title">Fitur</h3></div>
                        <div class="box-body">
                            <label style="display:block;font-weight:400;"><input type="checkbox" name="splash" value="1" @if($cfg['splash']) checked @endif> Splash screen (login, dashboard, server)</label>
                            <div class="form-group" style="margin-top:8px;">
                                <label>Teks splash (kosong = nama panel)</label>
                                <input type="text" name="splash_text" maxlength="40" value="{{ $cfg['splash_text'] }}" class="form-control">
                            </div>
                            <label style="display:block;font-weight:400;"><input type="checkbox" name="bento" value="1" @if($cfg['bento']) checked @endif> Bento grid di dashboard</label>
                            <label style="display:block;font-weight:400;"><input type="checkbox" name="smooth" value="1" @if($cfg['smooth']) checked @endif> Scroll halus (Lenis)</label>
                        </div>
                    </div>
                </div>
            </div>

            {!! csrf_field() !!}
            <div class="box" style="margin-bottom:0;">
                <div class="box-footer">
                    <button type="submit" class="btn btn-primary pull-right"><i class="fa fa-save"></i> Simpan tema</button>
                    <button type="submit" name="reset" value="1" class="btn btn-default" onclick="return confirm('Kembalikan semua pengaturan ke bawaan?');"><i class="fa fa-undo"></i> Reset bawaan</button>
                </div>
            </div>
        </fieldset>
    </form>
@endsection

@section('footer-scripts')
    @parent
    <script>
        (function () {
            var sel = document.getElementById('bg_type');
            function sync() {
                var t = sel.value;
                document.querySelector('.bg-grad').style.display = t === 'gradient' ? '' : 'none';
                document.querySelector('.bg-image').style.display = t === 'image' ? '' : 'none';
                document.querySelector('.bg-video').style.display = t === 'video' ? '' : 'none';
            }
            sel.addEventListener('change', sync); sync();
        })();
    </script>
@endsection
__GLASS_BLADE__

# ---------- konfigurasi bawaan (tidak menimpa yang sudah ada) ----------
if [ ! -f "$JSON" ]; then
  cat > "$JSON" <<'__GLASS_JSON__'
{
    "admin_only": false,
    "owner_id": null,
    "bg_type": "gradient",
    "bg_color": "#0b0d22",
    "c1": "#4c1d95",
    "c2": "#0e7490",
    "c3": "#9d174d",
    "bg_image": "",
    "bg_video": "",
    "bg_blur": 0,
    "bg_dim": 0.35,
    "glass_alpha": 0.08,
    "glass_blur": 18,
    "grain": 0.09,
    "radius": 16,
    "accent": "#7dd3fc",
    "accent2": "#a78bfa",
    "splash": true,
    "splash_text": "",
    "bento": true,
    "smooth": true
}
__GLASS_JSON__
fi
if [ ! -f "$PUB/config.js" ]; then
  cat > "$PUB/config.js" <<'__GLASS_CFGJS__'
window.GlassTheme={"bg_type":"gradient","bg_color":"#0b0d22","c1":"#4c1d95","c2":"#0e7490","c3":"#9d174d","bg_image":"","bg_video":"","bg_blur":0,"bg_dim":0.35,"glass_alpha":0.08,"glass_blur":18,"grain":0.09,"radius":16,"accent":"#7dd3fc","accent2":"#a78bfa","splash":true,"splash_text":"","bento":true,"smooth":true};
__GLASS_CFGJS__
fi

# ---------- sisipkan ke layout (bersihkan dulu agar tidak dobel) ----------
say "Memasang ke wrapper.blade.php & layouts/admin.blade.php ..."
strip_markers

cat > "$TMP/head.html" <<'__GLASS_HEAD__'
<!-- glass-theme -->
<script>if(!/^\/admin(\/|$)/.test(location.pathname))document.documentElement.classList.add('glass-splashing');</script>
<link rel="stylesheet" href="/themes/glass/glass.css?v={{ @filemtime(public_path('themes/glass/glass.css')) }}">
<!-- /glass-theme -->
__GLASS_HEAD__

cat > "$TMP/body.html" <<'__GLASS_BODY__'
<!-- glass-theme -->
<script src="https://cdn.jsdelivr.net/npm/gsap@3.12.5/dist/gsap.min.js"></script>
<script src="https://cdn.jsdelivr.net/npm/lenis@1.1.13/dist/lenis.min.js"></script>
<script src="https://cdn.jsdelivr.net/npm/motion@10.18.0/dist/motion.js"></script>
<script src="/themes/glass/config.js?v={{ @filemtime(public_path('themes/glass/config.js')) }}"></script>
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
