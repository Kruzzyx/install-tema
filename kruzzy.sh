#!/usr/bin/env bash
# Kruzzy Cyber v31 untuk Pterodactyl 1.15.3
#   bash kruzzy.sh          pasang / perbarui
#   bash kruzzy.sh copot    kembalikan panel seperti semula
set -euo pipefail
P="${PANEL_DIR:-/var/www/pterodactyl}"
W="$P/resources/views/templates/wrapper.blade.php"
A="$P/resources/views/layouts/admin.blade.php"
R="$P/routes/base.php"
SIMPAN="$P/storage/kruzzy-folder"
LAMA="$(cat "$SIMPAN" 2>/dev/null || echo kruzzy)"
NAMA="${NAMA:-}"
NAMA="${NAMA:-$LAMA}"
[[ "$NAMA" =~ ^[a-z0-9][a-z0-9_-]{1,29}$ ]] && [ "$NAMA" != pterodactyl ] || { echo "Nama folder: huruf kecil/angka/-/_ (2-30), bukan 'pterodactyl'."; exit 1; }
if [ "${1:-}" != "copot" ] && [ "$NAMA" != "$LAMA" ] && [ -e "$P/public/themes/$NAMA" ]; then echo "Folder themes/$NAMA sudah dipakai."; exit 1; fi
D="$P/public/themes/$NAMA"
REQ="require base_path('routes/kruzzy.php');"

[ -f "$P/artisan" ] && [ -f "$W" ] && [ -f "$R" ] || { echo "Panel tidak ditemukan di $P"; exit 1; }

bersihkan() {
  local n
  for n in kruzzy "$LAMA" "$NAMA"; do
    sed -i "/themes\/$n\//d" "$W"
    if [ -f "$A" ]; then sed -i "/themes\/$n\//d" "$A"; fi
  done
  sed -i '/routes\/kruzzy\.php/d' "$R"
  rm -rf "$P/public/themes/$LAMA" "$D"
  rm -f "$P/routes/kruzzy.php"
}
# nginx bawaan panduan Pterodactyl melarang frame (DENY); ubah ke SAMEORIGIN (hanya domain sendiri)
CATATAN="$P/storage/kruzzy-frame"
POLA="X-Frame-Options[ \"']+"
daftar_nginx() { nginx -T 2>/dev/null | sed -n 's/^# configuration file \(.*\):$/\1/p' || true; }
atur_frame() {
  local dari="$1" ke="$2" f
  command -v nginx >/dev/null 2>&1 || return 0
  for f in $(daftar_nginx); do
    f="$(readlink -f "$f")"
    grep -qiE "$POLA$dari" "$f" || continue
    cp -p "$f" "$f.kzbak"
    sed -i -E "s/($POLA)$dari/\1$ke/Ig" "$f"
    if nginx -t >/dev/null 2>&1; then rm -f "$f.kzbak"; echo "nginx: $f -> $ke"; echo "$f" >> "$CATATAN"; else mv "$f.kzbak" "$f"; fi
  done
  nginx -s reload >/dev/null 2>&1 || systemctl reload nginx >/dev/null 2>&1 || true
}
# Pterodactyl juga mengirim DENY dari PHP (middleware SetSecurityHeaders)
frame_panel() {
  local f
  for f in $(grep -rl "X-Frame-Options" "$P/app/Http" 2>/dev/null || true); do
    sed -i -E "/X-Frame-Options/s/(['\"])$1(['\"])/\\1$2\\2/" "$f"
  done
}
cek_frame() {
  local url kepala
  url="$(sed -n 's/^APP_URL=//p' "$P/.env" 2>/dev/null | tr -d "\"'\r" || true)"
  kepala="$([ -n "$url" ] && curl -skI --max-time 10 "${url%/}/auth/login" 2>/dev/null || true)"
  if [ -z "$kepala" ]; then echo "CEK BINGKAI: tidak bisa mengakses panel dari VPS."
  elif echo "$kepala" | grep -qiE "x-frame-options: *deny|frame-ancestors +'none'"; then echo "CEK BINGKAI: GAGAL, server masih menolak (DENY). Musik akan putus saat pindah halaman."
  else echo "CEK BINGKAI: OK"; fi
}
segarkan() { (cd "$P" && php artisan route:clear && php artisan view:clear) >/dev/null; }

if [ "${1:-}" = "copot" ]; then
  bersihkan; segarkan
  frame_panel SAMEORIGIN DENY
  if [ -f "$CATATAN" ]; then atur_frame SAMEORIGIN DENY; rm -f "$CATATAN"; fi
  echo "Tema sudah dicopot. Panel kembali seperti semula."
  exit 0
fi

BK="$P/storage/kruzzy-backup/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BK"
cp -p "$W" "$BK/wrapper.blade.php"; cp -p "$R" "$BK/base.php"
[ -f "$A" ] && cp -p "$A" "$BK/admin.blade.php"
gagal() {
  trap - ERR
  echo "GAGAL. Mengembalikan panel..."
  bersihkan; segarkan || true
  echo "Panel dikembalikan. Backup ada di $BK"
  exit 1
}
trap gagal ERR

bersihkan
mkdir -p "$D"
echo "$NAMA" > "$SIMPAN"
VER="$(date +%s)"
cat > "$D/app.html" <<'KZ_EOF_APP_HTML'
<!DOCTYPE html>
<html lang="id">
<head>
<meta charset="UTF-8">
<title>Pterodactyl Kruzzy</title>
<script src="frame.js?v=__VER__"></script>
<meta name="robots" content="noindex">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Orbitron:wght@500;800&family=Rajdhani:wght@500;600;700&display=swap">
<style>
:root{
  color-scheme:dark;
  --bg:#06070c; --panel:#0c0f19; --text:#e6f4ff; --mut:#7f93b8;
  --red:#ff2b3d; --blue:#2d6bff; --cy:#19f0ff; --yl:#ffd21f; --line:#1c2640;
  box-sizing:border-box; padding-top:env(safe-area-inset-top,0px); padding-bottom:env(safe-area-inset-bottom,0px);
}
@media (prefers-color-scheme:dark){:root:not([data-theme="light"]){--bg:#06070c}}
:root[data-theme="dark"]{--bg:#06070c}
html{height:100%;scroll-padding-top:env(safe-area-inset-top,0px)}
*{box-sizing:border-box;margin:0;padding:0;-webkit-tap-highlight-color:transparent}
body{min-height:100%;background:var(--bg);color:var(--text);font-family:'Rajdhani','Segoe UI',system-ui,sans-serif;font-weight:500;font-size:16px;overflow-x:hidden}
.o{font-family:'Orbitron','Segoe UI',sans-serif}
/* latar: lantai grid + scanline */
.bg{position:fixed;inset:0;z-index:0;background:radial-gradient(ellipse at 50% 0,#1a1030 0,transparent 55%),radial-gradient(ellipse at 80% 100%,#2a0710 0,transparent 50%),var(--bg)}
.bg::before{content:"";position:absolute;left:-50%;right:-50%;bottom:0;height:55%;background:linear-gradient(var(--line) 1px,transparent 1px) 0 0/100% 38px,linear-gradient(90deg,var(--line) 1px,transparent 1px) 0 0/46px 100%;transform:perspective(380px) rotateX(62deg);transform-origin:bottom;opacity:.7;mask-image:linear-gradient(transparent,#000 70%)}
.bg::after{content:"";position:absolute;inset:0;background:repeating-linear-gradient(transparent 0 2px,rgba(0,0,0,.28) 2px 3px);pointer-events:none}
section{position:relative;z-index:1;min-height:100vh;min-height:100svh;display:none;padding:18px 16px 84px}
section.on{display:block}
/* sudut miring ala armor */
.cut{--k:14px;background:linear-gradient(135deg,var(--cy),var(--blue) 45%,var(--red));padding:1px;clip-path:polygon(var(--k) 0,100% 0,100% calc(100% - var(--k)),calc(100% - var(--k)) 100%,0 100%,0 var(--k))}
.cut>.in{background:var(--panel);clip-path:polygon(var(--k) 0,100% 0,100% calc(100% - var(--k)),calc(100% - var(--k)) 100%,0 100%,0 var(--k));padding:18px}
/* teks glitch */
.gl{position:relative;display:inline-block}
.gl::before,.gl::after{content:attr(data-t);position:absolute;left:0;top:0;width:100%;overflow:hidden}
.gl::before{color:var(--red);transform:translateX(-2px);animation:g1 var(--gd,3.2s) infinite steps(1)}
.gl::after{color:var(--cy);transform:translateX(2px);animation:g2 var(--gd,3.2s) infinite steps(1)}
@keyframes g1{0%,33%,47%,70%,100%{clip-path:inset(0 0 100% 0)}36%{clip-path:inset(10% 0 55% 0)}42%{clip-path:inset(60% 0 8% 0)}74%{clip-path:inset(30% 0 40% 0)}}
@keyframes g2{0%,34%,48%,71%,100%{clip-path:inset(100% 0 0 0)}38%{clip-path:inset(40% 0 30% 0)}44%{clip-path:inset(5% 0 70% 0)}76%{clip-path:inset(65% 0 10% 0)}}
.shake{animation:sh .35s}
@keyframes sh{20%{transform:translateX(-6px)}40%{transform:translateX(6px)}60%{transform:translateX(-4px)}80%{transform:translateX(3px)}}
/* LOADER */
#ld{display:none;align-items:center;justify-content:center;text-align:center}
#ld.on{display:flex}
.mark{display:block;width:92px;height:92px;margin:0 auto 18px;filter:drop-shadow(0 0 14px rgba(25,240,255,.6))}
#ld h1{font-size:28px;font-weight:800;letter-spacing:5px}
.bar{width:min(78vw,300px);height:8px;margin:26px auto 10px;background:#121a2d;clip-path:polygon(6px 0,100% 0,calc(100% - 6px) 100%,0 100%)}
.bar i{display:block;height:100%;width:0;background:linear-gradient(90deg,var(--blue),var(--cy))}
.lt{font-size:13px;letter-spacing:3px;color:var(--cy);min-height:18px}
/* LOGIN */
#lg{display:none;align-items:center;justify-content:center}
#lg.on{display:flex}
#lg .cut{width:min(100%,400px)}
.top{text-align:center;margin:4px 0 20px}
.top .mark{width:64px;height:64px;margin-bottom:10px}
.top small{display:block;color:var(--mut);letter-spacing:3px;font-size:13px}
.top h2{font-size:25px;font-weight:800;letter-spacing:2px;margin-top:4px}
label{display:block;font-size:13px;letter-spacing:2px;color:var(--mut);margin:0 0 6px}
.fd{position:relative;margin-bottom:14px}
.fd svg{position:absolute;left:14px;top:50%;width:19px;height:19px;margin-top:-9.5px;color:var(--cy);fill:none;stroke:currentColor;stroke-width:1.8}
input{width:100%;height:52px;padding:0 48px 0 44px;font:inherit;font-size:17px;color:#fff;background:#080b14;border:1px solid var(--line);border-left:3px solid var(--blue);border-radius:0;clip-path:polygon(0 0,calc(100% - 10px) 0,100% 10px,100% 100%,0 100%)}
input:focus{outline:none;border-color:var(--cy);box-shadow:0 0 0 1px var(--cy),0 0 18px rgba(25,240,255,.25)}
.eye{position:absolute;right:6px;top:50%;margin-top:-20px;width:40px;height:40px;background:none;border:0;color:var(--mut);cursor:pointer}
.eye svg{position:static;margin:0;width:20px;height:20px;color:inherit}
.btn{position:relative;width:100%;height:54px;margin-top:6px;border:0;cursor:pointer;font:inherit;font-family:'Orbitron',sans-serif;font-weight:800;font-size:15px;letter-spacing:4px;color:#fff;background:linear-gradient(90deg,var(--red),#c4132a);clip-path:polygon(12px 0,100% 0,100% calc(100% - 12px),calc(100% - 12px) 100%,0 100%,0 12px);transition:filter .15s}
.btn:hover{filter:brightness(1.15)}
.btn:active{transform:translateY(1px)}
:is(.btn,.eye,.md button,.tabs button,.chip):focus-visible{outline:2px solid var(--yl);outline-offset:2px}
.msg{min-height:20px;margin-top:10px;text-align:center;font-size:14px;color:var(--red)}
.lk{display:flex;justify-content:space-between;margin-top:6px;font-size:14px}
.lk a{color:var(--cy);text-decoration:none}
.cp{text-align:center;color:var(--mut);font-size:12px;margin-top:14px}
/* DASHBOARD */
.hd{display:flex;align-items:center;gap:10px;margin-bottom:14px}
.hd .mark{width:34px;height:34px;margin:0}
.hd b{font-size:17px;letter-spacing:2px}
.hd span{margin-left:auto;font-size:13px;color:var(--mut)}
.sys h3{font-size:15px;letter-spacing:3px;color:var(--cy);font-weight:700;display:flex;justify-content:space-between;align-items:center}
.sys h3 em{font-style:normal;color:var(--mut);font-size:12px;letter-spacing:1px}
.md{display:grid;grid-template-columns:1fr 1fr;gap:6px;margin:12px 0 4px}
.md button{height:42px;border:1px solid var(--line);background:#080b14;color:var(--mut);font:inherit;font-weight:700;font-size:15px;letter-spacing:2px;cursor:pointer;clip-path:polygon(8px 0,100% 0,calc(100% - 8px) 100%,0 100%)}
.md button[aria-pressed=true]{color:#fff;border-color:var(--cy);background:linear-gradient(90deg,rgba(45,107,255,.5),rgba(25,240,255,.25))}
.note{font-size:13px;color:var(--mut);margin:6px 0 12px;min-height:34px}
.g{margin-bottom:12px}
.g div.r{display:flex;justify-content:space-between;align-items:baseline;margin-bottom:5px}
.g b{font-size:14px;letter-spacing:2px;font-weight:700}
.g .v{font-family:'Orbitron',sans-serif;font-size:14px}
.g small{color:var(--mut);font-size:12px}
.cells{display:grid;grid-template-columns:repeat(24,1fr);gap:2px;height:10px}
.cells i{background:#131b30;clip-path:polygon(2px 0,100% 0,calc(100% - 2px) 100%,0 100%)}
.cells i.f{background:var(--c);box-shadow:0 0 6px var(--c)}
.rn{display:flex;gap:8px;margin-top:6px;flex-wrap:wrap}
.chip{padding:5px 12px;font-size:13px;letter-spacing:1px;border:1px solid var(--line);background:#080b14;clip-path:polygon(6px 0,100% 0,calc(100% - 6px) 100%,0 100%)}
.chip b{color:var(--yl)}
.tabs{display:grid;grid-template-columns:1fr 1fr;gap:6px;margin:16px 0}
.tabs button{height:46px;border:1px solid var(--line);background:#080b14;color:var(--mut);font:inherit;font-weight:700;font-size:15px;cursor:pointer;clip-path:polygon(10px 0,100% 0,calc(100% - 10px) 100%,0 100%)}
.tabs button[aria-pressed=true]{color:#fff;border-color:var(--red);background:linear-gradient(90deg,rgba(255,43,61,.45),rgba(255,43,61,.12))}
.sv{display:flex;align-items:center;gap:12px;margin-bottom:10px}
.sv .dot{width:10px;height:10px;background:var(--cy);box-shadow:0 0 8px var(--cy);transform:rotate(45deg);flex:none}
.sv .dot.off{background:#44506b;box-shadow:none}
.sv div{flex:1;min-width:0}
.sv b{display:block;font-size:17px}
.sv small{color:var(--mut);font-size:13px}
.empty{text-align:center;color:var(--mut);margin:26px 0}
.nv{position:fixed;left:0;right:0;top:0;z-index:9;display:flex;align-items:center;gap:2px;padding:calc(6px + env(safe-area-inset-top,0px)) 8px 6px 14px;background:rgba(6,7,12,.94);border-bottom:1px solid var(--line)}
.nv[hidden]{display:none}
.nv .mark{width:30px;height:30px;margin:0 8px 0 0}.nv b{margin-right:auto;font-size:15px;letter-spacing:2px}
.nv button{width:44px;height:42px;display:grid;place-items:center;color:var(--mut);background:none;border:0;border-bottom:2px solid transparent;cursor:pointer}
.nv button svg{width:21px;height:21px}.nv button[aria-current=page]{color:var(--cy);border-bottom-color:var(--cy)}
.nv button:focus-visible{outline:2px solid var(--yl);outline-offset:-2px}
@media (prefers-reduced-motion:reduce){.gl::before,.gl::after{animation:none}}

#ld.run .gl{--gd:1.2s}
#ld.run .gl::before,#ld.run .gl::after{animation-iteration-count:3}
#ld.run .mark{animation:pu 1.2s 3}
@keyframes pu{50%{filter:drop-shadow(0 0 28px rgba(255,43,61,.9))}}
#ld.run .bar i{animation:fl 2.4s linear forwards}
@keyframes fl{to{width:100%}}
.hd .chip{margin-left:10px;color:var(--yl);font:inherit;font-weight:700;cursor:pointer}
.dd{position:relative;margin-bottom:14px}
.ddb{width:100%;height:50px;display:flex;justify-content:space-between;align-items:center;padding:0 16px;background:#0c0f19;border:1px solid var(--cy);color:#fff;font-family:'Orbitron',sans-serif;font-size:14px;letter-spacing:2px;cursor:pointer;clip-path:polygon(10px 0,100% 0,100% 100%,0 100%,0 10px)}
.ddb svg{width:20px;height:20px;transition:transform .2s}.dd.open .ddb svg{transform:rotate(180deg)}
.ddl{position:absolute;left:0;right:0;top:54px;z-index:8;max-height:62vh;overflow:auto;background:#0a0d17;border:1px solid var(--cy);box-shadow:0 12px 30px rgba(0,0,0,.7)}
.ddl button{display:block;width:100%;text-align:left;padding:13px 16px;background:none;border:0;border-left:3px solid transparent;color:var(--text);font:inherit;font-size:16px;cursor:pointer}
.ddl button.on{color:var(--cy);border-left-color:var(--red);background:rgba(25,240,255,.08)}
.ddg{padding:10px 16px 4px;font-size:12px;letter-spacing:2px;color:var(--mut)}
:is(.ddb,.ddl button,.arow,.back):focus-visible{outline:2px solid var(--yl);outline-offset:-2px}
.panel{background:var(--panel);border:1px solid var(--line);border-left:3px solid var(--blue);padding:16px;margin-bottom:12px}
.panel h2{font-family:'Orbitron',sans-serif;font-size:15px;letter-spacing:2px;color:var(--cy)}
.panel p{color:var(--mut);font-size:14px;margin:4px 0 12px}
.fld{width:100%;height:auto;min-height:48px;padding:10px 14px;font:inherit;font-size:16px;color:#fff;background:#080b14;border:1px solid var(--line);border-left:3px solid var(--blue);border-radius:0;margin-bottom:12px;clip-path:none}
textarea.fld{min-height:80px;resize:vertical}
.btn.alt{background:linear-gradient(90deg,var(--blue),#1a4fd0)}.btn.red{background:linear-gradient(90deg,#8b0a1a,#5a0612)}
.pgadd{margin:0 0 12px}.panel .btn{margin-top:10px}
.back{display:flex;align-items:center;gap:4px;background:none;border:0;color:var(--cy);font:inherit;font-weight:700;margin-bottom:12px;cursor:pointer}.back svg{width:18px;height:18px}
.arow{display:flex;align-items:center;gap:12px;padding:14px;margin-bottom:10px;background:var(--panel);border:1px solid var(--line);border-left:3px solid var(--blue);cursor:pointer}
.arow .tx{flex:1;min-width:0}.name{font-size:17px;font-weight:700}.desc{color:var(--mut);font-size:13px;overflow-wrap:anywhere}
.row{display:flex;gap:8px;flex-wrap:wrap}
.bar-st{width:9px;height:9px;transform:rotate(45deg);background:#44506b;flex:none}.arow.run .bar-st{background:var(--cy);box-shadow:0 0 8px var(--cy)}
.arow.skc .sk{height:12px;margin:6px 0;background:#131b30;animation:pl 1s infinite alternate}.sk.l1{width:55%}.sk.l2{width:80%}@keyframes pl{to{opacity:.35}}
.stats{display:grid;grid-template-columns:1fr 1fr;gap:8px;margin-bottom:12px}
.m{padding:10px 12px;background:var(--panel);border:1px solid var(--line);border-left:3px solid var(--a,var(--cy))}
.m small{display:block;color:var(--mut);font-size:13px}.m b{font-family:'Orbitron',sans-serif;font-size:17px}
.stat{display:flex;align-items:center;gap:8px}.dot-s{width:10px;height:10px;transform:rotate(45deg);background:#44506b}.dot-s.run{background:var(--cy)}
.term{height:280px;overflow:auto;padding:10px;background:#04060b;border:1px solid var(--line);font:13px/1.55 ui-monospace,Menlo,Consolas,monospace;color:#b9f4ff;overflow-wrap:anywhere}
.term .ok{color:#4be3a0}.term .w{color:var(--yl)}.term .e{color:var(--red)}.term .b{color:var(--mut)}
.cmd{display:flex;gap:6px;margin-top:10px}.cmd .fld{margin:0}.cmd .btn{width:auto;margin:0;padding:0 16px;height:48px;font-size:12px;letter-spacing:2px}
.chip.on{border-color:var(--cy);color:var(--cy)}
button.chip{color:var(--text);font:inherit;cursor:pointer}
#toast{position:fixed;left:50%;bottom:76px;z-index:20;max-width:90vw;padding:10px 16px;text-align:center;background:#0c0f19;border:1px solid var(--cy);opacity:0;transform:translate(-50%,20px);transition:.25s;pointer-events:none}
#toast.show{opacity:1;transform:translate(-50%,0)}
html.lenis,html.lenis body{height:auto}.lenis.lenis-smooth{scroll-behavior:auto!important}.lenis.lenis-stopped{overflow:hidden}
section{padding-bottom:32px}
#db,#sc,#ac,#ad{padding-top:calc(70px + env(safe-area-inset-top,0px))}
.sv-c .sv{margin-bottom:0}
img.mark{object-fit:contain}
@keyframes shim{to{background-position:-200% 0}}
.sk,.skl{display:block;background:linear-gradient(90deg,#131b30,#1f2a4a,#131b30);background-size:200% 100%;animation:shim 1.1s linear infinite}
.sk{height:12px;margin:8px 0}.cut.skc{margin-bottom:10px}
.skl{height:11px;margin:9px 0}
.skm{height:58px;border:1px solid var(--line);background:linear-gradient(90deg,#0c0f19,#18213a,#0c0f19);background-size:200% 100%;animation:shim 1.1s linear infinite}
body.skel #db .cells i{background:linear-gradient(90deg,#131b30,#1f2a4a,#131b30);background-size:200% 100%;animation:shim 1.1s linear infinite;box-shadow:none}
body.skel #db :is(.v,.g small,.note,#mini){color:transparent!important;background:#131b30;animation:pl .8s infinite alternate}
.sysb{width:100%;display:flex;flex-wrap:wrap;align-items:center;gap:6px 10px;background:none;border:0;color:var(--text);cursor:pointer;text-align:left;padding:0;font:inherit}
.sysb .o{font-size:15px;letter-spacing:3px;color:var(--cy);font-weight:700}
.sysb em{display:none}
.sysb svg{margin-left:auto;width:20px;height:20px;transition:transform .25s}.sysb[aria-expanded=false] svg{transform:rotate(-90deg)}
.mini{order:3;flex-basis:100%;display:flex;flex-wrap:wrap;gap:4px 14px;font-size:14px;color:var(--mut)}.mini b{color:var(--text)}
#sysbody{overflow:hidden;margin-top:10px}
.sysb:focus-visible,.sv-c:focus-visible{outline:2px solid var(--yl);outline-offset:2px}
.sv-c{cursor:pointer}.sv-c:hover .in,.arow:hover{background:#10152a}.arow:hover{border-color:var(--cy)}
.sv .dot:not(.off){animation:pu2 2s infinite}@keyframes pu2{50%{box-shadow:0 0 14px var(--cy)}}
.sh{display:flex;align-items:center;gap:12px;margin-bottom:12px}.sh h2{flex:1;font-size:18px;letter-spacing:1px}
.sdot{width:12px;height:12px;transform:rotate(45deg);background:#44506b}.sdot.run{background:var(--cy);box-shadow:0 0 10px var(--cy)}.sdot.start{background:var(--yl)}
.hs{display:grid;grid-template-columns:repeat(3,1fr);gap:8px}.hs small{display:block;color:var(--mut);font-size:13px}.hs b{font-family:'Orbitron',sans-serif;font-size:15px}
.ctabs{display:flex;gap:6px;margin:14px 0;overflow-x:auto;scrollbar-width:none}.ctabs::-webkit-scrollbar{display:none}
.ctabs button{flex:none;height:40px;padding:0 16px;background:#080b14;border:1px solid var(--line);color:var(--mut);font:inherit;font-weight:700;font-size:15px;cursor:pointer;clip-path:polygon(8px 0,100% 0,calc(100% - 8px) 100%,0 100%)}
.ctabs button.on{color:#fff;border-color:var(--cy);background:linear-gradient(90deg,rgba(45,107,255,.5),rgba(25,240,255,.2))}
.pwr{display:grid;grid-template-columns:repeat(3,1fr);gap:8px;margin-bottom:12px}
.pwr button{height:46px;border:0;color:#fff;font:inherit;font-weight:700;font-size:15px;cursor:pointer;clip-path:polygon(10px 0,100% 0,calc(100% - 10px) 100%,0 100%)}
.pwr .go{background:linear-gradient(90deg,var(--blue),#1a4fd0)}.pwr .rs{background:linear-gradient(90deg,#9a7a00,#6a5400)}.pwr .sp{background:linear-gradient(90deg,#8b0a1a,#5a0612)}
.pwr button:disabled{opacity:.35;cursor:not-allowed}
.tbar{display:flex;align-items:center;gap:6px;padding:8px 10px;background:#0a0e18;border:1px solid var(--line);border-bottom:0;font-size:13px;color:var(--mut)}
.tbar i{width:9px;height:9px;border-radius:50%;background:var(--red)}.tbar i:nth-child(2){background:var(--yl)}.tbar i:nth-child(3){background:var(--cy)}.tbar span{margin-left:6px}
.live{margin-left:auto;width:8px;height:8px;border-radius:50%;background:#44506b}.live.on{background:#4be3a0;animation:blink 1.4s infinite}@keyframes blink{50%{opacity:.25}}
#sterm{height:62vh;min-height:420px}#sterm::after{content:"\258C";color:var(--cy);animation:blink 1s steps(1) infinite}
.cht{position:relative;margin-top:12px;padding:12px;background:var(--panel);border:1px solid var(--line);border-left:3px solid var(--blue)}
.cht h3{font-family:'Orbitron',sans-serif;font-size:13px;letter-spacing:2px}.cht span{position:absolute;right:12px;top:12px;font-family:'Orbitron',sans-serif;font-size:13px;color:var(--cy)}
.cht svg{display:block;width:100%;height:80px;margin-top:8px}
body.u #toad,body.u #t2,body.u .md{display:none}body.u .tabs{grid-template-columns:1fr}
.hd .hb{margin-left:auto;display:flex;gap:6px}.hd .hb .chip{margin-left:0}
.shade{position:fixed;inset:0;z-index:0;background:#000;opacity:var(--dim,0);pointer-events:none}
.bg video,.bg img{position:absolute;inset:0;width:100%;height:100%;object-fit:cover}
#lgv{position:fixed;inset:0;width:100%;height:100%;object-fit:cover;z-index:-1;filter:brightness(.6)}
.cut>.in,.panel,.arow{background-color:rgba(12,15,25,var(--ga,1))}
input:-webkit-autofill{-webkit-box-shadow:0 0 0 60px #080b14 inset!important;-webkit-text-fill-color:#fff!important}
input[type=file].fld{padding:12px 14px}
#lg .cut{background:var(--line);clip-path:none}
#cap{display:flex;justify-content:center;margin-top:10px;overflow:hidden}
#lg .cut>.in{clip-path:none;border-left:3px solid var(--blue)}
#lg input{clip-path:none}
#lg .btn{background:linear-gradient(90deg,var(--yl),var(--red));clip-path:polygon(14px 0,100% 0,100% calc(100% - 14px),calc(100% - 14px) 100%,0 100%,0 14px)}
#lg .cut{border-radius:30px 0 30px 0;overflow:hidden}
#lg .cut>.in{border-radius:29px 0 29px 0}
#lg input{border-radius:16px 0 16px 0}
#lg .btn{clip-path:none;border-radius:18px 0 18px 0}
#lg .c3d.custom{width:136px;height:136px}
#lg .c3d.custom .ring,#lg .c3d.custom .cube{display:none}
#lg .c3d #lgi{width:128px;height:128px;border:2px solid var(--cy);border-radius:30px 0 30px 0;filter:none;box-shadow:0 0 22px rgba(25,240,255,.35)}
input.mr{width:100%;height:28px;padding:0;margin:4px 0 12px;background:none;border:0;clip-path:none;accent-color:var(--cy)}
.seg{display:grid;grid-auto-flow:column;grid-auto-columns:1fr;gap:6px;margin-bottom:12px}
.seg button{height:42px;border:1px solid var(--line);background:#080b14;color:var(--mut);font:inherit;font-weight:700;font-size:15px;cursor:pointer;clip-path:polygon(8px 0,100% 0,calc(100% - 8px) 100%,0 100%)}
.seg button.on{color:#fff;border-color:var(--cy);background:linear-gradient(90deg,rgba(45,107,255,.5),rgba(25,240,255,.2))}
.sw{display:grid;grid-template-columns:repeat(2,1fr);gap:8px}
.swb{height:46px;display:flex;align-items:center;gap:10px;padding:0 12px;border:1px solid var(--line);background:#080b14;color:var(--text);font:inherit;font-size:15px;cursor:pointer}
.swb i{width:18px;height:18px;background:var(--sc);transform:rotate(45deg)}.swb.on{border-color:var(--cy)}
.note{font-size:13px;color:var(--mut);margin:0;min-height:0}
:is(.seg button,.swb):focus-visible{outline:2px solid var(--yl);outline-offset:2px}
.arow button.chip{color:var(--text);font:inherit;cursor:pointer}
a.btn{display:flex;align-items:center;justify-content:center;text-decoration:none}
.nv button[hidden]{display:none}

/* kz-v3 */
.fd>svg{z-index:2;pointer-events:none}
#lg{perspective:900px}
#lg.on .cut:not(.shake){animation:bdrop 1.3s both}
@keyframes bdrop{0%{opacity:0;transform:translateY(-100vh);animation-timing-function:cubic-bezier(.5,0,1,1)}45%{opacity:1;transform:translateY(0);animation-timing-function:cubic-bezier(0,0,.5,1)}62%{transform:translateY(-60px);animation-timing-function:cubic-bezier(.5,0,1,1)}78%{transform:translateY(0);animation-timing-function:cubic-bezier(0,0,.5,1)}88%{transform:translateY(-18px);animation-timing-function:cubic-bezier(.5,0,1,1)}100%{opacity:1;transform:translateY(0)}}
.c3d{position:relative;width:120px;height:120px;margin:0 auto 8px;display:grid;place-items:center;perspective:500px}
.top .c3d .mark{position:relative;width:42px;height:42px;margin:0}
.cube{position:absolute;inset:26px;transform-style:preserve-3d;animation:spin 7s linear infinite}
.cube i{position:absolute;inset:0;border:1px solid var(--cy);background:rgba(25,240,255,.06);box-shadow:inset 0 0 14px rgba(45,107,255,.6)}
.cube i:nth-child(1){transform:translateZ(34px)}.cube i:nth-child(2){transform:rotateY(180deg) translateZ(34px)}
.cube i:nth-child(3){transform:rotateY(90deg) translateZ(34px)}.cube i:nth-child(4){transform:rotateY(-90deg) translateZ(34px)}
.cube i:nth-child(5){transform:rotateX(90deg) translateZ(34px)}.cube i:nth-child(6){transform:rotateX(-90deg) translateZ(34px)}
@keyframes spin{from{transform:rotateX(-20deg) rotateY(0)}to{transform:rotateX(340deg) rotateY(360deg)}}
.ring{position:absolute;inset:4px;border:2px solid transparent;border-top-color:var(--red);border-bottom-color:var(--cy);border-radius:50%;animation:orb 3s linear infinite}
@keyframes orb{from{transform:rotateX(70deg) rotateZ(0)}to{transform:rotateX(70deg) rotateZ(360deg)}}
.side{background:#080b14;border:1px solid var(--line);padding:6px 0}
.side[hidden]{display:none}
.side h4{padding:14px 18px 6px;font-size:13px;letter-spacing:1px;color:var(--mut)}
.side button{display:flex;align-items:center;gap:14px;width:100%;padding:14px 16px;background:none;border:0;border-left:3px solid transparent;color:var(--text);font:inherit;font-size:17px;cursor:pointer;text-align:left}
.side button:hover,.side button:active,.side button:focus-visible{background:#10152a;border-left-color:var(--cy);color:var(--cy);outline:none}
.side svg{width:19px;height:19px;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
@media (prefers-reduced-motion:reduce){.cube,.ring,#lg.on .cut{animation:none!important}}
/* v4: logo tanpa kotak */
.c3d{width:130px;height:130px;margin-bottom:12px}
.ring{inset:-2px}
.top .c3d .mark{width:120px;height:120px}
.c3d.custom .mark{display:none!important}
#lgi{position:relative;width:110px;height:110px;object-fit:cover;filter:drop-shadow(0 0 14px rgba(25,240,255,.6))}
#icp{display:block;box-sizing:border-box;width:128px;height:128px;margin:0 auto 14px;border:2px solid var(--cy);border-radius:30px!important;box-shadow:0 0 22px rgba(25,240,255,.35);background:#080b14}
.swt{display:flex;align-items:center;justify-content:space-between;gap:12px;margin:0;color:var(--text);font-size:15px}
.swt input{appearance:none;flex:none;width:52px;height:28px;padding:0;border-radius:14px;background:#1c2640;border:1px solid var(--line);position:relative;cursor:pointer;clip-path:none}
.swt input::after{content:"";position:absolute;top:3px;left:3px;width:20px;height:20px;border-radius:50%;background:#7f93b8;transition:.2s}
.swt input:checked{background:var(--blue)}.swt input:checked::after{left:27px;background:#fff}
img.mark{pointer-events:none}
.top .c3d img.mark{transform:scale(2.4);animation:logo3d 4s ease-in-out infinite}
@keyframes logo3d{0%,100%{transform:translateY(0) scale(2.4) perspective(500px) rotateY(-28deg)}50%{transform:translateY(-7px) scale(2.5) perspective(500px) rotateY(28deg)}}
#ld img.mark{transform:scale(2.6);margin-bottom:36px}
@media (prefers-reduced-motion:reduce){.top .c3d img.mark{animation:none}}
.term,.term div{color:#ddd}.term div{white-space:pre-wrap}#sterm::after{color:#ddd}
#db,#sc,#ac,#ad{max-width:920px;margin:0 auto}
html.kz-framed{color-scheme:normal}html.kz-framed,html.kz-framed body{background:transparent}
html.kz-framed .bg,html.kz-framed .shade{display:none}
#sterm{height:60dvh;min-height:260px}
@media(max-width:380px){.nv b{font-size:0}.nv button{width:40px}.ctabs button{padding:0 12px}}
@media(min-width:700px){.stats{grid-template-columns:repeat(4,1fr)}}
.panel,.fld,.arow,.m,.cht,.btn,.chip,.cut,.cut>.in,.md button,.seg button,.tabs button,.ctabs button,.pwr button,.ddb,.ddl,.term,.cmd,.cmd input,.cp,#toast,#icp{border-radius:18px 0 18px 0!important;clip-path:none!important}
.panel,.cut,.cut>.in,.cht,.arow,.m,.ddl{overflow:hidden}
#lg .cut,#lg .cut>.in{border-radius:30px 0 30px 0!important}
#u,#p,#otp,#go2,#lg .fd{border-radius:16px 0 16px 0!important;clip-path:none!important}
/* form login: keempat sudut melengkung */
#lg .cut,#lg .cut>.in,#lg .c3d #lgi{border-radius:30px!important}
#lg .fd,#lg .fd input,#u,#p,#otp{border-radius:16px!important}
#lg .btn,#go,#go2{border-radius:18px!important}
#ld.custom .mark{display:none!important}
#ld #ldi{display:block;width:128px;height:128px;margin:0 auto 22px;object-fit:cover;border:2px solid var(--cy);border-radius:30px;box-shadow:0 0 22px rgba(25,240,255,.35);animation:pu 1.2s 3}
/* bagian Icon form login di Theme: semua sudut melengkung */
#icn #icp{border-radius:30px!important}
#icn .fld,#icn .seg button,#icn .chip{border-radius:16px!important}
#icn input[type=file]::file-selector-button{border-radius:12px}
input[type=file].fld{padding:8px 10px;font-size:14px;color:var(--mut);cursor:pointer}
input[type=file]::file-selector-button{margin-right:12px;padding:10px 16px;font:700 12px inherit;letter-spacing:1.5px;text-transform:uppercase;color:#fff;background:linear-gradient(90deg,var(--blue),var(--cy));border:0;border-radius:14px 0 14px 0;cursor:pointer}
input[type=file]:hover::file-selector-button{filter:brightness(1.15)}
#cap,.grecaptcha-badge{visibility:hidden!important;height:0!important;margin:0!important;overflow:hidden}
#amenu{position:fixed;inset:0;z-index:60}
#amenu .ab{position:absolute;inset:0;background:rgba(0,0,0,.55)}
#amenu nav{position:absolute;left:0;bottom:0;width:min(78vw,270px);overflow:auto;background:#0c0f19;border-right:1px solid var(--line);animation:sld .22s ease-out}
@keyframes sld{from{transform:translateX(-100%)}}
#amenu h4{margin:0;padding:20px 20px 8px;font:700 11px 'Orbitron',sans-serif;letter-spacing:2px;color:var(--mut)}
#amenu a{display:flex;align-items:center;gap:14px;padding:14px 20px;color:var(--text);text-decoration:none;border-left:3px solid transparent}
#amenu a svg{flex:none;width:19px;height:19px;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round;color:var(--mut)}
#amenu a.on{background:#10152a;border-left-color:var(--cy);color:var(--cy)}#amenu a.on svg{color:var(--cy)}
#amenu[hidden]{display:none}
.rcn{margin-top:10px;text-align:center;font-size:11px;color:var(--mut)}.rcn a{color:inherit;text-decoration:underline}
</style>
</head>
<body>
<div class="bg"><video id="bgv" muted loop playsinline hidden></video><img id="bgi" alt="" hidden></div>
<div class="shade"></div>

<svg width="0" height="0" style="position:absolute"><defs><symbol id="mk" viewBox="0 0 64 64"><path d="M32 4 58 18v18L32 60 6 36V18z" fill="#0c0f19" stroke="#19f0ff" stroke-width="2.5"/><path d="M16 26h32l-6 10H22z" fill="#ff2b3d"/><path d="M26 41h12l-3 8h-6z" fill="#2d6bff"/><path d="M32 4v10M6 18l10 4M58 18l-10 4" stroke="#19f0ff" stroke-width="2"/></symbol></defs></svg>

<nav class="nv" id="nv" aria-label="Menu utama" hidden>
  <svg class="mark"><use href="#mk"/></svg><b class="o"></b>
  <button type="button" id="n-menu" aria-label="Menu admin" title="Menu admin" aria-expanded="false" hidden><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M4 7h16M4 12h16M4 17h16"/></svg></button>
  <button type="button" id="n-cari" aria-label="Cari" title="Cari"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="11" cy="11" r="7"/><path d="M20 20l-4-4"/></svg></button>
  <button type="button" id="n-server" aria-label="Server" title="Server"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3l9 5-9 5-9-5zM3 12l9 5 9-5M3 16l9 5 9-5"/></svg></button>
  <button type="button" id="n-admin" aria-label="Admin" title="Admin"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3M5 5l2 2M17 17l2 2M19 5l-2 2M7 17l-2 2"/></svg></button>
  <button type="button" id="n-akun" aria-label="Akun" title="Akun"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="8" r="4"/><path d="M4 21c0-4 3.6-7 8-7s8 3 8 7"/></svg></button>
  <button type="button" id="n-out" aria-label="Logout" title="Logout"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M14 4H5v16h9M10 12h11M17 8l4 4-4 4"/></svg></button>
</nav>

<section id="ld" class="on">
  <div>
    <svg class="mark"><use href="#mk"/></svg>
    <h1 class="o gl" data-t="PTERODACTYL">PTERODACTYL</h1>
    <div class="bar"><i id="fl"></i></div>
    <div class="lt" id="lt">SINKRON ENERGON 0%</div>
  </div>
</section>
<script>(function(){try{var c=JSON.parse(localStorage.getItem('kz_ico')||'null');if(!c||!c.src)return;var l=document.getElementById('ld'),i=document.createElement('img');i.id='ldi';i.alt='';i.src=c.src;i.style.objectPosition=c.pos==='default'?'center':c.pos;l.classList.add('custom');l.firstElementChild.insertBefore(i,l.firstElementChild.firstChild)}catch(e){}})();</script>

<section id="lg">
  <video id="lgv" muted loop playsinline hidden></video>
  <div class="cut"><div class="in">
    <div class="top">
      <div class="c3d"><span class="ring"></span><svg class="mark"><use href="#mk"/></svg></div>
      <small>SELAMAT DATANG DI</small>
      <h2 class="o gl" data-t="PTERODACTYL KRUZZY">PTERODACTYL KRUZZY</h2>
    </div>
    <div id="f1"><label for="u">USERNAME ATAU EMAIL</label>
    <div class="fd"><svg viewBox="0 0 24 24"><circle cx="12" cy="8" r="4"/><path d="M4 21c0-4 3.6-7 8-7s8 3 8 7"/></svg><input id="u" type="text" autocomplete="username"></div>
    <label for="p">PASSWORD</label>
    <div class="fd"><svg viewBox="0 0 24 24"><rect x="5" y="11" width="14" height="10"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/></svg><input id="p" type="password" autocomplete="current-password"><button class="eye" id="eye" type="button" aria-label="Lihat password"><svg viewBox="0 0 24 24"><path d="M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/></svg></button></div>
    <button class="btn" id="go" type="button">MASUK</button>
    </div>
    <div id="f2" hidden><label for="otp">KODE VERIFIKASI / KODE PEMULIHAN</label><input class="fld" id="otp" autocomplete="one-time-code"><button class="btn" id="go2" type="button">VERIFIKASI</button></div>
    <div class="msg" id="msg" role="alert"></div>
    <div class="lk"><a href="/auth/password">Lupa password?</a></div><div id="cap"></div>
    <p class="cp">&copy; 2015 - 2026 Pterodactyl Software</p>
  </div></div>
</section>

<section id="db">
  <div class="cut sys"><div class="in">
    <button class="sysb" id="sysb" type="button" aria-expanded="false" aria-controls="sysbody"><span class="o" id="syst">STATUS SISTEM</span><em id="up"></em><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M6 9l6 6 6-6"/></svg><span class="mini" id="mini"></span></button>
    <div id="sysbody" hidden>
    <div class="md" role="group" aria-label="Mode data">
      <button id="mv" type="button" aria-pressed="true">MODE VPS</button>
      <button id="mp" type="button" aria-pressed="false">MODE PANEL</button>
    </div>
    <p class="note" id="nt"></p>
    <div class="g"><div class="r"><b>RAM</b><span class="v" id="rv"></span></div><div class="cells" id="rc" style="--c:var(--cy)"></div><small id="rs"></small></div>
    <div class="g"><div class="r"><b>CPU</b><span class="v" id="cv"></span></div><div class="cells" id="cc" style="--c:var(--red)"></div><small id="cs"></small></div>
    <div class="g"><div class="r"><b>DISK</b><span class="v" id="dv"></span></div><div class="cells" id="dc" style="--c:var(--yl)"></div><small id="ds"></small></div>
    <div class="rn"><span class="chip">Server aktif <b id="sa"></b></span><span class="chip">Node <b id="nn">-</b></span></div>
    </div>
  </div></div>
  <div class="tabs" role="group" aria-label="Daftar server">
    <button id="t1" type="button" aria-pressed="true">Server kamu</button>
    <button id="t2" type="button" aria-pressed="false">Semua server</button>
  </div>
  <input class="fld" id="q" type="search" placeholder="Cari server..." aria-label="Cari server" autocomplete="off" hidden>
  <div id="sl"></div>
  <p class="cp">Pterodactyl&reg; &copy; 2015 - 2026</p>
</section>

<section id="sc">
  <button class="back" id="sback" type="button"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M15 6l-6 6 6 6"/></svg>Semua server</button>
  <div class="cut"><div class="in">
    <div class="sh"><h2 class="o" id="sn"></h2><span class="sdot" id="sst" role="img"></span></div>
    <div class="hs"><div><small>Uptime</small><b id="kup">-</b></div><div><small>CPU</small><b id="kcpu">-</b></div><div><small>Memori</small><b id="kram">-</b></div></div>
  </div></div>
  <div class="ctabs" id="ctabs"><button class="on" type="button">Console</button><button type="button" data-t="files">Files</button><button type="button" data-t="databases">Databases</button><button type="button" data-t="schedules">Schedules</button><button type="button" data-t="users">Users</button><button type="button" data-t="backups">Backups</button><button type="button" data-t="network">Network</button><button type="button" data-t="startup">Startup</button><button type="button" data-t="settings">Settings</button><button type="button" data-t="activity">Activity</button></div>
  <div id="cmain">
    <div class="pwr"><button class="go" id="pst" type="button">Start</button><button class="rs" id="prs" type="button">Restart</button><button class="sp" id="psp" type="button">Stop</button></div>
    <div class="tbar"><i></i><i></i><i></i><span>console.log</span><em class="live" id="live"></em></div>
    <div class="term" id="sterm" data-lenis-prevent role="log" aria-label="Konsol server"></div>
    <div class="cmd"><input class="fld" id="scmd" placeholder="Ketik perintah..." autocomplete="off" autocapitalize="off" spellcheck="false" aria-label="Perintah konsol"><button class="btn" id="ssend" type="button">KIRIM</button></div>
    <div class="stats" id="sstats" style="margin-top:12px"></div>
    <div class="cht"><h3>Beban CPU</h3><span id="vcpu"></span><svg id="gcpu" viewBox="0 0 300 100" preserveAspectRatio="none"></svg></div>
    <div class="cht"><h3>Memori</h3><span id="vram"></span><svg id="gram" viewBox="0 0 300 100" preserveAspectRatio="none"></svg></div>
    <div class="cht"><h3>Jaringan</h3><span id="vnet"></span><svg id="gnet" viewBox="0 0 300 100" preserveAspectRatio="none"></svg></div>
  </div>
  
</section>
<section id="ac">
  <div class="hd"><svg class="mark"><use href="#mk"/></svg><b class="o">AKUN</b></div>
  <div class="ctabs" id="actabs" data-lenis-prevent><button class="on" type="button">Akun</button><button type="button">API</button><button type="button">SSH</button></div>
  <div id="pa">
    <div class="panel"><h2>Ubah email</h2><p>Email dipakai untuk login dan notifikasi panel.</p>
      <label for="a-em">ALAMAT EMAIL</label><input class="fld" id="a-em" type="email" autocomplete="email">
      <label for="a-emp">KONFIRMASI PASSWORD</label><input class="fld" id="a-emp" type="password" autocomplete="current-password">
      <button class="btn" id="b-em" type="button">Perbarui email</button></div>
    <div class="panel"><h2>Ubah password</h2><p>Gunakan minimal 8 karakter.</p>
      <label for="a-pc">PASSWORD SAAT INI</label><input class="fld" id="a-pc" type="password" autocomplete="current-password">
      <label for="a-pn">PASSWORD BARU</label><input class="fld" id="a-pn" type="password" autocomplete="new-password">
      <label for="a-pk">ULANGI PASSWORD BARU</label><input class="fld" id="a-pk" type="password" autocomplete="new-password">
      <button class="btn" id="b-pw" type="button">Perbarui password</button></div>
    <div class="panel"><h2>Verifikasi dua langkah</h2><p>Tambahkan lapisan keamanan dengan kode dari aplikasi autentikator.</p><div id="p2fa"></div></div>
  </div>
  <div id="pb" hidden>
    <div class="panel"><h2>Buat kunci API</h2><p>Kunci API (awalan ptlc_) dipakai untuk mengakses panel lewat program lain.</p>
      <label for="a-ad">DESKRIPSI</label><input class="fld" id="a-ad" placeholder="Contoh: bot monitoring">
      <label for="a-ai">IP YANG DIIZINKAN</label><textarea class="fld" id="a-ai" placeholder="Satu IP per baris. Kosongkan untuk mengizinkan semua."></textarea>
      <button class="btn" id="b-api" type="button">Buat kunci API</button></div>
    <div id="nk"></div>
    <div class="panel"><h2>Kunci API kamu</h2><div id="l-api"></div></div>
  </div>
  <div id="pc2" hidden>
    <div class="panel"><h2>Tambah kunci SSH</h2><p>Kunci SSH dipakai untuk masuk ke server lewat SFTP tanpa password.</p>
      <label for="a-sn">NAMA KUNCI</label><input class="fld" id="a-sn" placeholder="Contoh: laptop kerja">
      <label for="a-sk">KUNCI PUBLIK</label><textarea class="fld" id="a-sk" placeholder="ssh-ed25519 AAAA..."></textarea>
      <button class="btn" id="b-ssh" type="button">Tambah kunci SSH</button></div>
    <div class="panel"><h2>Kunci SSH kamu</h2><div id="l-ssh"></div></div>
  </div>
</section>
<section id="ad">
  <div class="hd"><svg class="mark"><use href="#mk"/></svg><b class="o">ADMINISTRATOR</b></div>
  <div class="side" id="admtabs"></div>
  <div id="adm-body"></div>
</section>
<div id="amenu" hidden></div>
<div id="toast" role="status"></div>
<script src="https://cdnjs.cloudflare.com/ajax/libs/gsap/3.12.5/gsap.min.js"></script>
<script src="app.js?v=__VER__"></script>
<script src="fx.js?v=__VER__"></script>
</body>
</html>
KZ_EOF_APP_HTML
cat > "$D/app.js" <<'KZ_EOF_APP_JS'
/* Kruzzy live: tampilan mockup + data asli Pterodactyl 1.15.3 */
(function(){
'use strict';
var $=function(i){return document.getElementById(i)};
var G=(window.matchMedia&&matchMedia('(prefers-reduced-motion: reduce)').matches)?null:window.gsap;
var LOGO='https://apikruzzy.vercel.app/153d32.png';
var me=null,boot={},servers=[],owned=[],all=[],res={},cur=null,ws=null,wsGen=0,mode='vps',tab='mine',stats=null,confTok='',timers=[],tt,route='';
var STATUS={running:'Berjalan',starting:'Memulai',stopping:'Berhenti...',offline:'Mati',suspended:'Ditangguhkan',installing:'Memasang',unknown:'...'};

function esc(v){return String(v==null?'':v).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;').replace(/"/g,'&quot;')}
function toast(t){var e=$('toast');e.textContent=t;e.classList.add('show');clearTimeout(tt);tt=setTimeout(function(){e.classList.remove('show')},3000)}
function cookie(n){var m=document.cookie.match('(?:^|; )'+n+'=([^;]*)');return m?decodeURIComponent(m[1]):''}
function raw(method,url,body){
  var h={'Accept':'application/json','X-Requested-With':'XMLHttpRequest','X-XSRF-TOKEN':cookie('XSRF-TOKEN')};
  if(body!==undefined)h['Content-Type']='application/json';
  return fetch(url,{method:method,credentials:'same-origin',headers:h,body:body===undefined?undefined:JSON.stringify(body)}).then(function(r){
    return r.text().then(function(t){
      var j={};try{j=t?JSON.parse(t):{}}catch(e){}
      if(!r.ok){var er=new Error((j.errors&&j.errors[0]&&j.errors[0].detail)||j.message||('Gagal ('+r.status+')'));er.status=r.status;er.code=j.errors&&j.errors[0]&&j.errors[0].code;throw er}
      return j;
    });
  });
}
function api(m,u,b){
  return raw(m,'/api/client'+u,b).catch(function(e){
    if(e.status===401){me=null;go('#/login')}
    else if(e.code==='TwoFactorAuthRequiredException'){toast('Aktifkan verifikasi dua langkah dulu.');go('#/account')}
    throw e;
  });
}
function fail(e){toast(e.message||'Terjadi kesalahan.')}
function size(b){if(b>=1073741824)return (b/1073741824).toFixed(1).replace('.0','')+' GB';if(b>=1048576)return Math.round(b/1048576)+' MB';return Math.round(b/1024)+' KB'}
function upt(ms){var m=Math.floor(ms/60000),h=Math.floor(m/60),d=Math.floor(h/24);return d?d+'h '+(h%24)+'j':h?h+'j '+(m%60)+'m':m+'m'}
function every(fn,ms){timers.push(setInterval(fn,ms))}

/* ---------- navigasi ---------- */
function go(h){if(location.hash===h)render();else location.hash=h}
function section(id){
  ['ld','lg','db','sc','ac','ad'].forEach(function(s){$(s).classList.toggle('on',s===id)});
  $('nv').hidden=id==='ld'||id==='lg';
  $('n-menu').hidden=id!=='ad';$('amenu').hidden=true;$('n-menu').setAttribute('aria-expanded','false');
  var on={db:'n-server',sc:'n-server',ac:'n-akun',ad:'n-admin'}[id];
  ['n-cari','n-server','n-admin','n-akun'].forEach(function(n){if(n===on)$(n).setAttribute('aria-current','page');else $(n).removeAttribute('aria-current')});
  window.scrollTo(0,0);
  if(G)G.fromTo('#'+id,{opacity:0,y:14},{opacity:1,y:0,duration:.35,clearProps:'opacity,transform'});
}
function render(){
  var p=(location.hash||'#/').slice(2).split('/');route=p[0];
  timers.forEach(clearInterval);timers=[];closeWs();
  if(!me){if(route!=='login'){location.hash='#/login';return}section('lg');return}
  if(route==='login'){location.hash='#/';return}
  if(route==='server'&&p[1]){openServer(p[1])}
  else if(route==='account'){section('ac');acTab(0);loadAccount()}
  else if(route==='admin'&&me.root_admin){if(p[1]==='theme'){section('ad');adTab('theme')}else location.replace('/admin')}
  else{section('db');$('q').hidden=route!=='search';$('q').value='';loadDash().then(function(){if(route==='search')$('q').focus()})}
}
window.addEventListener('hashchange',render);

/* ---------- login ---------- */
function shake(t){$('msg').textContent=t;var c=document.querySelector('#lg .cut');c.classList.remove('shake');void c.offsetWidth;c.classList.add('shake')}
function loggedIn(){sessionStorage.removeItem('kz_seen');sessionStorage.setItem('kz_login','1');location.replace(location.pathname+'#/');location.reload()}
var capTok='',capId=null,capT;
var btT;
function tombol(t,kunci){clearTimeout(btT);var g=$('go');g.textContent=t;g.disabled=!!kunci}
function gagal(t){tombol('GAGAL',false);btT=setTimeout(function(){tombol('MASUK',false)},1500);shake(t)}
function capGagal(t){clearTimeout(capT);gagal(t)}
function captcha(){
  tombol('PROSES...',true);$('msg').textContent='';
  capT=setTimeout(function(){capGagal('Captcha tidak merespons. Cek reCAPTCHA di panel.')},60000);
  function run(){grecaptcha.ready(function(){try{
    if(capId===null)capId=grecaptcha.render('cap',{sitekey:boot.sitekey,size:'invisible',badge:'inline',
      callback:function(t){clearTimeout(capT);capTok=t;doLogin()},
      'error-callback':function(){capGagal('Captcha error. Cek site key dan domain reCAPTCHA.')}});
    else grecaptcha.reset(capId);
    grecaptcha.execute(capId)}catch(e){capGagal('Captcha gagal: '+e.message)}})}
  if(window.grecaptcha)return run();
  var c=document.createElement('script');c.src='https://www.google.com/recaptcha/api.js?render=explicit';c.onload=run;
  c.onerror=function(){capGagal('reCAPTCHA diblokir atau gagal dimuat.')};document.head.appendChild(c);
}
function doLogin(){
  var u=$('u').value.trim(),p=$('p').value;$('msg').textContent='';
  if(!u||!p){shake('Isi username/email dan password.');return}
  if(boot.recaptcha&&!capTok){captcha();return}
  tombol('PROSES...',true);
  raw('GET','/sanctum/csrf-cookie').then(function(){return raw('POST','/auth/login',{user:u,password:p,'g-recaptcha-response':capTok})}).then(function(j){
    if(j.data.complete){tombol('BERHASIL',true);setTimeout(loggedIn,800);return}
    tombol('MASUK',false);
    confTok=j.data.confirmation_token;$('f1').hidden=true;$('f2').hidden=false;$('otp').focus();
  }).catch(function(e){gagal(e.message)}).then(function(){capTok=''});
}
function doOtp(){
  var v=$('otp').value.trim(),b={confirmation_token:confTok};
  if(/^\d{6}$/.test(v))b.authentication_code=v;else b.recovery_token=v;
  raw('POST','/auth/login/checkpoint',b).then(loggedIn).catch(function(e){shake(e.message)});
}
$('go').onclick=doLogin;$('go2').onclick=doOtp;
$('lg').addEventListener('keydown',function(e){if(e.key==='Enter'){if($('f2').hidden)doLogin();else doOtp()}});
$('eye').onclick=function(){$('p').type=$('p').type==='password'?'text':'password'};

/* ---------- daftar server ---------- */
function fetchServers(q){
  var out=[];
  function page(n){return api('GET','?page='+n+'&per_page=100'+(q?'&type='+q:'')).then(function(j){
    out=out.concat(j.data.map(function(x){return x.attributes}));
    var pg=j.meta.pagination;return pg.current_page<pg.total_pages?page(n+1):out;
  })}
  return page(1);
}
function stateOf(s){if(s.status==='suspended'||s.is_suspended)return 'suspended';if(s.status==='installing')return 'installing';var r=res[s.identifier];return r?r.current_state:'unknown'}
function loadRes(list){
  var q=list.filter(function(s){return !s.status&&!s.is_suspended});
  var at=location.hash;
  function next(){var s=location.hash===at&&q.shift();if(!s)return Promise.resolve();return api('GET','/servers/'+s.identifier+'/resources').then(function(j){res[s.identifier]=j.attributes}).catch(function(){}).then(next)}
  return Promise.all([next(),next()]);
}
function loadDash(){
  if(!servers.length)$('sl').innerHTML='<div class="cut skc"><div class="in" style="padding:14px"><i class="sk" style="width:50%"></i><i class="sk" style="width:80%"></i></div></div>';
  var jobs=[fetchServers('').then(function(l){owned=l})];
  if(me.root_admin){jobs.push(fetchServers('admin-all').then(function(l){all=l}));jobs.push(loadStats())}
  return Promise.all(jobs).then(function(){
    var mine={};owned.forEach(function(s){mine[s.uuid]=1});
    all.forEach(function(s){if(s.server_owner)mine[s.uuid]=1});
    servers=me.root_admin?all.concat(owned.filter(function(s){return !all.some(function(a){return a.uuid===s.uuid})})):owned;
    servers.forEach(function(s){s.mine=!!mine[s.uuid]});
    list();draw();
    var poll=function(){loadRes(servers).then(function(){if(route===''||route==='search'){list();draw()}})};
    poll();every(poll,60000);
    if(me.root_admin)every(function(){loadStats().then(draw)},5000);
  }).catch(function(e){$('sl').innerHTML='<div class="empty">'+esc(e.message)+'</div>'});
}
function loadStats(){return raw('GET','/kruzzy/stats').then(function(j){stats=j}).catch(function(){stats=null})}
function shown(){return me.root_admin&&tab==='all'?servers:servers.filter(function(s){return s.mine})}
function list(){
  var q=$('q').value.trim().toLowerCase(),rows=shown();
  if(q)rows=rows.filter(function(s){return (s.name+' '+(s.description||'')).toLowerCase().indexOf(q)>-1});
  $('t1').textContent='Server kamu ('+servers.filter(function(s){return s.mine}).length+')';
  $('t2').textContent='Semua server ('+servers.length+')';
  $('sl').innerHTML=rows.map(function(s){var st=stateOf(s);return '<div class="cut sv-c" role="button" tabindex="0" data-id="'+esc(s.identifier)+'" style="margin-bottom:10px"><div class="in sv" style="padding:14px"><span class="dot'+(st==='running'?'':' off')+'"></span><div><b>'+esc(s.name)+'</b><small>'+esc(s.description||s.node||'')+'</small></div><small>'+esc(STATUS[st]||st)+'</small></div></div>'}).join('')||'<div class="empty">'+(q?'Server tidak ditemukan.':'Belum ada server.')+'</div>';
}
function cells(id,p){var h='',f=Math.round(Math.min(100,p||0)/100*24);for(var i=0;i<24;i++)h+='<i'+(i<f?' class="f"':'')+'></i>';$(id).innerHTML=h}
function panelTotals(){
  var t={ram:0,ramMax:0,cpu:0,cpuMax:0,dsk:0,dskMax:0};
  shown().forEach(function(s){var r=res[s.identifier]&&res[s.identifier].resources,l=s.limits;
    t.ramMax+=l.memory*1048576;t.dskMax+=l.disk*1048576;t.cpuMax+=l.cpu;
    if(r){t.ram+=r.memory_bytes;t.dsk+=r.disk_bytes;t.cpu+=r.cpu_absolute}});
  return t;
}
function draw(){
  var admin=me.root_admin,vps=admin&&mode==='vps'&&stats,m;
  document.body.classList.toggle('u',!admin);
  $('syst').textContent=admin?'STATUS SISTEM':'STATUS SERVERMU';
  $('mv').setAttribute('aria-pressed',mode==='vps');$('mp').setAttribute('aria-pressed',mode!=='vps');
  if(vps){m={ram:stats.ram_used,ramMax:stats.ram_total,cpuP:stats.cpu,dsk:stats.disk_used,dskMax:stats.disk_total,rs:'dari RAM VPS',cs:'rata-rata '+(stats.cores||'?')+' core VPS',ds:'dari disk VPS'};
    $('nt').textContent='Angka dari VPS tempat panel berjalan: RAM, CPU, dan disk.';$('up').textContent=stats.uptime?'uptime '+upt(stats.uptime*1000):''}
  else{var t=panelTotals();m={ram:t.ram,ramMax:t.ramMax,cpuP:t.cpuMax?t.cpu/t.cpuMax*100:null,cpuRaw:t.cpu,dsk:t.dsk,dskMax:t.dskMax,rs:'dari total batas RAM server',cs:t.cpuMax?'dari total batas CPU server':'tanpa batas CPU',ds:'dari total batas disk server'};
    $('nt').textContent='Angka dari panel: pemakaian server dibanding total alokasinya.';$('up').textContent=''}
  var pr=m.ramMax?m.ram/m.ramMax*100:0,pd=m.dskMax?m.dsk/m.dskMax*100:0,pc=m.cpuP;
  $('rv').textContent=size(m.ram||0)+' / '+(m.ramMax?size(m.ramMax):'∞');$('rs').textContent=m.rs;cells('rc',pr);
  var cv=pc==null?Math.round(m.cpuRaw||0)+'%':Math.round(pc)+'%';
  $('cv').textContent=cv;$('cs').textContent=m.cs;cells('cc',pc);
  $('dv').textContent=size(m.dsk||0)+' / '+(m.dskMax?size(m.dskMax):'∞');$('ds').textContent=m.ds;cells('dc',pd);
  var ss=shown();$('sa').textContent=ss.filter(function(s){return stateOf(s)==='running'}).length+'/'+ss.length;
  $('nn').parentNode.hidden=!(admin&&stats);if(stats)$('nn').textContent=stats.nodes;
  $('mini').innerHTML='<span>RAM <b>'+Math.round(pr)+'%</b></span><span>CPU <b>'+cv+'</b></span><span>Disk <b>'+Math.round(pd)+'%</b></span>'+($('up').textContent?'<span>Uptime <b>'+$('up').textContent.replace('uptime ','')+'</b></span>':'');
}
$('mv').onclick=function(){mode='vps';draw()};$('mp').onclick=function(){mode='pnl';draw()};
$('t1').onclick=$('t2').onclick=function(){tab=this.id==='t2'?'all':'mine';$('t1').setAttribute('aria-pressed',tab==='mine');$('t2').setAttribute('aria-pressed',tab==='all');list();draw()};
$('q').oninput=list;
function openCard(e){var c=e.target.closest('[data-id]');if(c)go('#/server/'+c.getAttribute('data-id'))}
$('sl').onclick=openCard;$('sl').onkeydown=function(e){if(e.key==='Enter')openCard(e)};
$('sysb').onclick=function(){var o=this.getAttribute('aria-expanded')==='true';this.setAttribute('aria-expanded',!o);$('sysbody').hidden=o};

/* ---------- konsol server ---------- */
var live={state:'offline',h:{cpu:[],ram:[],net:[]},st:null,rx:null,t:0,perms:[]};
function closeWs(){wsGen++;if(ws){ws.onclose=null;ws.close();ws=null}$('live').className='live'}
/* warna konsol sama seperti bawaan Pterodactyl */
var ANSI=['#000000','#E54B4B','#9ECE58','#FAED70','#396FE2','#BB80B3','#2DDAFD','#d0d0d0','rgba(255,255,255,.2)','#FF5370','#C3E88D','#FFCB6B','#82AAFF','#C792EA','#89DDFF','#ffffff'];
function c256(n){if(n<16)return ANSI[n];if(n>231){var g=8+(n-232)*10;return 'rgb('+g+','+g+','+g+')'}n-=16;return 'rgb('+[n/36|0,(n/6|0)%6,n%6].map(function(x){return x?55+x*40:0}).join(',')+')'}
function paint(el,t){
  var st={},parts=t.split(/\x1b\[([0-9;]*)m/);
  for(var i=0;i<parts.length;i++){
    if(i%2){
      var c=parts[i].split(';').map(Number);
      for(var k=0;k<c.length;k++){var n=c[k];
        if(n===0)st={};else if(n===1)st.b=1;else if(n===22)st.b=0;else if(n===4)st.u=1;else if(n===24)st.u=0;
        else if(n>=30&&n<=37)st.f=ANSI[n-30];else if(n>=90&&n<=97)st.f=ANSI[n-82];else if(n===39)st.f='';
        else if(n>=40&&n<=47)st.g=ANSI[n-40];else if(n>=100&&n<=107)st.g=ANSI[n-92];else if(n===49)st.g='';
        else if(n===38||n===48){var key=n===38?'f':'g';
          if(c[k+1]===5){st[key]=c256(c[k+2]||0);k+=2}else if(c[k+1]===2){st[key]='rgb('+[c[k+2]|0,c[k+3]|0,c[k+4]|0]+')';k+=4}}
      }
    }else if(parts[i]){
      var s=document.createElement('span');s.textContent=parts[i];
      if(st.f)s.style.color=st.f;if(st.g)s.style.backgroundColor=st.g;if(st.b)s.style.fontWeight='bold';if(st.u)s.style.textDecoration='underline';
      el.appendChild(s);
    }
  }
}
function addLn(text){
  var t=String(text).replace(/\x1b\[[0-9;?]*[A-LN-Za-ln-z]/g,'').replace(/[\r\n]+$/,'');
  if(/\[(Pterodactyl|Kruzzy) Daemon\]/i.test(t.replace(/\x1b\[[0-9;]*m/g,'')))return;
  t=t.replace(/^container@pterodactyl~\s*/,'');
  var w=$('sterm'),near=w.scrollHeight-w.scrollTop-w.clientHeight<60,d=document.createElement('div');
  if(w.querySelector('.skl'))w.innerHTML='';
  paint(d,t);w.appendChild(d);while(w.children.length>400)w.removeChild(w.firstChild);if(near)w.scrollTop=w.scrollHeight;
}
function can(p){return live.perms.indexOf('*')>-1||live.perms.indexOf(p)>-1}
function setState(s){
  live.state=s;var e=$('sst');e.className='sdot '+(s==='running'?'run':s==='offline'?'':'start');e.setAttribute('aria-label',STATUS[s]||s);
  $('pst').disabled=s!=='offline'||!can('control.start');$('prs').disabled=s==='offline'||!can('control.restart');
  $('psp').disabled=s==='offline'||!can('control.stop');$('psp').textContent=s==='stopping'?'Kill':'Stop';
  if(s==='offline'){$('kup').textContent=$('kcpu').textContent=$('kram').textContent='-'}
}
function area(a,max,col){var n=a.length,p=a.map(function(v,i){return (i/(n-1||1)*300).toFixed(1)+','+(96-Math.min(v/(max||1),1)*90).toFixed(1)}).join(' ');return '<polygon points="0,100 '+p+' 300,100" fill="'+col+'" opacity=".16"/><polyline points="'+p+'" fill="none" stroke="'+col+'" stroke-width="1.8" vector-effect="non-scaling-stroke"/>'}
function box(l,v,lim,c){return '<div class="m" style="--a:'+c+'"><small>'+l+'</small><b>'+esc(v)+(lim?'<span class="lim"> / '+esc(lim)+'</span>':'')+'</b></div>'}
function onStats(x){
  var L=cur.limits,now=Date.now(),rx=x.network?x.network.rx_bytes+x.network.tx_bytes:0;
  var net=live.rx==null?0:Math.max(0,(rx-live.rx)/((now-live.t)/1000||1)/1024);live.rx=rx;live.t=now;
  var h=live.h;h.cpu.push(x.cpu_absolute);h.ram.push(x.memory_bytes);h.net.push(net);
  ['cpu','ram','net'].forEach(function(k){while(h[k].length>30)h[k].shift()});
  var run=live.state!=='offline',mx=L.memory?L.memory*1048576:x.memory_limit_bytes;
  $('kup').textContent=run?upt(x.uptime||0):'-';$('kcpu').textContent=run?Math.round(x.cpu_absolute)+'%':'-';$('kram').textContent=run?size(x.memory_bytes):'-';
  $('sstats').innerHTML=box('Memori',size(x.memory_bytes),L.memory?size(L.memory*1048576):'∞','#19f0ff')+box('CPU',Math.round(x.cpu_absolute)+'%',L.cpu?L.cpu+'%':'∞','#ff2b3d')+box('Disk',size(x.disk_bytes),L.disk?size(L.disk*1048576):'∞','#ffd21f')+box('Jaringan',run?net.toFixed(1)+' KB/s':'-','','#2d6bff');
  $('gcpu').innerHTML=area(h.cpu,L.cpu||Math.max(100,Math.max.apply(null,h.cpu)),'#ff2b3d');$('vcpu').textContent=Math.round(x.cpu_absolute)+'%';
  $('gram').innerHTML=area(h.ram,mx||Math.max.apply(null,h.ram),'#19f0ff');$('vram').textContent=size(x.memory_bytes);
  $('gnet').innerHTML=area(h.net,Math.max(50,Math.max.apply(null,h.net)),'#ffd21f');$('vnet').textContent=net.toFixed(1)+' KB/s';
}
function connect(id,gen,wait){
  api('GET','/servers/'+id+'/websocket').then(function(j){
    if(gen!==wsGen)return;
    var s=new WebSocket(j.data.socket);ws=s;
    var send=function(ev,args){if(s.readyState===1)s.send(JSON.stringify({event:ev,args:args||[null]}))};
    var reauth=function(){api('GET','/servers/'+id+'/websocket').then(function(n){send('auth',[n.data.token])}).catch(function(){})};
    var authed=false;
    s.onopen=function(){send('auth',[j.data.token])};
    s.onmessage=function(m){
      if(gen!==wsGen)return;
      var d=JSON.parse(m.data),a=(d.args||[])[0];
      if(d.event==='auth success'){$('live').className='live on';if(!authed){authed=true;$('sterm').innerHTML='';send('send logs');send('send stats')}}
      else if(d.event==='console output'||d.event==='install output'||d.event==='transfer logs')addLn(a);
      else if(d.event==='status'){setState(a)}
      else if(d.event==='stats'){var x=JSON.parse(a);if(x.state!==live.state)setState(x.state);onStats(x)}
      else if(d.event==='token expiring'||d.event==='token expired')reauth();
      else if(d.event==='jwt error')addLn('Sesi konsol bermasalah: '+a,'e');
    };
    s.onclose=function(){if(gen!==wsGen)return;$('live').className='live';authed=false;setTimeout(function(){if(gen===wsGen)connect(id,gen,Math.min(wait*2,30000))},wait)};
  }).catch(function(e){if(gen!==wsGen)return;
    if(e.status===429)setTimeout(function(){if(gen===wsGen)connect(id,gen,wait)},30000);
    else{$('sterm').innerHTML='';addLn(e.message)}});
}
function openServer(id){
  section('sc');var gen=wsGen;
  live={state:'offline',h:{cpu:[],ram:[],net:[]},rx:null,t:0,perms:[]};
  $('sn').textContent='...';$('sterm').innerHTML='<i class="skl" style="width:70%"></i><i class="skl" style="width:45%"></i><i class="skl" style="width:85%"></i>';
  $('sstats').innerHTML='';['gcpu','gram','gnet','vcpu','vram','vnet'].forEach(function(i){$(i).innerHTML=''});setState('offline');
  api('GET','/servers/'+id).then(function(j){
    if(gen!==wsGen)return;
    cur=j.attributes;live.perms=j.meta.is_server_owner?['*']:j.meta.user_permissions;if(me.root_admin)live.perms=['*'];
    $('sn').textContent=cur.name;$('scmd').disabled=$('ssend').disabled=!can('control.console');setState('offline');
    if(cur.status||cur.is_suspended){$('sterm').innerHTML='';addLn('Server sedang '+(STATUS[stateOf(cur)]||cur.status)+', konsol tidak tersedia.','w');return}
    connect(cur.identifier,gen,2000);
  }).catch(function(e){$('sterm').innerHTML='';addLn(e.message,'e')});
}
function power(sig){if(!cur)return;api('POST','/servers/'+cur.identifier+'/power',{signal:sig}).catch(fail)}
$('pst').onclick=function(){power('start')};$('prs').onclick=function(){power('restart')};
$('psp').onclick=function(){if(live.state==='stopping'){if(confirm('Paksa matikan server? Data bisa rusak.'))power('kill')}else power('stop')};
function sendC(){var v=$('scmd').value;if(!v.trim()||!ws||ws.readyState!==1)return;ws.send(JSON.stringify({event:'send command',args:[v]}));$('scmd').value=''}
$('ssend').onclick=sendC;$('scmd').onkeydown=function(e){if(e.key==='Enter')sendC()};
$('ctabs').onclick=function(e){var b=e.target.closest('[data-t]');if(b&&cur)location.href='/server/'+cur.identifier+'/'+b.getAttribute('data-t')+'?asli'};
$('sback').onclick=function(){go('#/')};

/* ---------- akun ---------- */
function acTab(i){[].forEach.call(document.querySelectorAll('#actabs button'),function(b,k){b.classList.toggle('on',k===i)});['pa','pb','pc2'].forEach(function(id,k){$(id).hidden=k!==i});$('nk').innerHTML=''}
[].forEach.call(document.querySelectorAll('#actabs button'),function(b,i){b.onclick=function(){acTab(i)}});
function loadAccount(){
  api('GET','/account').then(function(j){$('a-em').value=j.attributes.email;r2fa()}).catch(function(){r2fa()});
  loadKeys();loadSsh();
}
$('b-em').onclick=function(){api('PUT','/account/email',{email:$('a-em').value.trim(),password:$('a-emp').value}).then(function(){$('a-emp').value='';toast('Email diperbarui.')}).catch(fail)};
$('b-pw').onclick=function(){var n=$('a-pn').value;
  if(n.length<8){toast('Password baru minimal 8 karakter.');return}
  if(n!==$('a-pk').value){toast('Ulangi password tidak sama.');return}
  api('PUT','/account/password',{current_password:$('a-pc').value,password:n,password_confirmation:$('a-pk').value}).then(function(){['a-pc','a-pn','a-pk'].forEach(function(i){$(i).value=''});toast('Password diperbarui.')}).catch(fail)};
function r2fa(setup){
  var on=me.use_totp,h='<div class="stat"><span class="dot-s'+(on?' run':'')+'"></span><span>'+(on?'Aktif':'Belum aktif')+'</span></div>';
  if(on)h+='<label for="a-tp" style="margin-top:12px">PASSWORD</label><input class="fld" id="a-tp" type="password" autocomplete="current-password"><button class="btn red" id="b2" type="button">Nonaktifkan</button>';
  else if(setup)h+='<p style="margin-top:12px">Masukkan kunci ini ke aplikasi autentikator, atau <a style="color:var(--cy)" href="'+esc(setup.image_url_data)+'">buka langsung di aplikasi</a>.</p><input class="fld" readonly value="'+esc(setup.secret)+'" aria-label="Kunci rahasia"><label for="a-tc">KODE 6 DIGIT</label><input class="fld" id="a-tc" inputmode="numeric" maxlength="6"><label for="a-tp">PASSWORD</label><input class="fld" id="a-tp" type="password" autocomplete="current-password"><button class="btn" id="b2" type="button">Konfirmasi</button>';
  else h+='<button class="btn alt" id="b2" type="button">Aktifkan verifikasi dua langkah</button>';
  $('p2fa').innerHTML=h;
  $('b2').onclick=function(){
    if(on)api('POST','/account/two-factor/disable',{password:$('a-tp').value}).then(function(){me.use_totp=false;r2fa();toast('Dinonaktifkan.')}).catch(fail);
    else if(!setup)api('GET','/account/two-factor').then(function(j){r2fa(j.data)}).catch(fail);
    else api('POST','/account/two-factor',{code:$('a-tc').value,password:$('a-tp').value}).then(function(j){me.use_totp=true;r2fa();
      $('p2fa').insertAdjacentHTML('beforeend','<p style="margin-top:12px">Simpan kode pemulihan ini. Tidak ditampilkan lagi.</p><textarea class="fld" readonly rows="10">'+esc(j.attributes.tokens.join('\n'))+'</textarea>')}).catch(fail);
  };
}
function rows(el,items,empty,del){
  $(el).innerHTML=items.map(function(k,i){return '<div class="arow"><div class="tx"><div class="name">'+esc(k.n)+'</div><div class="desc">'+esc(k.d)+'</div></div><button class="chip" data-del="'+i+'" type="button">Hapus</button></div>'}).join('')||'<div class="empty">'+empty+'</div>';
  $(el).onclick=function(e){var b=e.target.closest('[data-del]');if(b&&confirm('Hapus kunci ini?'))del(items[+b.getAttribute('data-del')])};
}
function loadKeys(){api('GET','/account/api-keys').then(function(j){rows('l-api',j.data.map(function(x){var a=x.attributes;return {n:a.identifier,d:a.description,id:a.identifier}}),'Belum ada kunci API.',function(k){api('DELETE','/account/api-keys/'+k.id).then(loadKeys).catch(fail)})}).catch(fail)}
function loadSsh(){api('GET','/account/ssh-keys').then(function(j){rows('l-ssh',j.data.map(function(x){var a=x.attributes;return {n:a.name,d:a.fingerprint}}),'Belum ada kunci SSH.',function(k){api('POST','/account/ssh-keys/remove',{fingerprint:k.d}).then(loadSsh).catch(fail)})}).catch(fail)}
$('b-api').onclick=function(){
  api('POST','/account/api-keys',{description:$('a-ad').value.trim(),allowed_ips:$('a-ai').value.split(/\s+/).filter(Boolean)}).then(function(j){
    var tk=j.attributes.identifier+j.meta.secret_token;
    $('nk').innerHTML='<div class="panel"><h2>Kunci API baru</h2><p>Salin sekarang. Kunci ini tidak ditampilkan lagi.</p><input class="fld" id="a-tk" readonly value="'+esc(tk)+'"><button class="btn alt" id="b-cp" type="button">Salin kunci</button></div>';
    $('b-cp').onclick=function(){$('a-tk').select();if(navigator.clipboard)navigator.clipboard.writeText(tk).then(function(){toast('Kunci disalin.')})};
    $('a-ad').value='';$('a-ai').value='';loadKeys();
  }).catch(fail)};
$('b-ssh').onclick=function(){api('POST','/account/ssh-keys',{name:$('a-sn').value.trim(),public_key:$('a-sk').value.trim()}).then(function(){$('a-sn').value='';$('a-sk').value='';loadSsh();toast('Kunci SSH ditambahkan.')}).catch(fail)};

/* ---------- admin ---------- */
var ADM=[
 ['BASIC ADMINISTRATION',[['/admin/settings','Settings','M14 7a4 4 0 0 0 5 5l-9 9-4-4 9-9z'],['/admin/api','Application API','M8 8l-5 4 5 4M16 8l5 4-5 4'],['theme','Theme','M12 3a9 9 0 1 0 0 18c3 0 0-4 3-5s6 1 6-4-4-9-9-9zM8 10h.01M12 7h.01M16 10h.01']]],
 ['MANAGEMENT',[['/admin/databases','Databases','M4 6c0-4 16-4 16 0s-16 4-16 0v12c0 4 16 4 16 0V6M4 12c0 4 16 4 16 0'],['/admin/locations','Locations','M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM3 12h18M12 3c-4 5-4 13 0 18 4-5 4-13 0-18'],['/admin/nodes','Nodes','M9 3h6v5H9zM3 16h6v5H3zM15 16h6v5h-6zM12 8v4M6 16v-4h12v4'],['/admin/servers','Servers','M3 4h18v6H3zM3 14h18v6H3zM7 7h.01M7 17h.01'],['/admin/users','Users','M9 11a4 4 0 1 0 0-8 4 4 0 0 0 0 8zM2 21c0-8 14-8 14 0M16 4a4 4 0 0 1 0 7M18 14c3 1 4 3 4 7']]],
 ['SERVICE MANAGEMENT',[['/admin/mounts','Mounts','M4 20L16 8M14 4v2M20 10h-2M19 5l-1 1'],['/admin/nests','Nests','M3 3h7v7H3zM14 3h7v7h-7zM3 14h7v7H3zM14 14h7v7h-7z']]]];
$('admtabs').innerHTML=ADM.map(function(g){return '<h4>'+g[0]+'</h4>'+g[1].map(function(a){return '<button type="button" data-k="'+a[0]+'"><svg viewBox="0 0 24 24"><path d="'+a[2]+'"/></svg>'+a[1]+'</button>'}).join('')}).join('');
$('amenu').innerHTML='<div class="ab"></div><nav>'+ADM.map(function(g,gi){return '<h4>'+g[0]+'</h4>'+(gi?'':'<a href="/admin"><svg viewBox="0 0 24 24"><path d="M3 11l9-8 9 8v10H3z"/></svg>Overview</a>')+g[1].map(function(a){return '<a href="'+(a[0]==='theme'?'#/admin/theme':a[0])+'"'+(a[0]==='theme'?' class="on"':'')+'><svg viewBox="0 0 24 24"><path d="'+a[2]+'"/></svg>'+a[1]+'</a>'}).join('')}).join('')+'</nav>';
$('amenu').onclick=function(e){if(e.target.closest('.ab')||e.target.closest('a[href^="#"]')){e.preventDefault();this.hidden=true;$('n-menu').setAttribute('aria-expanded','false')}};
$('admtabs').onclick=function(e){var b=e.target.closest('[data-k]');if(!b)return;var k=b.getAttribute('data-k');if(k.charAt(0)==='/')location.href=k;else adTab(k)};
function adTab(k){
  var t=k==='theme';$('admtabs').hidden=t;$('adm-body').innerHTML='';
  if(!t)return;
  themeView();
}

/* ---------- tema ---------- */
var TH={pal:0,mode:'none',url:'',mus:'',ico:'',pos:'default',own:0,dim:45,ga:100,snd:0,vol:60,lgl:'',lgn:'Kruzzy'};
var PAL=[['Cyber','#19f0ff','#2d6bff','#ff2b3d'],['Autobot','#4aa3ff','#1f5bff','#ff2b3d'],['Decepticon','#d58bff','#7c3aed','#ff2bd6'],['Energon','#4be3a0','#19f0ff','#ffd21f'],['Bumblebee','#ffd21f','#ff9f1c','#ff2b3d']];
function play(v){var p=v.play();if(p&&p.catch)p.catch(function(){v.muted=true;v.play().catch(function(){})})}
function thApply(){
  var r=document.documentElement.style,p=PAL[TH.pal]||PAL[0],framed=document.documentElement.classList.contains('kz-framed'),m=!framed&&TH.url?TH.mode:'none',v=$('bgv'),im=$('bgi'),lv=$('lgv');
  if(framed)try{parent.kzTheme(TH)}catch(e){}
  r.setProperty('--cy',p[1]);r.setProperty('--blue',p[2]);r.setProperty('--red',p[3]);r.setProperty('--dim',m==='none'?0:TH.dim/100);r.setProperty('--ga',TH.ga/100);
  v.hidden=m!=='vid';im.hidden=m!=='img';
  if(m==='vid'){if(v.getAttribute('src')!==TH.url)v.src=TH.url;v.muted=true;play(v)}else v.pause();
  if(m==='img'&&im.getAttribute('src')!==TH.url)im.src=TH.url;
  var h=$('lg').querySelector('h2'),t='PTERODACTYL '+String(TH.lgn).toUpperCase();h.textContent=t;h.setAttribute('data-t',t);
  lv.hidden=true;
  var box=document.querySelector('#lg .c3d'),li=$('lgi'),pk=!!TH.ico||TH.pos!=='default';
  box.classList.toggle('custom',pk);
  if(pk){if(!li){li=document.createElement('img');li.id='lgi';li.alt='';box.appendChild(li)}li.src=TH.ico||LOGO;li.style.objectPosition=TH.pos==='default'?'center':TH.pos}
  else if(li)li.remove();
  var ld=$('ld'),ldi=$('ldi');
  if(pk){ld.classList.add('custom');if(!ldi){ldi=document.createElement('img');ldi.id='ldi';ldi.alt='';ld.firstElementChild.insertBefore(ldi,ld.firstElementChild.firstChild)}ldi.src=TH.ico||LOGO;ldi.style.objectPosition=TH.pos==='default'?'center':TH.pos}
  else{ld.classList.remove('custom');if(ldi)ldi.remove()}
  try{if(pk)localStorage.setItem('kz_ico',JSON.stringify({src:TH.ico||LOGO,pos:TH.pos}));else localStorage.removeItem('kz_ico')}catch(e){}
}
function seg(id,o,c){return '<div class="seg" id="'+id+'">'+o.map(function(x){return '<button type="button" data-v="'+x[0]+'"'+(x[0]===c?' class="on"':'')+'>'+x[1]+'</button>'}).join('')+'</div>'}
function rg(id,l,v,a,b){return '<label for="'+id+'">'+l+': <span id="'+id+'v">'+v+'%</span></label><input class="mr" id="'+id+'" type="range" min="'+a+'" max="'+b+'" value="'+v+'">'}
function themeView(){
  var b=$('adm-body');
  if(TH.own&&me.id!==1){b.innerHTML='<div class="panel"><h2>Dilarang</h2><p>Tema hanya bisa diubah oleh admin utama (ID 1).</p></div>';return}
  b.innerHTML='<div class="panel"><h2>Warna tema</h2><p>Berlaku untuk semua pengguna.</p><div class="sw" id="sw">'+PAL.map(function(p,i){return '<button class="swb'+(TH.pal===i?' on':'')+'" data-p="'+i+'" type="button" style="--sc:linear-gradient(135deg,'+p[1]+','+p[3]+')"><i></i>'+p[0]+'</button>'}).join('')+'</div></div>'+
  '<div class="panel"><h2>Latar kustom</h2><p>Pakai link gambar atau video (mp4/webm).</p>'+seg('bgm',[['none','Bawaan'],['img','Gambar'],['vid','Video']],TH.mode)+'<label for="bgu">LINK GAMBAR ATAU VIDEO</label><input class="fld" id="bgu" type="url" placeholder="https://.../latar.mp4" value="'+esc(TH.url)+'"><label for="bf">ATAU PILIH FILE GAMBAR / VIDEO (maks 30 MB)</label><input class="fld" id="bf" type="file" accept="image/png,image/jpeg,image/gif,image/webp,video/mp4,video/webm">'+rg('bgd','GELAPKAN LATAR',TH.dim,0,85)+rg('gaa','TRANSPARANSI KARTU',TH.ga,40,100)+'</div>'+
  '<div class="panel"><h2>Musik</h2><p>Video latar selalu bisu. Isi link file audio, atau unggah dari HP. Browser menahan suara sampai layar disentuh.</p><label for="mus">LINK MUSIK MP3 / MP4</label><input class="fld" id="mus" type="url" placeholder="https://.../lagu.mp3" value="'+esc(TH.mus||'')+'"><label for="mf">ATAU UNGGAH MP3 / MP4 (maks 30 MB)</label><input class="fld" id="mf" type="file" accept=".mp3,.mp4,.m4a,.ogg,audio/*,video/mp4">'+seg('snd',[['1','Nyala'],['0','Mati']],TH.snd?'1':'0')+rg('vol','VOLUME MUSIK',TH.vol,0,100)+'</div>'+
  '<div class="panel" id="icn"><h2>Icon form login</h2><p>Pilih gambar dari galeri, lalu atur bagian yang difokuskan.</p><img id="icp" alt="Pratinjau icon" src="'+esc(TH.ico||LOGO)+'" style="border-radius:30px!important;object-position:'+(TH.pos==='default'?'center':TH.pos)+';object-fit:'+(TH.ico||TH.pos!=='default'?'cover':'contain;padding:12px')+'"><label for="if">UNGGAH GAMBAR</label><input class="fld" id="if" type="file" accept="image/png,image/jpeg,image/gif,image/webp">'+seg('pos',[['default','Default'],['bottom','Bawah'],['center','Tengah'],['top','Atas']],TH.pos)+'<button class="chip" id="icd" type="button">Pakai gambar default</button></div>'+
  '<div class="panel"><h2>Tampilan login</h2><p>Latar, warna, dan musik login sama dengan halaman panel.</p><label for="lgn">TEKS SETELAH KATA PTERODACTYL</label><input class="fld" id="lgn" maxlength="40" value="'+esc(TH.lgn)+'"></div>'+
  (me.id===1?'<div class="panel"><label class="swt" for="own">MENGATUR TEMA ADMIN ID 1 ONLY<input type="checkbox" id="own"'+(TH.own?' checked':'')+'></label></div>':'')+
  '<button class="btn" id="thsave" type="button">Simpan untuk semua</button><p style="text-align:center;font-size:12px;color:var(--mut);letter-spacing:1px">Versi tema v31</p>';
  var keep=function(){TH.url=$('bgu').value.trim();TH.mus=$('mus').value.trim();TH.lgl='';TH.lgn=$('lgn').value.trim()||'Kruzzy'};
  var re=function(){keep();thApply();themeView()};
  [].forEach.call(b.querySelectorAll('#sw .swb'),function(x){x.onclick=function(){TH.pal=+x.getAttribute('data-p');re()}});
  [].forEach.call(b.querySelectorAll('#bgm button'),function(x){x.onclick=function(){TH.mode=x.getAttribute('data-v');re()}});
  [].forEach.call(b.querySelectorAll('#snd button'),function(x){x.onclick=function(){TH.snd=+x.getAttribute('data-v');re()}});
  [['bgd','dim'],['gaa','ga'],['vol','vol']].forEach(function(x){var e=$(x[0]);e.oninput=function(){TH[x[1]]=+e.value;$(x[0]+'v').textContent=e.value+'%';thApply()}});
  function unggah(input,selesai){
    var f=input.files[0];if(!f)return;
    if(f.size>31457280){toast('File lebih dari 30 MB.');return}
    var d=new FormData();d.append('lagu',f);if(input.id==='mf')d.append('jenis','musik');toast('Mengunggah...');
    fetch('/kruzzy/musik',{method:'POST',credentials:'same-origin',headers:{Accept:'application/json','X-Requested-With':'XMLHttpRequest','X-XSRF-TOKEN':cookie('XSRF-TOKEN')},body:d})
    .then(function(r){return r.json().catch(function(){return {}}).then(function(j){if(!r.ok)throw new Error(j.message||(j.errors&&j.errors[0]&&j.errors[0].detail)||'Unggah gagal ('+r.status+')');return j})})
    .then(function(j){selesai(j.url);toast('Terunggah. Tekan Simpan untuk semua.')}).catch(fail);
  }
  $('mf').onchange=function(){unggah(this,function(u){$('mus').value=u})};
  $('bf').onchange=function(){unggah(this,function(u){keep();TH.url=u;TH.mode=/\.(mp4|webm)$/i.test(u)?'vid':'img';thApply();themeView()})};
  $('if').onchange=function(){unggah(this,function(u){keep();TH.ico=u;thApply();themeView()})};
  $('icd').onclick=function(){TH.ico='';TH.pos='default';re()};
  [].forEach.call(b.querySelectorAll('#pos button'),function(x){x.onclick=function(){TH.pos=x.getAttribute('data-v');re()}});
  if($('own'))$('own').onchange=function(){TH.own=this.checked?1:0};
  $('thsave').onclick=function(){if(/youtu\.?be|spotify\.com|tiktok\.com/i.test($('mus').value)){toast('Link YouTube/Spotify/TikTok tidak bisa. Pakai file mp3/mp4.');return}keep();thApply();raw('POST','/kruzzy/theme',TH).then(function(){toast('Tema disimpan untuk semua pengguna.')}).catch(fail)};
}

/* ---------- menu & mulai ---------- */
$('n-cari').onclick=function(){go('#/search')};$('n-server').onclick=function(){go('#/')};
$('n-menu').onclick=function(){var m=$('amenu');m.hidden=!m.hidden;m.querySelector('nav').style.top=$('nv').offsetHeight+'px';this.setAttribute('aria-expanded',String(!m.hidden))};
$('n-admin').onclick=function(){location.href='/admin'};$('n-akun').onclick=function(){go('#/account')};
$('n-out').onclick=function(){raw('POST','/auth/logout',{}).catch(function(){}).then(function(){me=null;location.replace(location.pathname+'#/login');location.reload()})};
[].forEach.call(document.querySelectorAll('svg.mark'),function(s){var i=new Image();i.className='mark';i.alt='';i.onload=function(){s.style.display='none';s.parentNode.insertBefore(i,s)};i.src=LOGO});
var steps=['SINKRON ENERGON','MEMUAT MODUL','MENGHUBUNGKAN NODE','SIAP'],t0=Date.now(),first=!sessionStorage.getItem('kz_seen');
var ld=setInterval(function(){var p=Math.min(99,Math.round((Date.now()-t0)/24));$('lt').textContent=steps[Math.min(3,Math.floor(p/34))]+' '+p+'%'},60);
if(first)$('ld').classList.add('run');else $('ld').classList.remove('on');
raw('GET','/sanctum/csrf-cookie').catch(function(){}).then(function(){
  return Promise.all([
    raw('GET','/kruzzy/boot').then(function(j){boot=j;Object.assign(TH,j.theme||{});thApply();if(j.name){document.querySelector('#nv b').textContent=j.name.toUpperCase();document.title=j.name}}).catch(function(){}),
    raw('GET','/api/client/account').then(function(j){sessionStorage.removeItem('kz_login');me=j.attributes;me.root_admin=!!me.admin}).catch(function(e){me=null;if(sessionStorage.getItem('kz_login'))$('msg').textContent='Password diterima, tapi sesi gagal: '+e.message;sessionStorage.removeItem('kz_login')})
  ]);
}).then(function(){
  return me?raw('GET','/kruzzy/boot').then(function(j){me.use_totp=!!j.use_totp;me.root_admin=!!j.admin}).catch(function(){}):0;
}).then(function(){
  setTimeout(function(){clearInterval(ld);try{sessionStorage.setItem('kz_seen','1')}catch(e){}
    if(me)$('n-admin').hidden=!me.root_admin;render()},first?Math.max(0,2400-(Date.now()-t0)):0);
});
})();
KZ_EOF_APP_JS
cat > "$D/redirect.js" <<'KZ_EOF_REDIRECT_JS'
/* arahkan halaman utama panel ke tampilan Kruzzy; tambahkan ?asli untuk halaman bawaan */
(function () {
  function target(path) {
    var m = path.match(/^\/server\/([A-Za-z0-9_-]+)\/?$/);
    if (m) return '#/server/' + m[1];
    return { '/': '#/', '/auth/login': '#/login', '/account': '#/account' }[path] || null;
  }
  function check(url) {
    var u = new URL(url || location.href, location.href);
    var t = u.searchParams.has('asli') && u.pathname !== '/auth/login' ? null : target(u.pathname);
    if (t) location.replace('/themes/kruzzy/app.html' + t);
  }
  check();
  ['pushState', 'replaceState'].forEach(function (name) {
    var orig = history[name];
    history[name] = function (state, title, url) {
      var r = orig.apply(this, arguments);
      if (url) check(String(url));
      return r;
    };
  });
  window.addEventListener('popstate', function () { check(); });
})();
KZ_EOF_REDIRECT_JS
cat > "$D/kruzzy.css" <<'KZ_EOF_KRUZZY_CSS'
/* Kruzzy Cyber - tema untuk Pterodactyl Panel 1.15.3 */
@import url('https://fonts.googleapis.com/css2?family=Orbitron:wght@500;800&family=Rajdhani:wght@500;600;700&display=swap');
:root{--kz-bg:#06070c;--kz-panel:#0c0f19;--kz-deep:#080b14;--kz-text:#e6f4ff;--kz-mut:#7f93b8;--kz-red:#ff2b3d;--kz-blue:#2d6bff;--kz-cy:#19f0ff;--kz-line:#1c2640;
  --kz-cut:polygon(14px 0,100% 0,100% calc(100% - 14px),calc(100% - 14px) 100%,0 100%,0 14px)}

/* latar */
html body{background:var(--kz-bg)!important;color:var(--kz-text)!important;font-family:'Rajdhani',system-ui,sans-serif!important;font-weight:500;font-size:16px}
body::before{content:"";position:fixed;inset:0;z-index:-2;background:radial-gradient(ellipse at 50% 0,#1a1030 0,transparent 55%),radial-gradient(ellipse at 80% 100%,#2a0710 0,transparent 50%),var(--kz-bg)}
body::after{content:"";position:fixed;left:-50%;right:-50%;bottom:0;height:55%;z-index:-1;pointer-events:none;background:linear-gradient(var(--kz-line) 1px,transparent 1px) 0 0/100% 38px,linear-gradient(90deg,var(--kz-line) 1px,transparent 1px) 0 0/46px 100%;transform:perspective(380px) rotateX(62deg);transform-origin:bottom;opacity:.6;-webkit-mask-image:linear-gradient(transparent,#000 70%);mask-image:linear-gradient(transparent,#000 70%)}
body p,body .font-sans{font-family:'Rajdhani',system-ui,sans-serif!important}
h1,h2,h3,.font-header{font-family:'Orbitron',sans-serif!important;letter-spacing:1px}

/* navbar atas */
div:has(>div>#logo){background:rgba(6,7,12,.94)!important;border-bottom:1px solid var(--kz-line)}
#logo a{display:inline-flex;align-items:center;gap:8px;font-family:'Orbitron',sans-serif!important;font-size:15px!important;font-weight:800;letter-spacing:2px;text-transform:uppercase;line-height:1.2}
#logo a::before{content:"";flex:none;width:30px;height:30px;background:url('https://apikruzzy.vercel.app/153d32.png') center/contain no-repeat}
[class*="NavigationBar__RightNavigation"]>*:hover{background:rgba(25,240,255,.08)!important}
[class*="NavigationBar__RightNavigation"] .active{color:var(--kz-cy)!important;box-shadow:inset 0 -2px var(--kz-cy)!important}
@media (max-width:480px){[class*="NavigationBar__RightNavigation"]>*{padding-left:.7rem!important;padding-right:.7rem!important}#logo a{font-size:12px!important;letter-spacing:1px;padding-left:10px!important;padding-right:4px!important;gap:6px}#logo a::before{width:24px;height:24px}#logo{min-width:0;overflow:hidden;white-space:nowrap}}
[class*="SubNavigation-sc"]{background:var(--kz-panel)!important;border-bottom:1px solid var(--kz-line)}
[class*="SubNavigation-sc"] .active{color:var(--kz-cy)!important;box-shadow:inset 0 -2px var(--kz-cy)!important}

/* login */
[class*="LoginFormContainer___StyledH-"]{font-size:20px!important;letter-spacing:3px;text-transform:uppercase}
[class*="LoginFormContainer___StyledDiv-"]{flex-direction:column;border-radius:0!important;border:1px solid transparent;background:linear-gradient(var(--kz-panel),var(--kz-panel)) padding-box,linear-gradient(135deg,var(--kz-cy),var(--kz-blue) 45%,var(--kz-red)) border-box!important;clip-path:var(--kz-cut);padding:24px 20px!important;max-width:420px;margin-left:auto!important;margin-right:auto!important}
[class*="LoginFormContainer___StyledImg"]{width:88px!important;filter:drop-shadow(0 0 14px rgba(25,240,255,.6));content:url('https://apikruzzy.vercel.app/153d32.png')}
[class*="LoginFormContainer___StyledDiv2"]::after{content:"PTERODACTYL KRUZZY";display:block;margin-top:10px;text-align:center;font:800 19px 'Orbitron',sans-serif;letter-spacing:2px;color:#fff;text-shadow:-2px 0 var(--kz-red),2px 0 var(--kz-cy)}

/* form */
[class*="Label-sc"]{color:var(--kz-mut)!important;letter-spacing:2px}
input[class*="Input-sc"],textarea[class*="Input__Textarea"],select[class*="Select-sc"]{background-color:var(--kz-deep)!important;color:#fff!important;border:1px solid var(--kz-line)!important;border-left:3px solid var(--kz-blue)!important;border-radius:0!important}
input[class*="Input-sc"][type=checkbox],input[class*="Input-sc"][type=radio]{border-left-width:1px!important}
input[class*="Input-sc"]:focus,textarea[class*="Input__Textarea"]:focus{border-color:var(--kz-cy)!important;box-shadow:0 0 0 1px var(--kz-cy),0 0 18px rgba(25,240,255,.25)!important}

/* tombol */
[class*="Button__ButtonStyle"],button.flex-1{border-radius:0!important;clip-path:polygon(10px 0,100% 0,100% calc(100% - 10px),calc(100% - 10px) 100%,0 100%,0 10px);font-family:'Orbitron',sans-serif;letter-spacing:2px}
[class*="LoginFormContainer"] [class*="Button__ButtonStyle"]{background:linear-gradient(90deg,var(--kz-red),#c4132a)!important;border:0!important;color:#fff!important;font-weight:800}

/* daftar server & kotak */
[class*="GreyRowBox-sc"]{background:var(--kz-panel)!important;border:1px solid var(--kz-line)!important;border-left:3px solid var(--kz-blue)!important;border-radius:0!important}
a[class*="GreyRowBox-sc"]:hover{border-color:var(--kz-cy)!important;background:#10152a!important}
[class*="GreyRowBox-sc"] .icon{background:#131b30!important;color:var(--kz-cy);border-radius:0!important;clip-path:polygon(50% 0,100% 50%,50% 100%,0 50%)}
[class*="ContentBox___StyledDiv-"],[class*="TitledGreyBox___StyledDiv-"],[class*="MessageBox__Container"],[class*="Modal__ModalContainer"]>div{background-color:var(--kz-panel)!important;border-radius:0!important}
[class*="ContentBox___StyledDiv-"],[class*="TitledGreyBox___StyledDiv-"]{border:1px solid var(--kz-line);border-left:3px solid var(--kz-blue)}
[class*="TitledGreyBox___StyledDiv2"]{background:var(--kz-deep)!important;border-color:var(--kz-line)!important;color:var(--kz-cy)}

/* warna abu bawaan panel */
.bg-gray-600,.bg-gray-700.shadow-lg,.bg-neutral-700{background-color:var(--kz-panel)!important}
.bg-gray-900,.bg-neutral-900{background-color:var(--kz-deep)!important}
.bg-gray-600.shadow-lg{border:1px solid var(--kz-line);border-radius:0!important}
input.bg-gray-900{border-bottom:2px solid var(--kz-blue)!important}
input.bg-gray-900:focus{border-bottom-color:var(--kz-cy)!important}

/* v7: tab dan halaman server */
[class*="SubNavigation-sc"]{scrollbar-width:none;padding:8px 6px}
[class*="SubNavigation-sc"]::-webkit-scrollbar{display:none}
[class*="SubNavigation-sc"] a{margin:0 3px!important;padding:8px 16px!important;font-weight:700;background:var(--kz-deep);border:1px solid var(--kz-line);clip-path:polygon(8px 0,100% 0,calc(100% - 8px) 100%,0 100%)}
[class*="SubNavigation-sc"] a.active{color:#fff!important;border-color:var(--kz-cy);box-shadow:none!important;background:linear-gradient(90deg,rgba(45,107,255,.5),rgba(25,240,255,.2))}
[class*="Button__ButtonStyle"]{background:linear-gradient(90deg,var(--kz-blue),#1a4fd0)!important;border:0!important;color:#fff!important;font-size:13px;transition:filter .2s,transform .15s}
[class*="Button__ButtonStyle"]:active{transform:scale(.96)}
[class*="Button__ButtonStyle"][color="red"],button[class*="bg-red"]{background:linear-gradient(90deg,var(--kz-red),#c4132a)!important}
[class*="Button__ButtonStyle"][color="grey"]{background:#131b30!important;box-shadow:inset 0 0 0 1px var(--kz-cy)}
input[type=checkbox]{border-color:var(--kz-cy)!important;border-radius:0!important}
[class*="Modal"] h2,[class*="TitledGreyBox"] p{color:var(--kz-cy)}
code,pre{background:var(--kz-deep)!important;border-radius:0!important}
/* file manager */
div:has(>label+a[href*="/files"]){background:var(--kz-panel)!important;border:1px solid var(--kz-line);border-left:3px solid var(--kz-blue);border-radius:8px!important;margin-bottom:8px;min-height:54px;min-width:0}
div:has(>label+a[href*="/files"]):hover{border-color:var(--kz-cy)}
div:has(>label+a[href*="/files"])>a{min-width:0;overflow:hidden}
div:has(>label+a[href*="/files"])>a *{background:transparent!important;border:0!important}
div[class*="DropdownMenu___StyledDiv"]{background:var(--kz-panel)!important;color:var(--kz-text)!important;border:1px solid var(--kz-line)!important;border-radius:8px!important;padding:4px!important;box-shadow:0 12px 30px #000}
div[class*="DropdownMenu___StyledDiv"] [class*="StyledRow"]{background:transparent;border:0!important;border-radius:6px}
div[class*="DropdownMenu___StyledDiv"] [class*="StyledRow"]:hover{background:#17203a!important;color:#fff!important}

/* activity log */
div:has(>[class*="grid-cols-10"]){background:transparent!important;border:0!important}
div[class*="grid-cols-10"]{background:var(--kz-panel)!important;border:1px solid var(--kz-line)!important;border-left:3px solid var(--kz-blue)!important;margin-bottom:8px;border-radius:0!important;padding-right:8px}
div[class*="grid-cols-10"]:hover{border-color:var(--kz-cy)!important;background:#10152a!important}
div[class*="grid-cols-10"] a,div[class*="grid-cols-10"] strong{color:var(--kz-cy)!important}

/* di dalam shell: latar milik shell yang terlihat */
html.kz-framed,html.kz-framed body{background:transparent!important}
html.kz-framed body::before,html.kz-framed body::after{display:none}

/* navbar seragam dengan tampilan Kruzzy */
html.kz-menu div:has(>div>#logo){display:none!important}
#kz-nav{display:flex;align-items:center;gap:2px;padding:6px 8px 6px 14px;background:rgba(6,7,12,.94);border-bottom:1px solid var(--kz-line)}
#kz-nav img{width:30px;height:30px;object-fit:contain;transform:scale(1.6);margin-right:12px}
#kz-nav b{flex:1;min-width:0;overflow:hidden;white-space:nowrap;text-overflow:ellipsis;font:800 15px 'Orbitron',sans-serif;letter-spacing:2px;color:#e6f4ff}
#kz-nav a,#kz-nav button{flex:none;width:44px;height:42px;display:grid;place-items:center;color:var(--kz-mut);background:none;border:0;cursor:pointer}
#kz-nav a:hover,#kz-nav button:hover{color:var(--kz-cy)}
#kz-nav svg{width:21px;height:21px;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
@media(max-width:380px){#kz-nav b{font-size:0}#kz-nav a,#kz-nav button{width:40px}}
/* hilangkan garis scroll abu-abu mendatar */
::-webkit-scrollbar:horizontal{height:0!important;display:none!important}

/* semua kotak melengkung */
[class*="GreyRowBox-sc"],[class*="GreyRowBox-sc"] .icon,[class*="ContentBox___StyledDiv-"],[class*="TitledGreyBox___StyledDiv-"],[class*="Button__ButtonStyle"],button.flex-1,[class*="SubNavigation-sc"] a,div:has(>label+a[href*="/files"]),div[class*="grid-cols-10"]{border-radius:18px 0 18px 0!important;clip-path:none!important}
.grecaptcha-badge{visibility:hidden!important}

/* tombol bawaan mengikuti tema */
[data-kz]{border:0!important;color:#fff!important;font-weight:700;letter-spacing:.5px;transition:filter .2s}
[data-kz]:hover:not(:disabled){filter:brightness(1.15)}
[data-kz]:disabled{opacity:.5}
[data-kz=pri]{background:linear-gradient(90deg,var(--kz-blue),var(--kz-cy))!important}
[data-kz=sec]{background:#10152a!important;border:1px solid var(--kz-line)!important;color:var(--kz-cy)!important}
[data-kz=danger]{background:linear-gradient(90deg,#a30d1c,var(--kz-red))!important}
[data-kz=ok]{background:linear-gradient(90deg,#0b8f55,#19f09a)!important}

/* tombol bawaan panel */
[data-kz]{border-radius:18px 0 18px 0!important;clip-path:none!important;font-weight:700!important;letter-spacing:.5px;border:0!important;transition:filter .15s,box-shadow .15s}
[data-kz]:hover:not(:disabled){filter:brightness(1.15)}
[data-kz]:disabled{opacity:.5}
[data-kz="primary"]{background:linear-gradient(90deg,var(--kz-blue),var(--kz-cy))!important;color:#fff!important;box-shadow:0 0 14px rgba(25,240,255,.2)}
[data-kz="grey"]{background:var(--kz-panel)!important;color:var(--kz-text)!important;border:1px solid var(--kz-line)!important}
[data-kz="grey"]:hover:not(:disabled){border-color:var(--kz-cy)!important}
[data-kz="danger"]{background:linear-gradient(90deg,var(--kz-red),#a60f23)!important;color:#fff!important}
[data-kz="success"]{background:linear-gradient(90deg,#1fbf75,var(--kz-cy))!important;color:#06070c!important}
[data-kz="warn"]{background:linear-gradient(90deg,#ffd21f,#ff9f1c)!important;color:#06070c!important}
KZ_EOF_KRUZZY_CSS
cat > "$D/admin.css" <<'KZ_EOF_ADMIN_CSS'
/* warna halaman admin bawaan */
body,.content-wrapper,.right-side{background:#06070c!important;color:#e6f4ff}
.main-header .navbar,.main-header .logo{background:#0c0f19!important;border-bottom:1px solid #1c2640}
.main-sidebar,.sidebar-menu>li.header,.treeview-menu{background:#080b14!important}
.sidebar-menu>li.active>a,.sidebar-menu>li>a:hover{background:#10152a!important;border-left-color:var(--cy,#19f0ff)!important;color:var(--cy,#19f0ff)!important}
.box,.info-box,.modal-content,.nav-tabs-custom,.nav-tabs-custom>.tab-content,.panel{background:#0c0f19!important;color:#e6f4ff;border-color:#1c2640!important}
.box{border-top-color:var(--blue,#2d6bff)!important;border-radius:0}
.box-header,.box-footer,.modal-header,.modal-footer,.table>tbody>tr>td,.table>tbody>tr>th{background:transparent!important;color:#e6f4ff;border-color:#1c2640!important}
.table-hover>tbody>tr:hover{background:#10152a}
.form-control,.select2-selection{background:#080b14!important;color:#fff!important;border-color:#1c2640!important}
.select2-dropdown{background:#080b14!important;color:#fff}
.content-header>h1,h3,h4,label{color:#e6f4ff}
.main-footer{background:#0c0f19!important;border-color:#1c2640!important}

/* v5: selaras dengan tema */
@import url('https://fonts.googleapis.com/css2?family=Orbitron:wght@500;800&family=Rajdhani:wght@500;600;700&display=swap');
body{font-family:'Rajdhani',system-ui,sans-serif!important;font-size:15px}
.content-wrapper{background:radial-gradient(ellipse at 50% 0,#1a1030,transparent 60%),#06070c!important}
.main-header .logo span{font:800 16px 'Orbitron',sans-serif;letter-spacing:3px;color:#e6f4ff;text-transform:uppercase}
.content-header>h1,.box-title{font-family:'Orbitron',sans-serif;letter-spacing:1px}
.content-header>h1{font-size:20px}.content-header>h1>small{display:block;margin-top:6px;color:#7f93b8}
.box-title{font-size:15px!important;color:var(--cy,#19f0ff)}
.breadcrumb{background:#0c0f19!important;border-left:3px solid var(--blue,#2d6bff);border-radius:0}
.box,.nav-tabs-custom,.small-box,.info-box{border:1px solid #1c2640!important;border-left:3px solid var(--blue,#2d6bff)!important;border-radius:0!important;box-shadow:0 8px 24px rgba(0,0,0,.35)}
.nav-tabs-custom>.nav-tabs>li>a{color:#7f93b8!important;background:transparent!important;border-color:transparent!important}
.nav-tabs-custom>.nav-tabs>li.active{border-top-color:var(--cy,#19f0ff)!important}.nav-tabs-custom>.nav-tabs>li.active>a{color:#fff!important}
.btn{border-radius:0!important;border:0!important;font-weight:700;clip-path:polygon(8px 0,100% 0,100% calc(100% - 8px),calc(100% - 8px) 100%,0 100%,0 8px);transition:filter .2s,transform .15s}
.btn:hover{filter:brightness(1.2)}.btn:active{transform:scale(.96)}
.btn-primary,.btn-success{background:linear-gradient(90deg,var(--blue,#2d6bff),#1a4fd0)!important;color:#fff!important}
.btn-danger{background:linear-gradient(90deg,var(--red,#ff2b3d),#c4132a)!important}
.btn-default{background:#131b30!important;color:#e6f4ff!important}
.btn-group>.btn.active{background:linear-gradient(90deg,#0fb9c9,var(--blue,#2d6bff))!important}
.form-control{border-left:3px solid var(--blue,#2d6bff)!important;border-radius:0!important;transition:box-shadow .2s}
.form-control:focus{box-shadow:0 0 0 1px var(--cy,#19f0ff),0 0 16px rgba(25,240,255,.3)!important}
.sidebar-menu>li>a{transition:padding .2s,color .2s,background .2s}.sidebar-menu>li>a:hover{padding-left:20px}
@media (max-width:767px){.sidebar-open .content-wrapper,.sidebar-open .main-footer{transform:none!important}.sidebar-open .main-sidebar{box-shadow:12px 0 30px #000}}
#kz-skel{position:fixed;left:0;right:0;bottom:0;top:100px;z-index:700;padding:18px;background:#06070c}
#kz-skel i,.kz-sk{display:block;height:52px;margin-bottom:14px;background:linear-gradient(90deg,#0c0f19,#1f2a4a,#0c0f19);background-size:200% 100%;animation:kzsh 1.1s linear infinite}
@keyframes kzsh{to{background-position:-200% 0}}
/* v6: header dan latar seperti tampilan Kruzzy */
.content-wrapper{background:radial-gradient(ellipse at 50% 0,#1a1030,transparent 55%),radial-gradient(ellipse at 80% 100%,#2a0710,transparent 50%),#06070c!important}
.main-header .logo::before{content:"";display:inline-block;width:30px;height:30px;margin-right:8px;vertical-align:middle;background:url('https://apikruzzy.vercel.app/153d32.png') center/260% no-repeat}
.sidebar-menu>li.header{color:#7f93b8!important;font-weight:700;letter-spacing:1px}
.sidebar-menu>li>a{color:#e6f4ff;font-size:16px}
@media (max-width:767px){
.main-header{display:flex;background:#06070c;border-bottom:1px solid #1c2640}
.main-header .logo{width:auto!important;float:none!important;border:0}
.main-header .navbar{flex:1;width:auto!important;margin:0!important;border:0}
.fixed .content-wrapper,.fixed .right-side,.fixed .main-sidebar{padding-top:50px!important}
#kz-skel{top:50px}}

/* v8: tidak ada kotak putih */
.table-responsive,.table,.table>thead>tr>th,.table>thead>tr>td,.table-bordered,.table-bordered>tbody>tr>td,.table-bordered>tbody>tr>th,hr{border-color:#1c2640!important}
.box-body,.box-header,.box-footer,.table,.table>thead>tr>th,.table>tbody>tr,.table-striped>tbody>tr:nth-of-type(odd){background-color:transparent!important;color:#e6f4ff}
.input-group-addon,.well,.bg-white,.list-group-item,.nav-stacked>li>a,.panel-heading,.panel-body,.panel-footer,.thumbnail,.popover,.dropdown-menu,.callout-default,.jumbotron,.progress{background:#0c0f19!important;color:#e6f4ff!important;border-color:#1c2640!important}
.dropdown-menu>li>a{color:#e6f4ff!important}.dropdown-menu>li>a:hover,.select2-results__option--highlighted{background:#17203a!important}
.form-control[disabled],.form-control[readonly],fieldset[disabled] .form-control{background:#10152a!important;color:#9fb0d0!important}
.select2-container--default .select2-selection--single .select2-selection__rendered{color:#fff!important}
.select2-container--default .select2-selection--multiple .select2-selection__choice{background:#17203a!important;border-color:var(--cy,#19f0ff)!important;color:#fff!important}
.select2-search__field,.select2-results__option[aria-selected=true]{background:#080b14!important;color:#fff!important}
.checkbox label::before,.radio label::before{background:#080b14!important;border-color:var(--cy,#19f0ff)!important}
.pagination>li>a,.pagination>li>span{background:#0c0f19!important;border-color:#1c2640!important;color:#e6f4ff!important}
.pagination>.active>a,.pagination>.active>span{background:var(--blue,#2d6bff)!important}
.nav-tabs-custom>.nav-tabs,.nav-tabs{border-color:#1c2640!important}
.nav-tabs>li>a:hover,.nav-tabs>li.active>a{background:#10152a!important;border-color:#1c2640!important}
code,pre,kbd{background:#080b14!important;color:#b9f4ff!important;border-color:#1c2640!important}
.ace_editor,.ace_gutter{background:#080b14!important;color:#e6f4ff!important}.ace_active-line,.ace_gutter-active-line{background:#10152a!important}.ace_editor .ace_cursor{color:#fff}
.sweet-alert{background:#0c0f19!important;border:1px solid var(--cy,#19f0ff)}.sweet-alert h2,.sweet-alert p{color:#e6f4ff!important}
.sweet-alert .sa-icon.sa-success .sa-fix,.sweet-alert .sa-icon.sa-success::before,.sweet-alert .sa-icon.sa-success::after{background:#0c0f19!important}
.text-muted,.help-block,.small{color:#7f93b8!important}
html.kz-framed,html.kz-framed body,html.kz-framed .wrapper,html.kz-framed .content-wrapper,html.kz-framed .right-side{background:transparent!important}

/* semua kotak melengkung */
.box,.btn,.form-control,.small-box,.info-box,.alert,.callout,.well,.modal-content,.nav-tabs-custom,.table-responsive,.sweet-alert,.dropdown-menu,.breadcrumb{border-radius:18px 0 18px 0!important;clip-path:none!important}
.box,.small-box,.info-box,.nav-tabs-custom{overflow:hidden}

/* sidebar admin sama dengan menu Kruzzy */
.sidebar-menu,.sidebar-menu li{list-style:none}.sidebar-menu a{text-decoration:none!important}
.main-sidebar{background:#0c0f19!important;border-right:1px solid #1c2640}
.sidebar-menu>li.header{font:700 11px 'Orbitron',sans-serif!important;letter-spacing:2px!important;color:#7f93b8!important;padding:20px 20px 8px!important;background:transparent!important}
.sidebar-menu>li>a{display:flex!important;align-items:center;gap:14px;padding:14px 20px!important;font-size:16px;font-weight:600;color:#e6f4ff!important;border-left:3px solid transparent!important}
.sidebar-menu>li>a:hover{padding-left:20px!important}
.sidebar-menu>li>a>i,.sidebar-menu>li>a>.fa{display:none!important}
.sidebar-menu>li>a::before{content:"";flex:none;width:19px;height:19px;background:#7f93b8;-webkit-mask:center/contain no-repeat;mask:center/contain no-repeat}
.sidebar-menu>li.active>a::before,.sidebar-menu>li>a:hover::before{background:var(--cy,#19f0ff)}
.sidebar-menu a[href$="/admin"]::before{-webkit-mask-image:url("data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20viewBox='0%200%2024%2024'%20fill='none'%20stroke='%23000'%20stroke-width='2'%20stroke-linecap='round'%20stroke-linejoin='round'%3E%3Cpath%20d='M3%2011l9-8%209%208v10H3z'/%3E%3C/svg%3E");mask-image:url("data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20viewBox='0%200%2024%2024'%20fill='none'%20stroke='%23000'%20stroke-width='2'%20stroke-linecap='round'%20stroke-linejoin='round'%3E%3Cpath%20d='M3%2011l9-8%209%208v10H3z'/%3E%3C/svg%3E")}
.sidebar-menu a[href*="/admin/settings"]::before{-webkit-mask-image:url("data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20viewBox='0%200%2024%2024'%20fill='none'%20stroke='%23000'%20stroke-width='2'%20stroke-linecap='round'%20stroke-linejoin='round'%3E%3Cpath%20d='M14%207a4%204%200%200%200%205%205l-9%209-4-4%209-9z'/%3E%3C/svg%3E");mask-image:url("data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20viewBox='0%200%2024%2024'%20fill='none'%20stroke='%23000'%20stroke-width='2'%20stroke-linecap='round'%20stroke-linejoin='round'%3E%3Cpath%20d='M14%207a4%204%200%200%200%205%205l-9%209-4-4%209-9z'/%3E%3C/svg%3E")}
.sidebar-menu a[href*="/admin/api"]::before{-webkit-mask-image:url("data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20viewBox='0%200%2024%2024'%20fill='none'%20stroke='%23000'%20stroke-width='2'%20stroke-linecap='round'%20stroke-linejoin='round'%3E%3Cpath%20d='M8%208l-5%204%205%204M16%208l5%204-5%204'/%3E%3C/svg%3E");mask-image:url("data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20viewBox='0%200%2024%2024'%20fill='none'%20stroke='%23000'%20stroke-width='2'%20stroke-linecap='round'%20stroke-linejoin='round'%3E%3Cpath%20d='M8%208l-5%204%205%204M16%208l5%204-5%204'/%3E%3C/svg%3E")}
.sidebar-menu a[href*="admin/theme"]::before,.sidebar-menu a[href*="?theme"]::before{-webkit-mask-image:url("data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20viewBox='0%200%2024%2024'%20fill='none'%20stroke='%23000'%20stroke-width='2'%20stroke-linecap='round'%20stroke-linejoin='round'%3E%3Cpath%20d='M12%203a9%209%200%201%200%200%2018c3%200%200-4%203-5s6%201%206-4-4-9-9-9zM8%2010h.01M12%207h.01M16%2010h.01'/%3E%3C/svg%3E");mask-image:url("data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20viewBox='0%200%2024%2024'%20fill='none'%20stroke='%23000'%20stroke-width='2'%20stroke-linecap='round'%20stroke-linejoin='round'%3E%3Cpath%20d='M12%203a9%209%200%201%200%200%2018c3%200%200-4%203-5s6%201%206-4-4-9-9-9zM8%2010h.01M12%207h.01M16%2010h.01'/%3E%3C/svg%3E")}
.sidebar-menu a[href*="/admin/databases"]::before{-webkit-mask-image:url("data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20viewBox='0%200%2024%2024'%20fill='none'%20stroke='%23000'%20stroke-width='2'%20stroke-linecap='round'%20stroke-linejoin='round'%3E%3Cpath%20d='M4%206c0-4%2016-4%2016%200s-16%204-16%200v12c0%204%2016%204%2016%200V6M4%2012c0%204%2016%204%2016%200'/%3E%3C/svg%3E");mask-image:url("data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20viewBox='0%200%2024%2024'%20fill='none'%20stroke='%23000'%20stroke-width='2'%20stroke-linecap='round'%20stroke-linejoin='round'%3E%3Cpath%20d='M4%206c0-4%2016-4%2016%200s-16%204-16%200v12c0%204%2016%204%2016%200V6M4%2012c0%204%2016%204%2016%200'/%3E%3C/svg%3E")}
.sidebar-menu a[href*="/admin/locations"]::before{-webkit-mask-image:url("data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20viewBox='0%200%2024%2024'%20fill='none'%20stroke='%23000'%20stroke-width='2'%20stroke-linecap='round'%20stroke-linejoin='round'%3E%3Cpath%20d='M12%203a9%209%200%201%200%200%2018%209%209%200%200%200%200-18zM3%2012h18M12%203c-4%205-4%2013%200%2018%204-5%204-13%200-18'/%3E%3C/svg%3E");mask-image:url("data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20viewBox='0%200%2024%2024'%20fill='none'%20stroke='%23000'%20stroke-width='2'%20stroke-linecap='round'%20stroke-linejoin='round'%3E%3Cpath%20d='M12%203a9%209%200%201%200%200%2018%209%209%200%200%200%200-18zM3%2012h18M12%203c-4%205-4%2013%200%2018%204-5%204-13%200-18'/%3E%3C/svg%3E")}
.sidebar-menu a[href*="/admin/nodes"]::before{-webkit-mask-image:url("data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20viewBox='0%200%2024%2024'%20fill='none'%20stroke='%23000'%20stroke-width='2'%20stroke-linecap='round'%20stroke-linejoin='round'%3E%3Cpath%20d='M9%203h6v5H9zM3%2016h6v5H3zM15%2016h6v5h-6zM12%208v4M6%2016v-4h12v4'/%3E%3C/svg%3E");mask-image:url("data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20viewBox='0%200%2024%2024'%20fill='none'%20stroke='%23000'%20stroke-width='2'%20stroke-linecap='round'%20stroke-linejoin='round'%3E%3Cpath%20d='M9%203h6v5H9zM3%2016h6v5H3zM15%2016h6v5h-6zM12%208v4M6%2016v-4h12v4'/%3E%3C/svg%3E")}
.sidebar-menu a[href*="/admin/servers"]::before{-webkit-mask-image:url("data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20viewBox='0%200%2024%2024'%20fill='none'%20stroke='%23000'%20stroke-width='2'%20stroke-linecap='round'%20stroke-linejoin='round'%3E%3Cpath%20d='M3%204h18v6H3zM3%2014h18v6H3zM7%207h.01M7%2017h.01'/%3E%3C/svg%3E");mask-image:url("data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20viewBox='0%200%2024%2024'%20fill='none'%20stroke='%23000'%20stroke-width='2'%20stroke-linecap='round'%20stroke-linejoin='round'%3E%3Cpath%20d='M3%204h18v6H3zM3%2014h18v6H3zM7%207h.01M7%2017h.01'/%3E%3C/svg%3E")}
.sidebar-menu a[href*="/admin/users"]::before{-webkit-mask-image:url("data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20viewBox='0%200%2024%2024'%20fill='none'%20stroke='%23000'%20stroke-width='2'%20stroke-linecap='round'%20stroke-linejoin='round'%3E%3Cpath%20d='M9%2011a4%204%200%201%200%200-8%204%204%200%200%200%200%208zM2%2021c0-8%2014-8%2014%200M16%204a4%204%200%200%201%200%207M18%2014c3%201%204%203%204%207'/%3E%3C/svg%3E");mask-image:url("data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20viewBox='0%200%2024%2024'%20fill='none'%20stroke='%23000'%20stroke-width='2'%20stroke-linecap='round'%20stroke-linejoin='round'%3E%3Cpath%20d='M9%2011a4%204%200%201%200%200-8%204%204%200%200%200%200%208zM2%2021c0-8%2014-8%2014%200M16%204a4%204%200%200%201%200%207M18%2014c3%201%204%203%204%207'/%3E%3C/svg%3E")}
.sidebar-menu a[href*="/admin/mounts"]::before{-webkit-mask-image:url("data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20viewBox='0%200%2024%2024'%20fill='none'%20stroke='%23000'%20stroke-width='2'%20stroke-linecap='round'%20stroke-linejoin='round'%3E%3Cpath%20d='M4%2020L16%208M14%204v2M20%2010h-2M19%205l-1%201'/%3E%3C/svg%3E");mask-image:url("data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20viewBox='0%200%2024%2024'%20fill='none'%20stroke='%23000'%20stroke-width='2'%20stroke-linecap='round'%20stroke-linejoin='round'%3E%3Cpath%20d='M4%2020L16%208M14%204v2M20%2010h-2M19%205l-1%201'/%3E%3C/svg%3E")}
.sidebar-menu a[href*="/admin/nests"]::before{-webkit-mask-image:url("data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20viewBox='0%200%2024%2024'%20fill='none'%20stroke='%23000'%20stroke-width='2'%20stroke-linecap='round'%20stroke-linejoin='round'%3E%3Cpath%20d='M3%203h7v7H3zM14%203h7v7h-7zM3%2014h7v7H3zM14%2014h7v7h-7z'/%3E%3C/svg%3E");mask-image:url("data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20viewBox='0%200%2024%2024'%20fill='none'%20stroke='%23000'%20stroke-width='2'%20stroke-linecap='round'%20stroke-linejoin='round'%3E%3Cpath%20d='M3%203h7v7H3zM14%203h7v7h-7zM3%2014h7v7H3zM14%2014h7v7h-7z'/%3E%3C/svg%3E")}
@media (max-width:767px){
  .main-sidebar,.left-side{width:min(78vw,270px)!important;transform:translate(-100%,0)!important}
  .sidebar-open .main-sidebar{transform:none!important}
  body.sidebar-open::before{content:"";position:fixed;inset:0;background:rgba(0,0,0,.55);z-index:809;pointer-events:none}
  .box-header .box-tools{position:static!important;margin:12px 0 0!important;padding:0!important}
}
/* kolom cari + tombol di kepala kotak */
.box-header .box-tools,.box-tools form{display:block!important;width:100%!important;min-width:0!important;max-width:none!important;float:none!important}
.box-tools .input-group{display:flex!important;gap:8px;width:100%!important;max-width:none}
.box-tools .input-group .form-control{flex:1;min-width:0;width:auto!important;float:none;height:40px;border-left:3px solid var(--blue,#2d6bff)!important}
.box-tools .input-group-btn{display:flex;gap:8px;width:auto;white-space:nowrap}
.box-tools .input-group-btn .btn,.box-tools .input-group-btn>.btn{display:flex;align-items:center;justify-content:center;height:40px;margin:0!important;float:none;clip-path:none!important;border-radius:18px 0 18px 0!important}
KZ_EOF_ADMIN_CSS
cat > "$D/fx.js" <<'KZ_EOF_FX_JS'
/* Kruzzy FX: Lenis (scroll halus), GSAP (masuk bertahap), Motion (sentuhan), skeleton */
(function(){
  var calm=window.matchMedia&&matchMedia('(prefers-reduced-motion: reduce)').matches;
  var app=!!document.getElementById('ld');
  function load(src,done){var c=document.createElement('script');c.src=src;c.onload=done;document.head.appendChild(c)}
  function stagger(sel){
    var e=document.querySelectorAll(sel);
    if(!calm&&window.gsap&&e.length)gsap.fromTo(e,{opacity:0,y:18},{opacity:1,y:0,duration:.45,ease:'power3.out',stagger:{amount:.35},clearProps:'opacity,transform'});
  }
  function enter(){
    if(!app)return stagger('.content-header,.box,.nav-tabs-custom,.small-box,.info-box');
    var h=location.hash;
    if(h==='#/admin')stagger('.side h4,.side button');
    else if(h==='#/account'){
      ['l-api','l-ssh'].forEach(function(i){var e=document.getElementById(i);if(e&&!e.children.length)e.innerHTML='<i class="sk"></i><i class="sk" style="width:70%"></i>'});
      stagger('#ac .panel');
    }else if(h.indexOf('#/server/')===0)stagger('#sc .cut,#sc .pwr button,#sc .cht');
  }
  if(!calm){
    load('https://cdn.jsdelivr.net/npm/lenis@1.1.14/dist/lenis.min.js',function(){
      var l=new Lenis({lerp:.1,prevent:function(n){return !!(n.matches&&n.matches('.term,.table-responsive,.modal,.main-sidebar,.select2-container,textarea,.ace_editor'))}});
      requestAnimationFrame(function raf(t){l.raf(t);requestAnimationFrame(raf)});
    });
    load('https://cdn.jsdelivr.net/npm/motion@11.11.13/dist/motion.js',function(){
      document.addEventListener('pointerdown',function(e){
        var b=e.target.closest('button,.btn,.sv-c,.arow');
        if(b&&!b.disabled&&!b.classList.contains('eye'))Motion.animate(b,{scale:[1,.95,1]},{duration:.28});
      });
    });
  }
  if(app){
    window.addEventListener('hashchange',enter);
    var list=document.getElementById('sl'),had=false;
    new MutationObserver(function(){var now=!!list.querySelector('.sv-c');if(now&&!had)stagger('.sv-c');had=now}).observe(list,{childList:true});
    return;
  }
  fetch('/kruzzy/boot',{credentials:'same-origin',headers:{Accept:'application/json'}}).then(function(r){return r.json()}).then(function(j){
    var PAL=[['#19f0ff','#2d6bff','#ff2b3d'],['#4aa3ff','#1f5bff','#ff2b3d'],['#d58bff','#7c3aed','#ff2bd6'],['#4be3a0','#19f0ff','#ffd21f'],['#ffd21f','#ff9f1c','#ff2b3d']];
    var p=PAL[(j.theme||{}).pal]||PAL[0],st=document.documentElement.style;
    st.setProperty('--cy',p[0]);st.setProperty('--blue',p[1]);st.setProperty('--red',p[2]);
  }).catch(function(){});
  var menu=document.querySelector('.sidebar-menu');
  if(menu){var li=document.createElement('li');li.innerHTML='<a href="/themes/kruzzy/app.html#/admin/theme"><i class="fa fa-paint-brush"></i> <span>Theme</span></a>';
    menu.insertBefore(li,menu.querySelectorAll('li.header')[1]||null)}
  if(window.gsap)enter();else load('https://cdnjs.cloudflare.com/ajax/libs/gsap/3.12.5/gsap.min.js',enter);
  /* skeleton saat pindah halaman admin */
  function clear(){var k=document.getElementById('kz-skel');if(k)k.remove()}
  document.addEventListener('click',function(e){
    var a=e.target.closest('a[href]');
    if(!a||e.defaultPrevented||e.ctrlKey||e.metaKey||a.target||a.hasAttribute('download')||a.origin!==location.origin||a.getAttribute('href').charAt(0)==='#'||a.pathname.indexOf('/admin')!==0||/export|download/.test(a.pathname))return;
    clear();var k=document.createElement('div');k.id='kz-skel';k.innerHTML='<i style="width:55%"></i><i></i><i style="height:180px"></i><i></i>';document.body.appendChild(k);
    setTimeout(clear,8000);
  });
  window.addEventListener('pageshow',clear);
})();
KZ_EOF_FX_JS
cat > "$D/frame.js" <<'KZ_EOF_FRAME'
/* bingkai (musik tidak putus), latar cadangan, dan ikon inisial */
(function(){
  var doc=document.documentElement;
  function ready(fn){if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',fn);else fn()}
  var boot=fetch('/kruzzy/boot',{credentials:'same-origin',headers:{Accept:'application/json'}}).then(function(r){return r.json()});

  /* "Kruzzy Cpanel" dan "KruzzyCpanel" = KC */
  function initials(n){
    n=String(n||'').trim();
    var caps=/[a-z]/.test(n)?n.match(/[A-Z]/g):null;
    if(!caps)caps=n.split(/[\s_-]+/).filter(Boolean).map(function(w){return w[0].toUpperCase()});
    return caps.slice(0,3).join('')||'P';
  }
  function icon(name){
    var c=document.createElement('canvas');c.width=c.height=192;var x=c.getContext('2d'),t=initials(name);
    var g=x.createLinearGradient(0,0,192,192);g.addColorStop(0,'#19f0ff');g.addColorStop(.5,'#2d6bff');g.addColorStop(1,'#ff2b3d');
    x.fillStyle=g;x.fillRect(0,0,192,192);x.fillStyle='#0c0f19';x.fillRect(10,10,172,172);
    x.fillStyle='#fff';x.textAlign='center';x.textBaseline='middle';x.font='800 '+(t.length>2?68:92)+'px Orbitron,Arial,sans-serif';x.fillText(t,96,102);
    var url=c.toDataURL('image/png');
    ready(function(){
      [].forEach.call(document.querySelectorAll('link[rel*="icon"]'),function(l){l.remove()});
      ['icon','apple-touch-icon'].forEach(function(rel){var l=document.createElement('link');l.rel=rel;l.href=url;document.head.appendChild(l)});
    });
    if(window.MediaMetadata&&navigator.mediaSession)navigator.mediaSession.metadata=new MediaMetadata({title:name,artist:location.hostname,artwork:[{src:url,sizes:'192x192',type:'image/png'}]});
  }
  boot.then(function(j){icon(j.name)}).catch(function(){});
  /* beri tanda jenis tombol bawaan panel (biru, abu, merah, hijau) agar bisa diberi gaya tema */
  function tombol(){
    var t=0;
    function pindai(){
      t=0;
      [].forEach.call(document.querySelectorAll('button[class*="Button"],a[class*="Button"]'),function(e){
        if(e.getAttribute('data-kz'))return;
        var c=(getComputedStyle(e).backgroundColor.match(/[\d.]+/g)||[]).map(Number);
        if(c.length<3||c[3]===0)return;
        var r=c[0],g=c[1],b=c[2],k='grey';
        if(r>150&&g<110&&b<110)k='danger';else if(g>r+30&&g>b+10)k='success';else if(r>180&&g>120&&b<90)k='warn';else if(b>r+50)k='primary';
        e.setAttribute('data-kz',k);
      });
    }
    function tunda(){if(!t)t=setTimeout(pindai,80)}
    new MutationObserver(tunda).observe(document.body,{childList:true,subtree:true});
    pindai();
  }
  function menu(){
    boot.then(function(j){
      var A='/themes/kruzzy/app.html',n=document.createElement('nav');n.id='kz-nav';
      function ic(d){return '<svg viewBox="0 0 24 24"><path d="'+d+'"/></svg>'}
      function link(h,l,d){return '<a href="'+h+'" aria-label="'+l+'" title="'+l+'">'+ic(d)+'</a>'}
      n.innerHTML='<img src="https://apikruzzy.vercel.app/153d32.png" alt=""><b></b>'+link(A+'#/search','Cari','M11 4a7 7 0 1 0 0 14 7 7 0 0 0 0-14zM20 20l-4-4')+link(A+'#/','Server','M12 3l9 5-9 5-9-5zM3 12l9 5 9-5M3 16l9 5 9-5')+(j.admin?link('/admin','Admin','M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6zM12 2v3M12 19v3M2 12h3M19 12h3M5 5l2 2M17 17l2 2M19 5l-2 2M7 17l-2 2'):'')+link(A+'#/account','Akun','M12 4a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM4 21c0-4 3.6-7 8-7s8 3 8 7')+'<button type="button" aria-label="Logout" title="Logout">'+ic('M14 4H5v16h9M10 12h11M17 8l4 4-4 4')+'</button>';
      n.querySelector('b').textContent=String(j.name||'Pterodactyl').toUpperCase();
      n.querySelector('button').onclick=function(){
        var m=document.cookie.match('(?:^|; )XSRF-TOKEN=([^;]*)');
        fetch('/auth/logout',{method:'POST',credentials:'same-origin',headers:{Accept:'application/json','X-Requested-With':'XMLHttpRequest','X-XSRF-TOKEN':m?decodeURIComponent(m[1]):''}}).catch(function(){}).then(function(){location.replace(A+'#/login')});
      };
      document.body.insertBefore(n,document.body.firstChild);
      doc.classList.add('kz-menu');
      var P=[['#19f0ff','#2d6bff','#ff2b3d'],['#4aa3ff','#1f5bff','#ff2b3d'],['#d58bff','#7c3aed','#ff2bd6'],['#4be3a0','#19f0ff','#ffd21f'],['#ffd21f','#ff9f1c','#ff2b3d']][(j.theme||{}).pal]||['#19f0ff','#2d6bff','#ff2b3d'];
      ['--kz-cy','--kz-blue','--kz-red'].forEach(function(k,i){doc.style.setProperty(k,P[i])});
    }).catch(function(){});
  }
  if(/\/shell\.html$/.test(location.pathname))return;

  function jenis(c){
    var m=String(c).match(/[\d.]+/g);if(!m||m.length<3)return '';
    var r=+m[0],g=+m[1],b=+m[2],a=m.length>3?+m[3]:1;if(a<.2)return '';
    var mx=Math.max(r,g,b),mn=Math.min(r,g,b),d=mx-mn;if(d<40)return 'sec';
    var h=mx===r?((g-b)/d+6)%6:mx===g?(b-r)/d+2:(r-g)/d+4;h*=60;
    return h<25||h>335?'danger':(h>70&&h<170?'ok':'pri');
  }
  function tandai(){
    [].forEach.call(document.querySelectorAll('[class*="Button__ButtonStyle"]:not([data-kz])'),function(e){var k=jenis(getComputedStyle(e).backgroundColor);if(k)e.setAttribute('data-kz',k)});
  }
  if(!/\/themes\//.test(location.pathname)){
    var tt=0;ready(function(){tandai();new MutationObserver(function(){cancelAnimationFrame(tt);tt=requestAnimationFrame(tandai)}).observe(document.body,{childList:true,subtree:true})});
  }
  if(window!==window.parent){
    if(location.pathname==='/admin'&&location.search==='?theme'){location.replace('/themes/kruzzy/app.html#/admin/theme');return}
    doc.classList.add('kz-framed');
    ['click','touchend','keydown'].forEach(function(n){document.addEventListener(n,function(){try{parent.kzGesture()}catch(e){}},true)});
    document.addEventListener('click',function(e){var a=e.target.closest&&e.target.closest('a[href]');if(a&&/^https?:$/.test(a.protocol)&&a.origin!==location.origin){a.target='_blank';a.rel='noopener'}},true);
    if(!/^\/(admin|auth|themes)(\/|$)/.test(location.pathname)){ready(menu);ready(tombol)}
    return;
  }
  var no=0;try{no=+sessionStorage.getItem('kz_noframe')||0}catch(e){}
  if(Date.now()-no>60000){location.replace('/themes/kruzzy/shell.html#'+encodeURIComponent(location.pathname+location.search+location.hash));return}

  /* bingkai ditolak server: tetap tampilkan latar kustom di halaman ini */
  if(/\/app\.html$/.test(location.pathname))return;
  boot.then(function(j){
    var t=j.theme||{};if(!t.url||t.mode==='none')return;
    ready(function(){
      var css=document.createElement('style');
      css.textContent='html{background:#06070c!important}body,.wrapper,.content-wrapper,.right-side{background:transparent!important}body::before,body::after{display:none!important}#kz-bg,#kz-dim{position:fixed;inset:0;width:100%;height:100%;object-fit:cover;pointer-events:none}#kz-bg{z-index:-3}#kz-dim{z-index:-2;background:#000}';
      var m=document.createElement(t.mode==='vid'?'video':'img');m.id='kz-bg';
      if(t.mode==='vid'){m.muted=true;m.loop=true;m.autoplay=true;m.playsInline=true}
      m.src=t.url;
      var d=document.createElement('div');d.id='kz-dim';d.style.opacity=t.dim/100;
      document.head.appendChild(css);document.body.appendChild(m);document.body.appendChild(d);
    });
  }).catch(function(){});
})();
KZ_EOF_FRAME
cat > "$D/shell.html" <<'KZ_EOF_SHELL'
<!DOCTYPE html>
<html lang="id">
<head>
<meta charset="UTF-8">
<title>Pterodactyl</title>
<meta name="robots" content="noindex">
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>
html,body{margin:0;height:100%;overflow:hidden;background:#06070c}
#base,#bgv,#bgi,#dim{position:fixed;inset:0;width:100%;height:100%;object-fit:cover;pointer-events:none}
#base{background:radial-gradient(ellipse at 50% 0,#1a1030,transparent 55%),radial-gradient(ellipse at 80% 100%,#2a0710,transparent 50%),#06070c}
#dim{background:#000;opacity:0}
#f{position:fixed;inset:0;width:100%;height:100%;border:0;background:transparent}
#m{border-radius:18px 0 18px 0!important;position:fixed;right:12px;bottom:calc(12px + env(safe-area-inset-bottom,0px));z-index:9;padding:10px 14px;font:700 13px system-ui,sans-serif;background:#0c0f19;color:#19f0ff;border:1px solid #19f0ff;border-radius:8px;opacity:.9}
#tap{position:fixed;inset:0;z-index:20;display:flex;align-items:center;justify-content:center;background:rgba(6,7,12,.75);font:700 18px system-ui,sans-serif;color:#19f0ff}
#sp{position:fixed;inset:0;z-index:15;display:flex;align-items:center;justify-content:center;background:#06070c;transition:opacity .4s}
#sp.out{opacity:0;pointer-events:none}
#spi{width:128px;height:128px;object-fit:cover;border:2px solid #19f0ff;border-radius:30px;box-shadow:0 0 22px rgba(25,240,255,.35);animation:pu 1.2s infinite}
#spi.d{border:0;box-shadow:none;object-fit:contain;border-radius:0;filter:drop-shadow(0 0 14px rgba(25,240,255,.6))}
@keyframes pu{50%{transform:scale(1.06)}}
[hidden]{display:none!important}
</style>
</head>
<body>
<div id="base"></div>
<video id="bgv" muted loop playsinline autoplay hidden></video><img id="bgi" alt="" hidden><div id="dim"></div>
<iframe id="f" title="Panel" allow="clipboard-read; clipboard-write; fullscreen"></iframe>
<div id="sp"><img id="spi" alt=""></div>
<script>(function(){var i=document.getElementById('spi'),c=null;try{c=JSON.parse(localStorage.getItem('kz_ico')||'null')}catch(e){}
if(c&&c.src){i.src=c.src;i.style.objectPosition=c.pos==='default'?'center':c.pos}else{i.src='https://apikruzzy.vercel.app/153d32.png';i.className='d'}})();</script>
<audio id="a" loop preload="auto"></audio>
<button id="m" type="button">♪ OFF</button>
<div id="tap" hidden><span>♪ Ketuk untuk masuk</span></div>
<script src="frame.js?v=__VER__"></script>
<script src="shell.js?v=__VER__"></script>
</body>
</html>
KZ_EOF_SHELL
cat > "$D/shell.js" <<'KZ_EOF_SHELLJS'
(function(){
  var $=function(i){return document.getElementById(i)},f=$('f'),a=$('a'),btn=$('m'),v=$('bgv'),im=$('bgi');
  var MP3='/themes/kruzzy/musik.mp3',TH={mode:'none',url:'',mus:'',dim:45,snd:1,vol:60},bad={},last='';
  var pref=null;try{pref=localStorage.getItem('kz_music')}catch(e){}
  function want(){return pref?pref==='on':!!+TH.snd}
  function label(){btn.textContent=a.paused?'♪ OFF':'♪ ON'}
  function play(){if(want()&&a.paused&&a.getAttribute('src'))a.play().then(function(){$('tap').hidden=true}).catch(function(e){if(e.name==='NotAllowedError')$('tap').hidden=false})}
  window.kzGesture=play;
  var stop=false,coba=0;
  a.onplay=label;
  a.onpause=function(){label();if(document.hidden&&!stop&&want()&&Date.now()-coba>5000){coba=Date.now();setTimeout(play,300)}};
  a.onerror=function(){var u=a.getAttribute('src');if(u){bad[u]=1;source()}};
  /* video selalu bisu; suara hanya dari musik */
  function source(){
    var src=[TH.mus,MP3].filter(function(u){return u&&!bad[u]})[0];
    if(!src){a.removeAttribute('src');a.load();btn.hidden=true;return}
    btn.hidden=false;
    if(a.getAttribute('src')!==src){a.src=src;play()}
  }
  btn.onclick=function(){
    pref=a.paused?'on':'off';
    try{localStorage.setItem('kz_music',pref)}catch(e){}
    stop=pref!=='on';if(pref==='on')play();else a.pause();
  };
  ['click','touchend','keydown'].forEach(function(n){document.addEventListener(n,function(e){if(e.target!==btn)play();if(e.type!=='keydown')setTimeout(function(){$('tap').hidden=true},50)},true)});
  window.kzTheme=function(t){
    Object.assign(TH,t||{});
    var m=TH.url?TH.mode:'none';
    v.hidden=m!=='vid';im.hidden=m!=='img';$('dim').style.opacity=m==='none'?0:TH.dim/100;
    if(m==='vid'){if(v.getAttribute('src')!==TH.url)v.src=TH.url;v.muted=true;v.play().catch(function(){})}else v.pause();
    if(m==='img'&&im.getAttribute('src')!==TH.url)im.src=TH.url;
    bad={};a.volume=TH.vol/100;source();
  };
  document.addEventListener('visibilitychange',function(){if(!document.hidden&&!v.hidden)v.play().catch(function(){})});
  if('mediaSession' in navigator){
    navigator.mediaSession.setActionHandler('play',function(){pref='on';stop=false;a.play()});
    navigator.mediaSession.setActionHandler('pause',function(){pref='off';stop=true;a.pause()});
  }
  function wanted(){var p='/';try{p=decodeURIComponent(location.hash.slice(1))||'/'}catch(e){}return /^\/(?![\/\\])/.test(p)&&p.indexOf('/themes/kruzzy/shell.html')!==0?p:'/'}
  function publik(l){
    if(l.pathname==='/themes/kruzzy/app.html'){
      var h=l.hash.slice(1)||'/',m=h.match(/^\/server\/[A-Za-z0-9_-]+/);
      if(m)return m[0];
      return {'/login':'/auth/login','/account':'/account','/admin/theme':'/admin?theme'}[h]||'/';
    }
    var q=l.search.replace(/([?&])asli(=[^&]*)?(&|$)/,'$1').replace(/[?&]$/,'');
    return l.pathname+q+l.hash;
  }
  function sync(){
    try{
      var l=f.contentWindow.location;if(l.href==='about:blank')return;
      var p=l.pathname+l.search+l.hash;
      if(p!==last){last=p;history.replaceState(null,'',publik(l))}
      if(f.contentDocument.title)document.title=f.contentDocument.title;
    }catch(e){}
  }
  var first=wanted();
  function selesai(){var p=$('sp');if(!p)return;p.classList.add('out');setTimeout(function(){p.remove()},500)}
  f.addEventListener('load',function(){setTimeout(selesai,250)},{once:true});setTimeout(selesai,7000);
  try{history.replaceState(null,'',publik(new URL(first,location.origin)))}catch(e){}
  fetch('/auth/login',{credentials:'same-origin'}).then(function(r){
    var x=r.headers.get('x-frame-options')||'',c=r.headers.get('content-security-policy')||'';
    if(/deny/i.test(x)||/frame-ancestors\s+'none'/i.test(c)){sessionStorage.setItem('kz_noframe',Date.now());location.replace(first);return}
    sessionStorage.removeItem('kz_noframe');
    f.src=first;f.onload=sync;setInterval(sync,500);
  }).catch(function(){f.src=first;f.onload=sync;setInterval(sync,500)});
  window.addEventListener('hashchange',function(){if(!/shell\.html$/.test(location.pathname))return;var p=wanted();if(p!==last)f.src=p});
  fetch('/kruzzy/boot',{credentials:'same-origin',headers:{Accept:'application/json'}}).then(function(r){return r.json()}).then(function(j){window.kzTheme(j.theme)}).catch(function(){source()});
})();
KZ_EOF_SHELLJS
MP3="$P/storage/kruzzy-musik.mp3"
if [ -n "${MUSIK:-}" ]; then cp "$MUSIK" "$MP3"; fi
cat > "$P/routes/kruzzy.php" <<'KZ_EOF_ROUTES_PHP'
<?php

// Rute tema Kruzzy. Dimuat dari routes/base.php (middleware web + sesi login).
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Route;
use Pterodactyl\Http\Middleware\RequireTwoFactorAuthentication;

Route::get('/kruzzy/boot', function (Request $request) {
    $file = storage_path('app/kruzzy-theme.json');
    $user = $request->user();

    return response()->json([
        'sitekey' => config('recaptcha.website_key'),
        'name' => config('app.name'),
        'recaptcha' => (bool) config('recaptcha.enabled', false),
        'theme' => is_file($file) ? json_decode(file_get_contents($file), true) : null,
        'admin' => (bool) ($user?->root_admin),
        'use_totp' => (bool) ($user?->use_totp),
    ]);
})->withoutMiddleware(['auth', RequireTwoFactorAuthentication::class]);

Route::get('/kruzzy/stats', function (Request $request) {
    abort_unless((bool) $request->user()?->root_admin, 403);

    $mem = [];
    foreach (@file('/proc/meminfo') ?: [] as $line) {
        if (preg_match('/^(\w+):\s+(\d+)/', $line, $m)) {
            $mem[$m[1]] = (int) $m[2] * 1024;
        }
    }
    $cpuTimes = function () {
        $line = @file('/proc/stat')[0] ?? '';
        $v = array_map('intval', array_slice(preg_split('/\s+/', trim($line)), 1, 8));

        return count($v) < 5 ? null : [array_sum($v), $v[3] + $v[4]];
    };
    $a = $cpuTimes();
    usleep(200000);
    $b = $cpuTimes();
    $cpu = ($a && $b && $b[0] > $a[0]) ? round(100 * (1 - ($b[1] - $a[1]) / ($b[0] - $a[0])), 1) : 0;
    $total = (int) @disk_total_space(base_path());
    $up = @file_get_contents('/proc/uptime');

    return response()->json([
        'ram_total' => $mem['MemTotal'] ?? 0,
        'ram_used' => ($mem['MemTotal'] ?? 0) - ($mem['MemAvailable'] ?? 0),
        'cpu' => $cpu,
        'cores' => preg_match_all('/^processor/m', (string) @file_get_contents('/proc/cpuinfo')),
        'disk_total' => $total,
        'disk_used' => $total - (int) @disk_free_space(base_path()),
        'uptime' => $up ? (int) $up : 0,
        'nodes' => \Pterodactyl\Models\Node::query()->count(),
        'servers' => \Pterodactyl\Models\Server::query()->count(),
        'users' => \Pterodactyl\Models\User::query()->count(),
        'version' => config('app.version'),
    ]);
});

Route::post('/kruzzy/musik', function (Request $request) {
    abort_unless((bool) $request->user()?->root_admin, 403);

    $file0 = storage_path('app/kruzzy-theme.json');
    $old = is_file($file0) ? json_decode(file_get_contents($file0), true) : [];
    if (!empty($old['own']) && (int) $request->user()->id !== 1) {
        return response()->json(['message' => 'Dilarang: tema hanya bisa diubah admin utama (ID 1).'], 403);
    }
    $request->validate(['lagu' => 'required|file|max:30720|mimetypes:audio/mpeg,audio/mp4,audio/x-m4a,audio/ogg,video/mp4,video/webm,audio/webm,image/png,image/jpeg,image/gif,image/webp']);

    $file = $request->file('lagu');
    $ext = strtolower($file->getClientOriginalExtension());
    abort_unless(in_array($ext, ['mp3', 'mp4', 'm4a', 'ogg', 'webm', 'png', 'jpg', 'jpeg', 'gif', 'webp'], true), 422);
    $name = 'lagu' . time() . '.' . $ext;
    $dir = storage_path('app/kruzzy-musik');
    $file->move($dir, $name);

    if ($request->input('jenis') === 'musik') {
        $mp3 = 'lagu' . time() . 'a.mp3';
        $p = new \Symfony\Component\Process\Process(['/usr/bin/ffmpeg', '-nostdin', '-y', '-i', "$dir/$name", '-vn', '-b:a', '128k', "$dir/$mp3"]);
        $p->setTimeout(120);
        $p->run();
        if (! $p->isSuccessful()) {
            return response()->json(['message' => 'Gagal mengambil audio. Pastikan ffmpeg terpasang dan file punya suara.'], 422);
        }
        @unlink("$dir/$name");
        $name = $mp3;
    }

    return response()->json(['url' => url('/kruzzy/lagu/' . $name)]);
});

Route::get('/kruzzy/lagu/{name}', function (string $name) {
    $path = storage_path('app/kruzzy-musik/' . $name);
    abort_unless(is_file($path), 404);

    return response()->file($path);
})->where('name', 'lagu[0-9]+a?\.(mp3|mp4|m4a|ogg|webm|png|jpg|jpeg|gif|webp)')->withoutMiddleware(['auth', RequireTwoFactorAuthentication::class]);

Route::post('/kruzzy/theme', function (Request $request) {
    abort_unless((bool) $request->user()?->root_admin, 403);

    $file0 = storage_path('app/kruzzy-theme.json');
    $old = is_file($file0) ? json_decode(file_get_contents($file0), true) : [];
    if (!empty($old['own']) && (int) $request->user()->id !== 1) {
        return response()->json(['message' => 'Dilarang: tema hanya bisa diubah admin utama (ID 1).'], 403);
    }

    $data = $request->validate([
        'pal' => 'required|integer|between:0,4',
        'mode' => 'required|in:none,img,vid',
        'url' => ['nullable', 'string', 'max:600', 'regex:~^https?://[^\s"\'<>]+$~'],
        'mus' => ['nullable', 'string', 'max:600', 'regex:~^https?://[^\s"\'<>]+$~'],
        'ico' => ['nullable', 'string', 'max:600', 'regex:~^https?://[^\s"\'<>]+$~'],
        'pos' => 'required|in:default,top,center,bottom',
        'own' => 'required|integer|between:0,1',
        'dim' => 'required|integer|between:0,85',
        'ga' => 'required|integer|between:40,100',
        'snd' => 'required|integer|between:0,1',
        'vol' => 'required|integer|between:0,100',
        'lgl' => ['nullable', 'string', 'max:600', 'regex:~^https?://[^\s"\'<>]+$~'],
        'lgn' => 'required|string|max:40',
    ]);
    // Laravel mengubah string kosong menjadi null.
    $data['url'] ??= '';
    $data['lgl'] ??= '';
    $data['mus'] ??= '';
    $data['ico'] ??= '';
    if ((int) $request->user()->id !== 1) {
        $data['own'] = 0;
    }
    file_put_contents(storage_path('app/kruzzy-theme.json'), json_encode($data), LOCK_EX);

    return response()->json(['ok' => true]);
});
KZ_EOF_ROUTES_PHP

sed -i "s/__VER__/$VER/g" "$D/app.html" "$D/shell.html"
sed -i "s#themes/kruzzy#themes/$NAMA#g" "$D"/*
if [ -f "$MP3" ]; then cp "$MP3" "$D/musik.mp3"; fi
chmod 755 "$D"; chmod 644 "$D"/* "$P/routes/kruzzy.php"
chown -R --reference="$P/public" "$D"
chown --reference="$R" "$P/routes/kruzzy.php"
php -l "$P/routes/kruzzy.php" >/dev/null

# sambungkan ke panel
sed -i "0,/^Route::/s##$REQ\nRoute::#" "$R"
sed -i "s#<head>#<head>\n        <script src=\"/themes/$NAMA/redirect.js?v=$VER\"></script>#" "$W"
sed -i "s#</head>#    <link rel=\"stylesheet\" href=\"/themes/$NAMA/kruzzy.css?v=$VER\">\n    </head>#" "$W"
[ -f "$A" ] && sed -i "s#</head>#    <link rel=\"stylesheet\" href=\"/themes/$NAMA/admin.css?v=$VER\">\n    </head>#" "$A"
[ -f "$A" ] && sed -i "s#</head>#    <script defer src=\"/themes/$NAMA/fx.js?v=$VER\"></script>\n    </head>#" "$A"
sed -i "s#<head>#<head>\n        <script src=\"/themes/$NAMA/frame.js?v=$VER\"></script>#" "$W"
if [ -f "$A" ]; then sed -i "s#<head>#<head>\n        <script src=\"/themes/$NAMA/frame.js?v=$VER\"></script>#" "$A"; fi
grep -qF "$REQ" "$R"
grep -q "themes/$NAMA/redirect.js" "$W"
php -l "$R" >/dev/null
# pasang ffmpeg dan ubah musik mp4 yang sudah diunggah menjadi mp3
command -v ffmpeg >/dev/null 2>&1 || { echo "Memasang ffmpeg..."; apt-get install -y ffmpeg >/dev/null 2>&1 || echo "ffmpeg gagal dipasang: jalankan 'apt install ffmpeg'."; }
TJ="$P/storage/app/kruzzy-theme.json"
if command -v ffmpeg >/dev/null 2>&1 && [ -f "$TJ" ]; then
  LG="$(grep -oE '"mus":"[^"]*"' "$TJ" | grep -oE 'lagu[0-9]+\.(mp4|webm)' || true)"
  if [ -n "$LG" ] && [ -f "$P/storage/app/kruzzy-musik/$LG" ]; then
    BR="${LG%.*}a.mp3"
    if ffmpeg -nostdin -y -i "$P/storage/app/kruzzy-musik/$LG" -vn -b:a 128k "$P/storage/app/kruzzy-musik/$BR" >/dev/null 2>&1; then
      chown --reference="$TJ" "$P/storage/app/kruzzy-musik/$BR"; chmod 644 "$P/storage/app/kruzzy-musik/$BR"
      sed -i -E "s/(\"mus\":\"[^\"]*)$LG/\\1$BR/" "$TJ"
      echo "Musik diubah jadi audio saja: $BR"
    fi
  fi
fi
segarkan
(cd "$P" && php artisan route:list) | grep 'kruzzy/boot' >/dev/null
trap - ERR
atur_frame DENY SAMEORIGIN
frame_panel DENY SAMEORIGIN
sleep 2
cek_frame
echo "Link: /themes/$NAMA/app.html"
echo "Tema terpasang. Buka panel lalu muat ulang halamannya."
