#!/usr/bin/env bash
# Neobrutalism v3 - tema Pterodactyl Panel 1.x
#   Pasang : bash thema.sh
#   Hapus  : bash thema.sh uninstall
#   Path lain: PANEL=/path/panel bash thema.sh
set -euo pipefail
PANEL="${PANEL:-/var/www/pterodactyl}"
ASSET="$PANEL/public/theme-glass"
WRAP="$PANEL/resources/views/templates/wrapper.blade.php"
ADMIN="$PANEL/resources/views/layouts/admin.blade.php"
ROUTES="$PANEL/routes/admin.php"

say(){ printf '\033[1;36m[glass]\033[0m %s\n' "$*"; }
die(){ printf '\033[1;31m[gagal]\033[0m %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" = 0 ] || die "Jalankan sebagai root."
for f in "$WRAP" "$ADMIN" "$ROUTES"; do [ -f "$f" ] || die "File tidak ada: $f"; done
OWNER="$(stat -c '%U:%G' "$PANEL/storage")"

unpatch(){
  sed -i '/GLASS:START/,/GLASS:END/d' "$WRAP" "$ADMIN" "$ROUTES"
}
clear_cache(){
  cd "$PANEL"
  php artisan view:clear >/dev/null
  php artisan route:clear >/dev/null
  php artisan config:clear >/dev/null
}

if [ "${1:-}" = uninstall ]; then
  unpatch
  rm -rf "$ASSET" "$PANEL/resources/views/admin/glass" \
    "$PANEL/resources/views/partials/glass.blade.php" \
    "$PANEL/app/Http/Controllers/Admin/GlassThemeController.php" \
    "$PANEL/storage/app/glass-theme.json"
  clear_cache; say "Tema sudah dihapus."; exit 0
fi

if ! command -v ffmpeg >/dev/null; then
  say "Memasang ffmpeg..."
  if command -v apt-get >/dev/null; then apt-get update -qq && apt-get install -y -qq ffmpeg
  elif command -v dnf >/dev/null; then dnf install -y ffmpeg || die "Aktifkan repo RPM Fusion lalu ulangi."
  else die "Pasang ffmpeg secara manual."; fi
fi

BACKUP="$PANEL/storage/glass-backup/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BACKUP" && cp "$WRAP" "$ADMIN" "$ROUTES" "$BACKUP/"
say "Backup: $BACKUP"

mkdir -p "$ASSET/vendor" "$ASSET/uploads" "$PANEL/resources/views/admin/glass" "$PANEL/resources/views/partials"

say "Mengunduh GSAP, Motion, Lenis..."
get(){ curl -fsSL --retry 3 "$1" -o "$ASSET/vendor/$2" || die "Gagal unduh $1"; }
get https://cdn.jsdelivr.net/npm/gsap@3.12.5/dist/gsap.min.js gsap.js
get https://cdn.jsdelivr.net/npm/motion@11.11.17/dist/motion.js motion.js
get https://cdn.jsdelivr.net/npm/lenis@1.1.14/dist/lenis.min.js lenis.js

# ───────────────────────── CSS ─────────────────────────
cat > "$ASSET/glass.css" <<'CSS'
@import url('https://fonts.googleapis.com/css2?family=Space+Grotesk:wght@400;500;600;700&display=swap');
/* Neubrutalism: warna solid, garis hitam tebal, bayangan keras, tanpa kaca */
html.gl{--k:#0b0b0b;--paper:#fff8e7;--white:#fff;--sh:5px 5px 0 var(--k);background:#2b2b33;height:auto!important}
html.gl body{background:transparent!important;color:#fff;height:auto!important;min-height:100%;text-shadow:1px 2px 0 rgba(0,0,0,.85);font-family:'Space Grotesk',system-ui,sans-serif!important}
html.gl :is(h1,h2,h3,h4,h5,h6,button,input,select,textarea,a,p,label){font-family:'Space Grotesk',system-ui,sans-serif}
html.gl #app{background:transparent!important}
html.lenis,html.lenis body{height:auto!important}.lenis.lenis-smooth{scroll-behavior:auto!important}

#gl-bg{position:fixed;inset:0;z-index:-2;overflow:hidden;pointer-events:none}
#gl-bg>*{position:absolute;inset:-24px;width:calc(100% + 48px);height:calc(100% + 48px);object-fit:cover;filter:blur(var(--blur,0px))}
#gl-bg .blob{background:radial-gradient(circle,rgba(0,0,0,.25) 2px,transparent 3px) 0 0/22px 22px,var(--a)}
#gl-bg:after{content:"";position:absolute;inset:0;background:rgba(0,0,0,var(--dim,.25))}
html.gl body:after{content:"";position:fixed;inset:0;pointer-events:none;z-index:99998;opacity:.08;
  background-image:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='160' height='160'%3E%3Cfilter id='n'%3E%3CfeTurbulence baseFrequency='.85' numOctaves='2' stitchTiles='stitch'/%3E%3C/filter%3E%3Crect width='100%25' height='100%25' filter='url(%23n)'/%3E%3C/svg%3E")}

/* permukaan */
html.gl :is([data-gl=card],[data-gl=pop],[data-gl=nav],.box,.nav-tabs-custom,.info-box,.small-box,.panel,.well,.callout,.alert,.sweet-alert,.modal-content,.dropdown-menu,.select2-dropdown){
  background:var(--paper)!important;color:var(--k)!important;border:3px solid var(--k)!important;border-radius:10px!important;box-shadow:var(--sh)!important;text-shadow:none}
html.gl :is([data-gl=card],[data-gl=pop],[data-gl=nav],.box,.nav-tabs-custom,.info-box,.small-box,.panel,.well,.alert,.sweet-alert,.modal-content,.dropdown-menu,.select2-dropdown) *:not(button,button *,.btn,.btn *,.label,code,code *,.CodeMirror *,.xterm *,.gl-stats *){color:var(--k)!important;text-shadow:none}
html.gl [data-gl] [data-gl=card]{box-shadow:none!important;border-width:2px!important}
html.gl [data-row]{margin-bottom:12px!important}
html.gl a[data-gl=card]{transition:translate .15s,box-shadow .15s}
html.gl a[data-gl=card]:hover{translate:-3px -3px;box-shadow:8px 8px 0 var(--k)!important}
html.gl [data-gl=clear]{background:transparent!important}
html.gl :is(.box-header,.modal-header){background:var(--a)!important;border-bottom:3px solid var(--k)!important;border-radius:6px 6px 0 0}
html.gl :is(.box-body,.box-footer,.tab-content,.tab-pane,.modal-body,.modal-footer,.panel-heading,.panel-body,.panel-footer,.table-responsive,.bg-gray,.bg-gray-light){background:transparent!important;border-color:var(--k)!important}

/* tombol */
html.gl :is(button,.btn,[data-gl=btn],input[type=submit]):not(.close,.gl-ui *){border:3px solid var(--k)!important;border-radius:8px!important;box-shadow:3px 3px 0 var(--k)!important;font-weight:700;text-shadow:none}
html.gl :is(button,.btn):not(.close,.gl-ui *):active{translate:3px 3px;box-shadow:none!important}
html.gl :is(.btn-primary,.label-primary,button[type=submit]):not(.gl-ui *){background:var(--a)!important;color:var(--k)!important}
html.gl button[type=submit] *{color:var(--k)!important}
html.gl .btn-default{background:var(--white)!important;color:var(--k)!important}

/* form */
html.gl :is(input:not([type=checkbox]):not([type=radio]):not([type=range]),textarea,.form-control,.select2-selection,.input-group-addon){
  background-color:var(--white)!important;color:var(--k)!important;border:3px solid var(--k)!important;border-radius:8px!important;text-shadow:none}
html.gl :is(input,select,textarea,.select2-selection):focus{box-shadow:4px 4px 0 var(--a)!important;outline:0}
html.gl select:not([multiple]):not([hidden]){appearance:none;padding-right:38px!important;background:var(--white) url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='14' height='9'%3E%3Cpath d='M1 1l6 6 6-6' fill='none' stroke='black' stroke-width='3'/%3E%3C/svg%3E") no-repeat right 14px center!important;color:var(--k)!important;border:3px solid var(--k)!important;border-radius:8px!important}
html.gl .select2-selection--single{height:46px!important;display:flex;align-items:center}
html.gl .select2-selection__rendered{color:var(--k)!important}
html.gl .select2-selection__choice,html.gl .select2-results__option--highlighted{background:var(--a)!important;color:var(--k)!important;border:2px solid var(--k)!important}
html.gl .select2-selection__choice *{color:var(--k)!important}
html.gl .select2-search__field{border:0!important;box-shadow:none!important;background:transparent!important}
html.gl input[type=checkbox]:not(.tg input,.checkbox input),html.gl input[type=radio]:not(.sw input,.radio input){appearance:none;width:22px;height:22px;border:3px solid var(--k);background:#fff;border-radius:4px;vertical-align:middle}
html.gl input[type=radio]:not(.sw input,.radio input){border-radius:50%}
html.gl input:is([type=checkbox],[type=radio]):not(.tg input,.sw input,.checkbox input,.radio input):checked{background:var(--a);box-shadow:inset 0 0 0 3px #fff}
html.gl input[type=range]{appearance:none;width:100%;height:14px;background:#fff;border:3px solid var(--k)}
html.gl input[type=range]::-webkit-slider-thumb{appearance:none;width:24px;height:28px;background:var(--a);border:3px solid var(--k)}
html.gl input[type=file]::file-selector-button{background:var(--a);border:2px solid var(--k);border-radius:4px;font-weight:700;padding:6px 12px}
html.gl *{scrollbar-width:thin;scrollbar-color:var(--k) var(--paper)}
html.gl ::selection{background:var(--a);color:var(--k)}

/* tabel, tab, list */
html.gl :is(.table,.table tr,.table th,.table td){background:transparent!important;border-color:var(--k)!important}
html.gl .table>thead>tr>th,html.gl .table>tbody>tr>th{border-bottom:3px solid var(--k)!important}
html.gl .table-hover>tbody>tr:hover{background:var(--a)!important}
html.gl :is(.pagination>li>a,.pagination>li>span,.list-group-item){background:#fff!important;color:var(--k)!important;border:2px solid var(--k)!important}
html.gl :is(.pagination>.active>span,.nav-tabs-custom>.nav-tabs>li.active>a){background:var(--a)!important;border-color:var(--k)!important}
html.gl :is(pre,code,.ace_editor){background:#15161c!important;color:#fff!important;border:2px solid var(--k)!important;text-shadow:none}

/* konsol, grafik, editor tetap gelap agar terbaca */
html.gl #app div:has(>.xterm),html.gl #app div:has(>div>canvas):not(.xterm){background:#15161c!important;border:3px solid var(--k)!important;border-radius:10px!important;box-shadow:var(--sh)!important}
html.gl #app div:has(>div>canvas):not(.xterm) *{color:#fff!important}
html.gl .CodeMirror{border:3px solid var(--k)!important;border-radius:10px;box-shadow:var(--sh);text-shadow:none}

/* dashboard */
html.gl-dash #app div:has(>a[href^="/server/"]){display:grid;grid-template-columns:repeat(auto-fill,minmax(min(100%,330px),1fr));gap:20px}
html.gl-dash #app a[href^="/server/"]{display:flex;flex-direction:column;align-items:stretch;gap:14px;margin:0!important}
html.gl-dash #app a[href^="/server/"]>div:not(:first-child):not(.status-bar):not(.gl-stats){display:none!important}
.gl-stats{display:grid;grid-template-columns:1fr 1fr;gap:8px;width:100%;text-shadow:none}
.gl-stats div{background:#fff;border:2px solid var(--k);border-radius:8px;padding:8px 10px;color:var(--k);min-width:0}
.gl-stats div:first-child{background:var(--a)}
.gl-stats div:last-child:nth-child(odd){grid-column:1/-1}
.gl-stats small{display:block;font-size:10px;font-weight:700;text-transform:uppercase}
.gl-stats b{display:block;font-size:14px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}

/* login, admin layout */
html.gl-auth #app h2{color:#fff;font-weight:700}
html.gl .skin-blue .wrapper,html.gl .content-wrapper,html.gl .right-side{background:transparent!important}
html.gl .main-footer{background:var(--paper)!important;color:var(--k)!important;border-top:3px solid var(--k);text-shadow:none}
html.gl .content-header h1{display:inline-block;background:var(--a);color:var(--k);border:3px solid var(--k);box-shadow:var(--sh);border-radius:8px;padding:6px 14px;font-weight:700;text-shadow:none}
html.gl .content-header h1 small{display:block;color:var(--k)!important;margin:0}
html.gl .content-header .breadcrumb{display:none}
html.gl .box-header:has(.box-tools .input-group){display:flex;flex-direction:column;gap:12px}
html.gl .box-header:has(.box-tools .input-group):before,html.gl .box-header:has(.box-tools .input-group):after{display:none}
html.gl .box-header .box-tools:has(.input-group){position:static!important;width:100%!important}
html.gl .box-tools form{width:100%;margin:0}
html.gl .box-tools .input-group{display:flex!important;flex-wrap:wrap;gap:10px;width:100%!important}
html.gl .box-tools .input-group>.form-control{flex:1 1 180px;width:auto!important;min-width:0;height:46px}
html.gl .box-tools .input-group-btn{display:flex;gap:10px;width:auto}
html.gl .box-tools .input-group-btn .btn{height:46px;min-width:46px;margin:0!important}

/* topbar, sidebar, pilihan */
.gl-ui{font-family:'Space Grotesk',system-ui,sans-serif;color:#0b0b0b;text-shadow:none}
.gl-ui svg{width:24px;height:24px;fill:none;stroke:currentColor;stroke-width:2.4;stroke-linecap:round;stroke-linejoin:round;flex:none}
html.gl-nav body{padding-top:calc(68px + env(safe-area-inset-top,0px))}
html.gl-nav .main-header,html.gl-nav .main-sidebar{display:none!important}
html.gl-nav .content-wrapper,html.gl-nav .main-footer,html.gl-nav .right-side{margin-left:0!important}
html.gl-nav .content-wrapper{padding-top:0!important}
#gl-top{position:fixed;top:0;left:0;right:0;z-index:45;display:flex;align-items:center;gap:14px;padding:calc(9px + env(safe-area-inset-top,0px)) 12px 9px;background:var(--a);border-bottom:3px solid #0b0b0b}
#gl-top b{flex:1;font-size:19px;text-transform:capitalize;overflow:hidden;white-space:nowrap;text-overflow:ellipsis}
.gl-ui button{display:flex;align-items:center;justify-content:center;width:44px;height:44px;flex:none;background:#fff;color:#0b0b0b;border:3px solid #0b0b0b;border-radius:8px;box-shadow:3px 3px 0 #0b0b0b;cursor:pointer}
.gl-ui button[hidden]{display:none}
#gl-shade{position:fixed;inset:0;z-index:99993;background:rgba(0,0,0,.55);opacity:0;visibility:hidden;transition:.2s}
#gl-side{position:fixed;top:0;bottom:0;left:0;z-index:99995;width:min(310px,82vw);display:flex;flex-direction:column;background:#fff8e7;border-right:4px solid #0b0b0b;transform:translateX(-110%);visibility:hidden;transition:transform .28s cubic-bezier(.2,.9,.3,1.1),visibility .28s;padding:env(safe-area-inset-top,0px) 0 env(safe-area-inset-bottom,0px)}
.gl-open #gl-side{transform:none;visibility:visible}.gl-open #gl-shade{opacity:1;visibility:visible}
#gl-side header{display:flex;justify-content:flex-end;padding:12px;background:var(--a);border-bottom:3px solid #0b0b0b}
#gl-side nav{flex:1;overflow-y:auto;padding:14px 12px}
#gl-side nav a{display:flex;align-items:center;gap:14px;padding:11px 14px;margin-bottom:6px;border:3px solid transparent;border-radius:8px;color:#0b0b0b;font-weight:700;text-decoration:none;cursor:pointer}
#gl-side nav a:is(.on,:hover){background:var(--a);border-color:#0b0b0b;box-shadow:4px 4px 0 #0b0b0b}
#gl-side nav h6{margin:14px 4px 10px;padding-top:12px;border-top:3px solid #0b0b0b;font-size:11px;font-weight:700;letter-spacing:.12em;text-transform:uppercase}
#gl-side nav h6:first-child{margin-top:0;border-top:0;padding-top:0}
#gl-side footer{display:flex;align-items:center;gap:12px;padding:12px;border-top:3px solid #0b0b0b}
#gl-side footer span{flex:1;font-weight:700;overflow:hidden}
#gl-sheet{position:fixed;inset:0;z-index:99996;display:flex;align-items:center;justify-content:center;padding:24px;background:rgba(0,0,0,.6)}
#gl-sheet>div{width:min(420px,100%);max-height:70%;overflow-y:auto;background:#fff8e7;border:3px solid #0b0b0b;border-radius:10px;box-shadow:7px 7px 0 #0b0b0b;padding:12px}
#gl-sheet button{width:100%;height:auto;justify-content:flex-start;text-align:left;padding:12px;margin-bottom:8px;box-shadow:none}
#gl-sheet button.on{background:var(--a)}

/* skeleton, musik */
#gl-skel{position:fixed;inset:0;z-index:99990;background:#fff8e7;display:grid;grid-template-columns:repeat(2,1fr);grid-auto-rows:120px;gap:18px;padding:90px 6vw;align-content:start}
#gl-skel i{border:3px solid #0b0b0b;border-radius:10px;box-shadow:5px 5px 0 #0b0b0b;background:linear-gradient(100deg,#eee4cc 30%,#fff 50%,#eee4cc 70%) 0 0/300% 100%;animation:gl-shine 1s linear infinite}
#gl-skel i:first-child{grid-column:span 2}
@keyframes gl-shine{to{background-position:-150% 0}}
#gl-music{position:fixed;right:16px;bottom:calc(16px + env(safe-area-inset-bottom,0px));z-index:99991;width:48px;height:48px;border-radius:8px;background:var(--a);color:#0b0b0b;border:3px solid #0b0b0b;box-shadow:4px 4px 0 #0b0b0b;font-size:20px}
@media(prefers-reduced-motion:reduce){#gl-skel i{animation:none}}
CSS

# ───────────────────────── JS ─────────────────────────
cat > "$ASSET/glass.js" <<'JS'
(() => {
  const G = window.GLASS || {}, d = document, H = d.documentElement;
  const C = {violet:['#a78bfa','#22d3ee'], ocean:['#38bdf8','#2dd4bf'], lime:['#a3e635','#34d399'],
             coral:['#fb7185','#fb923c'], gold:['#ff6a00','#ffb000'], sakura:['#f472b6','#c084fc']};
  const [a, b] = C[G.color] || C.gold;
  H.style.setProperty('--dim', (G.dim ?? 25) / 100); H.style.setProperty('--blur', (G.blur ?? 0) + 'px');
  H.style.setProperty('--a', a); H.style.setProperty('--b', b); H.classList.add('gl');
  const calm = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const page = () => { H.classList.toggle('gl-auth', location.pathname.startsWith('/auth')); H.classList.toggle('gl-dash', location.pathname === '/'); };
  page();

  // latar gambar / video (video selalu bisu)
  const bg = d.createElement('div'); bg.id = 'gl-bg';
  let m;
  if (G.background && G.bg_type === 'video') {
    m = d.createElement('video'); m.muted = m.autoplay = m.loop = m.playsInline = true; m.src = G.background;
  } else if (G.background) { m = d.createElement('img'); m.alt = ''; m.src = G.background; }
  else { m = d.createElement('div'); m.className = 'blob'; }
  bg.appendChild(m); d.body.prepend(bg);

  // skeleton
  let sk;
  const skelOff = () => { if (sk) { sk.remove(); sk = null; } };
  const skelOn = ms => {
    skelOff(); sk = d.createElement('div'); sk.id = 'gl-skel'; sk.innerHTML = '<i></i>'.repeat(7);
    d.body.appendChild(sk); setTimeout(skelOff, ms);
  };
  skelOn(600);
  addEventListener('pageshow', e => e.persisted && skelOff());
  d.addEventListener('click', e => {
    const l = e.target.closest('.sidebar-menu a[href], .nav-tabs a[href]');
    if (l && !e.defaultPrevented && !e.ctrlKey && !e.metaKey && l.target !== '_blank' &&
        !l.getAttribute('href').startsWith('#') && l.origin === location.origin) skelOn(2500);
  });
  const push = history.pushState;
  history.pushState = function (...x) {
    const old = location.pathname; push.apply(this, x);
    if (old !== location.pathname) { page(); skelOn(250); }
  };
  addEventListener('popstate', page);

  // deteksi semua permukaan (termasuk menu putih) lalu ubah jadi kaca
  const SKIP = '.xterm,.CodeMirror,.ace_editor,#gl-bg,#gl-skel,#gl-music,.gl-ui,svg,input,select,textarea';
  const queue = new Set(); let waiting = false;
  function classify(el) {
    if (el.nodeType !== 1 || el.dataset.gl || el.closest(SKIP)) return;
    const s = getComputedStyle(el), v = s.backgroundColor.match(/[\d.]+/g);
    if (!v || (v[3] !== undefined && +v[3] < .5)) return;
    const [r, g, bl] = v.map(Number), hi = Math.max(r, g, bl), lo = Math.min(r, g, bl);
    const w = el.offsetWidth, h = el.offsetHeight;
    if (el.matches('button,a.btn') || (el.matches('button,a') && hi - lo > 70)) return 'btn';
    const slate = hi <= 140 && hi >= 18 && bl >= r, white = lo >= 225;
    if ((!slate && !white) || w < 110 || h < 28) return;
    if (/fixed|absolute/.test(s.position) && w < 500) return 'pop';
    if (w >= innerWidth - 24 && h < 90) return 'nav';
    if (w >= innerWidth - 24 && h > innerHeight * .9) return 'clear';
    return 'card';
  }
  function flush() {
    waiting = false;
    const found = [];
    queue.forEach(root => {
      if (!root.isConnected) return;
      [root, ...root.querySelectorAll('*')].forEach(el => {
        const t = classify(el); if (t) found.push([el, t]);
      });
    });
    queue.clear();
    found.forEach(([el, t]) => { if (t === 'card' && el.offsetHeight < 90 && el.offsetWidth > innerWidth * .6) el.dataset.row = 1; el.dataset.gl = t; });
    const cards = found.filter(f => f[1] === 'card').map(f => f[0]).slice(0, 16);
    if (window.gsap && !calm && cards.length)
      gsap.fromTo(cards, {y:18, opacity:0}, {y:0, opacity:1, duration:.45, stagger:.04, ease:'power3.out', clearProps:'transform,opacity'});
  }
  const add = n => { queue.add(n); if (!waiting) { waiting = true; requestAnimationFrame(flush); } };
  new MutationObserver(list => list.forEach(x => x.addedNodes.forEach(n =>
    n.nodeType === 1 && !n.closest(SKIP) && add(n)))).observe(d.body, {childList:true, subtree:true});
  add(d.body);
  d.querySelectorAll('.box').forEach((el, i) => window.gsap && !calm &&
    gsap.from(el, {y:24, opacity:0, delay:i * .05, duration:.5, clearProps:'transform,opacity'}));

  // micro animation (Motion)
  d.addEventListener('pointerdown', e => {
    const t = e.target.closest('button,.btn,.sidebar-menu a');
    if (t && window.Motion && !calm) Motion.animate(t, {scale:[1, .95, 1]}, {duration:.25});
  });

  // smooth scroll (Lenis)
  if (window.Lenis && !calm) {
    const lenis = new Lenis({lerp:.11, prevent: n => !!n.matches?.('.xterm,.CodeMirror,.ace_editor,.modal,.main-sidebar,.select2-dropdown,#modal-portal,.sweet-overlay,#gl-side,#gl-sheet')});
    const raf = t => { lenis.raf(t); requestAnimationFrame(raf); }; requestAnimationFrame(raf);
  }

  // musik: jalan selama tab terbuka, mati saat ditutup
  if (G.music) {
    const au = new Audio(G.music); au.loop = true; au.preload = 'auto';
    au.volume = Math.min(1, Math.max(0, (G.volume ?? 40) / 100));
    const get = k => { try { return localStorage.getItem(k); } catch { return null; } };
    const set = (k, v) => { try { localStorage.setItem(k, v); } catch {} };
    au.addEventListener('loadedmetadata', () => {
      if (get('gl-src') === G.music) au.currentTime = +get('gl-time') || 0;
      set('gl-src', G.music);
    }, {once:true});
    au.addEventListener('timeupdate', () => set('gl-time', au.currentTime));
    const btn = d.createElement('button'); btn.id = 'gl-music'; btn.type = 'button';
    const icon = () => { btn.textContent = au.paused ? '▶' : '❚❚'; btn.title = au.paused ? 'Putar musik' : 'Jeda musik'; };
    au.onplay = au.onpause = icon; icon(); d.body.appendChild(btn);
    const events = ['pointerdown', 'keydown'];
    const unlock = e => {
      if (e.target === btn) return;
      events.forEach(n => removeEventListener(n, unlock, true));
      if (get('gl-off') !== '1') au.play().catch(() => {});
    };
    btn.onclick = () => { if (au.paused) { set('gl-off', '0'); au.play(); } else { set('gl-off', '1'); au.pause(); } };
    if (get('gl-off') !== '1') au.play().catch(() => events.forEach(n => addEventListener(n, unlock, true)));
  }
})();

(() => {
  const d = document, H = d.documentElement;
  const el = (tag, attr = {}, html = '') => { const e = d.createElement(tag); Object.assign(e, attr); e.innerHTML = html; return e; };
  const ico = p => `<svg viewBox="0 0 24 24"><path d="${p}"/></svg>`;
  const I = {
    menu:'M3 6h18M3 12h18M3 18h18', x:'M6 6l12 12M18 6L6 18', server:'M3 4h18v6H3zM3 14h18v6H3zM7 7h.01M7 17h.01',
    user:'M12 12a4 4 0 100-8 4 4 0 000 8zM4 21c0-4 4-6 8-6s8 2 8 6', key:'M14 10a5 5 0 10-4 4l-7 7h4v-3h3v-3zM16 8h.01',
    term:'M4 6l6 6-6 6M13 18h7', file:'M6 3h8l5 5v13H6zM14 3v5h5', db:'M4 6c0-4 16-4 16 0s-16 4-16 0v12c0 4 16 4 16 0V6M4 12c0 4 16 4 16 0',
    clock:'M12 3a9 9 0 100 18 9 9 0 000-18zM12 7v5l3 3', box:'M3 7l9-4 9 4v10l-9 4-9-4zM3 7l9 4 9-4M12 11v10', net:'M9 3h6v5H9zM3 16h6v5H3zM15 16h6v5h-6zM12 8v4M6 16v-4h12v4',
    play:'M7 4l13 8-13 8z', gear:'M4 7h10M18 7h2M4 17h2M10 17h10M14 4v6M6 14v6', pulse:'M3 12h4l3-8 4 16 3-8h4', out:'M10 4H4v16h6M15 8l4 4-4 4M19 12H9', search:'M10 4a6 6 0 100 12 6 6 0 000-12zM15 15l6 6'
  };

  // dropdown <select> diganti panel brutalism
  const pick = sel => {
    d.getElementById('gl-sheet')?.remove();
    const sheet = el('div', {id:'gl-sheet', className:'gl-ui'}), list = el('div');
    list.setAttribute('data-lenis-prevent', '');
    [...sel.options].forEach(o => {
      const b = el('button', {type:'button', disabled:o.disabled, className:o.selected ? 'on' : ''});
      b.textContent = o.text;
      b.onclick = () => {
        Object.getOwnPropertyDescriptor(HTMLSelectElement.prototype, 'value').set.call(sel, o.value);
        sel.dispatchEvent(new Event('change', {bubbles:true})); sheet.remove();
      };
      list.appendChild(b);
    });
    sheet.appendChild(list); sheet.onclick = e => e.target === sheet && sheet.remove(); d.body.appendChild(sheet);
  };
  let y = 0;
  const target = e => { const s = e.target.closest?.('select'); return s && !s.multiple && !s.disabled && s.options.length && !s.classList.contains('select2-hidden-accessible') ? s : null; };
  d.addEventListener('touchstart', e => y = e.touches[0].clientY, {passive:true});
  d.addEventListener('touchend', e => { const s = target(e); if (s && Math.abs(e.changedTouches[0].clientY - y) < 10) { e.preventDefault(); pick(s); } }, {passive:false});
  d.addEventListener('mousedown', e => { const s = target(e); if (s) { e.preventDefault(); pick(s); } });

  const eggFix = () => {
    const $ = window.jQuery, nest = d.getElementById('pNestId'), egg = d.getElementById('pEggId');
    if (!$ || !nest || !egg) return;
    const eggs = Object.values(window.Pterodactyl?.nests?.[nest.value]?.eggs || {});
    d.getElementById('gl-noegg')?.remove();
    if (!eggs.length) {
      const note = el('p', {id:'gl-noegg', className:'alert alert-warning'}, 'Nest ini belum punya egg. Import egg di Admin &gt; Nests, atau pilih nest lain.');
      egg.parentElement.appendChild(note);
      return;
    }
    setTimeout(() => {
      const box = d.getElementById('appendVariablesTo');
      const current = eggs.find(e => String(e.id) === egg.value) || eggs[0];
      if (!box || box.querySelector('input')) return;
      Object.values(current.variables || {}).forEach(v => {
        const group = el('div', {className:'form-group col-sm-6'}), label = el('label', {className:'control-label'}), help = el('p', {className:'help-block'});
        const input = el('input', {type:'text', className:'form-control', name:`environment[${v.env_variable}]`, value:v.default_value ?? ''});
        label.textContent = v.name; help.textContent = v.description || '';
        group.append(label, input, help); box.appendChild(group);
      });
    }, 500);
    if (egg.options.length) return;
    try { $(egg).select2({data: eggs.map(e => ({id:e.id, text:e.name}))}).trigger('change'); }
    catch (err) { console.error('[tema] skrip egg bawaan error', err); }
    const egg1 = eggs.find(e => String(e.id) === egg.value) || eggs[0];
    const image = d.getElementById('pDefaultContainer'), start = d.getElementById('pStartup');
    if (image && !image.options.length) Object.entries(egg1.docker_images || {}).forEach(([n, v]) => image.add(new Option(n, v)));
    if (start && !start.value) start.value = egg1.startup || '';
  };
  addEventListener('load', () => {
    setTimeout(eggFix, 400);
    window.jQuery?.('#pNestId').on('change', () => setTimeout(eggFix, 100));
  });

  const isAdmin = !!d.querySelector('.main-sidebar');
  if (!isAdmin && !d.getElementById('app')) return;

  const top = el('div', {id:'gl-top', className:'gl-ui'}), side = el('aside', {id:'gl-side', className:'gl-ui'}), shade = el('div', {id:'gl-shade', className:'gl-ui'});
  const openBtn = el('button', {type:'button', ariaLabel:'Buka menu'}, ico(I.menu)), title = el('b');
  const closeBtn = el('button', {type:'button', ariaLabel:'Tutup menu'}, ico(I.x)), head = el('header'), nav = el('nav'), foot = el('footer');
  const who = el('span'), outBtn = el('button', {type:'button', ariaLabel:'Keluar'}, ico(I.out));
  nav.setAttribute('data-lenis-prevent', '');
  top.append(openBtn, title); head.append(closeBtn); foot.append(who, outBtn); side.append(head, nav, foot);
  const toggle = v => H.classList.toggle('gl-open', v);
  openBtn.onclick = () => { render(); toggle(true); };
  closeBtn.onclick = shade.onclick = () => toggle(false);
  addEventListener('keydown', e => e.key === 'Escape' && toggle(false));
  outBtn.onclick = async () => {
    const token = d.querySelector('meta[name="csrf-token"], meta[name="_token"]')?.content;
    await fetch('/auth/logout', {method:'POST', headers:{'X-CSRF-TOKEN':token, 'X-Requested-With':'XMLHttpRequest'}});
    location.href = '/';
  };

  const link = (label, href, icon, run) => {
    const a = el('a', {href}, ico(I[icon] || I.box));
    a.append(label);
    if (location.pathname === href) a.className = 'on';
    a.onclick = e => {
      toggle(false);
      if (run) { e.preventDefault(); run(); return; }
      if (!isAdmin && !href.startsWith('/admin')) { e.preventDefault(); history.pushState(null, '', href); dispatchEvent(new PopStateEvent('popstate')); setTimeout(sync, 50); }
    };
    nav.appendChild(a);
  };
  function render() {
    nav.innerHTML = '';
    const u = window.PterodactylUser || {};
    who.textContent = u.username || d.querySelector('.user-menu .hidden-xs')?.textContent.trim() || 'Panel';
    if (isAdmin) {
      // diambil dari menu asli, jadi menu addon ikut muncul
      const icons = {servers:'server', users:'user', databases:'db', nodes:'net', settings:'gear', api:'key', 'theme-glass':'gear', nests:'box', mounts:'file', locations:'net'};
      d.querySelectorAll('.sidebar-menu li.header, .sidebar-menu a[href]').forEach(a => {
        if (a.tagName !== 'A') { const h = el('h6'); h.textContent = a.textContent.trim(); nav.appendChild(h); return; }
        link(a.textContent.trim(), a.pathname, icons[a.pathname.split('/')[2]] || 'pulse');
      });
      link('Kembali ke panel', '/', 'out', () => location.href = '/');
      return;
    }
    const m = location.pathname.match(/^\/server\/([^/]+)/);
    const group = text => { const h = el('h6'); h.textContent = text; nav.appendChild(h); };
    group('Basic');
    link('Servers', '/', 'server');
    if (m) group('Server Management');
    if (m) [['Console','','term'],['Files','/files','file'],['Databases','/databases','db'],['Schedules','/schedules','clock'],['Users','/users','user'],['Backups','/backups','box'],
      ['Network','/network','net'],['Startup','/startup','play'],['Settings','/settings','gear'],['Activity','/activity','pulse']].forEach(([n, p, i]) => { if (n === 'Network') group('Configuration'); link(n, `/server/${m[1]}${p}`, i); });
    group('Account Management');
    link('Account', '/account', 'user');
    if (location.pathname.startsWith('/account')) nav.lastChild.className = 'on';
    if (u.root_admin) link('Admin', '/admin', 'gear', () => location.href = '/admin');
  }

  // sembunyikan navbar bawaan, pakai milik tema
  function sync() {
    const auth = location.pathname.startsWith('/auth');
    H.classList.toggle('gl-nav', !auth); top.hidden = auth;
    title.textContent = isAdmin ? (d.querySelector('.content-header h1')?.firstChild?.textContent.trim() || 'Admin')
      : (location.pathname.split('/').filter(Boolean).pop() || 'Dashboard').replace(/^[0-9a-f]{8}$/, 'Console');
    if (isAdmin) return;
    const bar = d.getElementById('logo')?.parentElement?.parentElement;
    if (bar) bar.style.display = 'none';
    const sub = d.querySelector('#app a[href^="/server/"][href$="/files"]')?.parentElement;
    if (sub && sub.querySelector('a[href$="/settings"]')) sub.parentElement.style.display = 'none';
  }
  if (!isAdmin) {
    const find = el('button', {type:'button', id:'gl-find', ariaLabel:'Cari server'}, ico(I.search));
    find.onclick = () => d.getElementById('logo')?.parentElement?.querySelector('.navigation-link')?.click();
    top.append(find);
  }
  d.body.append(top, shade, side);
  let wait = false;
  new MutationObserver(() => { if (!wait) { wait = true; requestAnimationFrame(() => { wait = false; sync(); }); } })
    .observe(d.getElementById('app') || d.querySelector('.content-wrapper'), {childList:true, subtree:true});
  addEventListener('popstate', () => setTimeout(sync, 50));
  render(); sync();
})();
// kartu server: status, CPU, RAM, disk, alamat
(() => {
  const d = document, seen = new WeakMap();
  const get = async url => {
    const r = await fetch(url, {headers:{Accept:'application/json', 'X-Requested-With':'XMLHttpRequest'}});
    if (!r.ok) throw new Error(r.status);
    return (await r.json()).attributes;
  };
  const size = mb => mb >= 1024 ? (mb / 1024).toFixed(1) + ' GB' : Math.round(mb) + ' MB';
  const cap = mb => mb ? size(mb) : '∞';
  async function load(card) {
    seen.set(card, Date.now());
    const api = '/api/client/servers/' + card.getAttribute('href').split('/')[2];
    let box = card.querySelector('.gl-stats');
    if (!box) { box = d.createElement('div'); box.className = 'gl-stats'; card.appendChild(box); }
    const show = items => box.replaceChildren(...items.map(([k, v]) => {
      const cell = d.createElement('div'), key = d.createElement('small'), val = d.createElement('b');
      key.textContent = k; val.textContent = v; cell.append(key, val); return cell;
    }));
    try {
      const info = await get(api), lim = info.limits;
      const al = info.relationships?.allocations?.data.map(x => x.attributes).find(x => x.is_default);
      const address = al ? `${al.ip_alias || al.ip}:${al.port}` : '-';
      let live = null;
      try { live = await get(api + '/resources'); } catch {}
      const u = live?.resources;
      show([
        ['Status', info.is_suspended ? 'suspended' : info.is_installing ? 'installing' : live?.current_state || 'tidak tersedia'],
        ['CPU', `${u ? u.cpu_absolute.toFixed(1) : 0}% / ${lim.cpu ? lim.cpu + '%' : '∞'}`],
        ['RAM', `${size(u ? u.memory_bytes / 1048576 : 0)} / ${cap(lim.memory)}`],
        ['Disk', `${size(u ? u.disk_bytes / 1048576 : 0)} / ${cap(lim.disk)}`],
        ['Alamat', address]
      ]);
    } catch { show([['Status', 'gagal memuat']]); }
  }
  setInterval(() => {
    if (d.hidden || location.pathname !== '/') return;
    d.querySelectorAll('#app a[href^="/server/"][data-gl]').forEach(card => {
      if (!card.querySelector('.gl-stats') || Date.now() - (seen.get(card) || 0) > 15000) load(card);
    });
  }, 1000);
})();

// allocation: pilih otomatis, atau beri tahu kalau sudah habis
(() => {
  if (location.pathname !== '/admin/servers/new') return;
  addEventListener('load', () => {
    const $ = window.jQuery, node = document.getElementById('pNodeId'), al = document.getElementById('pAllocation');
    if (!$ || !node || !al) return;
    const note = document.createElement('p'); note.className = 'alert alert-warning';
    note.textContent = 'Node ini tidak punya allocation kosong. Tambah port di Admin > Nodes > (node) > Allocation.';
    const check = () => {
      note.remove();
      if (!al.options.length) al.parentElement.appendChild(note);
      else if (!al.value) $(al).val(al.options[0].value).trigger('change');
    };
    $(node).on('change', () => setTimeout(check, 200));
    setTimeout(check, 600);
  });
})();
JS

# ───────────────────── Laravel: partial ─────────────────────
cat > "$PANEL/resources/views/partials/glass.blade.php" <<'BLADE'
@php
    $gl = \Pterodactyl\Http\Controllers\Admin\GlassThemeController::config();
@endphp
@if($gl['enabled'])
<link rel="stylesheet" href="/theme-glass/glass.css?v={{ filemtime(public_path('theme-glass/glass.css')) }}">
<script>window.GLASS = {!! json_encode($gl, JSON_HEX_TAG | JSON_HEX_AMP) !!};</script>
<script defer src="/theme-glass/vendor/gsap.js"></script>
<script defer src="/theme-glass/vendor/motion.js"></script>
<script defer src="/theme-glass/vendor/lenis.js"></script>
<script defer src="/theme-glass/glass.js?v={{ filemtime(public_path('theme-glass/glass.js')) }}"></script>
@endif
BLADE

# ───────────────────── Laravel: controller ─────────────────────
cat > "$PANEL/app/Http/Controllers/Admin/GlassThemeController.php" <<'PHP'
<?php

namespace Pterodactyl\Http\Controllers\Admin;

use Illuminate\Http\Request;
use Illuminate\Support\Str;
use Illuminate\Validation\ValidationException;
use Pterodactyl\Http\Controllers\Controller;
use Symfony\Component\Process\Process;

class GlassThemeController extends Controller
{
    public const COLORS = [
        'violet' => ['Aurora Violet', '#a78bfa', '#22d3ee'],
        'ocean' => ['Ocean Cyan', '#38bdf8', '#2dd4bf'],
        'lime' => ['Acid Lime', '#a3e635', '#34d399'],
        'coral' => ['Sunset Coral', '#fb7185', '#fb923c'],
        'gold' => ['Blaze Orange', '#ff6a00', '#ffb000'],
        'sakura' => ['Sakura Pink', '#f472b6', '#c084fc'],
    ];

    public static function config(): array
    {
        $file = storage_path('app/glass-theme.json');
        $saved = is_file($file) ? (json_decode(file_get_contents($file), true) ?: []) : [];

        return array_merge([
            'enabled' => true, 'only_owner' => true, 'color' => 'gold',
            'background' => null, 'bg_type' => null, 'music' => null, 'volume' => 40, 'dim' => 25, 'blur' => 0,
        ], $saved);
    }

    private function canEdit(Request $request): bool
    {
        $user = $request->user();

        return $user->root_admin && (!self::config()['only_owner'] || $user->id === 1);
    }

    public function index(Request $request)
    {
        return view('admin.glass.index', [
            'cfg' => self::config(),
            'colors' => self::COLORS,
            'canEdit' => $this->canEdit($request),
            'isOwner' => $request->user()->id === 1,
        ]);
    }

    public function update(Request $request)
    {
        abort_unless($this->canEdit($request), 403, 'Hanya Admin ID 1 yang boleh mengubah tema.');
        $request->validate([
            'color' => 'required|in:' . implode(',', array_keys(self::COLORS)),
            'volume' => 'required|integer|min:0|max:100',
            'dim' => 'required|integer|min:0|max:80',
            'blur' => 'required|integer|min:0|max:15',
            'background' => 'nullable|file|max:102400',
            'music' => 'nullable|file|max:102400',
        ]);
        set_time_limit(300);

        $cfg = self::config();
        $old = [$cfg['background'], $cfg['music']];
        $cfg['enabled'] = $request->boolean('enabled');
        $cfg['color'] = $request->input('color');
        $cfg['volume'] = (int) $request->input('volume');
        $cfg['dim'] = (int) $request->input('dim');
        $cfg['blur'] = (int) $request->input('blur');
        if ($request->user()->id === 1) {
            $cfg['only_owner'] = $request->boolean('only_owner');
        }
        if ($request->boolean('reset_background')) {
            $cfg['background'] = $cfg['bg_type'] = null;
        }
        if ($request->boolean('reset_music')) {
            $cfg['music'] = null;
        }

        if ($file = $request->file('background')) {
            $ext = strtolower($file->getClientOriginalExtension());
            if (in_array($ext, ['jpg', 'jpeg', 'png', 'webp', 'gif'], true)) {
                $info = @getimagesize($file->getRealPath());
                $types = [IMAGETYPE_JPEG => 'jpg', IMAGETYPE_PNG => 'png', IMAGETYPE_WEBP => 'webp', IMAGETYPE_GIF => 'gif'];
                if (!$info || !isset($types[$info[2]])) {
                    throw ValidationException::withMessages(['background' => 'File gambar tidak valid.']);
                }
                $name = 'bg-' . Str::random(16) . '.' . $types[$info[2]];
                $file->move(public_path('theme-glass/uploads'), $name);
                $cfg['bg_type'] = 'image';
            } elseif (in_array($ext, ['mp4', 'webm', 'mov', 'mkv'], true)) {
                $name = 'bg-' . Str::random(16) . '.mp4';
                // -an = suara video dibuang
                $this->ffmpeg($file->getRealPath(), $name, ['-an', '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '28',
                    '-vf', "scale='min(1920,iw)':-2", '-pix_fmt', 'yuv420p', '-movflags', '+faststart'], 'background');
                $cfg['bg_type'] = 'video';
            } else {
                throw ValidationException::withMessages(['background' => 'Format latar tidak didukung.']);
            }
            $cfg['background'] = '/theme-glass/uploads/' . $name;
        }

        if ($file = $request->file('music')) {
            $name = 'music-' . Str::random(16) . '.mp3';
            $this->ffmpeg($file->getRealPath(), $name, ['-vn', '-c:a', 'libmp3lame', '-b:a', '128k'], 'music');
            $cfg['music'] = '/theme-glass/uploads/' . $name;
        }

        file_put_contents(storage_path('app/glass-theme.json'), json_encode($cfg, JSON_PRETTY_PRINT), LOCK_EX);

        foreach ($old as $url) {
            if ($url && !in_array($url, [$cfg['background'], $cfg['music']], true)) {
                @unlink(public_path(ltrim($url, '/')));
            }
        }

        return redirect()->route('admin.glass')->with('glass_ok', 'Tema berhasil disimpan.');
    }

    private function ffmpeg(string $in, string $name, array $args, string $field): void
    {
        $out = public_path('theme-glass/uploads/' . $name);
        $process = new Process(array_merge(['ffmpeg', '-y', '-protocol_whitelist', 'file', '-i', $in], $args, [$out]));
        $process->setTimeout(280);
        try {
            $process->mustRun();
        } catch (\Exception $e) {
            @unlink($out);
            report($e);
            throw ValidationException::withMessages([$field => 'ffmpeg gagal memproses file (rusak atau terlalu besar).']);
        }
    }
}
PHP

# ───────────────────── Laravel: halaman admin ─────────────────────
cat > "$PANEL/resources/views/admin/glass/index.blade.php" <<'BLADE'
@extends('layouts.admin')

@section('title')
    Tema
@endsection

@section('content-header')
    <h1>Tema <small>Latar, warna, dan musik panel.</small></h1>
@endsection

@section('content')
<style>
    .gb{display:grid;grid-template-columns:repeat(6,1fr);gap:18px}
    .gb>.box{margin:0;grid-column:span 3}.gb>.wide{grid-column:span 6}
    .sw{display:grid;grid-template-columns:repeat(3,1fr);gap:12px}
    .sw label{cursor:pointer;margin:0}.sw input{position:absolute;opacity:0}
    .sw span{display:block;height:80px;border:2px solid #05060b;border-radius:14px;box-shadow:4px 4px 0 #05060b;
        color:#05060b;font-weight:700;padding:8px;transition:translate .15s}
    .sw input:checked+span{outline:3px solid #fff;translate:-3px -3px}
    .sw input:focus-visible+span{outline:3px dashed #fff}
    .sw:before,.sw:after{content:none!important}
    .sw span{display:flex;align-items:flex-end;height:92px}
    .sw input:checked+span:after{content:"\2713";margin-left:auto;background:#000;color:#fff;border-radius:50%;width:24px;height:24px;text-align:center;line-height:24px}
    @media(max-width:600px){.sw{grid-template-columns:repeat(2,1fr)}}
    .tg{display:flex;align-items:center;gap:12px;cursor:pointer}
    .tg input{appearance:none;width:56px;height:30px;margin:0;border:2px solid #05060b;border-radius:20px;background:#555d7a;position:relative;cursor:pointer}
    .tg input:after{content:"";position:absolute;top:3px;left:3px;width:20px;height:20px;border-radius:50%;background:#fff;transition:left .2s}
    .tg input:checked{background:#22c55e}.tg input:checked:after{left:29px}
    @media(max-width:767px){.gb>.box{grid-column:span 6}}
</style>

@if(session('glass_ok'))<div class="alert alert-success">{{ session('glass_ok') }}</div>@endif
@unless($canEdit)<div class="alert alert-warning">Hanya Admin ID 1 yang boleh mengubah tema.</div>@endunless

<form method="POST" action="{{ route('admin.glass.update') }}" enctype="multipart/form-data">
    {{ csrf_field() }}
    <fieldset @unless($canEdit) disabled @endunless>
    <div class="gb">
        <div class="box wide"><div class="box-header"><h3 class="box-title">Warna</h3></div><div class="box-body sw">
            @foreach($colors as $key => $c)
                <label><input type="radio" name="color" value="{{ $key }}" @if($cfg['color'] === $key) checked @endif>
                <span style="background:linear-gradient(135deg,{{ $c[1] }},{{ $c[2] }})">{{ $c[0] }}</span></label>
            @endforeach
        </div></div>

        <div class="box"><div class="box-header"><h3 class="box-title">Latar belakang</h3></div><div class="box-body">
            <input type="file" name="background" class="form-control" accept=".jpg,.jpeg,.png,.webp,.gif,.mp4,.webm,.mov,.mkv">
            <p class="help-block">Gambar atau video, maks 100 MB. Suara video otomatis dibuang.<br>Aktif: {{ $cfg['background'] ?? 'gradasi bawaan' }}</p>
            <label><input type="checkbox" name="reset_background" value="1"> Kembali ke latar bawaan</label>
            <label style="display:block">Tingkat gelap latar (geser ke kiri = lebih terang)</label><input type="range" name="dim" min="0" max="80" value="{{ $cfg['dim'] }}">
            <label style="display:block">Blur latar</label><input type="range" name="blur" min="0" max="15" value="{{ $cfg['blur'] }}">
        </div></div>

        <div class="box"><div class="box-header"><h3 class="box-title">Musik</h3></div><div class="box-body">
            <input type="file" name="music" class="form-control" accept=".mp3,.wav,.ogg,.m4a,.aac,.flac,.mp4,.webm,.mov,.mkv">
            <p class="help-block">Boleh audio atau video. Dari video hanya suaranya yang diambil.</p>
            <p class="help-block">Aktif: {{ $cfg['music'] ?? 'tidak ada' }}</p>
                        <label>Volume</label><input type="range" name="volume" min="0" max="100" value="{{ $cfg['volume'] }}">
            <label><input type="checkbox" name="reset_music" value="1"> Hapus musik</label>
        </div></div>

        <div class="box wide"><div class="box-body">
            <label class="tg"><input type="checkbox" name="enabled" value="1" @if($cfg['enabled']) checked @endif> Aktifkan tema</label>
            <label class="tg"><input type="checkbox" name="only_owner" value="1" @if($cfg['only_owner']) checked @endif @unless($isOwner) disabled @endunless> Hanya Admin ID 1 yang boleh edit tema</label>
            <button type="submit" class="btn btn-primary">Simpan tema</button>
        </div></div>
    </div>
    </fieldset>
</form>
@endsection
BLADE

# ───────────────────── Patch panel ─────────────────────
say "Memasang ke panel..."
unpatch
GL_WRAP="$WRAP" GL_ADMIN="$ADMIN" php <<'PHP'
<?php
$inc = "{{-- GLASS:START --}}\n@include('partials.glass')\n{{-- GLASS:END --}}\n";
foreach ([getenv('GL_WRAP'), getenv('GL_ADMIN')] as $file) {
    $s = file_get_contents($file);
    $p = strripos($s, '</head>');
    if ($p === false) { fwrite(STDERR, "Tag </head> tidak ada di $file\n"); exit(1); }
    file_put_contents($file, substr($s, 0, $p) . "\n" . $inc . substr($s, $p));
}
$file = getenv('GL_ADMIN');
$s = file_get_contents($file);
$li = <<<'LI'

{{-- GLASS:START --}}
<li class="{{ Route::currentRouteName() === 'admin.glass' ? 'active' : '' }}">
    <a href="{{ route('admin.glass') }}"><i class="fa fa-paint-brush"></i> <span>Tema</span></a>
</li>
{{-- GLASS:END --}}
LI;
$s = preg_replace_callback('/<li[^>]*>\s*<a href="\{\{\s*route\(\'admin\.api\.index\'\)\s*\}\}".*?<\/li>/s',
    fn ($m) => $m[0] . $li, $s, 1, $n);
if (!$n) {
    $s = preg_replace_callback('/<li class="header">MANAGEMENT<\/li>/', fn ($m) => $li . "\n" . $m[0], $s, 1, $n);
}
if (!$n) { fwrite(STDERR, "Menu sidebar tidak ketemu, buka /admin/theme-glass secara manual.\n"); }
file_put_contents($file, $s);
PHP

cat >> "$ROUTES" <<'PHP'
// GLASS:START
Route::get('/theme-glass', [\Pterodactyl\Http\Controllers\Admin\GlassThemeController::class, 'index'])->name('admin.glass');
Route::post('/theme-glass', [\Pterodactyl\Http\Controllers\Admin\GlassThemeController::class, 'update'])->name('admin.glass.update');
// GLASS:END
PHP

chown -R "$OWNER" "$ASSET" "$PANEL/resources/views" "$PANEL/app/Http/Controllers/Admin" "$ROUTES"
clear_cache
chown -R "$OWNER" "$PANEL/storage" "$PANEL/bootstrap/cache"
say "Selesai! Buka panel, tekan Ctrl+F5, lalu Admin > Tema."
say "Kalau upload besar ditolak, cek client_max_body_size di nginx (100m)."
