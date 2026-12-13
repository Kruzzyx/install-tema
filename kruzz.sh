#!/usr/bin/env bash
# Update tema Neobrutalism (jalankan SETELAH thema.sh terpasang)
#   Pasang : bash thema-update.sh
#   Path lain: PANEL=/path/panel bash thema-update.sh
# Isi: loader rapi (bukan blok acak), efek "live" saat scroll,
#      console pas ukuran HP, semua tombol ikut tema.
set -euo pipefail
PANEL="${PANEL:-/var/www/pterodactyl}"
ASSET="$PANEL/public/theme-glass"
PARTIAL="$PANEL/resources/views/partials/glass.blade.php"

[ "$(id -u)" = 0 ] || { echo "Jalankan sebagai root." >&2; exit 1; }
[ -d "$ASSET" ] && [ -f "$PARTIAL" ] || { echo "Tema belum terpasang. Jalankan thema.sh dulu." >&2; exit 1; }
OWNER="$(stat -c '%U:%G' "$PANEL/storage")"

# ───────────────────────── CSS tambahan ─────────────────────────
cat > "$ASSET/extra.css" <<'CSS'
/* ===== loader rapi (menggantikan blok acak) ===== */
#gl-skel{display:grid;grid-template-columns:1fr;grid-auto-rows:88px;gap:16px;padding:92px 16px 24px;align-content:start;
  background:#fff8e7 linear-gradient(var(--a),var(--a)) 0 0/100% 68px no-repeat}
#gl-skel i:first-child{grid-column:auto}
#gl-skel i:nth-child(n+6){display:none}
#gl-skel:after{content:"Memuat…";position:fixed;left:50%;bottom:calc(28px + env(safe-area-inset-bottom,0px));translate:-50% 0;
  padding:10px 18px;background:var(--a);color:#0b0b0b;font:700 14px 'Space Grotesk',system-ui,sans-serif;
  border:3px solid #0b0b0b;border-radius:8px;box-shadow:4px 4px 0 #0b0b0b;animation:gl-blink 1s ease-in-out infinite}
@keyframes gl-blink{50%{opacity:.55}}

/* ===== efek live saat scroll ===== */
#gl-bg>*{transform:translate3d(0,var(--py,0px),0) scale(1.1);will-change:transform}
#gl-bg:before{content:"";position:absolute;inset:0;z-index:1;pointer-events:none;mix-blend-mode:screen;
  background:radial-gradient(circle at 50% calc(15% + var(--sp,0) * 70%),color-mix(in srgb,var(--a) 50%,transparent),transparent 60%)}
#gl-top:after{content:"";position:absolute;left:0;bottom:-3px;height:3px;width:calc(var(--sp,0) * 100%);background:#fff}
html.gl-scrolled #gl-top{box-shadow:0 5px 0 rgba(0,0,0,.35)}

/* ===== console pas layar HP ===== */
html.gl .gl-cbox{height:auto!important;min-height:0!important;max-height:none!important;overflow:hidden;padding:0!important;
  background:#15161c!important;border:3px solid var(--k)!important;border-radius:10px!important;box-shadow:var(--sh)!important;margin-bottom:14px}
html.gl .gl-term{height:clamp(220px,38vh,340px)!important;min-height:0!important;max-height:340px!important;overflow:hidden;padding:6px 4px!important}
html.gl .gl-term>*{height:100%!important;min-height:0!important}
html.gl .gl-cbox input{border:0!important;border-top:3px solid var(--k)!important;border-radius:0!important;box-shadow:none!important;height:46px}

/* ===== semua tombol ikut tema ===== */
html.gl :is(button,a.btn,.btn)[data-gv]:not(.gl-ui *):not(.close):not(#gl-music){
  border:3px solid var(--k)!important;border-radius:8px!important;box-shadow:3px 3px 0 var(--k)!important;
  color:var(--k)!important;font-weight:700;text-shadow:none;transition:translate .12s,box-shadow .12s}
html.gl [data-gv=gray]{background:#fff!important}
html.gl [data-gv=main]{background:var(--a)!important}
html.gl [data-gv=red]{background:#ff6b6b!important}
html.gl [data-gv=green]{background:#4ade80!important}
html.gl [data-gv]:not([data-gv=ghost]) *{color:var(--k)!important;text-shadow:none}
html.gl [data-gv]:not([data-gv=ghost]):not(:disabled):hover{translate:-2px -2px;box-shadow:5px 5px 0 var(--k)!important}
html.gl [data-gv]:not([data-gv=ghost]):active{translate:3px 3px;box-shadow:none!important}
html.gl [data-gv]:disabled{opacity:.45;cursor:not-allowed}
html.gl :is([data-gl=card],[data-gl=pop]) [data-gv=ghost]{background:transparent!important;border:0!important;box-shadow:none!important;color:var(--k)!important}
html.gl :is([data-gl=card],[data-gl=pop]) [data-gv=ghost] *{color:var(--k)!important}
@media(prefers-reduced-motion:reduce){#gl-skel:after{animation:none}#gl-bg>*{transform:scale(1.1)}}
CSS

# ───────────────────────── JS tambahan ─────────────────────────
cat > "$ASSET/extra.js" <<'JS'
(() => {
  const d = document, H = d.documentElement;
  requestAnimationFrame(() => H.classList.add('gl-ready'));

  // scroll live: progress, parallax latar, bayangan topbar
  let tick = false;
  const onScroll = () => {
    if (tick) return; tick = true;
    requestAnimationFrame(() => {
      tick = false;
      const y = scrollY, max = Math.max(1, H.scrollHeight - innerHeight);
      H.style.setProperty('--sp', Math.min(1, y / max).toFixed(4));
      H.style.setProperty('--py', -Math.min(y * .05, 28).toFixed(1) + 'px');
      H.classList.toggle('gl-scrolled', y > 8);
    });
  };
  addEventListener('scroll', onScroll, {passive: true});
  addEventListener('resize', onScroll);
  onScroll();

  // console: batasi tinggi supaya pas di HP
  const fitConsole = () => {
    const x = d.querySelector('.xterm');
    if (!x) return;
    let box = x;
    while (box && box.id !== 'app' && box !== d.body && !box.querySelector('input')) box = box.parentElement;
    if (!box || box.id === 'app' || box === d.body) return;
    let inner = x;
    while (inner.parentElement && inner.parentElement !== box) inner = inner.parentElement;
    if (inner.classList.contains('gl-term')) return;
    box.classList.add('gl-cbox'); inner.classList.add('gl-term');
    [150, 500].forEach(t => setTimeout(() => dispatchEvent(new Event('resize')), t));
  };

  // tombol: tentukan varian dari warna aslinya
  const hex = getComputedStyle(H).getPropertyValue('--a').trim().replace('#', '');
  const acc = hex.length === 6 ? [0, 2, 4].map(i => parseInt(hex.substr(i, 2), 16)) : [255, 106, 0];
  const variant = b => {
    const m = getComputedStyle(b).backgroundColor.match(/[\d.]+/g);
    if (!m) return 'gray';
    const [r, g, bl] = m.map(Number), a = m[3] === undefined ? 1 : +m[3];
    if (a < .4) return 'ghost';
    const hi = Math.max(r, g, bl), lo = Math.min(r, g, bl);
    if (hi - lo <= 70) return 'gray';
    if (Math.abs(r - acc[0]) + Math.abs(g - acc[1]) + Math.abs(bl - acc[2]) < 60) return 'main';
    if (r === hi && g < r * .6 && bl < r * .6) return 'red';
    if (g === hi && g > r * 1.15 && g > bl * 1.15) return 'green';
    return 'main';
  };
  const SKIP = '.gl-ui,#gl-music,.xterm,.close,#gl-bg,#gl-skel';
  const tagButtons = root => {
    const list = [];
    if (root.matches?.('button,a.btn,.btn')) list.push(root);
    root.querySelectorAll?.('button,a.btn,.btn').forEach(b => list.push(b));
    list.forEach(b => { if (!b.dataset.gv && !b.closest(SKIP)) b.dataset.gv = variant(b); });
  };

  let wait = false;
  const run = () => { wait = false; tagButtons(d.body); fitConsole(); };
  new MutationObserver(() => { if (!wait) { wait = true; requestAnimationFrame(run); } })
    .observe(d.body, {childList: true, subtree: true});
  run();
})();
JS

# ───────────────────────── Partial (muat extra + loader awal) ─────────────────────────
cat > "$PARTIAL" <<'BLADE'
@php
    $gl = \Pterodactyl\Http\Controllers\Admin\GlassThemeController::config();
@endphp
@if($gl['enabled'])
<style>
html:not(.gl-ready){background:#fff8e7}
html:not(.gl-ready)::before{content:"";position:fixed;inset:0;z-index:2147483000;background:#fff8e7;animation:glpre 0s 5s forwards}
html:not(.gl-ready)::after{content:"Memuat panel…";position:fixed;left:50%;top:50%;translate:-50% -50%;z-index:2147483001;padding:14px 22px;background:#fff;color:#0b0b0b;font:700 18px system-ui,sans-serif;border:3px solid #0b0b0b;border-radius:8px;box-shadow:5px 5px 0 #0b0b0b;animation:glpre 0s 5s forwards}
@keyframes glpre{to{opacity:0;visibility:hidden}}
</style>
<link rel="stylesheet" href="/theme-glass/glass.css?v={{ filemtime(public_path('theme-glass/glass.css')) }}">
<link rel="stylesheet" href="/theme-glass/extra.css?v={{ filemtime(public_path('theme-glass/extra.css')) }}">
<script>window.GLASS = {!! json_encode($gl, JSON_HEX_TAG | JSON_HEX_AMP) !!};</script>
<script defer src="/theme-glass/vendor/gsap.js"></script>
<script defer src="/theme-glass/vendor/motion.js"></script>
<script defer src="/theme-glass/vendor/lenis.js"></script>
<script defer src="/theme-glass/glass.js?v={{ filemtime(public_path('theme-glass/glass.js')) }}"></script>
<script defer src="/theme-glass/extra.js?v={{ filemtime(public_path('theme-glass/extra.js')) }}"></script>
@endif
BLADE

chown -R "$OWNER" "$ASSET" "$PARTIAL"
cd "$PANEL"
php artisan view:clear >/dev/null
echo "Selesai! Buka panel di HP, tekan refresh keras (atau hapus cache browser)."
