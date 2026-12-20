#!/usr/bin/env bash
# =====================================================================
#  KruzzyX Theme - Neo-Brutalism untuk Pterodactyl Panel (v1.11.x)
#  Satu file, semua kode ada di sini.
#
#  Pasang   : sudo bash theme.sh
#  Update   : sudo bash theme.sh update      (tanpa tanya ulang, setelan tema tetap)
#  Copot    : sudo bash theme.sh uninstall
#  Lokasi   : default /var/www/pterodactyl  (ubah: PTERO_DIR=/path bash theme.sh)
# =====================================================================
set -u

PTERO="${PTERO_DIR:-/var/www/pterodactyl}"
BK="$PTERO/.kruzzyx-backup"
R=$'\e[31m'; G=$'\e[32m'; Y=$'\e[33m'; C=$'\e[36m'; B=$'\e[1m'; N=$'\e[0m'
ok(){ echo "${G}[OK]${N} $*"; }
info(){ echo "${C}[..]${N} $*"; }
warn(){ echo "${Y}[!!]${N} $*"; }
die(){ echo "${R}[XX]${N} $*"; exit 1; }

[ "$(id -u)" -eq 0 ] || die "Jalankan sebagai root: sudo bash theme.sh"
[ -f "$PTERO/artisan" ] || die "Panel tidak ketemu di $PTERO (set PTERO_DIR=/path/panel)"
command -v php >/dev/null 2>&1 || die "php tidak ditemukan"
command -v python3 >/dev/null 2>&1 || { info "Install python3..."; apt-get update -y -qq && apt-get install -y -qq python3; }
command -v python3 >/dev/null 2>&1 || die "python3 dibutuhkan"

WRAPPER="$PTERO/resources/views/templates/wrapper.blade.php"
ADMINLAYOUT="$PTERO/resources/views/layouts/admin.blade.php"
ROUTES="$PTERO/routes/admin.php"
CTRL="$PTERO/app/Http/Controllers/Admin/KruzzyxController.php"
VIEWDIR="$PTERO/resources/views/kruzzyx"
PUB="$PTERO/public/kruzzyx"

finish_cache(){
  cd "$PTERO" || return
  php artisan view:clear >/dev/null 2>&1
  php artisan route:clear >/dev/null 2>&1
  php artisan config:clear >/dev/null 2>&1
  local OWN; OWN="$(stat -c '%U:%G' "$PTERO/artisan")"
  chown -R "$OWN" "$PTERO/storage" "$PTERO/bootstrap/cache" 2>/dev/null
}

# ---------------------------------------------------------------- UNINSTALL
if [ "${1:-}" = "uninstall" ]; then
  info "Mencopot tema KruzzyX..."
  if [ -d "$BK" ]; then
    [ -f "$BK/wrapper.blade.php" ] && cp -f "$BK/wrapper.blade.php" "$WRAPPER"
    [ -f "$BK/admin.blade.php" ] && cp -f "$BK/admin.blade.php" "$ADMINLAYOUT"
    [ -f "$BK/routes_admin.php" ] && cp -f "$BK/routes_admin.php" "$ROUTES"
  else
    warn "Backup tidak ada, membersihkan penanda secara manual."
    python3 - "$WRAPPER" "$ADMINLAYOUT" "$ROUTES" <<'PY'
import re,sys
for p in sys.argv[1:]:
    try: s=open(p,encoding='utf-8').read()
    except Exception: continue
    s=re.sub(r"\{\{-- KRUZZYX-HEAD --\}\}\n@include\('kruzzyx\.head'[^\n]*\n","",s)
    s=re.sub(r"\{\{-- KRUZZYX-MENU --\}\}.*?</li>\n","",s,flags=re.S)
    s=re.sub(r"// KRUZZYX-BEGIN.*?// KRUZZYX-END\n?","",s,flags=re.S)
    open(p,'w',encoding='utf-8').write(s)
PY
  fi
  rm -rf "$PUB" "$VIEWDIR" "$CTRL" "$PTERO/storage/app/kruzzyx" "$BK"
  rm -f /etc/php/*/fpm/conf.d/99-kruzzyx.ini 2>/dev/null
  finish_cache
  ok "Selesai. Tema dicopot, tampilan kembali ke bawaan."
  exit 0
fi

# ---------------------------------------------------------------- INPUT
echo
echo "${B}=== KruzzyX Theme Installer ===${N}"
echo "Isi username Telegram (tanpa @ juga boleh). Kosongkan (Enter) kalau tidak dipakai."
UPDATE=0; [ "${1:-}" = "update" ] && UPDATE=1
ask(){ local v=""; [ "$UPDATE" -eq 1 ] && { echo ""; return; }; if [ -r /dev/tty ]; then read -r -p "$1" v </dev/tty || v=""; fi; echo "$v"; }
if [ "$UPDATE" -eq 0 ]; then
  OLD="$(grep -rliE 'zhaher|pterozha' "$PTERO/resources/views" "$PTERO/public" --include='*.php' --include='*.css' --include='*.js' -s 2>/dev/null | grep -v '/kruzzyx/' | head -5)"
  if [ -n "$OLD" ]; then
    warn "Tema lama (Pterozha/Zhaher) masih terpasang, bisa bentrok dengan KruzzyX (banner/footer dobel, warna header putih):"
    echo "$OLD" | sed 's/^/     /'
    A="$(ask 'Tetap lanjut pasang? (y/N): ')"
    case "$A" in y|Y) ;; *) die "Dibatalkan. Copot tema lama dulu, lalu jalankan lagi." ;; esac
  fi
fi
TG1="$(ask '1) Telegram install panel/tema (contoh @cpanelkruzzy): ')"
TG2="$(ask '2) Telegram hubungi dev (contoh @kruzzyxofficial)   : ')"
TG3="$(ask '3) Telegram channel info (contoh @kruzzyxchannel)   : ')"
OWNER_ID="$(ask '4) ID admin utama yang boleh edit tema (Enter = 1): ')"
[ -z "$OWNER_ID" ] && OWNER_ID=1

# ---------------------------------------------------------------- FFMPEG
if ! command -v ffmpeg >/dev/null 2>&1; then
  info "Install ffmpeg..."
  apt-get update -y -qq && apt-get install -y -qq ffmpeg || warn "ffmpeg gagal dipasang. Upload media tetap jalan tapi tanpa konversi."
fi
command -v ffmpeg >/dev/null 2>&1 && ok "ffmpeg siap"

# ---------------------------------------------------------------- BACKUP
mkdir -p "$BK"
[ -f "$BK/wrapper.blade.php" ] || cp "$WRAPPER" "$BK/wrapper.blade.php"
[ -f "$BK/admin.blade.php" ]   || cp "$ADMINLAYOUT" "$BK/admin.blade.php"
[ -f "$BK/routes_admin.php" ]  || cp "$ROUTES" "$BK/routes_admin.php"
ok "Backup file asli di $BK"

mkdir -p "$PUB/media" "$VIEWDIR" "$PTERO/storage/app/kruzzyx"

# ================================================================= CSS
cat > "$PUB/kx.css" <<'KX_CSS'
@import url('https://fonts.googleapis.com/css2?family=Space+Grotesk:wght@400;500;700&family=Archivo+Black&display=swap');

:root{
  --kx-bg:#f7ecd6;--kx-card:#fff7e6;--kx-card2:#efe2c0;--kx-inp:#fffdf6;--kx-ink:#1a1410;--kx-line:#1a1410;
  --kx-a1:#ee3a2c;--kx-a2:#f3c64a;--kx-a3:#3aa76d;--kx-on1:#fff;--kx-on2:#1a1410;--kx-ov:.7;
  --kx-b:3px solid var(--kx-line);--kx-sh:4px 4px 0 var(--kx-line);--kx-r:14px;
  --kx-font:'Space Grotesk',system-ui,-apple-system,sans-serif;--kx-head:'Archivo Black','Space Grotesk',sans-serif;
}

/* ============================ DASAR ============================ */
html.kx-on{background:var(--kx-bg)!important}
html.kx-on body{background:transparent!important;color:var(--kx-ink)!important;font-family:var(--kx-font)!important;-webkit-font-smoothing:antialiased;min-height:100vh}
html.kx-on ::selection{background:var(--kx-a2);color:var(--kx-on2)}
html.lenis,html.lenis body{height:auto}
.lenis.lenis-smooth{scroll-behavior:auto!important}
.lenis.lenis-stopped{overflow:hidden}
::-webkit-scrollbar{width:12px;height:12px}
::-webkit-scrollbar-track{background:var(--kx-card2);border-left:2px solid var(--kx-line)}
::-webkit-scrollbar-thumb{background:var(--kx-a1);border:2px solid var(--kx-line);border-radius:8px}

#kx-bg{position:fixed;inset:0;z-index:-1;overflow:hidden;background:radial-gradient(rgba(0,0,0,.11) 1.2px,transparent 1.6px) 0 0/22px 22px,var(--kx-bg)}
#kx-bg .kx-media{position:absolute;inset:0;width:100%;height:100%;object-fit:cover}
#kx-bg.has-media::after{content:"";position:absolute;inset:0;background:var(--kx-bg);opacity:var(--kx-ov)}

/* grain */
@keyframes kx-grain{0%,100%{transform:translate(0,0)}20%{transform:translate(-3%,2%)}40%{transform:translate(2%,-3%)}60%{transform:translate(-2%,-1%)}80%{transform:translate(3%,3%)}}
html.kx-on body::after{content:"";position:fixed;inset:-10%;pointer-events:none;z-index:9997;opacity:.07;
  background-image:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='180' height='180'%3E%3Cfilter id='n'%3E%3CfeTurbulence type='fractalNoise' baseFrequency='.85' numOctaves='2' stitchTiles='stitch'/%3E%3CfeColorMatrix values='0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 1.4 -.2'/%3E%3C/filter%3E%3Crect width='100%25' height='100%25' filter='url(%23n)'/%3E%3C/svg%3E");
  animation:kx-grain 1.2s steps(5) infinite}

/* ============================ CLIENT (DASHBOARD / SERVER / ACCOUNT) ============================ */
html.kx-client #app{background:transparent!important;color:var(--kx-ink)}
html.kx-client h1,html.kx-client h2,html.kx-client h3,html.kx-client h4{font-family:var(--kx-head)!important;font-weight:400!important;letter-spacing:.01em;color:var(--kx-ink)!important}
html.kx-client a{color:var(--kx-a1);font-weight:700}
html.kx-client p,html.kx-client label,html.kx-client li,html.kx-client td,html.kx-client th{font-family:var(--kx-font)}
html.kx-client hr{border-color:var(--kx-line)!important;border-width:2px}
html.kx-client code,html.kx-client pre{font-family:ui-monospace,Menlo,monospace}

/* painter classes */
.kx-s{border:var(--kx-b)!important;border-radius:var(--kx-r)!important;box-shadow:var(--kx-sh)!important;color:var(--kx-ink)!important}
.kx-s.kx-d0,.kx-s.kx-d1{background:var(--kx-card)!important}
.kx-s.kx-d2{background:var(--kx-card2)!important;box-shadow:none!important;border-width:2px!important}
.kx-clear{background:transparent!important}
.kx-t{color:var(--kx-ink)!important}
.kx-ta{color:var(--kx-a1)!important}

/* navbar */
.kx-nav,.kx-nav.kx-s{background:transparent!important;border:0!important;box-shadow:none!important;padding:14px 16px 4px!important;overflow:visible!important}
.kx-nav>div,.kx-nav>div>div{height:auto!important;max-width:1200px;margin-left:auto;margin-right:auto;align-items:center;gap:8px}
#logo{flex:1}
.kx-brand{display:inline-flex!important;align-items:center;background:var(--kx-a1)!important;color:var(--kx-on1)!important;border:var(--kx-b);border-radius:14px;box-shadow:var(--kx-sh);padding:12px 18px!important;font-family:var(--kx-head)!important;font-size:22px!important;font-weight:400!important;line-height:1;text-decoration:none!important;height:auto!important;transition:transform .12s,box-shadow .12s}
.kx-brand:hover{transform:translate(-2px,-2px);box-shadow:6px 6px 0 var(--kx-line)}
.kx-navlink{display:inline-flex!important;align-items:center;justify-content:center;min-width:48px;height:48px!important;padding:0 14px!important;margin-left:6px;background:var(--kx-a2)!important;color:var(--kx-on2)!important;border:var(--kx-b)!important;border-radius:14px!important;box-shadow:var(--kx-sh)!important;box-sizing:border-box;transition:transform .12s,box-shadow .12s}
.kx-navlink:hover{transform:translate(-2px,-2px);box-shadow:6px 6px 0 var(--kx-line)!important;color:var(--kx-on2)!important}
.kx-navlink:active{transform:translate(4px,4px);box-shadow:0 0 0 var(--kx-line)!important}
.kx-navlink.active{background:var(--kx-card)!important}
.kx-navlink svg,.kx-navlink *{color:inherit!important}

/* sub navigation (server / account) */
html.kx-client a.active{background:var(--kx-a1)!important;color:var(--kx-on1)!important;border-radius:10px;box-shadow:none!important}
html.kx-client a.active *{color:var(--kx-on1)!important}

/* buttons */
html.kx-client button:not(.kx-btn-n){font-family:var(--kx-font)!important;font-weight:700!important;letter-spacing:0!important;text-transform:none!important;background:var(--kx-a2)!important;color:var(--kx-on2)!important;border:var(--kx-b)!important;border-radius:12px!important;box-shadow:3px 3px 0 var(--kx-line)!important;transition:transform .12s,box-shadow .12s,background .12s}
html.kx-client button.kx-btn-r{background:var(--kx-a1)!important;color:var(--kx-on1)!important}
html.kx-client button.kx-btn-g{background:var(--kx-a3)!important;color:#fff!important}
html.kx-client button.kx-btn-n{background:transparent!important;border:2px solid transparent!important;box-shadow:none!important;border-radius:10px!important}
html.kx-client button *{color:inherit!important}
html.kx-client button:not(.kx-btn-n):hover:not(:disabled){transform:translate(-1px,-1px);box-shadow:5px 5px 0 var(--kx-line)!important}
html.kx-client button:not(.kx-btn-n):active:not(:disabled){transform:translate(3px,3px);box-shadow:0 0 0 var(--kx-line)!important}
html.kx-client button.kx-btn-n:hover{border-color:var(--kx-line)!important;background:var(--kx-card2)!important}
html.kx-client button:disabled{opacity:.5;cursor:not-allowed}

/* input */
html.kx-client input:not([type=checkbox]):not([type=radio]):not([type=range]):not([type=file]),html.kx-client textarea,html.kx-client select{background:var(--kx-inp)!important;color:var(--kx-ink)!important;border:var(--kx-b)!important;border-radius:10px!important;box-shadow:3px 3px 0 var(--kx-line)!important;font-family:var(--kx-font)!important;outline:none!important;transition:box-shadow .12s,background .12s}
html.kx-client input:focus:not([type=checkbox]):not([type=radio]),html.kx-client textarea:focus,html.kx-client select:focus{background:var(--kx-card)!important;box-shadow:4px 4px 0 var(--kx-a1)!important}
html.kx-client ::placeholder{color:var(--kx-ink);opacity:.45}
html.kx-client input.kx-cb{appearance:none;-webkit-appearance:none;width:22px;height:22px;border:var(--kx-b)!important;border-radius:6px;background:var(--kx-inp)!important;display:inline-grid;place-content:center;box-shadow:2px 2px 0 var(--kx-line);cursor:pointer;vertical-align:middle;transition:background .12s}
html.kx-client input.kx-cb:checked{background:var(--kx-a1)!important}
html.kx-client input.kx-cb:checked::after{content:"";width:6px;height:11px;border:solid var(--kx-on1);border-width:0 3px 3px 0;transform:rotate(45deg) translate(-1px,-1px)}

/* tabel */
html.kx-client table{border-collapse:separate;border-spacing:0}
html.kx-client th{background:var(--kx-a2)!important;color:var(--kx-on2)!important;font-weight:700}

/* server row + bento */
.kx-bento{display:grid!important;grid-template-columns:repeat(auto-fill,minmax(min(100%,300px),1fr));gap:16px;align-items:stretch}
.kx-bento>*{grid-column:1/-1;margin-top:0!important;margin-bottom:0!important}
.kx-bento>.kx-srvrow{grid-column:auto}
.kx-bento>.kx-srvrow.kx-w2{grid-column:span 2}
@media(max-width:700px){.kx-bento>.kx-srvrow.kx-w2{grid-column:auto}}
.kx-srvrow{display:flex!important;align-items:center;gap:14px;padding:16px!important;position:relative;text-decoration:none!important;background:var(--kx-card2)!important;border:var(--kx-b)!important;border-radius:var(--kx-r)!important;box-shadow:var(--kx-sh)!important;transition:transform .14s,box-shadow .14s}
.kx-srvrow:hover{transform:translate(-2px,-2px);box-shadow:7px 7px 0 var(--kx-line)!important}
.kx-srvrow *{color:var(--kx-ink)!important}
.kx-srvrow .icon{width:50px;height:50px;flex:none;display:grid;place-items:center;background:var(--kx-card)!important;border:var(--kx-b);border-radius:12px}
.kx-srvrow .status-bar{position:static!important;width:14px!important;height:44px!important;margin:0 0 0 auto!important;border:var(--kx-b);border-radius:8px!important;opacity:1!important;flex:none}

/* konsol */
html.kx-client #terminal,html.kx-client .xterm{background:#17120d!important;border-radius:12px}
html.kx-client #terminal{border:var(--kx-b);box-shadow:var(--kx-sh);padding:6px}
html.kx-client .xterm-viewport{background:#17120d!important}

/* banner dashboard */
#kx-banner{position:relative;max-width:1200px;width:calc(100% - 32px);margin:12px auto 18px;border:var(--kx-b);border-radius:20px;box-shadow:var(--kx-sh);overflow:hidden;text-align:center;padding:30px 16px 24px;background:var(--kx-bimg,linear-gradient(135deg,var(--kx-a1),var(--kx-a2))) center/cover}
#kx-banner::before{content:"";position:absolute;inset:0;background:rgba(0,0,0,.22)}
#kx-banner>*{position:relative}
#kx-banner .t1{display:block;font-family:var(--kx-head);color:#fff;font-size:clamp(20px,6vw,34px);text-shadow:3px 3px 0 #1a1410,-1px -1px 0 #1a1410,1px -1px 0 #1a1410,-1px 1px 0 #1a1410}
#kx-banner .t2{display:block;font-family:var(--kx-head);color:var(--kx-a2);font-size:clamp(26px,9vw,64px);line-height:1;margin:2px 0 14px;white-space:nowrap;text-shadow:4px 4px 0 #1a1410,-1px -1px 0 #1a1410,1px -1px 0 #1a1410,-1px 1px 0 #1a1410}
#kx-banner .pill{display:inline-block;background:var(--kx-card);color:var(--kx-ink);border:var(--kx-b);border-radius:999px;padding:5px 16px;font-weight:700;font-size:14px;box-shadow:2px 2px 0 var(--kx-line)}

/* footer */
#kx-footer{max-width:1200px;width:calc(100% - 32px);margin:26px auto 90px;text-align:center;color:var(--kx-ink);font-size:14px}
#kx-footer .kx-copy{margin-bottom:18px}
#kx-footer .kx-copy b{color:var(--kx-a1)}
.kx-cred{background:var(--kx-a1);color:var(--kx-on1);border:var(--kx-b);border-radius:14px;box-shadow:var(--kx-sh);padding:20px 16px;text-align:var(--kx-fa,center)}
.kx-cred small{display:block;letter-spacing:.03em;font-size:var(--kx-fs,16px);line-height:1.25;overflow-wrap:anywhere;font-weight:700;font-family:var(--kx-font)}
.kx-cred p{margin:6px 0 12px;font-size:14px;color:var(--kx-on1)}
.kx-tgrow{display:grid;grid-template-columns:repeat(auto-fit,minmax(170px,1fr));gap:10px}
.kx-tg{display:flex;align-items:center;gap:10px;text-align:left;background:var(--kx-card);color:var(--kx-ink)!important;border:var(--kx-b);border-radius:12px;padding:8px 12px;text-decoration:none!important;box-shadow:2px 2px 0 var(--kx-line);transition:transform .12s,box-shadow .12s}
.kx-tg:hover{transform:translate(-2px,-2px);box-shadow:5px 5px 0 var(--kx-line)}
.kx-tg:nth-child(1) i{background:var(--kx-a3)}.kx-tg:nth-child(2) i{background:var(--kx-card2)}.kx-tg:nth-child(3) i{background:var(--kx-a2)}
.kx-tg i{width:30px;height:30px;flex:none;border:2px solid var(--kx-line);border-radius:50%;display:grid;place-items:center}
.kx-tg i svg{width:15px;height:15px}
.kx-tg span{display:block;line-height:1.2;font-weight:700}
.kx-tg span small{display:block;font-weight:500;font-size:11px;opacity:.7}

/* FAB musik */
#kx-fab{position:fixed;right:14px;bottom:calc(14px + env(safe-area-inset-bottom,0px));z-index:9999;display:flex;flex-direction:column;gap:12px}
#kx-fab button{width:50px!important;height:50px!important;padding:0!important;border-radius:50%!important;background:var(--kx-card)!important;color:var(--kx-ink)!important;border:var(--kx-b)!important;box-shadow:var(--kx-sh)!important;display:grid!important;place-items:center;cursor:pointer;transition:transform .12s,box-shadow .12s}
#kx-fab button:hover{transform:translate(-2px,-2px);box-shadow:6px 6px 0 var(--kx-line)!important}
#kx-fab button:active{transform:translate(3px,3px);box-shadow:0 0 0 var(--kx-line)!important}
#kx-fab button.off{background:var(--kx-card2)!important}
#kx-fab svg{width:22px;height:22px;color:var(--kx-ink)!important}

/* skeleton */
@keyframes kx-sh{to{background-position:-200% 0}}
.kx-sk,#kx-skel>div{background:linear-gradient(90deg,var(--kx-card2) 25%,var(--kx-card) 50%,var(--kx-card2) 75%)!important;background-size:200% 100%;animation:kx-sh 1.3s linear infinite;border:var(--kx-b);border-radius:var(--kx-r)}
.kx-sk{min-height:160px;box-shadow:var(--kx-sh)}
.kx-sk>*{visibility:hidden}
#kx-skel{position:fixed;inset:96px 0 0 0;z-index:5;pointer-events:none;display:grid;gap:16px;max-width:1200px;margin:0 auto;padding:0 16px;grid-template-columns:repeat(auto-fit,minmax(260px,1fr));grid-auto-rows:110px;align-content:start;transition:opacity .3s}
#kx-skel.out{opacity:0}
#kx-skel .w2{grid-column:span 2}#kx-skel .h2{grid-row:span 2}

/* auth */
.kx-logo{display:inline-block;font-family:var(--kx-head);font-size:40px;color:var(--kx-on1);background:var(--kx-a1);border:var(--kx-b);border-radius:16px;box-shadow:var(--kx-sh);padding:10px 20px;transform:rotate(-2deg);margin:0 auto 14px}
body.kx-auth img[src*="pterodactyl"]{display:none!important}

/* ============================ ADMIN (AdminLTE) ============================ */
html.kx-admin,html.kx-admin body{color:var(--kx-ink)!important;font-family:var(--kx-font)!important}
html.kx-admin body,html.kx-admin .wrapper,html.kx-admin .content-wrapper,html.kx-admin .right-side{background:transparent!important}
html.kx-admin h1,html.kx-admin h2,html.kx-admin h3,html.kx-admin h4,html.kx-admin h5,html.kx-admin .box-title{font-family:var(--kx-head)!important;font-weight:400!important;color:var(--kx-ink)!important}
html.kx-admin a{color:var(--kx-a1)}
html.kx-admin a:hover{color:var(--kx-ink)}
html.kx-admin .text-muted,html.kx-admin small{color:var(--kx-ink)!important;opacity:.7}
html.kx-admin hr{border-top:3px solid var(--kx-line)}
html.kx-admin .content-header>h1>small{font-family:var(--kx-font);opacity:.7}
html.kx-admin .breadcrumb{background:transparent!important}
html.kx-admin .breadcrumb>li,html.kx-admin .breadcrumb>li+li:before{color:var(--kx-ink)!important}

/* header */
html.kx-admin .main-header,html.kx-admin .main-header .navbar{background:transparent!important;border:0!important;box-shadow:none!important}
html.kx-admin .main-header .logo{background:var(--kx-a1)!important;color:var(--kx-on1)!important;font-family:var(--kx-head)!important;font-weight:400!important;border:var(--kx-b)!important;border-radius:14px;box-shadow:var(--kx-sh);margin:6px 0 0 8px;width:214px!important;height:44px!important;line-height:38px!important;text-align:center}
html.kx-admin .main-header .navbar{margin-left:230px!important;margin-top:6px;min-height:44px}
html.kx-admin .main-header .sidebar-toggle,html.kx-admin .main-header .navbar-custom-menu>.navbar-nav>li>a{background:var(--kx-a2)!important;color:var(--kx-on2)!important;border:var(--kx-b)!important;border-radius:12px!important;box-shadow:3px 3px 0 var(--kx-line);height:44px;padding:11px 14px!important;margin:0 0 0 10px!important}
html.kx-admin .main-header .sidebar-toggle:hover,html.kx-admin .main-header .navbar-custom-menu>.navbar-nav>li>a:hover{background:var(--kx-a1)!important;color:var(--kx-on1)!important}

/* sidebar */
html.kx-admin .main-sidebar{background:var(--kx-card)!important;border-right:var(--kx-b);box-shadow:4px 0 0 var(--kx-line);padding-top:62px!important}
html.kx-admin .sidebar-menu>li>a{color:var(--kx-ink)!important;font-weight:700;margin:4px 10px;padding:10px 12px;border:3px solid transparent;border-radius:12px;background:transparent!important;transition:transform .12s,box-shadow .12s}
html.kx-admin .sidebar-menu>li:hover>a{background:var(--kx-a2)!important;color:var(--kx-on2)!important;border-color:var(--kx-line);box-shadow:3px 3px 0 var(--kx-line);transform:translate(-1px,-1px)}
html.kx-admin .sidebar-menu>li.active>a{background:var(--kx-a1)!important;color:var(--kx-on1)!important;border-color:var(--kx-line);box-shadow:3px 3px 0 var(--kx-line)}
html.kx-admin .sidebar-menu>li.header{background:transparent!important;color:var(--kx-ink)!important;opacity:.6;font-family:ui-monospace,Menlo,monospace;letter-spacing:.12em;font-size:11px}
html.kx-admin .sidebar-menu .treeview-menu{background:var(--kx-card2)!important}
html.kx-admin .sidebar-menu .treeview-menu>li>a{color:var(--kx-ink)!important}

/* kotak putih -> kartu */
html.kx-admin .box,html.kx-admin .nav-tabs-custom,html.kx-admin .info-box,html.kx-admin .small-box,html.kx-admin .modal-content,html.kx-admin .well,html.kx-admin .panel,html.kx-admin .dropdown-menu,html.kx-admin .popover,html.kx-admin .list-group-item,html.kx-admin .box.box-solid,html.kx-admin .select2-dropdown{background:var(--kx-card)!important;color:var(--kx-ink)!important;border:var(--kx-b)!important;border-radius:var(--kx-r)!important;box-shadow:var(--kx-sh)!important}
html.kx-admin .box-header,html.kx-admin .box-body,html.kx-admin .modal-header,html.kx-admin .modal-body,html.kx-admin .modal-footer,html.kx-admin .tab-content,html.kx-admin .panel-body,html.kx-admin .nav-tabs-custom>.tab-content{background:transparent!important;color:var(--kx-ink)!important;border-color:var(--kx-line)!important}
html.kx-admin .box-header.with-border,html.kx-admin .modal-header{border-bottom:3px solid var(--kx-line)!important}
html.kx-admin .box-footer,html.kx-admin .modal-footer,html.kx-admin .panel-footer{background:var(--kx-card2)!important;border-top:3px solid var(--kx-line)!important;border-radius:0 0 11px 11px}
html.kx-admin .content-wrapper .box.box-primary>.box-header,html.kx-admin .content-wrapper .box.box-info>.box-header,html.kx-admin .content-wrapper .box.box-warning>.box-header{background:var(--kx-a2) none!important}
html.kx-admin .content-wrapper .box.box-primary>.box-header .box-title,html.kx-admin .content-wrapper .box.box-primary>.box-header .box-title small,html.kx-admin .content-wrapper .box.box-primary>.box-header .box-title *,html.kx-admin .content-wrapper .box.box-info>.box-header .box-title,html.kx-admin .content-wrapper .box.box-info>.box-header .box-title small,html.kx-admin .content-wrapper .box.box-info>.box-header .box-title *,html.kx-admin .content-wrapper .box.box-warning>.box-header .box-title,html.kx-admin .content-wrapper .box.box-warning>.box-header .box-title small,html.kx-admin .content-wrapper .box.box-warning>.box-header .box-title *,html.kx-admin .content-wrapper .box.box-primary>.box-header>.fa,html.kx-admin .content-wrapper .box.box-primary>.box-header>.glyphicon,html.kx-admin .content-wrapper .box.box-primary>.box-header>.ion,html.kx-admin .content-wrapper .box.box-info>.box-header>.fa,html.kx-admin .content-wrapper .box.box-info>.box-header>.glyphicon,html.kx-admin .content-wrapper .box.box-info>.box-header>.ion,html.kx-admin .content-wrapper .box.box-warning>.box-header>.fa,html.kx-admin .content-wrapper .box.box-warning>.box-header>.glyphicon,html.kx-admin .content-wrapper .box.box-warning>.box-header>.ion{color:var(--kx-on2)!important}
html.kx-admin .content-wrapper .box.box-danger>.box-header{background:var(--kx-a1) none!important}
html.kx-admin .content-wrapper .box.box-danger>.box-header .box-title,html.kx-admin .content-wrapper .box.box-danger>.box-header .box-title small,html.kx-admin .content-wrapper .box.box-danger>.box-header .box-title *,html.kx-admin .content-wrapper .box.box-danger>.box-header>.fa,html.kx-admin .content-wrapper .box.box-danger>.box-header>.glyphicon,html.kx-admin .content-wrapper .box.box-danger>.box-header>.ion{color:var(--kx-on1)!important}
html.kx-admin .content-wrapper .box.box-success>.box-header{background:var(--kx-a3) none!important}
html.kx-admin .content-wrapper .box.box-success>.box-header .box-title,html.kx-admin .content-wrapper .box.box-success>.box-header .box-title small,html.kx-admin .content-wrapper .box.box-success>.box-header .box-title *,html.kx-admin .content-wrapper .box.box-success>.box-header>.fa,html.kx-admin .content-wrapper .box.box-success>.box-header>.glyphicon,html.kx-admin .content-wrapper .box.box-success>.box-header>.ion{color:#fff!important}
html.kx-admin .content-wrapper .box.box-default>.box-header,html.kx-admin .content-wrapper .box.box-solid>.box-header{background:var(--kx-card2) none!important}
html.kx-admin .content-wrapper .box.box-default>.box-header .box-title,html.kx-admin .content-wrapper .box.box-default>.box-header .box-title small,html.kx-admin .content-wrapper .box.box-default>.box-header .box-title *,html.kx-admin .content-wrapper .box.box-solid>.box-header .box-title,html.kx-admin .content-wrapper .box.box-solid>.box-header .box-title small,html.kx-admin .content-wrapper .box.box-solid>.box-header .box-title *,html.kx-admin .content-wrapper .box.box-default>.box-header>.fa,html.kx-admin .content-wrapper .box.box-default>.box-header>.glyphicon,html.kx-admin .content-wrapper .box.box-default>.box-header>.ion,html.kx-admin .content-wrapper .box.box-solid>.box-header>.fa,html.kx-admin .content-wrapper .box.box-solid>.box-header>.glyphicon,html.kx-admin .content-wrapper .box.box-solid>.box-header>.ion{color:var(--kx-ink)!important}
html.kx-admin .box-header{border-radius:11px 11px 0 0}
html.kx-admin .box-header .box-title{color:var(--kx-ink)}
html.kx-admin .modal-backdrop.in{opacity:.55;background:#000}

/* small-box / info-box */
html.kx-admin .small-box h3,html.kx-admin .small-box p,html.kx-admin .info-box-number,html.kx-admin .info-box-text{color:inherit!important;font-family:var(--kx-head)}
html.kx-admin .small-box.bg-aqua,html.kx-admin .small-box.bg-yellow,html.kx-admin .small-box.bg-orange{background:var(--kx-a2)!important;color:var(--kx-on2)!important}
html.kx-admin .small-box.bg-red,html.kx-admin .small-box.bg-maroon{background:var(--kx-a1)!important;color:var(--kx-on1)!important}
html.kx-admin .small-box.bg-green,html.kx-admin .small-box.bg-olive,html.kx-admin .small-box.bg-teal{background:var(--kx-a3)!important;color:#fff!important}
html.kx-admin .small-box.bg-blue,html.kx-admin .small-box.bg-purple,html.kx-admin .small-box.bg-navy,html.kx-admin .small-box.bg-gray{background:var(--kx-card2)!important;color:var(--kx-ink)!important}
html.kx-admin .small-box>.small-box-footer{background:rgba(0,0,0,.14)!important;color:inherit!important;border-radius:0 0 11px 11px}
html.kx-admin .small-box .icon{color:rgba(0,0,0,.18)!important}
html.kx-admin .info-box-icon{background:var(--kx-a2)!important;color:var(--kx-on2)!important;border-right:var(--kx-b);border-radius:11px 0 0 11px}
html.kx-admin .info-box-content,html.kx-admin .info-box .progress-description{color:var(--kx-ink)!important}

/* callout / alert / label */
html.kx-admin .callout,html.kx-admin .alert{border:var(--kx-b)!important;border-radius:var(--kx-r)!important;box-shadow:var(--kx-sh)}
html.kx-admin .callout.callout-info,html.kx-admin .callout.callout-warning,html.kx-admin .alert-info,html.kx-admin .alert-warning{background:var(--kx-a2)!important;color:var(--kx-on2)!important}
html.kx-admin .callout.callout-danger,html.kx-admin .alert-danger{background:var(--kx-a1)!important;color:var(--kx-on1)!important}
html.kx-admin .callout.callout-success,html.kx-admin .alert-success{background:var(--kx-a3)!important;color:#fff!important}
html.kx-admin .callout a,html.kx-admin .alert a{color:inherit!important;text-decoration:underline}
html.kx-admin .callout h4,html.kx-admin .callout p,html.kx-admin .alert h4{color:inherit!important}
html.kx-admin .label,html.kx-admin .badge{border:2px solid var(--kx-line);border-radius:8px;font-weight:700;padding:.25em .6em;color:var(--kx-ink)!important;background:var(--kx-card2)!important}
html.kx-admin .label-success,html.kx-admin .label-success.label{background:var(--kx-a3)!important;color:#fff!important}
html.kx-admin .label-danger{background:var(--kx-a1)!important;color:var(--kx-on1)!important}
html.kx-admin .label-warning,html.kx-admin .label-primary,html.kx-admin .label-info{background:var(--kx-a2)!important;color:var(--kx-on2)!important}

/* tombol */
html.kx-admin .btn{font-family:var(--kx-font);font-weight:700;border:var(--kx-b)!important;border-radius:12px!important;box-shadow:3px 3px 0 var(--kx-line)!important;text-shadow:none;transition:transform .12s,box-shadow .12s,background .12s}
html.kx-admin .btn-default{background:var(--kx-card2)!important;color:var(--kx-ink)!important}
html.kx-admin .btn-primary,html.kx-admin .btn-warning,html.kx-admin .btn-info{background:var(--kx-a2)!important;color:var(--kx-on2)!important}
html.kx-admin .btn-success{background:var(--kx-a3)!important;color:#fff!important}
html.kx-admin .btn-danger{background:var(--kx-a1)!important;color:var(--kx-on1)!important}
html.kx-admin .btn:hover:not(.disabled):not([disabled]){transform:translate(-1px,-1px);box-shadow:5px 5px 0 var(--kx-line)!important}
html.kx-admin .btn:active:not(.disabled):not([disabled]){transform:translate(3px,3px);box-shadow:0 0 0 var(--kx-line)!important}
html.kx-admin .btn[disabled],html.kx-admin .btn.disabled{opacity:.5}
html.kx-admin .btn-group .btn{margin-right:4px}

/* form */
html.kx-admin .form-control,html.kx-admin .input-group-addon,html.kx-admin .select2-container--default .select2-selection--single,html.kx-admin .select2-container--default .select2-selection--multiple{background:var(--kx-inp)!important;color:var(--kx-ink)!important;border:var(--kx-b)!important;border-radius:10px!important;box-shadow:3px 3px 0 var(--kx-line)!important;height:auto;min-height:36px}
html.kx-admin .input-group-addon{background:var(--kx-a2)!important;color:var(--kx-on2)!important}
html.kx-admin .form-control:focus{background:var(--kx-card)!important;box-shadow:4px 4px 0 var(--kx-a1)!important;border-color:var(--kx-line)!important}
html.kx-admin .form-control[disabled],html.kx-admin .form-control[readonly]{background:var(--kx-card2)!important;opacity:.85}
html.kx-admin .select2-container--default .select2-selection--single .select2-selection__rendered{color:var(--kx-ink)!important;line-height:30px}
html.kx-admin .select2-container--default .select2-selection--single .select2-selection__arrow{height:34px}
html.kx-admin .select2-container--default .select2-results__option{color:var(--kx-ink)}
html.kx-admin .select2-container--default .select2-results__option--highlighted[aria-selected]{background:var(--kx-a1)!important;color:var(--kx-on1)!important}
html.kx-admin .select2-container--default .select2-search--dropdown .select2-search__field{background:var(--kx-inp);color:var(--kx-ink);border:2px solid var(--kx-line)}
html.kx-admin input[type=checkbox],html.kx-admin input[type=radio]{accent-color:var(--kx-a1);width:18px;height:18px}
html.kx-admin .help-block,html.kx-admin .control-label{color:var(--kx-ink)!important}
html.kx-admin .dropdown-menu>li>a{color:var(--kx-ink)!important}
html.kx-admin .dropdown-menu>li>a:hover{background:var(--kx-a2)!important}

/* tabel */
html.kx-admin .table,html.kx-admin table{background:transparent!important;color:var(--kx-ink)!important}
html.kx-admin .table>thead>tr>th{background:var(--kx-a2)!important;color:var(--kx-on2)!important;border-bottom:3px solid var(--kx-line)!important;border-top:0!important}
html.kx-admin .table>tbody>tr>td,html.kx-admin .table>tbody>tr>th{border-top:2px solid rgba(0,0,0,.16)!important;background:transparent!important;color:var(--kx-ink)!important;vertical-align:middle!important}
html.kx-admin .table-striped>tbody>tr:nth-of-type(odd)>td{background:var(--kx-card2)!important}
html.kx-admin .table-hover>tbody>tr:hover>td{background:var(--kx-a2)!important;color:var(--kx-on2)!important}
html.kx-admin .table-bordered,html.kx-admin .table-bordered>tbody>tr>td{border-color:var(--kx-line)!important}

/* tab, pagination, progress */
html.kx-admin .nav-tabs-custom>.nav-tabs{background:var(--kx-card2)!important;border-bottom:3px solid var(--kx-line)!important;border-radius:11px 11px 0 0}
html.kx-admin .nav-tabs-custom>.nav-tabs>li>a{color:var(--kx-ink)!important;font-weight:700;border-right:2px solid var(--kx-line)}
html.kx-admin .nav-tabs-custom>.nav-tabs>li.active,html.kx-admin .nav-tabs-custom>.nav-tabs>li.active>a{background:var(--kx-a1)!important;color:var(--kx-on1)!important;border-top-color:transparent!important}
html.kx-admin .nav-tabs-custom>.nav-tabs>li:not(.active):hover>a{background:var(--kx-a2)!important}
html.kx-admin .nav-pills>li>a{color:var(--kx-ink)!important;font-weight:700}
html.kx-admin .nav-pills>li.active>a{background:var(--kx-a1)!important;color:var(--kx-on1)!important}
html.kx-admin .pagination>li>a,html.kx-admin .pagination>li>span{background:var(--kx-card)!important;color:var(--kx-ink)!important;border:3px solid var(--kx-line)!important;margin:0 3px;border-radius:10px!important;font-weight:700}
html.kx-admin .pagination>.active>a,html.kx-admin .pagination>.active>span{background:var(--kx-a1)!important;color:var(--kx-on1)!important}
html.kx-admin .progress{background:var(--kx-card2)!important;border:3px solid var(--kx-line);border-radius:999px;height:16px;box-shadow:none}
html.kx-admin .progress-bar{background:var(--kx-a1)!important}
html.kx-admin pre{background:#17120d!important;color:#f7ecd6!important;border:var(--kx-b);border-radius:10px}
html.kx-admin code{background:var(--kx-card2);color:var(--kx-a1);border:2px solid var(--kx-line);border-radius:6px;padding:1px 6px}
html.kx-admin pre code{background:transparent;border:0;color:inherit}
html.kx-admin .main-footer{background:transparent!important;border-top:3px solid var(--kx-line)!important;color:var(--kx-ink)!important}
html.kx-admin .main-footer a{font-weight:700}
html.kx-admin [style*="background-color: #fff"],html.kx-admin [style*="background-color:#fff"],html.kx-admin [style*="background: #fff"],html.kx-admin [style*="background:#fff"],html.kx-admin [style*="background: white"],html.kx-admin [style*="background-color: white"]{background:var(--kx-card)!important;color:var(--kx-ink)!important}
html.kx-admin .bg-white,html.kx-admin .bg-gray-light,html.kx-admin .bg-gray{background:var(--kx-card)!important;color:var(--kx-ink)!important}

/* bento admin */
html.kx-admin .kx-bento-row{display:grid;grid-template-columns:repeat(auto-fit,minmax(220px,1fr));gap:16px;margin:0 0 6px}
html.kx-admin .kx-bento-row:before,html.kx-admin .kx-bento-row:after{display:none}
html.kx-admin .kx-bento-row>[class*="col-"]{float:none;width:auto;padding:0}
html.kx-admin .kx-bento-row .small-box,html.kx-admin .kx-bento-row .info-box{margin-bottom:0;height:100%}
html.kx-admin .kx-pre{opacity:0}
.kx-credit{opacity:.9}

/* ---- splash ---- */
html.kx-sp body>*:not(#kx-splash){visibility:hidden}
@keyframes kx-float{0%,100%{translate:0 0}50%{translate:0 -16px}}
#kx-splash{position:fixed;inset:0;z-index:10000;display:grid;place-items:center;padding:20px;overflow:hidden;background:repeating-linear-gradient(90deg,var(--kx-bg) 0 102px,var(--kx-card2) 102px 204px);transition:opacity .45s,transform .45s}
#kx-splash.out{opacity:0;transform:scale(1.03);pointer-events:none}
#kx-splash .card{position:relative;z-index:2;width:min(100%,520px);background:var(--kx-card2);border:var(--kx-b);border-radius:26px;box-shadow:0 10px 0 var(--kx-line);padding:30px 28px 22px;text-align:center}
#kx-splash .pill{display:inline-block;background:var(--kx-a2);color:var(--kx-on2);border:var(--kx-b);border-radius:999px;padding:5px 18px;font-family:ui-monospace,Menlo,monospace;font-weight:700;font-size:14px;box-shadow:2px 2px 0 var(--kx-line)}
#kx-splash h2{margin:18px 0 8px;font-family:var(--kx-head);font-weight:400;font-size:clamp(26px,8vw,44px);line-height:1.1;color:var(--kx-ink)}
#kx-splash p{margin:0 0 18px;color:var(--kx-ink);opacity:.8;font-size:18px}
#kx-splash .bar{height:26px;border:var(--kx-b);border-radius:999px;background:var(--kx-card);overflow:hidden}
#kx-splash .bar b{display:block;height:100%;width:0;background:var(--kx-a1);border-right:3px solid var(--kx-line)}
#kx-splash .meta{display:flex;justify-content:space-between;margin-top:10px;font-family:ui-monospace,Menlo,monospace;font-size:14px;color:var(--kx-ink)}
#kx-splash small{display:block;margin-top:16px;font-family:ui-monospace,Menlo,monospace;opacity:.6;color:var(--kx-ink)}
#kx-splash .sh{position:absolute;z-index:1;border:var(--kx-b);box-shadow:var(--kx-sh);animation:kx-float 5s ease-in-out infinite}
#kx-splash .s1{left:-60px;top:15%;width:200px;height:200px;border-radius:50%;background:var(--kx-a1)}
#kx-splash .s2{right:10%;top:12%;width:92px;height:92px;border-radius:24px;background:#3d7be0;transform:rotate(28deg);animation-delay:-1.5s}
#kx-splash .s3{right:-70px;bottom:8%;width:170px;height:170px;border-radius:50%;background:var(--kx-a2);animation-delay:-3s}
#kx-splash .s4{left:8%;bottom:7%;width:84px;height:84px;border-radius:50% 0 50% 50%;background:var(--kx-a3);transform:rotate(-40deg);animation-delay:-2s}

/* ---- admin: banner, judul halaman jadi kartu, slider ---- */
html.kx-admin #kx-banner{max-width:none;width:auto;margin:0 15px 16px}
html.kx-admin .content-header{background:var(--kx-card);border:var(--kx-b);border-radius:var(--kx-r);box-shadow:var(--kx-sh);margin:0 15px 18px;padding:14px 18px!important;position:relative}
html.kx-admin .content-header>h1{margin:0!important;font-size:24px}
html.kx-admin .content-header>h1>small{display:block;margin:4px 0 0;font-size:14px;font-family:var(--kx-font)}
html.kx-admin .content-header>.breadcrumb{position:static!important;float:none!important;padding:6px 0 0!important;margin:0!important}
html.kx-admin input[type=range]{-webkit-appearance:none;appearance:none;height:28px;background:transparent!important;border:0!important;box-shadow:none!important;padding:0}
html.kx-admin input[type=range]::-webkit-slider-runnable-track{box-sizing:border-box;height:20px;background:var(--kx-card2);border:3px solid var(--kx-line);border-radius:999px}
html.kx-admin input[type=range]::-webkit-slider-thumb{-webkit-appearance:none;width:26px;height:26px;margin-top:-6px;background:var(--kx-a1);border:3px solid var(--kx-line);border-radius:50%;box-shadow:2px 2px 0 var(--kx-line)}
html.kx-admin input[type=range]::-moz-range-track{height:14px;background:var(--kx-card2);border:3px solid var(--kx-line);border-radius:999px}
html.kx-admin input[type=range]::-moz-range-thumb{width:20px;height:20px;background:var(--kx-a1);border:3px solid var(--kx-line);border-radius:50%}

/* ---- admin: bar atas ala dashboard (menu, brand, cari, headset, titik tiga) ---- */
html.kx-abar-on.kx-admin .main-header>.logo,html.kx-abar-on.kx-admin .main-header>.navbar{display:none!important}
html.kx-abar-on.kx-admin .main-header{max-height:none!important;height:auto!important}
.kx-abar{position:relative;display:flex;align-items:center;gap:10px;padding:12px;background:color-mix(in srgb,var(--kx-bg) 92%,transparent);-webkit-backdrop-filter:blur(6px);backdrop-filter:blur(6px)}
.kx-ab{display:inline-flex;align-items:center;justify-content:center;flex:none;width:50px;height:50px;padding:0;background:var(--kx-card);color:var(--kx-ink)!important;border:var(--kx-b);border-radius:14px;box-shadow:var(--kx-sh);cursor:pointer;text-decoration:none!important;transition:transform .12s,box-shadow .12s}
.kx-ab.y{background:var(--kx-a2);color:var(--kx-on2)!important}
.kx-ab svg{width:22px;height:22px}
.kx-ab:hover{transform:translate(-2px,-2px);box-shadow:6px 6px 0 var(--kx-line)}
.kx-ab:active{transform:translate(4px,4px);box-shadow:0 0 0 var(--kx-line)}
.kx-ab-brand{flex:1;min-width:0;display:flex;align-items:center;height:50px;padding:0 18px;background:var(--kx-a1);color:var(--kx-on1)!important;border:var(--kx-b);border-radius:14px;box-shadow:var(--kx-sh);font-family:var(--kx-head);font-size:22px;text-decoration:none!important;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.kx-amenu{position:absolute;right:12px;top:100%;width:min(340px,calc(100vw - 24px));display:grid;gap:10px;padding:12px;background:var(--kx-card);border:var(--kx-b);border-radius:20px;box-shadow:var(--kx-sh);z-index:1100}
.kx-amenu[hidden]{display:none}
.kx-ai{display:flex;align-items:center;gap:12px;padding:14px;background:var(--kx-card2);color:var(--kx-ink)!important;border:var(--kx-b);border-radius:14px;box-shadow:3px 3px 0 var(--kx-line);font-weight:700;text-decoration:none!important}
.kx-ai img{width:30px;height:30px;border-radius:50%;border:2px solid var(--kx-line)}
.kx-ai.kx-danger{color:var(--kx-a1)!important}
.kx-asearch{position:fixed;inset:0;z-index:10001;display:flex;justify-content:center;align-items:flex-start;padding:84px 14px 14px;background:rgba(0,0,0,.45)}
.kx-asearch[hidden]{display:none}
.kx-as-card{width:min(560px,100%);padding:14px;background:var(--kx-card);border:var(--kx-b);border-radius:20px;box-shadow:var(--kx-sh)}
.kx-as-card input{width:100%;padding:12px 14px;background:var(--kx-inp);color:var(--kx-ink);border:var(--kx-b);border-radius:12px;box-shadow:3px 3px 0 var(--kx-line);font:inherit;outline:none}
.kx-as-list{display:grid;gap:8px;margin-top:12px;max-height:50vh;overflow:auto}
.kx-as-list a{padding:10px 14px;background:var(--kx-card2);color:var(--kx-ink)!important;border:var(--kx-b);border-radius:12px;font-weight:700;text-decoration:none!important}
.kx-as-list a.on,.kx-as-list a:hover{background:var(--kx-a2);color:var(--kx-on2)!important}
html.kx-abar-on.kx-admin .content-wrapper{padding-top:78px!important}
html.kx-abar-on.kx-admin .main-sidebar{padding-top:78px!important}

/* header kotak admin: paksa warna tema (menang lawan CSS lain) */
html.kx-admin.kx-on .content-wrapper .box>.box-header{background-image:none!important}
html.kx-admin.kx-on .content-wrapper .box.box-primary>.box-header,html.kx-admin.kx-on .content-wrapper .box.box-info>.box-header,html.kx-admin.kx-on .content-wrapper .box.box-warning>.box-header{background-color:var(--kx-a2)!important}
html.kx-admin.kx-on .content-wrapper .box.box-danger>.box-header{background-color:var(--kx-a1)!important}
html.kx-admin.kx-on .content-wrapper .box.box-success>.box-header{background-color:var(--kx-a3)!important}
html.kx-admin.kx-on .content-wrapper .box.box-default>.box-header{background-color:var(--kx-card2)!important}
html.kx-admin.kx-on .content-wrapper .box.box-primary>.box-header .box-title,html.kx-admin.kx-on .content-wrapper .box.box-info>.box-header .box-title,html.kx-admin.kx-on .content-wrapper .box.box-warning>.box-header .box-title{color:var(--kx-on2)!important}
html.kx-admin.kx-on .content-wrapper .box.box-danger>.box-header .box-title{color:var(--kx-on1)!important}
html.kx-admin.kx-on .content-wrapper .box.box-success>.box-header .box-title{color:#fff!important}
html.kx-admin.kx-on .content-wrapper .box.box-default>.box-header .box-title{color:var(--kx-ink)!important}

@media(max-width:767px){
  html.kx-admin .content-header>.breadcrumb{display:none}
  html.kx-admin .table-responsive{border:0!important;overflow:visible!important}
  html.kx-admin table.kx-rt,html.kx-admin table.kx-rt tbody{display:block;border:0!important}
  html.kx-admin table.kx-rt thead{display:none}
  html.kx-admin table.kx-rt tr{display:block;background:var(--kx-card);border:var(--kx-b);border-radius:var(--kx-r);box-shadow:var(--kx-sh);margin:0 0 16px;padding:12px 14px}
  html.kx-admin table.kx-rt td{display:flex!important;flex-direction:column;gap:3px;border:0!important;border-bottom:2px dashed rgba(0,0,0,.2)!important;padding:9px 0!important;background:transparent!important;overflow-wrap:anywhere}
  html.kx-admin table.kx-rt td:last-child{border-bottom:0!important}
  html.kx-admin table.kx-rt td[data-label]::before{content:attr(data-label);font-family:ui-monospace,Menlo,monospace;font-size:11px;letter-spacing:.14em;text-transform:uppercase;opacity:.6}
  html.kx-admin .table-hover>tbody>tr:hover>td{background:transparent!important;color:var(--kx-ink)!important}
}
@media(max-width:767px){
  html.kx-admin .main-header .logo{width:calc(100% - 16px)!important}
  html.kx-admin .main-header .navbar{margin-left:0!important}
  .kx-nav,.kx-nav.kx-s{padding:10px 10px 2px!important}
  #kx-footer{margin-bottom:100px}
}
/* ---- v2: umum, konsol, bar upload, login ---- */
.kx-hide{display:none!important}
.grecaptcha-badge{visibility:hidden!important;opacity:0!important;pointer-events:none!important}
html.kx-client .kx-conw{margin-left:0!important;margin-right:0!important;width:100%!important;max-width:100%!important;min-width:0!important;box-sizing:border-box!important}
html.kx-client .kx-conw>*{max-width:100%;box-sizing:border-box}
html.kx-client #terminal{min-height:320px;max-height:62vh}
html.kx-client input[placeholder^="Type a command"]{width:100%!important;max-width:100%!important;min-width:0!important;box-sizing:border-box!important}
html.kx-client .kx-upl{background:transparent!important;border:0!important;box-shadow:none!important;min-height:0!important;padding:6px 0!important;display:flex!important;justify-content:center;align-items:center}
html.kx-client .kx-upl svg{width:44px;height:44px;color:var(--kx-a1)!important}
html.kx-client .kx-upl svg circle,html.kx-client .kx-upl svg path{stroke:var(--kx-a1)}
body.kx-auth #kx-banner{max-width:none;width:100%;margin:0 0 18px;padding:24px 12px 20px}
body.kx-auth #kx-banner .t2{font-size:clamp(24px,10vw,52px)}
html.kx-client button.kx-lbtn[data-kxs]{position:relative;font-size:0!important}
html.kx-client button.kx-lbtn[data-kxs] *{visibility:hidden!important}
html.kx-client button.kx-lbtn[data-kxs]::after{content:attr(data-kxt);position:absolute;inset:0;display:grid;place-items:center;font-size:16px;font-weight:700;color:inherit}
html.kx-client button.kx-lbtn[data-kxs=s]{background:var(--kx-a3)!important;color:#fff!important}
@media(prefers-reduced-motion:reduce){
  html.kx-on body::after{animation:none}
  *,*::before,*::after{transition-duration:.01ms!important;animation-duration:.01ms!important}
}
KX_CSS
ok "kx.css ditulis"

# ================================================================= JS
cat > "$PUB/kx.js" <<'KX_JS'
(function(){
'use strict';
if(window.__kx)return;window.__kx=1;
var KX=window.KX||{},MODE=KX.mode||'client',D=document,W=window;
var reduce=W.matchMedia&&matchMedia('(prefers-reduced-motion: reduce)').matches;
function $(s,r){return(r||D).querySelector(s)}
function $$(s,r){return Array.prototype.slice.call((r||D).querySelectorAll(s))}
function el(t,c,h){var e=D.createElement(t);if(c)e.className=c;if(h!=null)e.innerHTML=h;return e}
function esc(s){return String(s).replace(/[&<>"']/g,function(c){return{'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]})}
function ls(src){return new Promise(function(res){var s=D.createElement('script');s.src=src;s.async=true;s.onload=function(){res(1)};s.onerror=function(){res(0)};D.head.appendChild(s)})}
function store(o,k,v){try{if(v===undefined)return o.getItem(k);o.setItem(k,v)}catch(e){return null}}

/* ---------- library dari CDN (kalau gagal, tema tetap jalan tanpa animasi lanjutan) ---------- */
var libs=Promise.all([
  ls('https://cdnjs.cloudflare.com/ajax/libs/gsap/3.12.5/gsap.min.js'),
  ls('https://cdn.jsdelivr.net/npm/lenis@1.1.18/dist/lenis.min.js'),
  ls('https://cdn.jsdelivr.net/npm/motion@11.11.17/dist/motion.js')
]);

/* ---------- background ---------- */
function initBg(){
  var bg=el('div');bg.id='kx-bg';var b=KX.bg||{};
  if(b.url){
    bg.className='has-media';
    if(b.type==='video'){
      var v=D.createElement('video');v.className='kx-media';v.src=b.url;
      v.muted=true;v.defaultMuted=true;v.loop=true;v.autoplay=true;v.playsInline=true;v.preload='auto';
      v.setAttribute('muted','');v.setAttribute('playsinline','');
      bg.appendChild(v);
      var go=function(){var p=v.play();if(p&&p.catch)p.catch(function(){})};
      go();D.addEventListener('visibilitychange',function(){D.hidden?v.pause():go()});
    }else{
      var i=D.createElement('img');i.className='kx-media';i.src=b.url;i.alt='';bg.appendChild(i);
      if(MODE==='client'&&b.type==='image')D.documentElement.style.setProperty('--kx-bimg','url("'+b.url+'")');
    }
  }
  D.documentElement.style.setProperty('--kx-ov',((KX.overlay==null?70:KX.overlay)/100));
  D.body.insertBefore(bg,D.body.firstChild);
}

/* ---------- musik ---------- */
var IC={
 von:'<path d="M11 5 6 9H3v6h3l5 4z"/><path d="M15.5 8.5a5 5 0 0 1 0 7M18.5 5.5a9 9 0 0 1 0 13"/>',
 voff:'<path d="M11 5 6 9H3v6h3l5 4z"/><path d="m16 9 5 6M21 9l-5 6"/>',
 mon:'<path d="M9 18V5l12-2v13"/><circle cx="6" cy="18" r="3"/><circle cx="18" cy="16" r="3"/>',
 moff:'<path d="M9 18V5l12-2v13"/><circle cx="6" cy="18" r="3"/><circle cx="18" cy="16" r="3"/><path d="M3 3l18 18"/>'
};
function svg(p){return'<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round">'+p+'</svg>'}
function initAudio(){
  var a=KX.audio;if(!a||!a.url)return;
  var au=new Audio(a.url);au.loop=true;au.preload='auto';
  au.volume=Math.max(0,Math.min(1,(a.volume==null?60:a.volume)/100));
  var muted=store(W.localStorage,'kx_muted')==='1',paused=store(W.sessionStorage,'kx_paused')==='1';
  au.muted=muted;
  var t0=parseFloat(store(W.sessionStorage,'kx_t')||'0')||0;
  au.addEventListener('loadedmetadata',function(){if(t0&&au.duration){try{au.currentTime=t0%au.duration}catch(e){}}});
  var evs=['pointerdown','keydown','touchstart'],armed=false;
  function once(){evs.forEach(function(e){D.removeEventListener(e,once,true)});armed=false;if(!paused&&a.autoplay!==false)play()}
  function gesture(){if(armed)return;armed=true;evs.forEach(function(e){D.addEventListener(e,once,true)})}
  function play(){var p=au.play();if(p&&p.catch)p.catch(gesture)}
  setInterval(function(){if(!au.paused)store(W.sessionStorage,'kx_t',String(au.currentTime))},1000);
  W.addEventListener('pagehide',function(){store(W.sessionStorage,'kx_t',String(au.currentTime))});
  var fab=el('div');fab.id='kx-fab';
  var bm=el('button');bm.type='button';bm.setAttribute('aria-label','Suara');
  var bp=el('button');bp.type='button';bp.setAttribute('aria-label','Musik');
  fab.appendChild(bm);fab.appendChild(bp);D.body.appendChild(fab);
  function draw(){
    bm.innerHTML=svg(muted?IC.voff:IC.von);bm.classList.toggle('off',muted);
    bp.innerHTML=svg(paused?IC.moff:IC.mon);bp.classList.toggle('off',paused);
  }
  bm.onclick=function(){muted=!muted;au.muted=muted;store(W.localStorage,'kx_muted',muted?'1':'0');draw()};
  bp.onclick=function(){paused=!paused;store(W.sessionStorage,'kx_paused',paused?'1':'0');if(paused)au.pause();else play();draw()};
  draw();
  if(a.autoplay!==false&&!paused)play();
  libs.then(function(){try{if(!reduce&&W.Motion&&Motion.animate)Motion.animate(fab.children,{scale:[0,1]},{duration:.45,delay:Motion.stagger?Motion.stagger(.1,{startDelay:.3}):0})}catch(e){}});
}

/* ---------- Lenis smooth scroll ---------- */
function initLenis(){
  if(reduce||!W.Lenis)return;
  try{
    var L=new Lenis({duration:1.15,easing:function(t){return Math.min(1,1.001-Math.pow(2,-10*t))},smoothWheel:true,touchMultiplier:1.4,
      prevent:function(n){return!!(n.closest&&n.closest('.xterm,textarea,.modal,.select2-results,.main-sidebar,[data-lenis-prevent],#modal-mount'))}});
    W.__kxLenis=L;
    if(W.gsap){gsap.ticker.add(function(t){L.raf(t*1000)});gsap.ticker.lagSmoothing(0)}
    else{(function f(t){L.raf(t);requestAnimationFrame(f)})(0)}
  }catch(e){}
}

/* ---------- animasi masuk (GSAP / Motion) ---------- */
function enter(list){
  if(reduce||!list.length)return;list=list.slice(0,40);
  try{
    if(W.gsap)gsap.fromTo(list,{y:16,opacity:0,scale:.985},{y:0,opacity:1,scale:1,duration:.5,ease:'power3.out',stagger:.045,overwrite:'auto',clearProps:'transform,opacity'});
    else if(W.Motion&&Motion.animate)Motion.animate(list,{opacity:[0,1],transform:['translateY(14px)','none']},{duration:.45});
  }catch(e){}
}

/* ---------- painter: ubah permukaan gelap/putih bawaan jadi kartu tema ---------- */
var SKIPTAG=/^(SVG|PATH|IMG|CANVAS|SCRIPT|STYLE|CIRCLE|G|USE|VIDEO|AUDIO|BR|HR|RECT|LINE|POLYLINE|POLYGON|DEFS|TITLE|LINK|META)$/i;
function rgb(c){var m=/rgba?\(\s*([\d.]+)[ ,]+([\d.]+)[ ,]+([\d.]+)(?:[ ,\/]+([\d.]+%?))?\s*\)/.exec(c||'');if(!m)return null;var a=m[4]===undefined?1:(m[4].slice(-1)==='%'?parseFloat(m[4])/100:parseFloat(m[4]));return[+m[1],+m[2],+m[3],a]}
function hsl(r,g,b){r/=255;g/=255;b/=255;var mx=Math.max(r,g,b),mn=Math.min(r,g,b),l=(mx+mn)/2,h=0,s=0;if(mx!==mn){var d=mx-mn;s=l>.5?d/(2-mx-mn):d/(mx+mn);h=mx===r?((g-b)/d+(g<b?6:0)):mx===g?((b-r)/d+2):((r-g)/d+4);h*=60}return{h:h,s:s,l:l}}
var SEEN=new WeakSet();
function paint(n){
  if(n.nodeType!==1||n.classList.contains('kx-done'))return;
  if(SKIPTAG.test(n.tagName))return;
  if(n.closest('.xterm,#kx-fab,#kx-footer,#kx-banner,#kx-skel,#kx-bg,.kx-skip'))return;
  n.classList.add('kx-done');
  var cs=getComputedStyle(n),tag=n.tagName;
  if(tag==='TEXTAREA'||(n.className&&String(n.className).indexOf('xterm')>-1))n.setAttribute('data-lenis-prevent','');
  if(tag==='BUTTON'){
    var c=rgb(cs.backgroundColor),k='y';
    if(!c||c[3]<.3)k='n';
    else{var h=hsl(c[0],c[1],c[2]);if(h.s>.35){k=(h.h<25||h.h>335)?'r':(h.h>70&&h.h<170)?'g':'y'}}
    n.classList.add('kx-btn-'+k);return;
  }
  if(tag==='INPUT'){
    if(n.type==='checkbox'){var r0=n.getBoundingClientRect();if(+cs.opacity>.1&&cs.display!=='none'&&cs.visibility!=='hidden'&&cs.position!=='absolute'&&r0.width>6)n.classList.add('kx-cb')}
    return;
  }
  if(tag==='SELECT')return;
  var bg=rgb(cs.backgroundColor),acc=false;
  if(bg&&bg[3]>.4){
    var hh=hsl(bg[0],bg[1],bg[2]);
    if(hh.s>.4&&hh.l>.15&&hh.l<.85){acc=true;n.classList.add('kx-acc')}
    else if(bg[3]>.55&&hh.s<.4&&(hh.l<.42||hh.l>.9)&&cs.position!=='fixed'){
      var r=n.getBoundingClientRect();
      if(r.width>=W.innerWidth*.97&&r.height>=W.innerHeight*.8)n.classList.add('kx-clear');
      else if(r.width>2&&r.height>2){
        var d=0;for(var p=n.parentElement;p&&p.id!=='app';p=p.parentElement)if(p.classList.contains('kx-s'))d++;
        n.classList.add('kx-s','kx-d'+Math.min(d,2));
      }
    }
  }
  if(!acc&&!n.closest('.kx-acc,button,.kx-srvrow')){
    var tc=rgb(cs.color);
    if(tc){var th=hsl(tc[0],tc[1],tc[2]);if(th.l>.55)n.classList.add(th.s<.3?'kx-t':'kx-ta')}
  }
}

/* ---------- komponen: nav, banner, footer, bento, auth ---------- */
function findNav(){
  var a=$('#logo')||$('a[href="/account"]');if(!a)return null;
  var n=a;while(n.parentElement&&n.parentElement.id!=='app'&&n.parentElement!==D.body&&n.getBoundingClientRect().width<W.innerWidth*.9)n=n.parentElement;
  return n;
}
var TG_ICON='<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M22 2 11 13"/><path d="M22 2 15 22l-4-9-9-4z"/></svg>';
function tgBtn(h,label){return'<a class="kx-tg" href="https://t.me/'+esc(h)+'" target="_blank" rel="noopener"><i>'+TG_ICON+'</i><span><small>'+label+'</small>@'+esc(h)+'</span></a>'}
function tgHtml(){
  var t=KX.tg||{},o='';
  if(t.install)o+=tgBtn(t.install,'Install panel/tema');
  if(t.dev)o+=tgBtn(t.dev,'Hubungi dev');
  if(t.channel)o+=tgBtn(t.channel,'Channel info');
  return o;
}
function mkFooter(){
  var br=esc(KX.brand||'KruzzyX'),t=KX.tg||{},f=el('div');f.id='kx-footer';
  var fo=KX.footer||{},ftxt=fo.text?esc(fo.text):'Panel by '+br;
  var fal=/^(left|center|right)$/.test(fo.align)?fo.align:'center',fsz=Math.max(10,Math.min(40,parseInt(fo.size,10)||16));
  var h='<div class="kx-cred" style="--kx-fa:'+fal+';--kx-fs:'+fsz+'px"><small>'+ftxt+'</small>';
  if(t.install)h+='<p>Mau install panel, protect, atau tema? Langsung ke <b>@'+esc(t.install)+'</b></p>';
  var b=tgHtml();if(b)h+='<div class="kx-tgrow">'+b+'</div>';
  f.innerHTML=h+'</div>';return f;
}
function mkBanner(kind){
  var br=esc(KX.brand||'KruzzyX');
  var t1=kind==='admin'?'Welcome to admin':kind==='server'?'Welcome to panel':'Welcome to dashboard';
  var t2=kind==='admin'?br.toUpperCase():'PTERODACTYL';
  var bo=KX.banner||{};if(bo.top)t1=esc(bo.top);if(bo.name)t2=esc(bo.name);
  var b=el('div','','<span class="t1">'+t1+'</span><span class="t2">'+t2+'</span><span class="pill">Dev by '+br+'</span>');
  b.id='kx-banner';b.dataset.k=kind;return b;
}
function decorate(){
  if(MODE!=='client')return;
  var path=location.pathname;
  D.body.classList.toggle('kx-auth',/^\/auth(\/|$)/.test(path));
  var nav=findNav();
  if(nav){
    nav.classList.add('kx-nav');
    $$('a,button',nav).forEach(function(x){
      var brand=!!x.closest('#logo')||(x.getAttribute('href')==='/'&&!x.querySelector('svg')&&x.textContent.trim().length>1);
      x.classList.add(brand?'kx-brand':'kx-navlink');
    });
  }
  var isAuth=/^\/auth(\/|$)/.test(path);
  var kind=(path==='/'||path==='')?'dash':/^\/server\//.test(path)?'server':'',bn=$('#kx-banner');
  if(bn&&bn.dataset.k==='auth'){if(!isAuth)bn.remove();bn=null}
  else if(bn&&(!kind||!nav||bn.dataset.k!==kind)){bn.remove();bn=null}
  if(kind&&nav&&!bn){var nb=mkBanner(kind);nav.insertAdjacentElement('afterend',nb);if(!reduce&&W.Motion&&Motion.animate){try{Motion.animate(nb,{opacity:[0,1],transform:['translateY(-10px)','none']},{duration:.5})}catch(e){}}}
  var wantF=(path==='/'||path==='')||/^\/account/.test(path),ft=$('#kx-footer');
  if(wantF&&!ft)D.body.appendChild(mkFooter());
  if(!wantF&&ft)ft.remove();
  if(path==='/'||path===''){
    var rows=$$('a[href^="/server/"]').filter(function(a){return!a.closest('.kx-nav')&&!a.closest('#kx-footer')});
    rows.forEach(function(a,i){a.classList.add('kx-srvrow');a.classList.toggle('kx-w2',rows.length>2&&i%5===0)});
    if(rows[0]&&rows[0].parentElement)rows[0].parentElement.classList.add('kx-bento');
  }
  if(isAuth){
    var h2=$$('h2').filter(function(h){return!h.closest('#kx-splash,#kx-banner')})[0];
    if(!$('#kx-banner')&&h2){
      var tt=h2.textContent.trim()||'Login',ab=mkBanner('auth'),s1=$('.t1',ab);
      if(s1)s1.textContent=(KX.banner&&KX.banner.top)?KX.banner.top:tt.toUpperCase();
      h2.insertAdjacentElement('beforebegin',ab);
    }
    if(h2)h2.classList.add('kx-hide');
    $$('img').forEach(function(i){if(!i.closest('#kx-bg,#kx-banner'))i.classList.add('kx-hide')});
    var lb=$('form button[type="submit"]');if(lb&&!lb.classList.contains('kx-lbtn'))initLogin(lb);
  }
  /* hapus copyright bawaan panel */
  $$('a[href*="pterodactyl.io"]').forEach(function(a){var q=a.closest('p')||a.parentElement;if(q&&!q.closest('#kx-footer')&&q.textContent.length<140)q.classList.add('kx-hide')});
  /* nama akun -> Account */
  if(KX.user)$$('a[href^="/account"]').forEach(function(a){
    var tw=D.createTreeWalker(a,NodeFilter.SHOW_TEXT),tn;
    while((tn=tw.nextNode())){if(tn.nodeValue.trim()===KX.user)tn.nodeValue='Account'}
  });
  /* konsol: jangan melebar keluar layar */
  var term=$('#terminal'),cmd=$('input[placeholder^="Type a command"]');
  if(term&&cmd&&!term.dataset.kxc){
    term.dataset.kxc='1';var n=term;
    while(n&&n.id!=='app'&&n!==D.body){n.classList.add('kx-conw');if(n.contains(cmd))break;n=n.parentElement}
    if(n&&n.parentElement&&n.parentElement.id!=='app')n.parentElement.classList.add('kx-conw');
  }
  /* bar upload file manager */
  if(/\/files/.test(path))$$('.kx-s').forEach(function(n){
    var empty=!n.textContent.trim()&&n.querySelector('svg')&&!n.querySelector('input,button,a,img,canvas,video,table'),r=n.getBoundingClientRect();
    n.classList.toggle('kx-upl',!!(empty&&r.height>0&&r.height<110));
  });
}

/* ---------- tombol login: Login -> Proses -> Berhasil login ---------- */
function setBtn(b,st,t){if(st){b.dataset.kxs=st;b.dataset.kxt=t}else{delete b.dataset.kxs;delete b.dataset.kxt}}
function patchXhr(){
  if(W.__kxXhr)return;W.__kxXhr=1;
  var xo=XMLHttpRequest.prototype.open,xs=XMLHttpRequest.prototype.send;
  XMLHttpRequest.prototype.open=function(m,u){this.__kxu=String(u);return xo.apply(this,arguments)};
  XMLHttpRequest.prototype.send=function(){
    var x=this;
    x.addEventListener('loadend',function(){
      var b=$('.kx-lbtn');if(!b||!/\/auth\/login(\/checkpoint)?(\?|$)/.test(x.__kxu||''))return;
      var ok=false;
      if(x.status===200){try{var j=JSON.parse(x.responseText);ok=!!(j&&j.data&&j.data.complete)}catch(e){}}
      if(ok)setBtn(b,'s','Berhasil login');else setBtn(b);
    });
    return xs.apply(this,arguments);
  };
}
function initLogin(b){
  b.classList.add('kx-lbtn');patchXhr();
  var form=b.closest('form');
  if(form)form.addEventListener('submit',function(){
    var ins=$$('input[name="username"],input[name="password"]',form);
    if(ins.some(function(i){return!i.value}))return;
    setBtn(b,'p','Proses');
    setTimeout(function(){if(b.dataset.kxs==='p'&&!b.disabled)setBtn(b)},1800);
  },true);
  new MutationObserver(function(){if(!b.disabled&&b.dataset.kxs==='p'&&b.__was)setBtn(b);b.__was=b.disabled}).observe(b,{attributes:true,attributeFilter:['disabled']});
}

/* ---------- skeleton ---------- */
function initSkel(){
  if(MODE!=='client')return;var app=$('#app');if(!app||app.children.length)return;
  var s=el('div','','<div class="w2 h2"></div><div></div><div></div><div class="w2"></div><div></div><div></div>');s.id='kx-skel';D.body.appendChild(s);
  var t=setInterval(function(){if(app.children.length){clearInterval(t);setTimeout(function(){s.classList.add('out');setTimeout(function(){s.remove()},320)},250)}},80);
  setTimeout(function(){clearInterval(t);s.remove()},8000);
}
function skelScan(){
  $$('svg[viewBox="0 0 50 50"]').forEach(function(sv){
    if(sv.__kx)return;sv.__kx=1;
    var n=sv.parentElement,i=0;
    while(n&&i<3&&n.getBoundingClientRect().width<240){n=n.parentElement;i++}
    if(n&&n.getBoundingClientRect().width>=240&&n.textContent.trim()===''&&!n.closest('button'))n.classList.add('kx-sk');
  });
  $$('.kx-sk').forEach(function(n){if(!n.querySelector('svg[viewBox="0 0 50 50"]'))n.classList.remove('kx-sk')});
}

/* ---------- observer ---------- */
var pend=new Set(),sched=0;
function queue(n){pend.add(n);if(!sched){sched=1;(W.requestIdleCallback||function(f){setTimeout(f,40)})(flush,{timeout:150})}}
function walk(root,fresh){
  var list=[root];
  if(root.nodeType===1){var all=root.querySelectorAll('*');if(all.length<5000)list=list.concat(Array.prototype.slice.call(all))}
  list.forEach(function(n){
    if(n.nodeType!==1)return;
    var had=n.classList.contains('kx-done');paint(n);
    if(!had&&!SEEN.has(n)&&n.classList.contains('kx-s')&&!n.classList.contains('kx-d2')){SEEN.add(n);fresh.push(n)}
  });
}
function flush(){
  sched=0;var nodes=Array.from(pend);pend.clear();var fresh=[];
  nodes.forEach(function(n){if(n.isConnected)walk(n,fresh)});
  decorate();skelScan();
  enter(fresh.filter(function(n){var r=n.getBoundingClientRect();return r.top<W.innerHeight&&r.bottom>0}));
}
function initClient(){
  var mo=new MutationObserver(function(ms){
    for(var i=0;i<ms.length;i++){
      var m=ms[i],t=m.target;
      if(t.nodeType===1&&t.closest&&t.closest('.xterm,#kx-fab,#kx-banner,#kx-footer,#kx-skel,#kx-bg'))continue;
      if(m.type==='childList'){for(var j=0;j<m.addedNodes.length;j++){var a=m.addedNodes[j];if(a.nodeType===1)queue(a)}}
      else if(m.type==='attributes'&&t.nodeType===1&&!t.classList.contains('kx-done'))queue(t);
    }
  });
  mo.observe(D.body,{childList:true,subtree:true,attributes:true,attributeFilter:['class']});
  ['pushState','replaceState'].forEach(function(k){var o=history[k];history[k]=function(){var r=o.apply(this,arguments);queue(D.body);return r}});
  W.addEventListener('popstate',function(){queue(D.body)});
  queue(D.body);
}

/* ---------- admin ---------- */
function initAdmin(){
  var cw=$('.content-wrapper');
  if(cw&&!$('#kx-banner'))cw.insertBefore(mkBanner('admin'),cw.firstChild);
  rtables();
  $$('.row').forEach(function(r){if(r.querySelector(':scope>[class*="col-"] .small-box,:scope>[class*="col-"] .info-box'))r.classList.add('kx-bento-row')});
  var f=$('.main-footer');
  if(f&&!f.dataset.kx){f.dataset.kx='1';
    $$('a[href*="pterodactyl.io"]',f).forEach(function(a){a.remove()});
    var tw=D.createTreeWalker(f,NodeFilter.SHOW_TEXT),tn,tl=[];while((tn=tw.nextNode()))tl.push(tn);
    tl.forEach(function(n){if(/copyright|\u00a9|2015/i.test(n.nodeValue)&&!(n.parentElement&&n.parentElement.closest('.pull-right')))n.nodeValue=''});
    var t=KX.tg||{},x='Tema oleh <b>'+esc(KX.brand||'KruzzyX')+'</b>';
    ['install','dev','channel'].forEach(function(k){if(t[k])x+=' &bull; <a href="https://t.me/'+esc(t[k])+'" target="_blank" rel="noopener">@'+esc(t[k])+'</a>'});
    f.insertAdjacentHTML('beforeend','<span class="kx-credit">'+x+'</span>')}
  var cards=$$('.small-box,.info-box,.box,.nav-tabs-custom').filter(function(c){return!c.closest('.kx-pg')});
  if(reduce||!cards.length)return;
  cards.forEach(function(c){c.classList.add('kx-pre')});
  var done=false;function show(){if(done)return;done=true;cards.forEach(function(c){c.classList.remove('kx-pre')})}
  setTimeout(show,2200);
  libs.then(function(){
    try{
      if(W.Motion&&Motion.animate){
        cards.forEach(function(c,i){c.classList.remove('kx-pre');Motion.animate(c,{opacity:[0,1],transform:['translateY(18px)','none']},{duration:.5,delay:Math.min(i,12)*.05})});
        done=true;
      }else if(W.gsap){cards.forEach(function(c){c.classList.remove('kx-pre')});gsap.from(cards,{y:18,opacity:0,duration:.5,stagger:.05,ease:'power3.out',clearProps:'all'});done=true}
      else show();
    }catch(e){show()}
  });
}

/* ---------- tabel admin jadi kartu di HP ---------- */
function rtables(){
  $$('.content table').forEach(function(t){
    if(t.dataset.kxrt)return;t.dataset.kxrt='1';
    var ths=$$('thead th',t).map(function(h){return h.textContent.trim()});
    if(!ths.length)return;
    t.classList.add('kx-rt');
    $$('tbody tr',t).forEach(function(tr){$$('td',tr).forEach(function(td,i){if(ths[i])td.setAttribute('data-label',ths[i])})});
  });
}

/* ---------- splash sambutan (sekali per sesi) ---------- */
function initSplash(){
  var root=D.documentElement;
  if(!KX.user||store(W.sessionStorage,'kx_sp')==='1'){root.classList.remove('kx-sp');return}
  store(W.sessionStorage,'kx_sp','1');
  var br=esc(KX.brand||'KruzzyX');
  var s=el('div','','<i class="sh s1"></i><i class="sh s2"></i><i class="sh s3"></i><i class="sh s4"></i><div class="card"><span class="pill">Dev by '+br+'</span><h2>Halo, '+esc(KX.user)+'!</h2><p>Selamat datang di <b>'+br+'</b></p><div class="bar"><b></b></div><div class="meta"><span>Menyiapkan dashboard</span><span class="pc">0%</span></div><small>Ketuk untuk lewati</small></div>');
  s.id='kx-splash';D.body.appendChild(s);
  var bar=$('.bar b',s),pc=$('.pc',s),t0=performance.now(),dur=reduce?400:2400,done=false;
  function end(){if(done)return;done=true;root.classList.remove('kx-sp');s.classList.add('out');setTimeout(function(){s.remove()},520)}
  s.addEventListener('click',end);
  (function tick(){
    if(done)return;
    var p=Math.min(1,(performance.now()-t0)/dur),e=1-Math.pow(1-p,2.2),v=Math.round(e*100);
    bar.style.width=v+'%';pc.textContent=v+'%';
    if(p<1)requestAnimationFrame(tick);else setTimeout(end,250);
  })();
}

/* ---------- admin: bar atas, menu akun, pencarian menu ---------- */
function adminSearch(){
  var links=$$('.sidebar-menu a[href]').filter(function(a){var h=a.getAttribute('href');return h&&h!=='#'&&h.indexOf('javascript')!==0}).map(function(a){return{t:a.textContent.replace(/\s+/g,' ').trim(),h:a.href}}).filter(function(x){return x.t});
  var o=el('div','kx-asearch','<div class="kx-as-card"><input type="search" placeholder="Cari menu admin..." aria-label="Cari menu admin" autocomplete="off"><div class="kx-as-list" data-lenis-prevent></div></div>');
  o.hidden=true;D.body.appendChild(o);
  var inp=$('input',o),list=$('.kx-as-list',o);
  function render(){
    var q=inp.value.trim().toLowerCase();list.innerHTML='';
    links.filter(function(x){return!q||x.t.toLowerCase().indexOf(q)>-1}).slice(0,12).forEach(function(x,i){var a=el('a',i===0?'on':'',esc(x.t));a.href=x.h;list.appendChild(a)});
  }
  function open(){o.hidden=false;inp.value='';render();setTimeout(function(){inp.focus()},30)}
  function close(){o.hidden=true}
  o.addEventListener('click',function(e){if(e.target===o)close()});
  inp.addEventListener('input',render);
  inp.addEventListener('keydown',function(e){if(e.key==='Enter'){var a=$('a',list);if(a)W.location.href=a.href}});
  D.addEventListener('keydown',function(e){
    var tg=(e.target&&e.target.tagName)||'';
    if(e.key==='Escape'&&!o.hidden){close();return}
    if(e.key==='/'&&!/INPUT|TEXTAREA|SELECT/.test(tg)&&!(e.target&&e.target.isContentEditable)){e.preventDefault();open()}
  });
  return open;
}
function adminBar(){
  var hdr=$('.main-header');if(!hdr||$('.kx-abar'))return;
  var logo=$('.logo',hdr),tog=$('.sidebar-toggle',hdr);
  var S='<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round">';
  var bar=el('div','kx-abar');
  var ham=el('button','kx-ab',S+'<path d="M4 7h16M4 12h16M4 17h16"/></svg>');ham.type='button';ham.setAttribute('aria-label','Menu samping');
  ham.addEventListener('click',function(){if(tog)tog.click()});
  var br=el('a','kx-ab-brand');br.href=(logo&&logo.getAttribute('href'))||'/admin';br.textContent=(logo&&logo.textContent.trim())||KX.brand||'Admin';
  var sb=el('button','kx-ab',S+'<circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/></svg>');sb.type='button';sb.setAttribute('aria-label','Cari menu');
  var kb=el('button','kx-ab',S+'<circle cx="12" cy="5" r="1.4" fill="currentColor"/><circle cx="12" cy="12" r="1.4" fill="currentColor"/><circle cx="12" cy="19" r="1.4" fill="currentColor"/></svg>');kb.type='button';kb.setAttribute('aria-label','Akun');
  bar.appendChild(ham);bar.appendChild(br);bar.appendChild(sb);
  var t=KX.tg||{};
  if(t.dev){var hs=el('a','kx-ab y',S+'<path d="M4 14v-2a8 8 0 0 1 16 0v2"/><rect x="3" y="14" width="4" height="6" rx="1.5"/><rect x="17" y="14" width="4" height="6" rx="1.5"/></svg>');hs.href='https://t.me/'+t.dev;hs.target='_blank';hs.rel='noopener';hs.setAttribute('aria-label','Hubungi dev');bar.appendChild(hs)}
  bar.appendChild(kb);
  var menu=el('div','kx-amenu');menu.hidden=true;
  $$('.navbar-custom-menu .navbar-nav>li>a',hdr).forEach(function(a){
    var ti=(a.getAttribute('title')||a.getAttribute('data-original-title')||'').trim(),sp=$('span',a),im=$('img',a);
    var txt=(sp&&sp.textContent.trim())||ti||a.textContent.trim()||'Menu';
    if(/user-menu/.test(a.parentElement.className)||/\/account/.test(a.getAttribute('href')||''))txt='Account';
    var it=el('a','kx-ai',(im?'<img src="'+esc(im.src)+'" alt="">':'')+'<span>'+esc(txt)+'</span>');
    it.href=a.getAttribute('href')||'#';
    if(/logout/i.test(it.href)||/logout/i.test(ti))it.classList.add('kx-danger');
    it.addEventListener('click',function(e){e.preventDefault();a.click()});
    menu.appendChild(it);
  });
  if(t.install){var ti2=el('a','kx-ai','<span>Telegram @'+esc(t.install)+'</span>');ti2.href='https://t.me/'+t.install;ti2.target='_blank';ti2.rel='noopener';menu.appendChild(ti2)}
  bar.appendChild(menu);hdr.appendChild(bar);
  D.documentElement.classList.add('kx-abar-on');
  kb.addEventListener('click',function(e){e.stopPropagation();menu.hidden=!menu.hidden});
  D.addEventListener('click',function(e){if(!menu.hidden&&!menu.contains(e.target))menu.hidden=true});
  sb.addEventListener('click',adminSearch());
}

/* ---------- start ---------- */
function start(){
  initBg();initSplash();initAudio();
  if(MODE==='admin'){try{adminBar()}catch(e){}}
  if(MODE==='admin')initAdmin();else{initSkel();initClient()}
  libs.then(initLenis);
}
if(D.readyState==='loading')D.addEventListener('DOMContentLoaded',start);else start();
})();
KX_JS
ok "kx.js ditulis"

# ================================================================= BLADE: head
cat > "$VIEWDIR/head.blade.php" <<'KX_HEAD'
@if(class_exists(\Pterodactyl\Http\Controllers\Admin\KruzzyxController::class))
@php
    $kxC = \Pterodactyl\Http\Controllers\Admin\KruzzyxController::config();
    $kxP = \Pterodactyl\Http\Controllers\Admin\KruzzyxController::PALETTES[$kxC['palette']];
    $kxMode = $kxMode ?? 'client';
    $kxPub = $kxC;
    unset($kxPub['owner_id'], $kxPub['lock']);
    $kxPub['mode'] = $kxMode;
    $kxUsr = auth()->user();
    $kxPub['user'] = $kxUsr ? (trim(($kxUsr->name_first ?? '') . ' ' . ($kxUsr->name_last ?? '')) ?: ($kxUsr->username ?? '')) : '';
    $kxV = @filemtime(public_path('kruzzyx/kx.js')) ?: 1;
    $kxVars = '';
    foreach ($kxP as $kxK => $kxVal) {
        if ($kxK !== 'name') {
            $kxVars .= '--kx-' . $kxK . ':' . $kxVal . ';';
        }
    }
@endphp
@if(!empty($kxC['enabled']))
<script>document.documentElement.classList.add('kx-on','kx-{{ $kxMode }}');</script>
<link rel="stylesheet" href="/kruzzyx/kx.css?v={{ $kxV }}">
<style>:root{ {!! $kxVars !!} }</style>
<script>window.KX={!! json_encode($kxPub, JSON_HEX_TAG|JSON_HEX_APOS|JSON_HEX_AMP|JSON_HEX_QUOT|JSON_UNESCAPED_SLASHES) !!};</script>
<script>try{if(window.KX.user&&sessionStorage.getItem('kx_sp')!=='1'){document.documentElement.classList.add('kx-sp');setTimeout(function(){document.documentElement.classList.remove('kx-sp')},6000)}}catch(e){}</script>
<script defer src="/kruzzyx/kx.js?v={{ $kxV }}"></script>
@endif
@endif
KX_HEAD
ok "view head ditulis"

# ================================================================= BLADE: halaman admin Theme
cat > "$VIEWDIR/admin.blade.php" <<'KX_ADMIN'
@extends('layouts.admin')

@section('title')
    KruzzyX Theme
@endsection

@section('content-header')
    <h1>KruzzyX Theme<small>Atur background, warna, dan musik panel.</small></h1>
    <ol class="breadcrumb">
        <li><a href="{{ route('admin.index') }}">Admin</a></li>
        <li class="active">KruzzyX Theme</li>
    </ol>
@endsection

@section('content')
<style>
    .kx-pg{display:flex;flex-direction:column;gap:32px;padding-bottom:8px}
    @media(min-width:992px){.kx-pg{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));align-items:start}}
    .kx-pg>.box{margin:0!important;transform:none!important;opacity:1!important;height:auto!important;min-height:0!important;overflow:visible!important;flex:none}
    .kx-prev audio{display:block;width:100%}
    .kx-pg .box{margin-bottom:0}
    .kx-pg .wide{grid-column:1/-1}
    .kx-pg .box-body{padding:18px}
    .kx-pg .form-group{margin-bottom:20px}
    .kx-pg .form-group>label:first-child{display:block;margin-bottom:8px}
    .kx-sub{margin:6px 0 14px;font-family:var(--kx-head,inherit);font-size:17px}
    .kx-sub:not(:first-child){margin-top:26px;padding-top:18px;border-top:3px dashed var(--kx-line,#222)}
    .kx-sw{display:flex;align-items:center;gap:12px;margin:10px 0;cursor:pointer;font-weight:700}
    .kx-sw input{position:absolute;opacity:0;width:0;height:0}
    .kx-sw .tr{flex:none;width:58px;height:32px;border:3px solid var(--kx-line,#222);border-radius:999px;background:var(--kx-card2,#ddd);position:relative;box-shadow:2px 2px 0 var(--kx-line,#222);transition:background .15s}
    .kx-sw .tr:after{content:"";position:absolute;top:2px;left:2px;width:22px;height:22px;border-radius:50%;background:#fff;border:3px solid var(--kx-line,#222);transition:left .15s}
    .kx-sw input:checked+.tr{background:var(--kx-a3,#3aa76d)}
    .kx-sw input:checked+.tr:after{left:28px}
    .kx-sw input:focus-visible+.tr{outline:3px solid var(--kx-a1,#3c8dbc);outline-offset:2px}
    .kx-sw small{display:block;font-weight:400;opacity:.7}
    .kx-pals{display:grid;grid-template-columns:repeat(auto-fill,minmax(150px,1fr));gap:12px}
    .kx-pal{margin:0;cursor:pointer}
    .kx-pal input{position:absolute;opacity:0}
    .kx-pal-in{display:block;border:3px solid var(--kx-line,#222);border-radius:12px;padding:10px;background:var(--kx-card,#fff);box-shadow:3px 3px 0 var(--kx-line,#222);transition:transform .12s,box-shadow .12s}
    .kx-pal:hover .kx-pal-in{transform:translate(-1px,-1px);box-shadow:5px 5px 0 var(--kx-line,#222)}
    .kx-pal input:checked+.kx-pal-in{outline:4px solid var(--kx-a1,#3c8dbc);outline-offset:2px}
    .kx-chips{display:flex;margin-bottom:8px}
    .kx-chips i{flex:1;height:22px;border:2px solid #1a1410;margin-left:-2px;border-radius:6px}
    .kx-chips i:first-child{margin-left:0}
    .kx-prev{margin-top:10px;border:3px solid var(--kx-line,#222);border-radius:12px;overflow:hidden;max-height:200px;background:var(--kx-card2,#eee)}
    .kx-prev img,.kx-prev video{display:block;width:100%;max-height:200px;object-fit:cover}
    .kx-note{font-size:12px;opacity:.75;margin-top:6px}
    fieldset.kx-fs{border:0;padding:0;margin:0;min-width:0}
    .kx-file{position:relative;display:flex;align-items:center;gap:12px;flex-wrap:wrap;padding:12px;margin:0;border:3px dashed var(--kx-line,#222);border-radius:14px;background:var(--kx-inp,#fff);cursor:pointer;font-weight:400;transition:background .12s,transform .12s,box-shadow .12s}
    .kx-file:hover,.kx-file.drag{background:var(--kx-card2,#eee);transform:translate(-1px,-1px);box-shadow:4px 4px 0 var(--kx-line,#222)}
    .kx-file input{position:absolute;opacity:0;width:1px;height:1px;pointer-events:none}
    .kx-file-btn{display:inline-flex;align-items:center;gap:8px;background:var(--kx-a2,#f3c64a);color:var(--kx-on2,#1a1410);font-weight:700;border:3px solid var(--kx-line,#222);border-radius:12px;padding:8px 16px;box-shadow:3px 3px 0 var(--kx-line,#222);transition:transform .1s,box-shadow .1s}
    .kx-file:active .kx-file-btn{transform:translate(3px,3px);box-shadow:0 0 0 var(--kx-line,#222)}
    .kx-file-name{flex:1;min-width:140px;opacity:.75;overflow-wrap:anywhere}
    .kx-file.has .kx-file-name{opacity:1;font-weight:700}
    .kx-fs[disabled] .kx-file{opacity:.5;cursor:not-allowed}
</style>

@if(!$canEdit)
<div class="row"><div class="col-xs-12"><div class="callout callout-warning">
    <h4>Mode lihat saja</h4>
    <p>Hanya admin utama (ID <b>{{ $kx['owner_id'] }}</b>) yang boleh mengubah tema ini.</p>
</div></div></div>
@endif
@if(!$ffmpeg)
<div class="row"><div class="col-xs-12"><div class="callout callout-danger">
    <h4>ffmpeg tidak ditemukan</h4>
    <p>File akan disimpan apa adanya (video tidak dibisukan di server, tapi tetap dibisukan di browser). Pasang dengan <code>apt install ffmpeg</code>.</p>
</div></div></div>
@endif

<form method="POST" action="{{ route('admin.kruzzyx.update') }}" enctype="multipart/form-data">
{!! csrf_field() !!}
<fieldset class="kx-fs" @if(!$canEdit) disabled @endif>
<div class="kx-pg">

    <div class="box box-primary">
        <div class="box-header with-border"><h3 class="box-title">Status &amp; akses</h3></div>
        <div class="box-body">
            <label class="kx-sw"><input type="checkbox" name="enabled" value="1" {{ !empty($kx['enabled']) ? 'checked' : '' }}><span class="tr"></span><span>Tema aktif<small>Matikan untuk kembali ke tampilan bawaan panel.</small></span></label>
            <label class="kx-sw"><input type="checkbox" name="lock" value="1" {{ !empty($kx['lock']) ? 'checked' : '' }}><span class="tr"></span><span>Kunci: hanya admin utama yang boleh edit<small>Kalau mati, semua admin boleh mengubah tema.</small></span></label>
            <div class="form-group">
                <label>ID admin utama</label>
                <input type="number" min="1" name="owner_id" class="form-control" value="{{ $kx['owner_id'] }}">
            </div>
            <div class="form-group" style="margin-bottom:0">
                <label>Nama brand</label>
                <input type="text" name="brand" maxlength="24" class="form-control" value="{{ $kx['brand'] }}">
            </div>
        </div>
    </div>

    <div class="box box-warning">
        <div class="box-header with-border"><h3 class="box-title">Warna (6 pilihan)</h3></div>
        <div class="box-body">
            <div class="kx-pals">
                @foreach($palettes as $key => $p)
                <label class="kx-pal">
                    <input type="radio" name="palette" value="{{ $key }}" data-vars="{{ json_encode($p) }}" {{ $kx['palette'] === $key ? 'checked' : '' }}>
                    <span class="kx-pal-in">
                        <span class="kx-chips"><i style="background:{{ $p['bg'] }}"></i><i style="background:{{ $p['a1'] }}"></i><i style="background:{{ $p['a2'] }}"></i><i style="background:{{ $p['a3'] }}"></i><i style="background:{{ $p['ink'] }}"></i></span>
                        <b>{{ $p['name'] }}</b>
                    </span>
                </label>
                @endforeach
            </div>
            <div class="kx-note">Pilihan langsung terlihat sebagai pratinjau di halaman ini. Klik Simpan agar berlaku ke semua halaman.</div>
        </div>
    </div>

    <div class="box box-success">
        <div class="box-header with-border"><h3 class="box-title">Latar belakang</h3></div>
        <div class="box-body">
            <div class="form-group">
                <label>Pilih file gambar atau video</label>
                <label class="kx-file"><input type="file" name="bg" id="kx-bgfile" accept="image/*,video/*"><span class="kx-file-btn"><svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="M12 16V4M6 10l6-6 6 6M4 20h16"/></svg> Pilih file</span><span class="kx-file-name">Belum ada file dipilih</span></label>
                <div class="kx-note">Gambar: jpg, png, webp, gif, avif. Video apa saja (mp4, webm, mov, mkv, avi, 3gp, dll). Suara video otomatis dimatikan. Pratinjau muncul setelah file dipilih.</div>
            </div>
            <div class="form-group">
                <label>Gelapkan/terangkan lapisan (<span id="kx-ovv">{{ $kx['overlay'] }}</span>%)</label>
                <input type="range" name="overlay" min="0" max="90" value="{{ $kx['overlay'] }}" id="kx-ov" style="width:100%">
            </div>
            <div class="kx-prev" id="kx-bgprev" @if(empty($kx['bg']['url'])) style="display:none" @endif>
                @if(($kx['bg']['type'] ?? '') === 'video')
                    <video src="{{ $kx['bg']['url'] }}" muted loop autoplay playsinline></video>
                @elseif(!empty($kx['bg']['url']))
                    <img src="{{ $kx['bg']['url'] }}" alt="">
                @endif
            </div>
            @if(!empty($kx['bg']['url']))
            <label class="kx-sw"><input type="checkbox" name="remove_bg" value="1"><span class="tr"></span><span>Hapus background saat ini</span></label>
            @endif
        </div>
    </div>

    <div class="box box-danger">
        <div class="box-header with-border"><h3 class="box-title">Musik</h3></div>
        <div class="box-body">
            <div class="form-group">
                <label>Pilih file audio atau video</label>
                <label class="kx-file"><input type="file" name="audio" id="kx-aufile" accept="audio/*,video/*"><span class="kx-file-btn"><svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="M12 16V4M6 10l6-6 6 6M4 20h16"/></svg> Pilih file</span><span class="kx-file-name">Belum ada file dipilih</span></label>
                <div class="kx-note">Audio: mp3, wav, ogg, m4a, aac, flac, opus. Video apa saja (mp4, webm, mov, mkv, avi, 3gp, dll), yang diambil hanya suaranya. Dikonversi ffmpeg ke mp3. Musik mati saat browser ditutup.</div>
                <div class="kx-prev" id="kx-auprev" style="display:none"></div>
            </div>
            @if(!empty($kx['audio']['url']))
                <audio controls src="{{ $kx['audio']['url'] }}" style="width:100%;margin-bottom:10px"></audio>
            @endif
            <div class="form-group">
                <label>Volume (<span id="kx-vv">{{ $kx['audio']['volume'] }}</span>%)</label>
                <input type="range" name="volume" min="0" max="100" value="{{ $kx['audio']['volume'] }}" id="kx-vol" style="width:100%">
            </div>
            <label class="kx-sw"><input type="checkbox" name="autoplay" value="1" {{ !empty($kx['audio']['autoplay']) ? 'checked' : '' }}><span class="tr"></span><span>Putar otomatis<small>Kalau browser memblokir, musik mulai di sentuhan/klik pertama.</small></span></label>
            @if(!empty($kx['audio']['url']))
            <label class="kx-sw"><input type="checkbox" name="remove_audio" value="1"><span class="tr"></span><span>Hapus musik saat ini</span></label>
            @endif
        </div>
    </div>

    <div class="box box-primary wide">
        <div class="box-header with-border"><h3 class="box-title">Banner &amp; teks footer</h3></div>
        <div class="box-body">
            <div class="kx-sub">Banner</div>
            <div class="row">
                <div class="col-md-6 form-group"><label>Teks atas banner</label><input type="text" name="banner_top" maxlength="40" class="form-control" placeholder="Kosong = WELCOME TO DASHBOARD" value="{{ $kx['banner']['top'] }}"></div>
                <div class="col-md-6 form-group"><label>Nama besar di banner</label><input type="text" name="banner_name" maxlength="24" class="form-control" placeholder="Kosong = PTERODACTYL" value="{{ $kx['banner']['name'] }}"></div>
            </div>
            <div class="kx-sub">Teks footer ("Panel by ...")</div>
            <div class="form-group">
                <label>Teks footer</label>
                <input type="text" name="footer_text" maxlength="40" class="form-control" placeholder="Kosong = Panel by {{ $kx['brand'] }}" value="{{ $kx['footer']['text'] }}">
            </div>
            <div class="row">
                <div class="col-md-6 form-group">
                    <label>Ukuran teks (<span id="kx-fszv">{{ $kx['footer']['size'] }}</span>px)</label>
                    <input type="range" name="footer_size" min="10" max="40" value="{{ $kx['footer']['size'] }}" id="kx-fsz" style="width:100%">
                </div>
                <div class="col-md-6 form-group">
                    <label>Posisi teks</label>
                    <select name="footer_align" class="form-control">
                        <option value="left" {{ $kx['footer']['align'] === 'left' ? 'selected' : '' }}>Kiri</option>
                        <option value="center" {{ $kx['footer']['align'] === 'center' ? 'selected' : '' }}>Tengah</option>
                        <option value="right" {{ $kx['footer']['align'] === 'right' ? 'selected' : '' }}>Kanan</option>
                    </select>
                </div>
            </div>
            <div class="kx-note" style="margin-top:0">Kosongkan kolom untuk memakai teks bawaan. Berlaku di footer halaman dashboard dan akun.</div>
        </div>
    </div>

    <div class="box box-info wide">
        <div class="box-header with-border"><h3 class="box-title">Telegram di footer</h3></div>
        <div class="box-body">
            <div class="row">
                <div class="col-md-4 form-group"><label>Install panel/tema</label><input type="text" name="tg_install" class="form-control" placeholder="tanpa @" value="{{ $kx['tg']['install'] }}"></div>
                <div class="col-md-4 form-group"><label>Hubungi dev</label><input type="text" name="tg_dev" class="form-control" placeholder="tanpa @" value="{{ $kx['tg']['dev'] }}"></div>
                <div class="col-md-4 form-group"><label>Channel info</label><input type="text" name="tg_channel" class="form-control" placeholder="tanpa @" value="{{ $kx['tg']['channel'] }}"></div>
            </div>
            <div class="kx-note">Kosongkan kolom yang tidak dipakai, tombolnya otomatis tidak tampil.</div>
        </div>
    </div>
</div>
</fieldset>

@if($canEdit)
<div style="margin:32px 0 48px"><button type="submit" class="btn btn-primary btn-lg btn-block" style="display:block;width:100%">Simpan tema</button></div>
@endif
</form>

<script>
(function(){
    var root=document.documentElement;
    document.querySelectorAll('input[name=palette]').forEach(function(r){
        r.addEventListener('change',function(){
            try{var v=JSON.parse(r.getAttribute('data-vars'));for(var k in v){if(k!=='name')root.style.setProperty('--kx-'+k,v[k])}}catch(e){}
        });
    });
    var f=document.getElementById('kx-bgfile'),pv=document.getElementById('kx-bgprev');
    if(f)f.addEventListener('change',function(){
        var x=f.files&&f.files[0];if(!x)return;
        var u=URL.createObjectURL(x);pv.style.display='block';
        pv.innerHTML=x.type.indexOf('video')===0?'<video src="'+u+'" muted loop autoplay playsinline></video>':'<img src="'+u+'" alt="">';
    });
    function bind(i,o){var a=document.getElementById(i),b=document.getElementById(o);if(a&&b)a.addEventListener('input',function(){b.textContent=a.value})}
    document.querySelectorAll('.kx-file').forEach(function(l){
        var i=l.querySelector('input'),n=l.querySelector('.kx-file-name');
        function set(){var x=i.files&&i.files[0];if(x){n.textContent=x.name+' ('+(x.size/1048576).toFixed(1)+' MB)';l.classList.add('has')}else{n.textContent='Belum ada file dipilih';l.classList.remove('has')}}
        i.addEventListener('change',set);
        ['dragenter','dragover'].forEach(function(e){l.addEventListener(e,function(ev){ev.preventDefault();l.classList.add('drag')})});
        ['dragleave','drop'].forEach(function(e){l.addEventListener(e,function(ev){ev.preventDefault();l.classList.remove('drag')})});
        l.addEventListener('drop',function(ev){if(ev.dataTransfer&&ev.dataTransfer.files.length){i.files=ev.dataTransfer.files;i.dispatchEvent(new Event('change'))}});
    });
    var af=document.getElementById('kx-aufile'),ap=document.getElementById('kx-auprev');
    if(af)af.addEventListener('change',function(){
        var x=af.files&&af.files[0];
        if(!x){ap.style.display='none';ap.innerHTML='';return}
        var u=URL.createObjectURL(x);ap.style.display='block';
        ap.innerHTML=x.type.indexOf('video')===0?'<video src="'+u+'" controls playsinline></video>':'<audio src="'+u+'" controls></audio>';
    });
    bind('kx-ov','kx-ovv');bind('kx-vol','kx-vv');bind('kx-fsz','kx-fszv');
})();
</script>
@endsection
KX_ADMIN
ok "view admin ditulis"

# ================================================================= CONTROLLER
cat > "$CTRL" <<'KX_CTRL'
<?php

namespace Pterodactyl\Http\Controllers\Admin;

use Illuminate\Http\Request;
use Illuminate\Http\RedirectResponse;
use Prologue\Alerts\AlertsMessageBag;
use Pterodactyl\Http\Controllers\Controller;

class KruzzyxController extends Controller
{
    const PALETTES = [
        'krem'  => ['name' => 'Krem Merah',    'bg' => '#f7ecd6', 'card' => '#fff7e6', 'card2' => '#efe2c0', 'inp' => '#fffdf6', 'ink' => '#1a1410', 'line' => '#1a1410', 'a1' => '#ee3a2c', 'a2' => '#f3c64a', 'a3' => '#3aa76d', 'on1' => '#ffffff', 'on2' => '#1a1410'],
        'mint'  => ['name' => 'Mint Pop',      'bg' => '#dcf3e6', 'card' => '#f3fff8', 'card2' => '#bfe6d0', 'inp' => '#fbfffd', 'ink' => '#0e2218', 'line' => '#0e2218', 'a1' => '#12a06b', 'a2' => '#ffd23f', 'a3' => '#ff6b5e', 'on1' => '#ffffff', 'on2' => '#0e2218'],
        'biru'  => ['name' => 'Biru Elektrik', 'bg' => '#e2eaff', 'card' => '#f4f7ff', 'card2' => '#c9d7fb', 'inp' => '#fbfcff', 'ink' => '#0d1433', 'line' => '#0d1433', 'a1' => '#2d58ff', 'a2' => '#ffd93d', 'a3' => '#17b886', 'on1' => '#ffffff', 'on2' => '#0d1433'],
        'ungu'  => ['name' => 'Ungu Grape',    'bg' => '#eee2fb', 'card' => '#faf5ff', 'card2' => '#dac5f4', 'inp' => '#fdfaff', 'ink' => '#1c0f33', 'line' => '#1c0f33', 'a1' => '#8a3ffc', 'a2' => '#ffd166', 'a3' => '#2fbf8a', 'on1' => '#ffffff', 'on2' => '#1c0f33'],
        'senja' => ['name' => 'Oranye Senja',  'bg' => '#ffe8d3', 'card' => '#fff6ee', 'card2' => '#ffd1a8', 'inp' => '#fffaf5', 'ink' => '#2a1204', 'line' => '#2a1204', 'a1' => '#ff5f13', 'a2' => '#ffd23f', 'a3' => '#2fa862', 'on1' => '#ffffff', 'on2' => '#2a1204'],
        'malam' => ['name' => 'Malam Neon',    'bg' => '#15121f', 'card' => '#221e32', 'card2' => '#2d2842', 'inp' => '#171424', 'ink' => '#f4efff', 'line' => '#050409', 'a1' => '#ff3d81', 'a2' => '#f3e04b', 'a3' => '#36e0a1', 'on1' => '#ffffff', 'on2' => '#15121f'],
    ];

    protected $alert;

    public function __construct(AlertsMessageBag $alert)
    {
        $this->alert = $alert;
    }

    public static function file(): string
    {
        return storage_path('app/kruzzyx/theme.json');
    }

    public static function defaults(): array
    {
        return [
            'enabled' => true,
            'lock' => true,
            'owner_id' => 1,
            'brand' => 'KruzzyX',
            'palette' => 'krem',
            'overlay' => 70,
            'bg' => ['type' => '', 'url' => ''],
            'audio' => ['url' => '', 'volume' => 60, 'autoplay' => true],
            'tg' => ['install' => '', 'dev' => '', 'channel' => ''],
            'banner' => ['top' => '', 'name' => ''],
            'footer' => ['text' => '', 'size' => 16, 'align' => 'center'],
        ];
    }

    public static function config(): array
    {
        $c = self::defaults();
        if (is_file(self::file())) {
            $j = json_decode((string) @file_get_contents(self::file()), true);
            if (is_array($j)) {
                $c = array_replace_recursive($c, $j);
            }
        }
        if (!isset(self::PALETTES[$c['palette']])) {
            $c['palette'] = 'krem';
        }

        return $c;
    }

    protected function canEdit(Request $request, array $c): bool
    {
        $u = $request->user();
        if (!$u || !$u->root_admin) {
            return false;
        }

        return empty($c['lock']) ? true : ((int) $u->id === (int) $c['owner_id']);
    }

    protected function ffmpeg(): bool
    {
        static $has = null;
        if ($has === null) {
            $o = [];
            $code = 1;
            @exec('command -v ffmpeg', $o, $code);
            $has = ($code === 0);
        }

        return $has;
    }

    protected function run(string $cmd): bool
    {
        $o = [];
        $code = 1;
        @exec($cmd . ' 2>&1', $o, $code);

        return $code === 0;
    }

    protected function handle($v): string
    {
        $v = ltrim(trim((string) $v), '@');

        return substr(preg_replace('/[^A-Za-z0-9_]/', '', $v), 0, 32);
    }

    protected function drop(string $url): void
    {
        if (strpos($url, '/kruzzyx/media/') === 0) {
            $p = public_path(ltrim($url, '/'));
            if (is_file($p)) {
                @unlink($p);
            }
        }
    }

    public function index(Request $request)
    {
        $c = self::config();

        return view('kruzzyx.admin', [
            'kx' => $c,
            'palettes' => self::PALETTES,
            'canEdit' => $this->canEdit($request, $c),
            'ffmpeg' => $this->ffmpeg(),
        ]);
    }

    public function update(Request $request): RedirectResponse
    {
        $c = self::config();
        if (!$this->canEdit($request, $c)) {
            $this->alert->danger('Hanya admin utama yang boleh mengubah tema.')->flash();

            return redirect()->route('admin.kruzzyx');
        }

        @set_time_limit(0);
        $dir = public_path('kruzzyx/media');
        if (!is_dir($dir)) {
            @mkdir($dir, 0755, true);
        }

        $c['enabled'] = $request->has('enabled');
        $c['lock'] = $request->has('lock');
        $pal = (string) $request->input('palette', 'krem');
        if (isset(self::PALETTES[$pal])) {
            $c['palette'] = $pal;
        }
        $c['overlay'] = max(0, min(90, (int) $request->input('overlay', 70)));
        $brand = trim(strip_tags((string) $request->input('brand', 'KruzzyX')));
        $c['brand'] = $brand !== '' ? mb_substr($brand, 0, 24) : 'KruzzyX';
        foreach (['install', 'dev', 'channel'] as $k) {
            $c['tg'][$k] = $this->handle($request->input('tg_' . $k, ''));
        }
        $c['banner']['top'] = mb_substr(trim(strip_tags((string) $request->input('banner_top', ''))), 0, 40);
        $c['banner']['name'] = mb_substr(trim(strip_tags((string) $request->input('banner_name', ''))), 0, 24);
        $c['footer']['text'] = mb_substr(trim(strip_tags((string) $request->input('footer_text', ''))), 0, 40);
        $c['footer']['size'] = max(10, min(40, (int) $request->input('footer_size', 16)));
        $al = (string) $request->input('footer_align', 'center');
        $c['footer']['align'] = in_array($al, ['left', 'center', 'right'], true) ? $al : 'center';
        $c['audio']['volume'] = max(0, min(100, (int) $request->input('volume', 60)));
        $c['audio']['autoplay'] = $request->has('autoplay');
        $oid = (int) $request->input('owner_id', $c['owner_id']);
        if ($oid > 0) {
            $c['owner_id'] = $oid;
        }

        if ($request->has('remove_bg')) {
            $this->drop($c['bg']['url']);
            $c['bg'] = ['type' => '', 'url' => ''];
        }
        if ($request->has('remove_audio')) {
            $this->drop($c['audio']['url']);
            $c['audio']['url'] = '';
        }

        if ($request->hasFile('bg')) {
            $r = $this->storeBg($request->file('bg'), $dir);
            if (is_string($r)) {
                $this->alert->danger($r)->flash();
            } else {
                $this->drop($c['bg']['url']);
                $c['bg'] = $r;
            }
        }
        if ($request->hasFile('audio')) {
            $r = $this->storeAudio($request->file('audio'), $dir);
            if (is_string($r) && strpos($r, '/kruzzyx/media/') !== 0) {
                $this->alert->danger($r)->flash();
            } else {
                $this->drop($c['audio']['url']);
                $c['audio']['url'] = $r;
            }
        }

        $jd = dirname(self::file());
        if (!is_dir($jd)) {
            @mkdir($jd, 0755, true);
        }
        file_put_contents(self::file(), json_encode($c, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES), LOCK_EX);
        $this->alert->success('Tema KruzzyX disimpan.')->flash();

        return redirect()->route('admin.kruzzyx');
    }

    protected function storeBg($f, string $dir)
    {
        if (!$f->isValid()) {
            return 'Upload background gagal. Cek batas ukuran upload PHP/nginx.';
        }
        $ext = strtolower($f->getClientOriginalExtension());
        $mime = strtolower((string) $f->getMimeType());
        $img = ['jpg', 'jpeg', 'png', 'webp', 'gif', 'avif', 'bmp', 'tif', 'tiff', 'heic'];
        $vid = ['mp4', 'webm', 'mov', 'mkv', 'm4v', 'avi', '3gp', '3g2', 'flv', 'wmv', 'mpg', 'mpeg', 'ts', 'mts', 'm2ts', 'ogv', 'f4v'];
        $isImg = in_array($ext, $img, true) || strpos($mime, 'image/') === 0;
        $isVid = !$isImg && (in_array($ext, $vid, true) || strpos($mime, 'video/') === 0);
        $name = bin2hex(random_bytes(8));
        $tmp = $f->getRealPath();

        if ($isImg) {
            if ($ext !== 'gif' && $this->ffmpeg()) {
                $try = $name . '.webp';
                $ok = $this->run('ffmpeg -y -i ' . escapeshellarg($tmp) . ' -vf ' . escapeshellarg("scale='min(1920,iw)':-2") . ' -q:v 80 ' . escapeshellarg($dir . '/' . $try));
                if ($ok && is_file($dir . '/' . $try)) {
                    return ['type' => 'image', 'url' => '/kruzzyx/media/' . $try];
                }
            }
            if (!in_array($ext, ['jpg', 'jpeg', 'png', 'webp', 'gif', 'avif'], true)) {
                return 'Format gambar ini butuh ffmpeg. Pakai jpg/png/webp atau pasang ffmpeg.';
            }
            $out = $name . '.' . $ext;
            $f->move($dir, $out);

            return ['type' => 'image', 'url' => '/kruzzyx/media/' . $out];
        }

        if ($isVid) {
            if ($this->ffmpeg()) {
                $out = $name . '.mp4';
                $ok = $this->run('ffmpeg -y -i ' . escapeshellarg($tmp) . ' -an -vf ' . escapeshellarg("scale='min(1280,iw)':-2") . ' -c:v libx264 -preset veryfast -crf 28 -pix_fmt yuv420p -movflags +faststart ' . escapeshellarg($dir . '/' . $out));
                if (!$ok || !is_file($dir . '/' . $out)) {
                    return 'ffmpeg gagal memproses video.';
                }
            } else {
                if (!in_array($ext, ['mp4', 'webm', 'm4v', 'ogv'], true)) {
                    return 'Video format ini butuh ffmpeg. Pakai mp4/webm atau pasang ffmpeg.';
                }
                $out = $name . '.' . $ext;
                $f->move($dir, $out);
            }

            return ['type' => 'video', 'url' => '/kruzzyx/media/' . $out];
        }

        return 'Format background tidak didukung.';
    }

    protected function storeAudio($f, string $dir)
    {
        if (!$f->isValid()) {
            return 'Upload audio gagal. Cek batas ukuran upload PHP/nginx.';
        }
        $ext = strtolower($f->getClientOriginalExtension());
        $mime = strtolower((string) $f->getMimeType());
        $aud = ['mp3', 'wav', 'ogg', 'm4a', 'aac', 'flac', 'opus', 'weba', 'wma', 'amr', 'mka'];
        $vid = ['mp4', 'webm', 'mov', 'mkv', 'm4v', 'avi', '3gp', '3g2', 'flv', 'wmv', 'mpg', 'mpeg', 'ts', 'mts', 'm2ts', 'ogv', 'f4v'];
        $isVideo = in_array($ext, $vid, true) || strpos($mime, 'video/') === 0;
        $isAudio = in_array($ext, $aud, true) || strpos($mime, 'audio/') === 0;
        if (!$isVideo && !$isAudio) {
            return 'Format audio/video tidak didukung.';
        }
        $name = bin2hex(random_bytes(8));
        if ($this->ffmpeg()) {
            $out = $name . '.mp3';
            $ok = $this->run('ffmpeg -y -i ' . escapeshellarg($f->getRealPath()) . ' -vn -c:a libmp3lame -b:a 128k ' . escapeshellarg($dir . '/' . $out));
            if (!$ok || !is_file($dir . '/' . $out)) {
                return $isVideo ? 'Gagal mengambil suara dari video (mungkin videonya tidak punya suara).' : 'ffmpeg gagal memproses audio.';
            }
        } else {
            if ($isVideo || !in_array($ext, ['mp3', 'wav', 'ogg', 'm4a', 'aac', 'opus', 'weba'], true)) {
                return 'Butuh ffmpeg untuk mengambil suara dari video / format ini.';
            }
            $out = $name . '.' . $ext;
            $f->move($dir, $out);
        }

        return '/kruzzyx/media/' . $out;
    }
}
KX_CTRL
ok "controller ditulis"

# ================================================================= CONFIG JSON
if [ "$UPDATE" -eq 0 ]; then
PTERO="$PTERO" TG1="$TG1" TG2="$TG2" TG3="$TG3" OWNER_ID="$OWNER_ID" python3 - <<'PY'
import json,os,re
p=os.path.join(os.environ['PTERO'],'storage/app/kruzzyx/theme.json')
os.makedirs(os.path.dirname(p),exist_ok=True)
d={'enabled':True,'lock':True,'owner_id':1,'brand':'KruzzyX','palette':'krem','overlay':70,
   'bg':{'type':'','url':''},'audio':{'url':'','volume':60,'autoplay':True},
   'tg':{'install':'','dev':'','channel':''},
   'banner':{'top':'','name':''},'footer':{'text':'','size':16,'align':'center'}}
if os.path.isfile(p):
    try:
        old=json.load(open(p))
        for k,v in old.items():
            if isinstance(v,dict) and isinstance(d.get(k),dict): d[k].update(v)
            else: d[k]=v
    except Exception: pass
def h(x): return re.sub(r'[^A-Za-z0-9_]','',x.strip().lstrip('@'))[:32]
d['tg']={'install':h(os.environ.get('TG1','')),'dev':h(os.environ.get('TG2','')),'channel':h(os.environ.get('TG3',''))}
oid=os.environ.get('OWNER_ID','').strip()
if oid.isdigit() and int(oid)>0: d['owner_id']=int(oid)
json.dump(d,open(p,'w'),indent=2)
PY
fi
ok "theme.json siap"

# ================================================================= PATCH FILE PANEL
python3 - "$WRAPPER" client <<'PY'
import sys
p,mode=sys.argv[1],sys.argv[2]
s=open(p,encoding='utf-8').read()
if 'KRUZZYX-HEAD' in s: sys.exit(0)
i=s.find('</head>')
if i<0: print('PERINGATAN: </head> tidak ketemu di',p); sys.exit(2)
s=s[:i]+"{{-- KRUZZYX-HEAD --}}\n@include('kruzzyx.head', ['kxMode' => '%s'])\n"%mode+s[i:]
open(p,'w',encoding='utf-8').write(s)
PY
[ $? -eq 2 ] && warn "wrapper.blade.php tidak dipatch (struktur beda)"
python3 - "$ADMINLAYOUT" admin <<'PY'
import sys
p,mode=sys.argv[1],sys.argv[2]
s=open(p,encoding='utf-8').read()
if 'KRUZZYX-HEAD' in s: sys.exit(0)
i=s.find('</head>')
if i<0: print('PERINGATAN: </head> tidak ketemu di',p); sys.exit(2)
s=s[:i]+"{{-- KRUZZYX-HEAD --}}\n@include('kruzzyx.head', ['kxMode' => '%s'])\n"%mode+s[i:]
open(p,'w',encoding='utf-8').write(s)
PY
[ $? -eq 2 ] && warn "admin.blade.php tidak dipatch (struktur beda)"

# menu "KruzzyX Theme" setelah Application API
python3 - "$ADMINLAYOUT" <<'PY'
import re,sys
p=sys.argv[1]
s=open(p,encoding='utf-8').read()
if 'KRUZZYX-MENU' in s: sys.exit(0)
item='''{{-- KRUZZYX-MENU --}}
<li class="{{ request()->routeIs('admin.kruzzyx*') ? 'active' : '' }}">
    <a href="{{ route('admin.kruzzyx') }}">
        <i class="fa fa-paint-brush"></i> <span>KruzzyX Theme</span>
    </a>
</li>
'''
m=re.search(r"<li\b[^>]*>\s*<a\b[^>]*admin\.api\.index[^>]*>.*?</li>",s,re.S)
if m:
    s=s[:m.end()]+"\n"+item+s[m.end():]
else:
    m=re.search(r'<li class="header">\s*MANAGEMENT',s)
    if not m: print('PERINGATAN: menu sidebar tidak ketemu'); sys.exit(2)
    s=s[:m.start()]+item+s[m.start():]
open(p,'w',encoding='utf-8').write(s)
PY
[ $? -eq 2 ] && warn "Menu admin tidak disisipkan, buka langsung: /admin/kruzzyx"

# route
if ! grep -q 'KRUZZYX-BEGIN' "$ROUTES"; then
cat >> "$ROUTES" <<'KX_ROUTE'

// KRUZZYX-BEGIN
Route::get('/kruzzyx', [\Pterodactyl\Http\Controllers\Admin\KruzzyxController::class, 'index'])->name('admin.kruzzyx');
Route::post('/kruzzyx', [\Pterodactyl\Http\Controllers\Admin\KruzzyxController::class, 'update'])->name('admin.kruzzyx.update');
// KRUZZYX-END
KX_ROUTE
fi
ok "panel dipatch (backup tersimpan)"

# ================================================================= LIMIT UPLOAD
for d in /etc/php/*/fpm/conf.d; do
  [ -d "$d" ] && printf 'upload_max_filesize=200M\npost_max_size=210M\nmax_execution_time=600\n' > "$d/99-kruzzyx.ini"
done
for NG in /etc/nginx/sites-available/pterodactyl.conf /etc/nginx/conf.d/pterodactyl.conf; do
  if [ -f "$NG" ]; then
    cp -n "$NG" "$NG.kruzzyx.bak"
    if grep -q 'client_max_body_size' "$NG"; then
      sed -i 's/client_max_body_size [^;]*;/client_max_body_size 200m;/' "$NG"
    else
      sed -i 's/^\(\s*server\s*{\)/\1\n    client_max_body_size 200m;/' "$NG"
    fi
    if nginx -t >/dev/null 2>&1; then systemctl reload nginx 2>/dev/null; ok "nginx: batas upload 200MB"
    else cp -f "$NG.kruzzyx.bak" "$NG"; warn "nginx -t gagal, config dikembalikan. Naikkan client_max_body_size manual."; fi
  fi
done
for s in $(systemctl list-units --type=service --no-legend 'php*-fpm*' 2>/dev/null | awk '{print $1}'); do systemctl reload "$s" 2>/dev/null; done

# ================================================================= IZIN & CACHE
OWN="$(stat -c '%U:%G' "$PTERO/artisan")"
chown -R "$OWN" "$PUB" "$VIEWDIR" "$CTRL" "$PTERO/storage/app/kruzzyx" 2>/dev/null
chmod -R u+rwX,go+rX "$PUB" 2>/dev/null
finish_cache

echo
ok "${B}KruzzyX Theme terpasang.${N}"
echo "  - Buka panel lalu hard refresh (Ctrl+Shift+R)."
echo "  - Atur tema: Admin > ${B}KruzzyX Theme${N} (di bawah Application API)."
echo "  - Copot: sudo bash theme.sh uninstall"
echo
