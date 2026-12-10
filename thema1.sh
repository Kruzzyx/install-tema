#!/usr/bin/env bash
# Kruzzy Theme untuk Pterodactyl 1.x
# SATU FILE, TEKS BIASA (tanpa base64): login.html, dashboard.html, kruzzy-live.js, dan redirect.js
# ada di dalam file ini. Video diambil dari VIDEO_URL (GitHub) atau dari video.mp4 di folder yang sama.
#
# Pakai:
#   sudo bash thema.sh install [--dry-run] [--video=/lokasi/video.mp4] [--video-url=https://.../video.mp4]
#                              [--link=https://.../login.mp4] [--name="Kruzzy"] [--hd=720 (opsional, perbesar video)] [--no-ask]
#                              [--panel=/var/www/pterodactyl] [--url=https://panel.kamu.com] [--skip-check]
#   sudo bash thema.sh uninstall | status | doctor | log
#   sudo bash thema.sh video /lokasi/video-baru.mp4     (atau link http...)
#   sudo bash thema.sh login [--link=https://.../video.mp4] [--name="Teks"]   (tanpa opsi = tampilkan pengaturan)
#
# Nama panel (Legal by @cwokece) ikut Admin > Settings > Company Name. Link video dan teks login juga bisa
# diubah admin dari tema: menu Pengaturan > Tampilan login.
if [ -z "${BASH_VERSION:-}" ]; then echo "Jalankan dengan bash: sudo bash thema.sh install"; exit 1; fi
set -uo pipefail
KZ_VER="1.3"

# ISI LINK VIDEO KAMU DI SINI (link "raw" GitHub), contoh:
# VIDEO_URL="https://raw.githubusercontent.com/USERNAME/REPO/main/video.mp4"
VIDEO_URL="https://raw.githubusercontent.com/Kruzzyx/install-tema/refs/heads/main/video.mp4"

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PANEL_DIR="${PANEL_DIR:-}"
DEST=""; WRAP=""; ALAYOUT=""; BK_ROOT=""
VIDEO_ARG=""; VIDEO_URL_ARG=""; URL_ARG=""; POS=""; DRY=0; SKIP_CHECK=0; CREATED_DEST=0; BK=""; SRC=""; TMPD=""; VIDEO=""; MULTI=""
NO_ASK=0; HD=0; HD_TARGET=720; LINK_ARG=""; LINK_SET=0; NAME_ARG=""; NAME_SET=0
MB='<!-- KRUZZY-THEME:BEGIN -->'
ME='<!-- KRUZZY-THEME:END -->'
AB='<!-- KRUZZY-ADMIN:BEGIN -->'
AE='<!-- KRUZZY-ADMIN:END -->'

if touch /var/log/kruzzy-theme.log 2>/dev/null; then LOG=/var/log/kruzzy-theme.log; else LOG="$HERE/kruzzy-theme.log"; fi

log() { printf '%s [%s] %s\n' "$(date '+%F %T')" "$1" "$2" >> "$LOG"; }
say() { printf '%s\n' "$1"; log INFO "$1"; }
ok()  { printf '  [OK]    %s\n' "$1"; log OK "$1"; }
bad() { printf '  [GAGAL] %s\n' "$1"; log ERROR "$1"; }
warn() { printf '  [PERINGATAN] %s\n' "$1"; log WARN "$1"; }

web_user()  { stat -c %U "$PANEL_DIR/public" 2>/dev/null || echo root; }
web_group() { stat -c %G "$PANEL_DIR/public" 2>/dev/null || echo root; }

artisan() { # jalankan sebagai user web supaya file cache/log tidak jadi milik root
  local u; u="$(web_user)"
  if [ "$u" != root ] && command -v su >/dev/null 2>&1 && su -s /bin/sh -c "cd '$PANEL_DIR' && php artisan $*" "$u"; then return 0; fi
  (cd "$PANEL_DIR" && php artisan "$@")
}

rollback() {
  log WARN "rollback dimulai"
  if [ -n "$BK" ] && [ -n "$WRAP" ] && [ -f "$BK/wrapper.blade.php" ]; then
    cat "$BK/wrapper.blade.php" > "$WRAP" && log INFO "wrapper.blade.php dikembalikan dari $BK" || log ERROR "gagal mengembalikan wrapper dari $BK"
  fi
  if [ -n "$BK" ] && [ -n "$ALAYOUT" ] && [ -f "$BK/admin.blade.php" ]; then
    cat "$BK/admin.blade.php" > "$ALAYOUT" && log INFO "layouts/admin.blade.php dikembalikan dari $BK" || log ERROR "gagal mengembalikan layouts/admin.blade.php"
  fi
  if [ "$CREATED_DEST" = 1 ] && [ -n "$DEST" ] && [ -d "$DEST" ]; then rm -rf "$DEST" && log INFO "folder tema dihapus"; fi
  if [ -n "$PANEL_DIR" ] && [ -f "$PANEL_DIR/artisan" ]; then artisan view:clear >> "$LOG" 2>&1 || true; fi
  log WARN "rollback selesai"
}
die() {
  bad "$1"; echo
  if [ -n "$BK" ]; then echo "Pemasangan dibatalkan dan panel dikembalikan seperti semula."; else echo "Pemasangan dibatalkan. Panel tidak diubah."; fi
  echo "Detail error ada di log: $LOG"
  rollback; exit 1
}
step() { # jalankan perintah dan catat outputnya ke log
  log CMD "$*"
  [ "$DRY" = 1 ] && return 0
  local out rc; out="$("$@" 2>&1)"; rc=$?
  [ -n "$out" ] && printf '%s\n' "$out" >> "$LOG"
  [ $rc -ne 0 ] && log ERROR "perintah gagal ($rc): $*"
  return $rc
}

setpaths() {
  DEST="$PANEL_DIR/public/themes/kruzzy"
  WRAP="$PANEL_DIR/resources/views/templates/wrapper.blade.php"
  ALAYOUT="$PANEL_DIR/resources/views/layouts/admin.blade.php"
  BK_ROOT="$PANEL_DIR/storage/kruzzy-backup"
}
is_panel() { [ -f "$1/artisan" ] && [ -f "$1/resources/views/templates/wrapper.blade.php" ]; }
detect_panel() {
  local c found n
  if [ -z "$PANEL_DIR" ]; then
    for c in /var/www/pterodactyl /var/www/panel /srv/pterodactyl /var/www/html/pterodactyl; do
      if is_panel "$c"; then PANEL_DIR="$c"; break; fi
    done
  fi
  if [ -z "$PANEL_DIR" ]; then
    found=""
    while IFS= read -r c; do is_panel "$(dirname "$c")" && found="$found$(dirname "$c")"$'\n'; done < <(find /var/www /srv /opt /home -maxdepth 3 -name artisan -type f 2>/dev/null)
    n="$(printf '%s' "$found" | grep -c .)"
    if [ "$n" = 1 ]; then PANEL_DIR="$(printf '%s' "$found" | head -n1)"; elif [ "$n" -gt 1 ]; then MULTI="$(printf '%s' "$found" | tr '\n' ' ')"; fi
  fi
  PANEL_DIR="${PANEL_DIR:-/var/www/pterodactyl}"
  setpaths
}

pm_install() { # pasang paket lewat apt/dnf/yum
  if command -v apt-get >/dev/null 2>&1; then step env DEBIAN_FRONTEND=noninteractive apt-get install -y "$@"
  elif command -v dnf >/dev/null 2>&1; then step dnf install -y "$@"
  elif command -v yum >/dev/null 2>&1; then step yum install -y "$@"
  else return 1; fi
}
ensure_deps() {
  local need="" c pkgs=""
  for c in awk sed grep sha256sum stat mktemp chown cp php; do command -v "$c" >/dev/null 2>&1 || need="$need $c"; done
  if [ -z "$need" ]; then ok "semua dependensi sudah ada"; return 0; fi
  log WARN "dependensi kurang:$need"
  case " $need " in *" php "*) die "php tidak ditemukan. Ini bukan server panel Pterodactyl yang valid." ;; esac
  for c in $need; do
    case "$c" in awk) pkgs="$pkgs gawk" ;; sed) pkgs="$pkgs sed" ;; grep) pkgs="$pkgs grep" ;; *) pkgs="$pkgs coreutils" ;; esac
  done
  say "Memasang dependensi otomatis:$pkgs"
  # shellcheck disable=SC2086
  pm_install $pkgs || die "Gagal memasang dependensi otomatis:$pkgs (pasang manual lalu ulangi)."
  for c in $need; do command -v "$c" >/dev/null 2>&1 || die "Dependensi '$c' masih tidak ada setelah dipasang."; done
  ok "dependensi terpasang:$pkgs"
}

# ---------------------------------------------------------------------------
# Isi tema (teks biasa). Ditulis ke folder sementara lalu diverifikasi checksum-nya.
# ---------------------------------------------------------------------------
write_files() {
  TMPD="$(mktemp -d /tmp/kruzzy.XXXXXX)" || die "Gagal membuat folder sementara."
  trap 'rm -rf "$TMPD"' EXIT
  SRC="$TMPD/isi"; mkdir -p "$SRC" || die "Gagal membuat folder sementara."
  cat > "$SRC/login.html" <<'KZ_EOF_LOGIN_HTML'
<!DOCTYPE html>
<html lang="id">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>Selamat Datang Di Pterodactyl Kruzzy</title>
<style>
:root {
  --bg: #04060f;
  --text: #eaf2ff;
  --muted: #9db8e6;
  --b1: #2f7bff;
  --b2: #38c6ff;
  --line: rgba(165, 205, 255, 0.30);
}
* { box-sizing: border-box; margin: 0; padding: 0; -webkit-tap-highlight-color: transparent; }
body { background: var(--bg); color: var(--text); font-family: 'Roboto', 'Segoe UI', system-ui, sans-serif; overflow: hidden; height: 100vh; height: 100svh; }

/* ===== LOADER ===== */
#loader {
  position: fixed; inset: 0; z-index: 300; background: #000;
  display: flex; flex-direction: column; align-items: center; justify-content: center;
  transition: opacity .9s ease, visibility .9s;
}
#loader.done { opacity: 0; visibility: hidden; }
#stars { position: absolute; inset: 0; overflow: hidden; }
#stars i { position: absolute; width: 2px; height: 2px; border-radius: 50%; background: #bfe0ff; animation: tw 3s ease-in-out infinite; }
@keyframes tw { 50% { opacity: .1; } }
.meteor {
  position: absolute; height: 2px; border-radius: 2px; transform-origin: left center; transform: rotate(145deg); opacity: 0;
  background: linear-gradient(90deg, rgba(255,255,255,0), rgba(190,225,255,.9) 70%, #fff);
  box-shadow: 0 0 8px 1px rgba(160,210,255,.7); animation: fall 1.2s linear forwards;
}
@keyframes fall {
  0% { opacity: 0; transform: rotate(145deg) translateX(0); }
  12% { opacity: 1; }
  100% { opacity: 0; transform: rotate(145deg) translateX(480px); }
}
.bh { position: relative; width: min(440px, 100vw); aspect-ratio: 440 / 300; margin-bottom: 8px; }
.bh canvas { position: absolute; inset: 0; width: 100%; height: 100%; }
.ring { position: absolute; border-radius: 50%; border: 1px solid rgba(120,190,255,.14); left: 50%; top: 50%; transform: translate(-50%, -50%); }
.r1 { width: 330px; height: 330px; } .r2 { width: 500px; height: 500px; }
.ltitle { position: relative; font-size: 34px; font-weight: 200; letter-spacing: 6px; color: #e4f1ff; text-shadow: 0 0 22px rgba(80,170,255,.6); }
.track { position: relative; width: 290px; height: 2px; margin-top: 26px; background: rgba(255,255,255,.14); }
.fill { height: 100%; width: 0; background: linear-gradient(90deg, transparent, #5ec2ff); }
.knob { position: absolute; top: 50%; left: 0; width: 12px; height: 12px; border-radius: 50%; background: #fff; transform: translate(-50%, -50%); box-shadow: 0 0 12px 3px rgba(80,180,255,.95); }
.pct { position: relative; margin-top: 16px; font-size: 12px; letter-spacing: 3px; color: #9fc4f0; }

/* ===== SOUND PILL ===== */
#snd {
  position: fixed; top: calc(14px + env(safe-area-inset-top, 0px)); right: 14px; z-index: 400;
  display: flex; align-items: center; gap: 8px; padding: 11px 18px; color: var(--text); font-size: 14px; cursor: pointer;
  background: rgba(8,16,40,.65); border: 1px solid var(--line); border-radius: 999px;
  backdrop-filter: blur(10px); -webkit-backdrop-filter: blur(10px);
}

#snd svg { width: 18px; height: 18px; flex: none; }
#snd.on svg { color: #5ec2ff; }
#snd.on .slash { display: none; }
#snd .eq { display: none; gap: 2px; align-items: flex-end; height: 14px; }
#snd.on .eq { display: flex; }
.eq i { width: 3px; height: 4px; border-radius: 2px; background: #5ec2ff; animation: eq .9s ease-in-out infinite; }
.eq i:nth-child(2) { animation-delay: .2s; } .eq i:nth-child(3) { animation-delay: .45s; }
@keyframes eq { 0%, 100% { height: 4px; } 50% { height: 14px; } }

/* ===== BACKGROUND ===== */
.hero { position: fixed; inset: 0; overflow: hidden; }
.bgfx { position: absolute; inset: 0; overflow: hidden; background: linear-gradient(135deg, #04163f, #0a3a8f 50%, #061a4d); }
.bgfx::before {
  content: ""; position: absolute; inset: -30%; will-change: transform;
  background: radial-gradient(circle at 30% 20%, rgba(56,198,255,.28), transparent 45%);
  animation: drift 16s ease-in-out infinite alternate;
}
@keyframes drift { to { transform: translate3d(18%, 14%, 0) scale(1.15); } }
#bgv { position: absolute; inset: 0; width: 100%; height: 100%; object-fit: cover; z-index: 1; opacity: 0; transform: translateZ(0); transition: opacity 1s ease; }
#bgv.ready { opacity: 1; }
.shade { position: absolute; inset: 0; z-index: 2; background: linear-gradient(180deg, rgba(0,0,0,0) 40%, rgba(2,8,24,.55) 100%); }

/* ===== FAB (ikon login) ===== */
#fab {
  position: fixed; right: 18px; bottom: calc(26px + env(safe-area-inset-bottom, 0px)); z-index: 150;
  width: 52px; height: 52px; border-radius: 50%; border: 1px solid rgba(190,225,255,.55);
  display: flex; align-items: center; justify-content: center; color: #fff; cursor: pointer;
  background: linear-gradient(145deg, rgba(120,180,255,.40), rgba(30,90,220,.28));
  backdrop-filter: blur(14px) saturate(150%); -webkit-backdrop-filter: blur(14px) saturate(150%);
  box-shadow: 0 8px 28px rgba(20,80,220,.55), inset 0 1px 0 rgba(255,255,255,.5);
  touch-action: none; user-select: none; -webkit-user-select: none; -webkit-touch-callout: none;
  opacity: 0; transform: scale(.6); pointer-events: none;
  transition: opacity .5s, transform .35s cubic-bezier(.3,1.6,.5,1);
}
#fab.ready { opacity: 1; transform: scale(1); pointer-events: auto; }
#fab svg { width: 24px; height: 24px; pointer-events: none; }
#fab::after { content: ""; position: absolute; inset: -6px; border-radius: 50%; border: 2px solid rgba(90,190,255,.55); animation: ping 2.4s ease-out infinite; pointer-events: none; }
@keyframes ping { from { transform: scale(.9); opacity: .9; } to { transform: scale(1.35); opacity: 0; } }
#fab.holding { transform: scale(.88); transition: transform .45s linear; }
#fab.drag { transform: scale(1.18); box-shadow: 0 0 0 4px rgba(90,190,255,.5), 0 12px 40px rgba(40,140,255,.9); transition: transform .2s; }
body.open #fab { opacity: 0; pointer-events: none; transform: scale(.6); }
#hint {
  position: fixed; left: 0; top: 0; text-align: center; z-index: 149;
  max-width: 220px; padding: 9px 14px; font-size: 12.5px; line-height: 1.4; color: var(--text);
  background: rgba(8,20,50,.6); border: 1px solid var(--line); border-radius: 14px;
  backdrop-filter: blur(10px); -webkit-backdrop-filter: blur(10px);
  opacity: 0; transform: translateY(6px); transition: opacity .5s, transform .5s; pointer-events: none;
}
#hint.show { opacity: 1; transform: none; }

/* ===== OVERLAY + MODAL ===== */
#overlay {
  position: fixed; inset: 0; z-index: 160; background: rgba(3,10,30,.35);
  backdrop-filter: blur(12px); -webkit-backdrop-filter: blur(12px);
  opacity: 0; visibility: hidden; transition: opacity .35s, visibility .35s;
}
body.open #overlay { opacity: 1; visibility: visible; }
#modal {
  position: fixed; z-index: 170; top: 50%; left: 50%; width: min(92vw, 400px);
  transform: translate(-50%, -46%) scale(.94); opacity: 0; visibility: hidden;
  transition: transform .4s cubic-bezier(.2,1.2,.4,1), opacity .3s, visibility .3s;
  padding: 26px 24px 22px; border-radius: 30px; overflow: hidden;
  background: linear-gradient(150deg, rgba(130,190,255,.26), rgba(30,90,220,.14) 55%, rgba(60,170,255,.18));
  border: 1px solid rgba(180,220,255,.45);
  backdrop-filter: blur(26px) saturate(160%); -webkit-backdrop-filter: blur(26px) saturate(160%);
  box-shadow: 0 24px 70px rgba(5,30,110,.65), 0 0 50px rgba(56,150,255,.25), inset 0 1px 0 rgba(255,255,255,.55), inset 0 -1px 0 rgba(120,190,255,.2);
}
#modal::before { content: ""; position: absolute; left: -20%; top: -45%; width: 140%; height: 70%; background: radial-gradient(ellipse, rgba(255,255,255,.22), transparent 65%); pointer-events: none; }
body.open #modal { transform: translate(-50%, -50%) scale(1); opacity: 1; visibility: visible; }
.x { position: absolute; top: 14px; right: 14px; width: 34px; height: 34px; border-radius: 50%; border: 1px solid var(--line); background: rgba(255,255,255,.08); color: var(--text); font-size: 18px; cursor: pointer; }
.head { position: relative; display: flex; flex-direction: column; align-items: center; gap: 2px; margin: 8px 0 24px; padding-right: 30px; padding-left: 30px; text-align: center; }
.row { display: flex; justify-content: center; flex-wrap: wrap; gap: 2px 8px; line-height: 1.15; }
.w {
  display: inline-block; color: #fff; opacity: .4; filter: blur(7px);
  transition: filter .5s ease, opacity .5s ease, text-shadow .5s ease;
}
.row.a { --fs: 21px; } .row.b { --fs: 32px; }
.row .w { font-size: var(--fs); }
.row.a .w { font-weight: 400; letter-spacing: 1.5px; color: #cfe3ff; }
.row.b .w { font-weight: 700; letter-spacing: .5px; }
.row.b .w:not(:first-child) { color: #8fd8ff; }
.row .br { flex: 0 0 100%; height: 0; }
.w.on { opacity: 1; filter: none; text-shadow: 0 0 18px rgba(90,190,255,.75); }
@media (prefers-reduced-motion: reduce) { .w { filter: none; opacity: 1; } }
label { position: relative; display: block; font-size: 11.5px; letter-spacing: 3px; color: var(--muted); margin-bottom: 9px; }
.field { position: relative; margin-bottom: 16px; }
input {
  width: 100%; height: 54px; padding: 0 18px; font-size: 16px; color: #fff;
  background: rgba(255,255,255,.09); border: 1px solid rgba(190,225,255,.28); border-radius: 18px;
  box-shadow: inset 0 2px 8px rgba(0,20,80,.25); transition: border-color .2s, box-shadow .2s, background .2s;
}
input:focus { outline: none; background: rgba(255,255,255,.13); border-color: #6cc8ff; box-shadow: 0 0 0 3px rgba(80,170,255,.32), inset 0 2px 8px rgba(0,20,80,.25); }
.eye { position: absolute; right: 16px; top: 50%; transform: translateY(-50%); background: none; border: 0; color: #bfe0ff; font-size: 14px; cursor: pointer; }
.login-btn {
  position: relative; overflow: hidden; width: 100%; height: 56px; margin-top: 4px; border: 0; border-radius: 20px; cursor: pointer;
  font-size: 16px; font-weight: 700; letter-spacing: 3px; color: #fff;
  background: linear-gradient(90deg, var(--b1), var(--b2));
  box-shadow: 0 10px 30px rgba(40,130,255,.55), inset 0 1px 0 rgba(255,255,255,.5); transition: transform .15s;
}
.login-btn::after { content: ""; position: absolute; top: 0; left: -60%; width: 40%; height: 100%; background: linear-gradient(100deg, transparent, rgba(255,255,255,.45), transparent); transform: skewX(-20deg); animation: sweep 3.2s ease-in-out infinite; }
@keyframes sweep { 0%, 55% { left: -60%; } 100% { left: 130%; } }
.login-btn:active { transform: scale(.98); }
.login-btn.busy { cursor: progress; opacity: .9; }
.login-btn.busy::before { content: ""; display: inline-block; width: 15px; height: 15px; margin-right: 10px; vertical-align: -2px; border: 2px solid rgba(255,255,255,.35); border-top-color: #fff; border-radius: 50%; animation: kzspin .8s linear infinite; }
@keyframes kzspin { to { transform: rotate(360deg); } }
.kzlogo { position: relative; display: grid; place-items: center; width: 54px; height: 54px; margin: -4px 0 12px; border-radius: 16px; font-size: 30px; font-weight: 800; color: #fff; background: linear-gradient(135deg, var(--b1), var(--b2)); box-shadow: 0 0 34px rgba(56,150,255,.6), inset 0 1px 0 rgba(255,255,255,.5); }
.msg { min-height: 18px; margin-top: 12px; font-size: 13px; text-align: center; color: #ff9a9a; }
.links { position: relative; display: flex; justify-content: space-between; margin-top: 10px; font-size: 14px; }
.links a { color: #bcd9ff; text-decoration: none; }
.copy { position: relative; text-align: center; color: #86a4d6; font-size: 12px; margin-top: 16px; }
</style>
</head>
<body class="loading">

<div id="snd" role="button" tabindex="0">
  <svg id="sico" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M9 18V5l12-2v13"/><circle cx="6" cy="18" r="3"/><circle cx="18" cy="16" r="3"/><path class="slash" d="M3 3l18 18"/></svg>
  <span class="eq"><i></i><i></i><i></i></span>
  <span id="stxt">Ketuk untuk suara</span>
</div>

<!-- LOADER -->
<div id="loader">
  <div id="stars"></div>
  <div class="bh">
    <div class="ring r2"></div><div class="ring r1"></div>
    <canvas id="bhc"></canvas>
  </div>
  <div class="kzlogo" id="kzlogo" aria-hidden="true">K</div>
  <div class="ltitle">Pterodactyl</div>
  <div class="track"><div class="fill" id="fill"></div><div class="knob" id="knob"></div></div>
  <div class="pct" id="pct">0%</div>
</div>

<!-- BACKGROUND -->
<section class="hero">
  <div class="bgfx"></div>
  <!-- Latar login: link dari config.json (diatur admin). Kalau kosong memakai /themes/kruzzy/video.mp4 bawaan -->
  <video id="bgv" muted loop playsinline preload="auto" disablepictureinpicture></video>
  <div class="shade"></div>
</section>

<!-- IKON LOGIN -->
<div id="hint">Ketuk untuk login.<br>Tahan sebentar lalu geser untuk pindah posisi.</div>
<div id="fab" role="button" tabindex="0" aria-label="Buka login">
  <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="8" r="4"/><path d="M4 21c0-4.2 3.6-7 8-7s8 2.8 8 7"/></svg>
</div>

<!-- FORM LOGIN -->
<div id="overlay"></div>
<div id="modal" role="dialog" aria-label="Selamat Datang Di Pterodactyl Kruzzy">
  <button class="x" id="close" type="button" aria-label="Tutup">&times;</button>
  <div class="head"><div class="row a"><span class="w">Selamat</span><span class="w">Datang</span><span class="w">Di</span></div><div class="row b" id="rowb"><span class="w">Pterodactyl</span><span class="w">Kruzzy</span></div></div>
  <div id="step1">
  <label for="u">USERNAME ATAU EMAIL</label>
  <div class="field"><input id="u" type="text" autocomplete="username"></div>
  <label for="p">PASSWORD</label>
  <div class="field">
    <input id="p" type="password" autocomplete="current-password">
    <button class="eye" id="eye" type="button">Lihat</button>
  </div>
  </div>
  <div id="step2" hidden>
    <label for="c2">KODE VERIFIKASI</label>
    <div class="field"><input id="c2" type="text" inputmode="numeric" autocomplete="one-time-code"></div>
  </div>
  <button class="login-btn" id="go" type="button">LOGIN</button>
  <div class="msg" id="msg"></div>
  <div class="links"><a href="#forgot">Lupa password?</a><a href="#help">Butuh bantuan?</a></div>
  <p class="copy">&copy; 2015 - 2026 Pterodactyl Software</p>
</div>

<script>

/* ===== Logo: huruf depan nama panel (otomatis) ===== */
function kzFirst(n) { var c = String(n || 'Kruzzy').trim().charAt(0); return /^[A-Za-z0-9\u00C0-\u024F]$/.test(c) ? c.toUpperCase() : 'K'; }
function kzIcon(l, c1, c2) {
  var s = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="' + c1 + '"/><stop offset="1" stop-color="' + c2 + '"/></linearGradient></defs><rect width="64" height="64" rx="16" fill="url(#g)"/><text x="32" y="46" font-family="Arial,Helvetica,sans-serif" font-size="38" font-weight="700" text-anchor="middle" fill="#fff">' + l + '</text></svg>';
  return 'data:image/svg+xml,' + encodeURIComponent(s);
}
function kzFav(l, c1, c2) {
  var ic = document.querySelector('link[rel="icon"]');
  if (!ic) { ic = document.createElement('link'); ic.rel = 'icon'; document.head.appendChild(ic); }
  ic.type = 'image/svg+xml'; ic.href = kzIcon(l, c1 || '#2f7bff', c2 || '#38c6ff');
}
kzFav('K');

/* ===== Bintang loader ===== */
(function () {
  var h = '';
  for (var i = 0; i < 90; i++) {
    h += '<i style="left:' + (Math.random() * 100) + '%;top:' + (Math.random() * 100) +
         '%;animation-delay:' + (Math.random() * 3).toFixed(2) + 's;opacity:' + (0.2 + Math.random() * 0.6).toFixed(2) + '"></i>';
  }
  document.getElementById('stars').innerHTML = h;
})();

/* ===== Bintang jatuh ===== */
function spawnMeteor() {
  var m = document.createElement('div');
  m.className = 'meteor';
  m.style.left = (30 + Math.random() * 70) + '%';
  m.style.top = (Math.random() * 45) + '%';
  m.style.width = (90 + Math.random() * 80) + 'px';
  m.style.animationDuration = (0.9 + Math.random() * 0.7).toFixed(2) + 's';
  m.addEventListener('animationend', function () { m.remove(); });
  document.getElementById('stars').appendChild(m);
}
setTimeout(spawnMeteor, 500);
var meteorT = setInterval(spawnMeteor, 1300);

/* ===== Lubang hitam (canvas): cakram berputar + cincin lensa gravitasi ===== */
var bhRaf = 0;
(function () {
  var cv = document.getElementById('bhc'), ctx = cv.getContext('2d');
  var W = 440, H = 300, cx = W / 2, cy = H / 2, R = 56, TILT = 0.2, ROT = -0.19;
  var dpr = Math.min(window.devicePixelRatio || 1, 2);
  cv.width = W * dpr; cv.height = H * dpr; ctx.scale(dpr, dpr);

  var N = (navigator.hardwareConcurrency || 4) <= 4 ? 650 : 1200, P = [], rIn = R * 1.5, rOut = R * 3.7, i;
  for (i = 0; i < N; i++) {
    var u = Math.pow(Math.random(), 1.7), r = rIn + u * (rOut - rIn), heat = u;
    var red = 255, grn = Math.round(238 - heat * 120), blu = Math.round(200 - heat * 170);
    P.push({
      r: r, th: Math.random() * 6.2832, heat: heat,
      sp: 0.9 / Math.pow(r / R, 1.5),
      s: 0.7 + Math.random() * 1.2,
      c: 'rgba(' + red + ',' + grn + ',' + blu + ','
    });
  }
  var glow = ctx.createRadialGradient(cx, cy, R, cx, cy, R * 3.6);
  glow.addColorStop(0, 'rgba(255,140,50,.30)'); glow.addColorStop(1, 'rgba(255,120,30,0)');
  var last = performance.now();

  function frame(now) {
    var dt = Math.min((now - last) / 1000, 0.05); last = now;
    ctx.globalCompositeOperation = 'source-over';
    ctx.clearRect(0, 0, W, H);
    ctx.fillStyle = glow; ctx.fillRect(0, 0, W, H);

    ctx.save(); ctx.translate(cx, cy); ctx.rotate(ROT);
    ctx.globalCompositeOperation = 'lighter';
    var p, a, ct, st, rh;
    for (i = 0; i < N; i++) {
      p = P[i]; p.th += p.sp * dt;
      st = Math.sin(p.th); ct = Math.cos(p.th);
      if (st < 0) {
        a = Math.min(1, (0.6 + 0.4 * -ct) * (1 - p.heat * 0.55));
        ctx.fillStyle = p.c + (a * 0.7).toFixed(2) + ')';
        ctx.fillRect(p.r * ct, p.r * st * TILT, p.s, p.s);
        rh = R * (1.07 + p.heat * 0.5);
        ctx.fillStyle = p.c + (a * 0.9).toFixed(2) + ')';
        ctx.fillRect(rh * ct, rh * st, p.s, p.s);
        ctx.fillStyle = p.c + (a * 0.28).toFixed(2) + ')';
        ctx.fillRect(rh * ct, -rh * st * 0.9, p.s, p.s);
      }
    }
    ctx.globalCompositeOperation = 'source-over';
    ctx.beginPath(); ctx.arc(0, 0, R, 0, 6.2832); ctx.fillStyle = '#000'; ctx.fill();
    ctx.save(); ctx.shadowColor = 'rgba(255,150,60,.95)'; ctx.shadowBlur = 20;
    ctx.lineWidth = 3; ctx.strokeStyle = 'rgba(255,224,176,.95)';
    ctx.beginPath(); ctx.arc(0, 0, R + 1.5, 0, 6.2832); ctx.stroke(); ctx.restore();

    ctx.globalCompositeOperation = 'lighter';
    for (i = 0; i < N; i++) {
      p = P[i]; st = Math.sin(p.th);
      if (st >= 0) {
        ct = Math.cos(p.th);
        a = Math.min(1, (0.65 + 0.35 * -ct) * (1 - p.heat * 0.45));
        ctx.fillStyle = p.c + a.toFixed(2) + ')';
        ctx.fillRect(p.r * ct, p.r * st * TILT, p.s * 1.1, p.s * 1.1);
      }
    }
    ctx.restore();
    bhRaf = requestAnimationFrame(frame);
  }
  bhRaf = requestAnimationFrame(frame);
})();

/* ===== Video (gambar) + suara (elemen audio terpisah) =====
   Video selalu bisu. Suara diputar lewat <audio> supaya tetap jalan saat layar mati / pindah aplikasi / pindah tab
   (Chrome menghentikan <video> di latar belakang, tapi tidak <audio>). */
var DEFV = '/themes/kruzzy/video.mp4', AUDF = '/themes/kruzzy/audio.m4a', vsrc = '', playing = false, userOff = false, brandName = 'Kruzzy';
var video = document.getElementById('bgv'), aud = new Audio(), AT = 'kz_at';
aud.loop = true; aud.preload = 'auto'; aud.setAttribute('playsinline', ''); aud.style.display = 'none'; document.body.appendChild(aud);
video.muted = true;
function showVideo() { video.classList.add('ready'); }
video.addEventListener('loadeddata', showVideo); video.addEventListener('canplay', showVideo);
video.addEventListener('error', function () { if (vsrc !== DEFV) { useVideo(DEFV); } else { video.style.display = 'none'; } });
function useVideo(u) {
  /* Suara: pakai audio.m4a (audio murni, andal di latar belakang) kalau ada; kalau tidak, suara dari videonya */
  var want = vsrc = u || DEFV; video.classList.remove('ready'); video.src = want;
  var probe = want === DEFV
    ? fetch(AUDF, { method: 'HEAD', cache: 'no-store' }).then(function (r) { return r.ok ? AUDF : want; }).catch(function () { return want; })
    : Promise.resolve(want);
  var pp = video.play(); if (pp && pp.catch) { pp.catch(function () {}); }
  return probe.then(function (a) {
    if (want !== vsrc) { return; }
    aud.src = a;
    aud.addEventListener('loadedmetadata', function () {
      try {
        var sv = JSON.parse(localStorage.getItem(AT) || 'null');
        if (sv && sv.s === vsrc && aud.duration) { aud.currentTime = (sv.t + (sv.p ? (Date.now() - sv.ts) / 1000 : 0)) % aud.duration; }
      } catch (e) {}
    }, { once: true });
  });
}
function syncV() {
  if (!document.hidden && !aud.paused && isFinite(video.duration) && isFinite(aud.duration) && Math.abs(video.currentTime - aud.currentTime) > 0.6) {
    try { video.currentTime = aud.currentTime; } catch (e) {}
  }
}
function saveAt() { try { localStorage.setItem(AT, JSON.stringify({ s: vsrc, t: aud.currentTime || 0, p: playing, off: userOff, ts: Date.now() })); } catch (e) {} }
setInterval(function () { syncV(); saveAt(); }, 2000);
window.addEventListener('pagehide', saveAt);
document.addEventListener('visibilitychange', function () {
  if (document.hidden) { saveAt(); video.pause(); return; }
  var pp = video.play(); if (pp && pp.catch) { pp.catch(function () {}); }
  syncV();
});
function msInit() {
  if (!('mediaSession' in navigator) || typeof MediaMetadata === 'undefined') { return; }
  try {
    navigator.mediaSession.metadata = new MediaMetadata({ title: 'Suara latar', artist: brandName, album: 'Pterodactyl' });
    navigator.mediaSession.setActionHandler('play', function () { startSound(); });
    navigator.mediaSession.setActionHandler('pause', function () { stopSound(true); });
  } catch (e) {}
}
function setSnd(on) {
  playing = on;
  document.getElementById('snd').classList.toggle('on', on);
  document.getElementById('stxt').textContent = on ? 'Suara aktif' : 'Ketuk untuk suara';
  if ('mediaSession' in navigator) { try { navigator.mediaSession.playbackState = on ? 'playing' : 'paused'; } catch (e) {} }
}
function startSound() {
  userOff = false; aud.volume = 1;
  var p = aud.play();
  if (p && p.then) { p.then(function () { setSnd(true); }).catch(function () { setSnd(false); }); } else { setSnd(true); }
  syncV();
}
function stopSound(byUser) { if (byUser) { userOff = true; } setSnd(false); aud.pause(); }
function toggleSound() { if (playing) { stopSound(true); } else { startSound(); } }
aud.addEventListener('pause', function () { if (playing) { setSnd(false); } });
aud.addEventListener('play', function () { if (!playing) { setSnd(true); } });
document.getElementById('snd').addEventListener('click', function (e) { e.stopPropagation(); toggleSound(); });
/* Sentuhan pertama di mana saja (selain tombol suara) otomatis menyalakan suara */
document.addEventListener('pointerup', function first(e) {
  document.removeEventListener('pointerup', first, true);
  if (!playing && !userOff && !e.target.closest('#snd')) { startSound(); }
}, true);

/* ===== Animasi judul: kata aktif jelas, kata lain disensor ===== */
/* Pecah span berisi beberapa kata jadi satu span per kata (supaya bisa turun baris & beranimasi per kata) */
(function () {
  var all = document.querySelectorAll('.w');
  for (var i = 0; i < all.length; i++) {
    var parts = all[i].textContent.trim().split(/\s+/);
    if (parts.length > 1) {
      for (var j = parts.length - 1; j >= 1; j--) {
        var n = document.createElement('span'); n.className = 'w'; n.textContent = parts[j];
        all[i].after(n);
      }
      all[i].textContent = parts[0];
    }
  }
})();
var words = document.querySelectorAll('.w'), wi = 0;
function nextWord() {
  var i;
  if (wi < words.length) {
    for (i = 0; i < words.length; i++) { words[i].classList.toggle('on', i === wi); }
    wi++;
    setTimeout(nextWord, 1600);
  } else {
    /* sudah sampai kata terakhir: tampilkan semua tanpa sensor 2 detik, lalu ulang */
    for (i = 0; i < words.length; i++) { words[i].classList.add('on'); }
    wi = 0;
    setTimeout(nextWord, 2000);
  }
}

/* ===== Ukuran judul menyesuaikan lebar (nama panjang otomatis mengecil) ===== */
function widest(row) {
  var m = 0, sp = row.querySelectorAll('.w');
  for (var k = 0; k < sp.length; k++) { m = Math.max(m, sp[k].offsetWidth); }
  return m;
}
function fitHead() {
  var head = document.querySelector('.head'), rows = head.querySelectorAll('.row');
  var maxW = head.clientWidth - 60;
  var base = [21, Math.min(32, Math.max(24, window.innerWidth * 0.08))];
  for (var i = 0; i < rows.length; i++) {
    var fs = base[i] || 21;
    rows[i].style.setProperty('--fs', fs + 'px');
    while (widest(rows[i]) > maxW && fs > 12) {
      fs -= 1; rows[i].style.setProperty('--fs', fs + 'px');
    }
  }
}
fitHead();
if (document.fonts && document.fonts.ready) { document.fonts.ready.then(fitHead); }
window.addEventListener('resize', fitHead);

/* ===== Pengaturan dari admin (config.json): link video + teks "Kruzzy" ===== */
function setBrand(n) {
  n = (n || '').trim() || 'Kruzzy'; brandName = n;
  var row = document.getElementById('rowb'), parts = n.split(/\s+/), k, s;
  row.innerHTML = '';
  s = document.createElement('span'); s.className = 'w'; s.textContent = 'Pterodactyl'; row.appendChild(s);
  if (parts.length > 1) { s = document.createElement('i'); s.className = 'br'; row.appendChild(s); }
  for (k = 0; k < parts.length; k++) { s = document.createElement('span'); s.className = 'w'; s.textContent = parts[k]; row.appendChild(s); }
  words = document.querySelectorAll('.w');
  var t = 'Selamat Datang Di Pterodactyl ' + n; document.title = t;
  document.getElementById('modal').setAttribute('aria-label', t);
  fitHead(); msInit();
  var l = kzFirst(n); kzFav(l); var kl = document.getElementById('kzlogo'); if (kl) { kl.textContent = l; }
}
function loadCfg() {
  return fetch('/themes/kruzzy/config.json?t=' + Date.now(), { cache: 'no-store' })
    .then(function (r) { return r.ok ? r.json() : {}; }).catch(function () { return {}; });
}
loadCfg().then(function (c) {
  c = c || {};
  setBrand(typeof c.name === 'string' ? c.name : 'Kruzzy');
  useVideo(typeof c.video === 'string' && /^https?:\/\//i.test(c.video) ? c.video : DEFV).then(function () {
    try { var sv = JSON.parse(localStorage.getItem(AT) || 'null'); if (sv && sv.p && !sv.off) { startSound(); } } catch (e) {}
  });
});

/* ===== Progres loading ===== */
var fill = document.getElementById('fill'), knob = document.getElementById('knob'), pct = document.getElementById('pct');
var t0 = performance.now();
function tick(now) {
  var x = Math.min((now - t0) / 4500, 1), n = Math.round(x * 100);
  fill.style.width = n + '%'; knob.style.left = n + '%'; pct.textContent = n + '%';
  if (x < 1) { requestAnimationFrame(tick); } else { finish(); }
}
function finish() {
  setTimeout(function () {
    document.getElementById('loader').classList.add('done');
    document.body.classList.remove('loading');
    video.play().catch(function () {});
    nextWord();
    setTimeout(function () { cancelAnimationFrame(bhRaf); clearInterval(meteorT); }, 1000);
    setTimeout(function () {
      document.getElementById('fab').classList.add('ready');
      var h = document.getElementById('hint'); positionHint(); h.classList.add('show');
      setTimeout(function () { h.classList.remove('show'); }, 7000);
    }, 600);
  }, 450);
}
requestAnimationFrame(tick);

/* ===== Buka / tutup form ===== */
function openForm() { fitHead(); document.body.classList.add('open'); document.getElementById('hint').classList.remove('show'); }
function closeForm() { document.body.classList.remove('open'); }
document.getElementById('overlay').addEventListener('click', closeForm);
document.getElementById('close').addEventListener('click', closeForm);
document.addEventListener('keydown', function (e) { if (e.key === 'Escape') { closeForm(); } });

/* ===== Ikon login: ketuk = buka, tahan sebentar = geser ===== */
var fab = document.getElementById('fab'), holdT = null, dragging = false, moved = false, down = false, sx = 0, sy = 0, ox = 0, oy = 0;
function positionHint() {
  var h = document.getElementById('hint'), r = fab.getBoundingClientRect();
  var w = h.offsetWidth, ht = h.offsetHeight;
  var left = Math.max(6, Math.min(window.innerWidth - w - 6, r.left + r.width / 2 - w / 2));
  var top = r.top - ht - 10;
  if (top < 6) { top = r.bottom + 10; }
  h.style.left = left + 'px'; h.style.top = top + 'px';
}
window.addEventListener('resize', positionHint);
function placeFab(x, y) {
  x = Math.max(6, Math.min(window.innerWidth - fab.offsetWidth - 6, x));
  y = Math.max(6, Math.min(window.innerHeight - fab.offsetHeight - 6, y));
  fab.style.left = x + 'px'; fab.style.top = y + 'px';
  fab.style.right = 'auto'; fab.style.bottom = 'auto';
  positionHint();
}
try { var sp = JSON.parse(localStorage.getItem('fabpos2') || 'null'); if (sp) { placeFab(sp[0], sp[1]); } } catch (e) {}
fab.setAttribute('draggable', 'false');
fab.addEventListener('contextmenu', function (e) { e.preventDefault(); });

function pDown(x, y) {
  if (down) { return; }
  down = true; moved = false; dragging = false;
  var r = fab.getBoundingClientRect();
  ox = x - r.left; oy = y - r.top; sx = x; sy = y;
  fab.classList.add('holding');
  holdT = setTimeout(function () {
    dragging = true; fab.classList.remove('holding'); fab.classList.add('drag');
    if (navigator.vibrate) { navigator.vibrate(30); }
  }, 450);
}
function pMove(x, y) {
  if (!down) { return; }
  if (dragging) { placeFab(x - ox, y - oy); }
  else if (holdT && Math.hypot(x - sx, y - sy) > 60) {
    clearTimeout(holdT); holdT = null; moved = true; fab.classList.remove('holding');
  }
}
function pUp(open) {
  if (!down) { return; }
  down = false; clearTimeout(holdT); holdT = null;
  fab.classList.remove('holding');
  if (dragging) {
    dragging = false; fab.classList.remove('drag');
    var r = fab.getBoundingClientRect();
    try { localStorage.setItem('fabpos2', JSON.stringify([r.left, r.top])); } catch (e) {}
  } else if (open && !moved) { openForm(); }
}
/* layar sentuh */
fab.addEventListener('touchstart', function (e) { e.preventDefault(); var t = e.touches[0]; pDown(t.clientX, t.clientY); }, { passive: false });
fab.addEventListener('touchmove', function (e) { e.preventDefault(); var t = e.touches[0]; pMove(t.clientX, t.clientY); }, { passive: false });
fab.addEventListener('touchend', function (e) { e.preventDefault(); pUp(true); }, { passive: false });
fab.addEventListener('touchcancel', function () { pUp(false); });
/* mouse (komputer) */
fab.addEventListener('mousedown', function (e) { if (e.button === 0) { e.preventDefault(); pDown(e.clientX, e.clientY); } });
window.addEventListener('mousemove', function (e) { pMove(e.clientX, e.clientY); });
window.addEventListener('mouseup', function () { pUp(true); });

/* ===== Form ===== */
var pw = document.getElementById('p');
document.getElementById('eye').addEventListener('click', function () {
  var show = pw.type === 'password';
  pw.type = show ? 'text' : 'password';
  this.textContent = show ? 'Tutup' : 'Lihat';
});
/* ===== Login ===== */
/* Mode asli aktif kalau halaman dibuka dari panel (/themes/kruzzy/...). Di luar itu hanya preview. */
var LIVE = location.pathname.indexOf('/themes/kruzzy/') === 0;
var token = '', busy = false, going = false;
var msg = document.getElementById('msg'), goBtn = document.getElementById('go');
var step1 = document.getElementById('step1'), step2 = document.getElementById('step2'), c2 = document.getElementById('c2'), uEl = document.getElementById('u');
if (LIVE) { var fg = document.querySelector('.links a[href="#forgot"]'); if (fg) { fg.href = '/auth/password'; } }

function setBtn(t) { goBtn.textContent = t; }
function say(t, ok) { msg.style.color = ok ? '#8ee6c0' : '#ff9a9a'; msg.textContent = t; }
function xsrf() { var m = document.cookie.match(/(?:^|; )XSRF-TOKEN=([^;]+)/); return m ? decodeURIComponent(m[1]) : ''; }
function post(url, body) {
  return fetch(url, {
    method: 'POST', credentials: 'same-origin',
    headers: { 'Content-Type': 'application/json', 'Accept': 'application/json', 'X-Requested-With': 'XMLHttpRequest', 'X-XSRF-TOKEN': xsrf() },
    body: JSON.stringify(body)
  }).then(function (r) {
    return r.json().catch(function () { return {}; }).then(function (j) { return { ok: r.ok, status: r.status, json: j }; });
  });
}
/* Ambil cookie CSRF sekaligus info reCAPTCHA dari halaman login bawaan panel */
var CLASSIC = '/auth/login?classic=1';
function panelInfo() {
  return fetch(CLASSIC, { credentials: 'same-origin' }).then(function (r) { return r.text(); }).then(function (t) {
    var m = t.match(/"recaptcha"\s*:\s*\{([^}]*)\}/), k = m && m[1].match(/"siteKey"\s*:\s*"([^"]*)"/);
    return { captcha: !!(m && /"enabled"\s*:\s*true/.test(m[1])), key: k ? k[1] : '' };
  }).catch(function () { return { captcha: false, key: '' }; });
}
function toClassic(why) { say(why + ' Mengalihkan ke login bawaan...', true); setTimeout(function () { location.href = CLASSIC; }, 1500); }
function getCaptcha(key) {
  return new Promise(function (resolve, reject) {
    var fin = false, to = setTimeout(function () { stop(new Error('timeout')); }, 25000);
    function stop(e) { if (!fin) { fin = true; clearTimeout(to); reject(e); } }
    function ok(tok) { if (!fin) { fin = true; clearTimeout(to); resolve(tok); } }
    function go() {
      try {
        var box = document.createElement('div'); document.body.appendChild(box);
        var id = grecaptcha.render(box, { sitekey: key, size: 'invisible', callback: ok, 'error-callback': function () { stop(new Error('captcha')); }, 'expired-callback': function () { stop(new Error('expired')); } });
        grecaptcha.execute(id);
      } catch (e) { stop(e); }
    }
    if (window.grecaptcha && window.grecaptcha.render) { go(); return; }
    window.__kzRc = go;
    var s = document.createElement('script'); s.async = true; s.onerror = function () { stop(new Error('load')); };
    s.src = 'https://www.google.com/recaptcha/api.js?render=explicit&onload=__kzRc'; document.head.appendChild(s);
  });
}
function loginFlow(u) {
  return panelInfo().then(function (inf) {
    if (!inf.captcha) { return ''; }
    if (!inf.key) { return Promise.reject({ kzClassic: 'Panel memakai reCAPTCHA.' }); }
    setBtn('MEMERIKSA RECAPTCHA');
    return getCaptcha(inf.key).catch(function () { return Promise.reject({ kzClassic: 'reCAPTCHA tidak bisa dimuat.' }); });
  }).then(function (tok) { setBtn('PROSES LOGIN'); return post('/auth/login', { user: u, password: pw.value, 'g-recaptcha-response': tok }); });
}
function errText(res) {
  var e = res.json && res.json.errors && res.json.errors[0];
  if (res.status === 429) { return 'Terlalu banyak percobaan. Coba lagi sebentar lagi.'; }
  if (e && e.detail) { return e.detail; }
  return 'Login gagal (kode ' + res.status + ').';
}
function done(res) {
  var d = res.json && res.json.data;
  if (!res.ok || !d) {
    if (/recaptcha|captcha/i.test(JSON.stringify(res.json || {}))) { toClassic('Panel meminta reCAPTCHA.'); return; }
    say(errText(res)); return;
  }
  if (d.complete) { going = true; say('Berhasil masuk. Mengalihkan...', true); location.href = d.intended || '/'; return; }
  if (d.confirmation_token) { token = d.confirmation_token; step1.hidden = true; step2.hidden = false; say(''); c2.focus(); return; }
  say('Respons panel tidak dikenali.');
}
function run(promise) {
  busy = true; goBtn.disabled = true; goBtn.classList.add('busy'); setBtn('PROSES LOGIN'); say('', true);
  promise.then(done).catch(function (e) { if (e && e.kzClassic) { toClassic(e.kzClassic); } else { say('Tidak bisa menghubungi panel. Cek koneksi kamu.'); } })
    .then(function () { busy = false; if (!going) { goBtn.disabled = false; goBtn.classList.remove('busy'); setBtn('LOGIN'); } });
}
function submit() {
  if (busy) { return; }
  if (token) {
    var code = c2.value.trim();
    if (!code) { say('Isi kode verifikasi dulu.'); return; }
    var body = { confirmation_token: token };
    if (code.length > 6) { body.recovery_token = code; } else { body.authentication_code = code; }
    run(post('/auth/login/checkpoint', body)); return;
  }
  var u = uEl.value.trim();
  if (!u || !pw.value) { say('Isi username dan password dulu.'); return; }
  if (!LIVE) { say('Preview: belum terhubung ke panel asli.', true); return; }
  run(loginFlow(u));
}
goBtn.addEventListener('click', submit);
[uEl, pw, c2].forEach(function (el) { el.addEventListener('keydown', function (e) { if (e.key === 'Enter') { submit(); } }); });
</script>
</body>
</html>
KZ_EOF_LOGIN_HTML
  cat > "$SRC/dashboard.html" <<'KZ_EOF_DASHBOARD_HTML'
<!DOCTYPE html>
<html lang="id">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>Legal by @cwokece</title>
<style>
:root {
  --text: #eef4ff; --muted: #96aedb; --b1: #2f7bff; --b2: #38c6ff;
  --line: rgba(165,205,255,.22); --glass: rgba(12,28,72,.5);
  --run: #4be3a0; --start: #ffb347; --off: #7f8fae;
  --sat: env(safe-area-inset-top, 0px); --sab: env(safe-area-inset-bottom, 0px);
}
* { box-sizing: border-box; margin: 0; padding: 0; -webkit-tap-highlight-color: transparent; }
body {
  min-height: 100vh; color: var(--text); padding-top: var(--sat);
  font-family: 'Inter', 'Roboto', 'Segoe UI', system-ui, sans-serif; -webkit-font-smoothing: antialiased;
  background: radial-gradient(ellipse at 20% -5%, rgba(56,198,255,.20), transparent 55%),
              radial-gradient(ellipse at 100% 40%, rgba(47,123,255,.14), transparent 50%),
              linear-gradient(170deg, #050d26, #081d52 60%, #050f2e);
  background-attachment: fixed;
}
button, input { font: inherit; color: inherit; }
.wrap { max-width: 640px; margin: 0 auto; padding: 22px 18px calc(120px + var(--sab)); }

/* ringkasan di atas */
.sr { position: absolute; width: 1px; height: 1px; overflow: hidden; clip: rect(0 0 0 0); white-space: nowrap; }
.hero { position: relative; overflow: hidden; margin-bottom: 20px; padding: 20px 20px 18px; border-radius: 28px; border: 1px solid rgba(180,220,255,.4);
  background: linear-gradient(150deg, rgba(130,190,255,.28), rgba(30,90,220,.2) 55%, rgba(60,170,255,.16));
  backdrop-filter: blur(22px) saturate(160%); -webkit-backdrop-filter: blur(22px) saturate(160%);
  box-shadow: 0 18px 50px rgba(4,25,100,.55), 0 0 40px rgba(56,150,255,.18), inset 0 1px 0 rgba(255,255,255,.45); }
.hero::before { content: ""; position: absolute; left: -20%; top: -60%; width: 140%; height: 80%; background: radial-gradient(ellipse, rgba(255,255,255,.18), transparent 65%); pointer-events: none; }
.orb { position: absolute; right: -8px; top: -4px; width: 138px; height: 138px; pointer-events: none; }
.orb .spin { transform-origin: 60px 60px; animation: orbit 16s linear infinite; }
.orb .tw { animation: twk 3s ease-in-out infinite; } .orb .tw:nth-of-type(2) { animation-delay: 1s; } .orb .tw:nth-of-type(3) { animation-delay: 2s; }
@keyframes orbit { to { transform: rotate(360deg); } }
@keyframes twk { 50% { opacity: .15; } }
.brandrow { position: relative; display: flex; align-items: center; gap: 9px; margin-bottom: 16px; }
.bm { flex: none; display: grid; place-items: center; width: 24px; height: 24px; border-radius: 9px; background: linear-gradient(135deg, var(--b1), var(--b2)); box-shadow: 0 0 16px rgba(56,198,255,.7); }
.bm { color: #fff; font-weight: 800; font-size: 14px; line-height: 1; }
.bm::after { content: none; }
.brandrow b { font-size: 15.5px; font-weight: 600; letter-spacing: .3px; }
.hero .lbl { position: relative; font-size: 13px; color: #cfe3ff; }
.hero .big { position: relative; display: flex; align-items: baseline; gap: 10px; margin: 6px 0 18px; }
.hero .big b { font-size: 52px; line-height: 1; font-weight: 300; text-shadow: 0 0 24px rgba(90,190,255,.75); }
.hero .big span { font-size: 14px; color: #cfe3ff; }
.hs { position: relative; display: grid; grid-template-columns: repeat(3, 1fr); padding-top: 14px; border-top: 1px solid rgba(190,225,255,.25); }
.hs div + div { padding-left: 14px; border-left: 1px solid rgba(190,225,255,.2); }
.hs small { display: block; font-size: 12px; color: var(--muted); }
.hs b { display: block; margin-top: 3px; font-size: 16px; font-weight: 600; }
@media (prefers-reduced-motion: reduce) { .orb .spin, .orb .tw { animation: none; } }

/* tabs */
.tabs { display: grid; grid-auto-flow: column; grid-auto-columns: 1fr; margin: 4px -18px 18px; border-bottom: 1px solid var(--line); background: rgba(5,16,50,.35); }
.tabs button { position: relative; height: 52px; padding: 0 8px; border: 0; background: none; font-size: 15px; color: var(--muted); cursor: pointer; transition: color .2s, background .2s; }
.tabs button.on { background: rgba(255,255,255,.06); }
.tabs button.on { color: #fff; font-weight: 600; }
.tabs button.on::after { content: ""; position: absolute; left: 0; right: 0; bottom: -1px; height: 2px; border-radius: 2px; background: linear-gradient(90deg, var(--b1), var(--b2)); box-shadow: 0 0 12px rgba(56,198,255,.8); }
.tabs button:focus-visible, .nav button:focus-visible { outline: 2px solid #8fd8ff; outline-offset: 2px; }

/* server cards */
.list { display: grid; gap: 12px; }
.srv {
  border-radius: 24px; border: 1px solid var(--line); background: var(--glass);
  backdrop-filter: blur(18px); -webkit-backdrop-filter: blur(18px);
  box-shadow: 0 12px 34px rgba(2,12,55,.45), inset 0 1px 0 rgba(255,255,255,.14);
}
.hd { display: flex; align-items: center; gap: 14px; padding: 16px 18px 14px 14px; }
.ico { flex: none; display: grid; place-items: center; width: 52px; height: 52px; border-radius: 18px; background: linear-gradient(145deg, rgba(120,180,255,.30), rgba(30,90,220,.22)); border: 1px solid rgba(190,225,255,.3); }
.ico svg { width: 24px; height: 24px; }
.tx { flex: 1; min-width: 0; }
.name { font-size: 16.5px; font-weight: 600; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.desc { margin-top: 3px; font-size: 12.5px; line-height: 1.45; color: var(--muted); display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; }
.bar-st { flex: none; width: 6px; height: 46px; border-radius: 4px; background: var(--c); box-shadow: 0 0 14px var(--c); }
.run { --c: var(--run); } .start { --c: var(--start); } .off { --c: var(--off); }

.in { margin: 0 16px; padding: 14px 0 18px; border-top: 1px solid var(--line); }
.row { display: flex; flex-wrap: wrap; align-items: center; gap: 8px; margin: 0 0 16px; }
.chip { padding: 5px 12px; font-size: 12.5px; border-radius: 999px; background: rgba(255,255,255,.08); border: 1px solid var(--line); }
.chip.s { color: var(--c); border-color: var(--c); }
.meters { display: grid; grid-template-columns: repeat(3, 1fr); gap: 14px; }
.m small { display: block; font-size: 12px; color: var(--muted); }
.m b { display: block; margin: 2px 0 6px; font-size: 13.5px; font-weight: 500; }
.bar { height: 5px; border-radius: 3px; background: rgba(255,255,255,.13); overflow: hidden; }
.bar i { display: block; height: 100%; border-radius: 3px; background: linear-gradient(90deg, var(--b1), var(--b2)); }
.bar i.hi { background: linear-gradient(90deg, #ff9a4d, #ff5d5d); }
.empty { padding: 40px 16px; text-align: center; color: var(--muted); font-size: 14px; line-height: 1.6; }
.foot { margin-top: 26px; text-align: center; font-size: 12px; color: #6f89bb; }

/* halaman akun */
.panel { margin-bottom: 14px; padding: 18px 18px 20px; border-radius: 24px; border: 1px solid var(--line); background: var(--glass); backdrop-filter: blur(18px); -webkit-backdrop-filter: blur(18px); box-shadow: 0 12px 34px rgba(2,12,55,.45), inset 0 1px 0 rgba(255,255,255,.14); }
.panel h2 { font-size: 17px; font-weight: 600; }
.panel > p { margin: 4px 0 14px; font-size: 13px; line-height: 1.5; color: var(--muted); }
.panel label { display: block; margin: 12px 0 7px; font-size: 13px; color: var(--muted); }
.fld { width: 100%; height: 48px; padding: 0 16px; font-size: 15px; border-radius: 16px; background: rgba(255,255,255,.08); border: 1px solid rgba(190,225,255,.26); }
textarea.fld { height: 92px; padding: 12px 16px; resize: vertical; line-height: 1.4; }
.fld:focus { outline: none; border-color: #6cc8ff; box-shadow: 0 0 0 3px rgba(80,170,255,.28); }
.btn { width: 100%; height: 48px; margin-top: 16px; border: 0; border-radius: 16px; font-weight: 700; color: #fff; cursor: pointer; background: linear-gradient(90deg, var(--b1), var(--b2)); box-shadow: 0 8px 24px rgba(40,130,255,.45), inset 0 1px 0 rgba(255,255,255,.4); transition: transform .15s; }
.btn:active { transform: scale(.98); }
.btn.alt { background: rgba(255,255,255,.08); box-shadow: none; border: 1px solid var(--line); }
.btn.red { background: rgba(255,93,93,.16); border: 1px solid rgba(255,130,130,.5); color: #ffc0c0; box-shadow: none; }
.btn:focus-visible, .fld:focus-visible, .del:focus-visible { outline: 2px solid #8fd8ff; outline-offset: 2px; }
.dot-s { width: 10px; height: 10px; border-radius: 50%; background: var(--c); box-shadow: 0 0 10px var(--c); }
.dot-s.off { --c: var(--off); } .dot-s.run { --c: var(--run); }
.stat { display: flex; align-items: center; gap: 8px; margin-bottom: 4px; font-size: 13.5px; }
.item { display: flex; align-items: center; gap: 12px; padding: 12px 0; border-top: 1px solid var(--line); }
.item:first-of-type { border-top: 0; }
.item .tx b { display: block; font-size: 14.5px; font-weight: 600; }
.item .tx small { display: block; margin-top: 2px; font-size: 12px; color: var(--muted); overflow: hidden; text-overflow: ellipsis; }
.del { flex: none; width: 38px; height: 38px; border-radius: 12px; border: 1px solid rgba(255,130,130,.4); background: rgba(255,93,93,.12); color: #ffb4b4; cursor: pointer; }
.del svg { width: 18px; height: 18px; }
.mute { padding: 8px 0 2px; font-size: 13px; color: var(--muted); }

/* konsol server */
.srv { cursor: pointer; }
.srv:focus-visible { outline: 2px solid #8fd8ff; outline-offset: 2px; }
.back { display: inline-flex; align-items: center; gap: 6px; height: 38px; padding: 0 16px 0 10px; margin-bottom: 12px; border-radius: 999px; border: 1px solid var(--line); background: rgba(255,255,255,.07); font-size: 13.5px; cursor: pointer; }
.back svg { width: 18px; height: 18px; }
.ch { display: flex; align-items: center; gap: 10px; }
.ch h2 { flex: 1; min-width: 0; font-size: 21px; font-weight: 600; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.ctabs { display: flex; gap: 24px; margin: 14px 0 16px; border-bottom: 1px solid var(--line); overflow-x: auto; scrollbar-width: none; }
.ctabs::-webkit-scrollbar { display: none; }
.ctabs button { position: relative; flex: none; padding: 0 0 11px; border: 0; background: none; font-size: 14.5px; color: var(--muted); cursor: pointer; }
.ctabs button.on { color: #fff; font-weight: 600; }
.ctabs button.on::after { content: ""; position: absolute; left: 0; right: 0; bottom: -1px; height: 2px; border-radius: 2px; background: linear-gradient(90deg, var(--b1), var(--b2)); box-shadow: 0 0 12px rgba(56,198,255,.8); }
.pwr { display: grid; grid-template-columns: repeat(3, 1fr); gap: 10px; margin-bottom: 14px; }
.pwr button { height: 48px; border-radius: 14px; border: 0; font-size: 15px; font-weight: 600; color: #fff; cursor: pointer; transition: transform .15s, opacity .2s; }
.pwr button:active:not(:disabled) { transform: scale(.97); }
.pwr button:disabled { opacity: .38; cursor: not-allowed; }
.pwr .go { background: linear-gradient(90deg, var(--b1), #4d93ff); box-shadow: 0 8px 22px rgba(40,130,255,.4); }
.pwr .rs { background: rgba(255,255,255,.14); border: 1px solid var(--line); }
.pwr .sp { background: linear-gradient(90deg, #e03a3a, #ff5d5d); box-shadow: 0 8px 22px rgba(224,58,58,.35); }
.pwr button:focus-visible, .back:focus-visible, .cmd button:focus-visible, .ctabs button:focus-visible { outline: 2px solid #8fd8ff; outline-offset: 2px; }
.term { height: 50vh; min-height: 280px; overflow-y: auto; padding: 14px; border-radius: 0; background: rgba(2,7,24,.82); border: 1px solid var(--line); border-top: 0; border-bottom: 0; font: 12px/1.55 ui-monospace, 'SF Mono', Menlo, Consolas, monospace; }
.ln { min-height: 1.55em; white-space: pre-wrap; word-break: break-word; color: #d6e4ff; }
.ln.d { color: #7fd6ff; } .ln.e { color: #ff8a8a; } .ln.ok { color: var(--run); } .ln.c { color: #ffd98a; } .ln.b { color: #4d8dff; }
.cmd { display: flex; align-items: center; margin-bottom: 14px; border-radius: 0 0 20px 20px; border: 1px solid var(--line); background: rgba(8,20,60,.85); font-family: ui-monospace, Menlo, Consolas, monospace; }
.cmd span { padding-left: 16px; color: var(--muted); font-size: 18px; }
.cmd input { flex: 1; min-width: 0; height: 50px; padding: 0 12px; border: 0; background: none; font: 14px ui-monospace, Menlo, Consolas, monospace; color: #fff; }
.cmd input:focus { outline: none; }
.cmd button { width: 54px; height: 50px; border: 0; background: none; color: #8fd8ff; cursor: pointer; }
.cmd button svg { width: 20px; height: 20px; }
.cmd:focus-within { border-color: #6cc8ff; box-shadow: 0 0 0 3px rgba(80,170,255,.25); }
.stats { display: grid; grid-template-columns: 1fr 1fr; gap: 10px; margin-bottom: 14px; }
.stats .m { padding: 12px 14px; border-radius: 16px; border: 1px solid var(--line); border-left: 3px solid rgba(190,225,255,.35); background: var(--glass); min-width: 0; }
.stats .m small { font-size: 12.5px; }
.stats .m b { margin: 3px 0 0; font-size: 20px; font-weight: 700; word-break: break-word; }
.stats .m b.adr { font-size: 16px; }
.lim { font-size: 13px; font-weight: 400; color: var(--muted); }
.cht { position: relative; margin-bottom: 12px; padding: 14px 14px 10px; border-radius: 20px; border: 1px solid var(--line); background: var(--glass); }
.cht h3 { font-size: 15px; font-weight: 600; }
.cht .cv { position: absolute; top: 15px; right: 16px; font-size: 12.5px; color: var(--muted); }
.cht svg { display: block; width: 100%; height: 96px; margin-top: 10px; }

/* header konsol */
.chero { margin-bottom: 4px; padding: 14px 18px 18px; }
.chero::after { content: ""; position: absolute; right: -40px; top: -40px; width: 220px; height: 220px; border-radius: 50%; background: radial-gradient(circle, var(--c), transparent 65%); opacity: .2; pointer-events: none; }
.chero .back { position: relative; margin-bottom: 14px; }
.chero .ch { position: relative; max-width: calc(100% - 116px); }
.chero .ch h2 { flex: 0 1 auto; font-size: 28px; font-weight: 500; }
.chero .hs { margin-top: 20px; }
.chero.run { --c: var(--run); } .chero.start { --c: var(--start); } .chero.off, .chero.stopping { --c: #ff5d5d; }
.sdot { flex: none; width: 10px; height: 10px; border-radius: 50%; background: var(--c); box-shadow: 0 0 12px var(--c); }
.pulse { position: absolute; right: 18px; top: 12px; width: 96px; height: 96px; pointer-events: none; }
.pulse::before { content: ""; position: absolute; inset: 7px; border-radius: 50%; border: 1.5px dashed var(--c); opacity: .5; animation: orbit 14s linear infinite; }
.pulse i { position: absolute; inset: 0; border-radius: 50%; border: 2px solid var(--c); opacity: .25; animation: ring 2.8s ease-out infinite; }
.chero.stopping .pulse i { animation-duration: 1.2s; }
.pulse i:nth-child(2) { animation-delay: .9s; } .pulse i:nth-child(3) { animation-delay: 1.8s; }
.chero.stopping .pulse i:nth-child(2) { animation-delay: .4s; } .chero.stopping .pulse i:nth-child(3) { animation-delay: .8s; }
.pc { position: absolute; inset: 24px; display: grid; place-items: center; border-radius: 50%; border: 1px solid var(--c); background: linear-gradient(145deg, rgba(120,180,255,.4), rgba(30,90,220,.3)); box-shadow: 0 0 22px var(--c); }
.pc svg { width: 22px; height: 22px; }
@keyframes ring { from { transform: scale(.55); opacity: .8; } to { transform: scale(1.25); opacity: 0; } }
@media (prefers-reduced-motion: reduce) { .pulse i, .pulse::before { animation: none !important; } }

/* sentuhan akhir */
body::before { content: ""; position: fixed; inset: 0; z-index: -1; pointer-events: none; animation: twk2 6s ease-in-out infinite;
  background-image: radial-gradient(1.3px 1.3px at 12% 18%, rgba(200,230,255,.8), transparent), radial-gradient(1px 1px at 78% 12%, rgba(200,230,255,.7), transparent), radial-gradient(1.5px 1.5px at 90% 46%, rgba(200,230,255,.6), transparent), radial-gradient(1px 1px at 24% 62%, rgba(200,230,255,.7), transparent), radial-gradient(1.3px 1.3px at 64% 80%, rgba(200,230,255,.6), transparent), radial-gradient(1px 1px at 8% 90%, rgba(200,230,255,.6), transparent), radial-gradient(1px 1px at 52% 34%, rgba(200,230,255,.5), transparent); }
@keyframes twk2 { 50% { opacity: .4; } }
#v-srv:not([hidden]), #v-acc:not([hidden]), #v-con:not([hidden]) { animation: fadeup .45s ease both; }
.list .srv { animation: fadeup .5s ease both; transition: transform .15s ease; }
.list .srv:nth-child(2) { animation-delay: .07s; } .list .srv:nth-child(3) { animation-delay: .14s; } .list .srv:nth-child(4) { animation-delay: .21s; } .list .srv:nth-child(5) { animation-delay: .28s; } .list .srv:nth-child(6) { animation-delay: .35s; }
.list .srv:active { transform: scale(.985); }
@keyframes fadeup { from { opacity: 0; transform: translateY(10px); } }
.srv.run .ico, .srv.start .ico { border-color: var(--c); box-shadow: 0 0 18px -3px var(--c); }
.tbar { display: flex; align-items: center; gap: 7px; height: 40px; padding: 0 14px; border: 1px solid var(--line); border-bottom-color: rgba(165,205,255,.14); border-radius: 20px 20px 0 0; background: rgba(8,22,66,.88); font: 12px ui-monospace, 'SF Mono', Menlo, Consolas, monospace; color: var(--muted); }
.tbar i { flex: none; width: 10px; height: 10px; border-radius: 50%; }
.tbar i:nth-child(1) { background: #ff6b6b; } .tbar i:nth-child(2) { background: #ffcc66; } .tbar i:nth-child(3) { background: #4be3a0; }
.tbar span { flex: 1; min-width: 0; margin-left: 8px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.live { flex: none; width: 8px; height: 8px; border-radius: 50%; background: var(--off); }
.live.run { background: var(--run); box-shadow: 0 0 10px var(--run); animation: lv 1.6s ease-in-out infinite; }
.live.start { background: var(--start); box-shadow: 0 0 10px var(--start); }
.live.off { background: #ff5d5d; box-shadow: 0 0 10px #ff5d5d; animation: lv 1.6s ease-in-out infinite; }
@keyframes lv { 50% { opacity: .35; } }
.term { scrollbar-width: thin; scrollbar-color: rgba(120,180,255,.4) transparent; }
.pwr button { display: flex; align-items: center; justify-content: center; gap: 8px; }
.pwr svg { width: 16px; height: 16px; }
.stats .m { border-left-color: var(--a, rgba(190,225,255,.35)); background: var(--glass); background: linear-gradient(110deg, color-mix(in srgb, var(--a, #8fd8ff) 16%, transparent), var(--glass) 62%); }
.stats .m b { font-variant-numeric: tabular-nums; }
@media (prefers-reduced-motion: reduce) { body::before, .list .srv, #v-srv, #v-acc, #v-con, .live { animation: none !important; } }

/* halaman admin dan tab konsol */
.arow { display: flex; align-items: center; gap: 12px; margin-bottom: 10px; padding: 14px 16px; border-radius: 22px; border: 1px solid var(--line); background: var(--glass); backdrop-filter: blur(16px); -webkit-backdrop-filter: blur(16px); box-shadow: 0 10px 28px rgba(2,12,55,.4), inset 0 1px 0 rgba(255,255,255,.12); cursor: pointer; animation: fadeup .4s ease both; transition: transform .15s; }
.arow:active { transform: scale(.985); }
.arow .tx { flex: 1; min-width: 0; }
.arow .bar-st { height: 38px; }
.pgadd { margin: 0 0 14px; }
#v-adm .hero { padding-bottom: 16px; }

/* bottom navbar */
.nav {
  position: fixed; left: 50%; bottom: calc(14px + var(--sab)); z-index: 50; transform: translateX(-50%);
  width: min(92vw, 420px); display: grid; grid-template-columns: repeat(5, 1fr); gap: 2px; padding: 6px;
  border-radius: 30px; border: 1px solid rgba(190,225,255,.38);
  background: linear-gradient(150deg, rgba(120,180,255,.24), rgba(14,50,150,.5));
  backdrop-filter: blur(24px) saturate(160%); -webkit-backdrop-filter: blur(24px) saturate(160%);
  box-shadow: 0 18px 46px rgba(3,20,90,.7), inset 0 1px 0 rgba(255,255,255,.4);
}
.nav button {
  display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 3px;
  height: 58px; border: 0; border-radius: 24px; background: none; color: #bcd5ff; font-size: 11px; cursor: pointer;
  transition: background .25s, color .25s;
}
.nav svg { width: 21px; height: 21px; }
.nav button.on { color: #fff; background: rgba(255,255,255,.17); box-shadow: inset 0 1px 0 rgba(255,255,255,.4), 0 0 18px rgba(90,190,255,.35); }
.nav button.out { color: #ffb4b4; }

.nav { height: 70px; transition: width .5s cubic-bezier(.3,1.25,.4,1), height .5s cubic-bezier(.3,1.25,.4,1), left .5s cubic-bezier(.3,1.25,.4,1), transform .5s cubic-bezier(.3,1.25,.4,1), border-radius .5s, padding .5s; }
.fabn { position: absolute; inset: 0; display: grid; place-items: center; color: #fff; opacity: 0; pointer-events: none; transition: opacity .15s; }
.fabn svg { width: 26px; height: 26px; }
.nav.mini { left: 100%; transform: translateX(calc(-100% - 18px)); width: 56px; height: 56px; padding: 0; border-radius: 28px; cursor: pointer; border-color: rgba(190,225,255,.55); background: linear-gradient(145deg, rgba(120,180,255,.4), rgba(30,90,220,.3)); }
.nav.mini .fabn { opacity: 1; transition: opacity .25s .25s; }
.nav.mini button { opacity: 0; visibility: hidden; pointer-events: none; transition: opacity .15s, visibility 0s .15s; }
.nav.mini::after { content: ""; position: absolute; inset: -6px; border-radius: 50%; border: 2px solid rgba(90,190,255,.55); animation: nping 2.4s ease-out infinite; pointer-events: none; }
.nav .navx { position: absolute; top: -48px; right: 4px; width: 38px; height: 38px; min-width: 0; padding: 0; gap: 0; border-radius: 50%; border: 1px solid rgba(190,225,255,.55); background: rgba(8,20,60,.92); color: #fff; display: grid; place-items: center; opacity: 0; visibility: hidden; transform: scale(.6); box-shadow: 0 8px 20px rgba(3,20,90,.6); transition: opacity .2s, transform .3s cubic-bezier(.3,1.6,.5,1), visibility 0s .2s; }
.nav .navx svg { width: 16px; height: 16px; }
.nav.incon:not(.mini) .navx { opacity: 1; visibility: visible; transform: none; transition-delay: .25s, .25s, 0s; }
@keyframes nping { from { transform: scale(.9); opacity: .9; } to { transform: scale(1.35); opacity: 0; } }
@media (prefers-reduced-motion: reduce) { .nav, .nav.mini::after { transition: none; animation: none; } }

#toast {
  position: fixed; left: 50%; bottom: calc(100px + var(--sab)); z-index: 60; transform: translate(-50%, 8px);
  max-width: 88vw; padding: 10px 16px; border-radius: 14px; font-size: 13px; text-align: center;
  background: rgba(6,18,50,.92); border: 1px solid var(--line); opacity: 0; pointer-events: none; transition: opacity .25s, transform .25s;
}
#toast.show { opacity: 1; transform: translate(-50%, 0); }
@media (prefers-reduced-motion: reduce) { #toast { transition: none; } }

/* tab dan navbar dipercantik */
.tabs { margin: 4px 0 18px; padding: 5px; gap: 4px; border: 1px solid var(--line); border-radius: 20px; background: rgba(5,16,50,.5); box-shadow: inset 0 2px 8px rgba(0,10,50,.35); }
.tabs button { height: 44px; border-radius: 15px; font-size: 14px; }
.tabs button.on { background: linear-gradient(135deg, rgba(47,123,255,.6), rgba(56,198,255,.34)); box-shadow: inset 0 1px 0 rgba(255,255,255,.38), 0 6px 18px rgba(40,130,255,.35); }
.tabs button.on::after { display: none; }
.nav button { font-size: 10.5px; font-weight: 500; transition: background .25s, color .25s, transform .15s; }
.nav button:active { transform: scale(.93); }
.nav button.on { background: linear-gradient(145deg, rgba(130,190,255,.38), rgba(47,123,255,.3)); }
.nav button.on svg { filter: drop-shadow(0 0 6px rgba(120,210,255,.85)); }
.nav button.on::after { content: ""; width: 4px; height: 4px; margin-top: -1px; border-radius: 50%; background: #8fd8ff; box-shadow: 0 0 8px #8fd8ff; }

/* pengaturan tampilan: warna dibaca dari variabel */
:root { --bg1: #050d26; --bg2: #081d52; --bg3: #050f2e; --ga: .5; --glass: rgba(12,28,72,var(--ga)); }
body { background: radial-gradient(ellipse at 20% -5%, color-mix(in srgb, var(--b2) 20%, transparent), transparent 55%), radial-gradient(ellipse at 100% 40%, color-mix(in srgb, var(--b1) 14%, transparent), transparent 50%), linear-gradient(170deg, var(--bg1), var(--bg2) 60%, var(--bg3)); background-attachment: fixed; }
.hero { background: linear-gradient(150deg, color-mix(in srgb, var(--b2) 24%, transparent), color-mix(in srgb, var(--b1) 20%, transparent) 55%, color-mix(in srgb, var(--b2) 16%, transparent)); }
.tabs button.on { background: linear-gradient(135deg, color-mix(in srgb, var(--b1) 60%, transparent), color-mix(in srgb, var(--b2) 34%, transparent)); }
.nav { background: linear-gradient(150deg, color-mix(in srgb, var(--b2) 24%, transparent), color-mix(in srgb, var(--b1) 38%, rgba(5,14,40,.6))); }
.nav.mini { background: linear-gradient(145deg, color-mix(in srgb, var(--b2) 42%, transparent), color-mix(in srgb, var(--b1) 32%, transparent)); }
.nav button.on { background: linear-gradient(145deg, color-mix(in srgb, var(--b2) 38%, transparent), color-mix(in srgb, var(--b1) 30%, transparent)); }
.sw { display: grid; grid-template-columns: repeat(3, 1fr); gap: 10px; margin: 6px 0 4px; }
.swb { display: flex; flex-direction: column; align-items: center; gap: 8px; padding: 12px 4px 10px; border-radius: 16px; border: 1px solid var(--line); background: rgba(255,255,255,.06); font-size: 12.5px; color: var(--muted); cursor: pointer; transition: transform .15s; }
.swb:active { transform: scale(.95); }
.swb i { width: 36px; height: 36px; border-radius: 50%; background: var(--sc); box-shadow: 0 0 14px -2px var(--sg); }
.swb.on { border-color: #fff; color: #fff; box-shadow: 0 0 0 2px rgba(255,255,255,.3); }
.swb:focus-visible, .clr:focus-visible, #ga:focus-visible { outline: 2px solid #8fd8ff; outline-offset: 2px; }
.two { display: grid; grid-template-columns: 1fr 1fr; gap: 12px; }
.clr { width: 100%; height: 48px; padding: 4px; border-radius: 16px; border: 1px solid rgba(190,225,255,.26); background: rgba(255,255,255,.08); cursor: pointer; }
#ga { width: 100%; accent-color: var(--b2); }
body.calm *, body.calm *::before, body.calm *::after { animation: none !important; }
body.calm::before { display: none; }

/* latar kustom, pemutar musik, skeleton, animasi kecil */
html { scroll-behavior: smooth; }
#bgl { position: fixed; inset: 0; z-index: -2; overflow: hidden; }
#bgl[hidden] { display: none; }
#bgl img, #bgl video { width: 100%; height: 100%; object-fit: cover; animation: bgin 1.1s ease both; }
#bgl::after { content: ""; position: absolute; inset: 0; background: rgba(3,8,24,var(--dim,.35)); }
@keyframes bgin { from { opacity: 0; transform: scale(1.04); } }
.seg { display: grid; grid-auto-flow: column; grid-auto-columns: 1fr; gap: 4px; margin: 6px 0 8px; padding: 4px; border-radius: 16px; border: 1px solid var(--line); background: rgba(5,16,50,.5); }
.seg button { height: 42px; border: 0; border-radius: 12px; background: none; color: var(--muted); font-size: 14px; cursor: pointer; transition: background .3s, color .3s; }
.seg button.on { color: #fff; font-weight: 600; background: linear-gradient(135deg, color-mix(in srgb, var(--b1) 60%, transparent), color-mix(in srgb, var(--b2) 34%, transparent)); }
.seg button:focus-visible { outline: 2px solid #8fd8ff; outline-offset: 2px; }
input[type=file].fld { height: auto; padding: 10px 12px; font-size: 13px; line-height: 1.4; }
input[type=file].fld::file-selector-button { margin-right: 12px; padding: 8px 14px; border: 0; border-radius: 10px; background: rgba(255,255,255,.14); color: #fff; font: inherit; cursor: pointer; }
.panel > p.note { margin: 12px 0 0; font-size: 12px; }
.mr { -webkit-appearance: none; appearance: none; width: 100%; height: 6px; border-radius: 3px; outline: none; cursor: pointer; background: linear-gradient(90deg, var(--b1), var(--b2)) 0 0 / var(--p, 0%) 100% no-repeat, rgba(255,255,255,.16); }
.mr::-webkit-slider-thumb { -webkit-appearance: none; width: 22px; height: 22px; border-radius: 50%; background: #fff; border: 4px solid var(--b1); box-shadow: 0 0 12px color-mix(in srgb, var(--b2) 70%, transparent); transition: transform .15s; }
.mr::-moz-range-thumb { width: 14px; height: 14px; border-radius: 50%; background: #fff; border: 4px solid var(--b1); box-shadow: 0 0 12px color-mix(in srgb, var(--b2) 70%, transparent); }
.mr:active::-webkit-slider-thumb { transform: scale(1.2); }
.mr:focus-visible { outline: 2px solid #8fd8ff; outline-offset: 6px; }
.mfab { position: fixed; left: 18px; bottom: calc(14px + var(--sab)); z-index: 50; display: grid; place-items: center; width: 56px; height: 56px; border-radius: 50%; border: 1px solid rgba(255,255,255,.4); color: #fff; cursor: pointer; background: linear-gradient(135deg, var(--b1), var(--b2)); box-shadow: 0 8px 26px color-mix(in srgb, var(--b1) 55%, transparent), inset 0 1px 0 rgba(255,255,255,.45); transition: opacity .3s, transform .35s cubic-bezier(.3,1.5,.5,1); }
.mfab svg { width: 24px; height: 24px; }
.mfab::after { content: ""; position: absolute; inset: -6px; border-radius: 50%; border: 2px solid color-mix(in srgb, var(--b2) 60%, transparent); animation: nping 2.4s ease-out infinite; pointer-events: none; }
.mfab.play svg { animation: bob 1.2s ease-in-out infinite; }
.mfab:active { transform: scale(.9); }
.nav:not(.mini) ~ .mfab { opacity: 0; pointer-events: none; transform: scale(.7); }
@keyframes bob { 50% { transform: translateY(-3px) rotate(-8deg); } }
.mcard { position: fixed; left: 16px; bottom: calc(90px + var(--sab)); z-index: 45; width: min(88vw, 360px); padding: 18px 18px 14px; border-radius: 26px; border: 1px solid color-mix(in srgb, var(--b1) 55%, transparent); background: linear-gradient(160deg, rgba(18,22,52,.97), rgba(10,12,34,.98)); box-shadow: 0 24px 60px rgba(0,0,0,.6), 0 0 40px color-mix(in srgb, var(--b1) 25%, transparent); transform-origin: left bottom; animation: mpop .4s cubic-bezier(.2,1.3,.4,1) both; }
.mcard[hidden] { display: none; }
@keyframes mpop { from { opacity: 0; transform: translateY(16px) scale(.9); } }
.mtop { display: flex; align-items: center; gap: 8px; margin-bottom: 16px; }
.mtag { padding: 6px 12px; border-radius: 999px; font-size: 11.5px; font-weight: 700; letter-spacing: 1.5px; color: #fff; background: linear-gradient(90deg, var(--b1), var(--b2)); }
.mtag.st { display: inline-flex; align-items: center; gap: 6px; color: #4be3a0; background: rgba(75,227,160,.1); border: 1px solid rgba(75,227,160,.45); transition: color .3s; }
.mtag.st i { width: 6px; height: 6px; border-radius: 50%; background: currentColor; }
.mtag.st.pause { color: var(--muted); border-color: var(--line); background: rgba(255,255,255,.05); }
.mx { margin-left: auto; width: 34px; height: 34px; border: 0; background: none; color: #cfe3ff; cursor: pointer; }
.mx svg { width: 20px; height: 20px; }
.mtit { font-size: 19px; font-weight: 700; }
.msub { margin-top: 3px; font-size: 13px; color: var(--muted); }
.eqb { display: flex; align-items: flex-end; gap: 4px; height: 22px; margin: 12px 0 10px; }
.eqb i { width: 5px; height: 35%; border-radius: 3px; background: linear-gradient(180deg, var(--b2), var(--b1)); transition: height .3s; }
.eqb.on i { animation: eqm .9s ease-in-out infinite; }
.eqb i:nth-child(2) { animation-delay: .15s; } .eqb i:nth-child(3) { animation-delay: .3s; } .eqb i:nth-child(4) { animation-delay: .45s; } .eqb i:nth-child(5) { animation-delay: .6s; } .eqb i:nth-child(6) { animation-delay: .75s; }
@keyframes eqm { 0%, 100% { height: 25%; } 50% { height: 100%; } }
.mtm { display: flex; justify-content: space-between; margin-top: 8px; font-size: 12px; color: var(--muted); font-variant-numeric: tabular-nums; }
.mctl { display: flex; align-items: center; justify-content: center; gap: 18px; margin: 14px 0; }
.mb { width: 56px; height: 56px; border-radius: 50%; border: 1px solid var(--line); background: rgba(255,255,255,.06); color: #fff; font-size: 14px; font-weight: 600; cursor: pointer; transition: transform .15s, background .2s; }
.mp { display: grid; place-items: center; width: 80px; height: 80px; border-radius: 50%; border: 0; color: #fff; cursor: pointer; background: linear-gradient(135deg, var(--b1), var(--b2)); box-shadow: 0 10px 30px color-mix(in srgb, var(--b1) 55%, transparent); transition: transform .15s; }
.mp svg { width: 30px; height: 30px; }
.mb:active, .mp:active { transform: scale(.92); }
.mb:focus-visible, .mp:focus-visible, .mx:focus-visible, .mfab:focus-visible, .msrc button:focus-visible { outline: 2px solid #8fd8ff; outline-offset: 2px; }
.mvol { display: flex; align-items: center; gap: 12px; padding: 12px 16px; border-radius: 18px; background: rgba(255,255,255,.06); }
.mvol svg { flex: none; width: 20px; height: 20px; color: #bcd5ff; }
.mvol span { font-size: 12px; letter-spacing: 2px; color: var(--muted); }
.mvol .mr { flex: 1; min-width: 0; }
.mvol b { min-width: 40px; text-align: right; font-size: 14px; }
.msrc { display: flex; gap: 6px; margin-top: 10px; padding: 4px; border-radius: 14px; background: rgba(255,255,255,.05); }
.msrc button { flex: 1; height: 34px; border: 0; border-radius: 10px; background: none; color: var(--muted); font-size: 12.5px; cursor: pointer; transition: background .25s, color .25s; }
.msrc button.on { color: #fff; background: rgba(255,255,255,.14); }
.mft { margin-top: 12px; text-align: center; font-size: 11.5px; letter-spacing: 2px; color: #6f89bb; }
.sk { position: relative; overflow: hidden; border-radius: 10px; background: rgba(255,255,255,.07); }
.sk::after { content: ""; position: absolute; inset: 0; transform: translateX(-100%); background: linear-gradient(90deg, transparent, rgba(255,255,255,.14), transparent); animation: shim 1.3s ease-in-out infinite; }
@keyframes shim { to { transform: translateX(100%); } }
.sk.i { flex: none; width: 52px; height: 52px; border-radius: 18px; }
.sk.l1 { height: 16px; width: 55%; } .sk.l2 { height: 12px; width: 80%; margin-top: 9px; } .sk.l3 { height: 10px; width: 50%; } .sk.l4 { height: 5px; margin-top: 10px; border-radius: 3px; }
.skc { pointer-events: none; cursor: default; }
#v-adm:not([hidden]), #v-set:not([hidden]) { animation: fadeup .45s ease both; }
.pane:not([hidden]), #con-pane:not([hidden]) { animation: fadeup .35s ease both; }
.panel, .arow, .chip { transition: transform .2s ease, box-shadow .2s ease, border-color .2s ease; }
@media (hover: hover) { .srv:hover { transform: translateY(-2px); } .arow:hover { transform: translateY(-2px); border-color: rgba(190,225,255,.4); } .swb:hover, .mb:hover { transform: translateY(-1px); } }
.btn, .pwr button, .swb, .mb, .mp { position: relative; overflow: hidden; }
.rp { position: absolute; border-radius: 50%; background: rgba(255,255,255,.35); transform: scale(0); animation: rip .55s ease-out forwards; pointer-events: none; }
@keyframes rip { to { transform: scale(1); opacity: 0; } }
@media (prefers-reduced-motion: reduce) { .rp, .sk::after, .mcard, .mfab::after, .mfab.play svg, .eqb.on i, #bgl img, #bgl video { animation: none !important; } html { scroll-behavior: auto; } }

/* konsol: tab dan tombol terbaca jelas di atas video */
.ctabs { gap: 4px; margin: 14px 0 16px; padding: 5px; border: 1px solid var(--line); border-radius: 20px; background: rgba(5,14,44,.64); backdrop-filter: blur(14px); -webkit-backdrop-filter: blur(14px); box-shadow: inset 0 2px 8px rgba(0,10,50,.35); }
.ctabs button { height: 40px; padding: 0 16px; border-radius: 14px; color: #b9cdf0; transition: background .3s, color .3s; }
.ctabs button.on { color: #fff; background: linear-gradient(135deg, color-mix(in srgb, var(--b1) 60%, transparent), color-mix(in srgb, var(--b2) 34%, transparent)); box-shadow: inset 0 1px 0 rgba(255,255,255,.35); }
.ctabs button.on::after { display: none; }
.pwr { gap: 10px; }
.pwr button { height: 52px; border-radius: 16px; border: 1px solid rgba(255,255,255,.2); backdrop-filter: blur(14px); -webkit-backdrop-filter: blur(14px); text-shadow: 0 1px 2px rgba(0,0,0,.35); }
.pwr .go { background: linear-gradient(135deg, #14935f, #3ad39a); box-shadow: 0 8px 22px rgba(30,180,120,.4), inset 0 1px 0 rgba(255,255,255,.35); }
.pwr .rs { background: rgba(10,24,64,.74); }
.pwr .sp { background: linear-gradient(135deg, #d93636, #ff6a6a); box-shadow: 0 8px 22px rgba(224,58,58,.38), inset 0 1px 0 rgba(255,255,255,.3); }
.pwr button:disabled { opacity: 1; cursor: not-allowed; color: #8396bb; text-shadow: none; background: rgba(8,18,48,.72); border-color: rgba(255,255,255,.1); box-shadow: none; }
.ico.sm { width: 42px; height: 42px; border-radius: 14px; }
.ico.sm svg { width: 20px; height: 20px; }
.foot { color: #a9c0ea; text-shadow: 0 1px 8px rgba(0,0,0,.6); }
.mfab { width: 52px; height: 52px; }
.mfab .slash { display: none; }
.mfab.mute .slash { display: block; }

/* dropdown admin */
.dd { position: relative; z-index: 20; margin: 0 0 16px; }
.ddb { display: flex; align-items: center; justify-content: space-between; width: 100%; height: 52px; padding: 0 18px; border-radius: 18px; border: 1px solid rgba(190,225,255,.38); background: linear-gradient(150deg, rgba(120,180,255,.22), rgba(14,50,150,.45)); font-size: 15.5px; font-weight: 600; cursor: pointer; backdrop-filter: blur(18px); -webkit-backdrop-filter: blur(18px); box-shadow: inset 0 1px 0 rgba(255,255,255,.3); }
.ddb svg { width: 20px; height: 20px; transition: transform .25s; }
.dd.open .ddb svg { transform: rotate(180deg); }
.ddb:focus-visible, .ddl button:focus-visible { outline: 2px solid #8fd8ff; outline-offset: 2px; }
.ddl { position: absolute; left: 0; right: 0; top: calc(100% + 8px); max-height: 60vh; overflow-y: auto; padding: 6px; border-radius: 20px; border: 1px solid rgba(190,225,255,.4); background: rgba(6,20,60,.96); backdrop-filter: blur(24px); -webkit-backdrop-filter: blur(24px); box-shadow: 0 18px 46px rgba(3,20,90,.75); animation: fadeup .2s ease both; }
.ddl[hidden] { display: none; }
.ddg { padding: 12px 14px 6px; font-size: 12px; color: var(--muted); }
.ddg:first-child { padding-top: 6px; }
.ddl button { display: block; width: 100%; height: 46px; padding: 0 14px; border: 0; border-radius: 14px; background: none; text-align: left; font-size: 15px; color: #cfe3ff; cursor: pointer; }
.ddl button.on { background: rgba(255,255,255,.14); color: #fff; font-weight: 600; box-shadow: inset 3px 0 0 var(--b2); }

/* admin mirip Pterodactyl */
.srch { margin: 0 0 12px; }
select.fld { appearance: none; -webkit-appearance: none; background-image: linear-gradient(45deg, transparent 50%, #bcd9ff 50%), linear-gradient(135deg, #bcd9ff 50%, transparent 50%); background-position: calc(100% - 20px) 21px, calc(100% - 14px) 21px; background-size: 6px 6px; background-repeat: no-repeat; }
select.fld option { background: #0a1d52; color: #fff; }
#adm-body .panel .btn.alt, #adm-body .panel .btn.red { margin-top: 10px; }
#adm-body .back { margin-bottom: 14px; }
#adm-body .arow:focus-visible { outline: 2px solid #8fd8ff; outline-offset: 2px; }

/* ===== Halus: layer GPU, easing lembut, kurangi repaint ===== */
:root { --ease: cubic-bezier(.22, 1, .36, 1); }
body { overscroll-behavior-y: none; }
button, .srv, .arow, .swb { touch-action: manipulation; }
#bgl img, #bgl video { transform: translateZ(0); backface-visibility: hidden; will-change: opacity; }
.nav, .mfab, .mcard, #toast { will-change: transform, opacity; }
.srv, .arow, .panel, .cht, .stats .m { contain: layout style; }
.list .srv, .arow, .pane:not([hidden]), #con-pane:not([hidden]), #v-srv:not([hidden]), #v-acc:not([hidden]), #v-con:not([hidden]), #v-adm:not([hidden]), #v-set:not([hidden]) { animation-timing-function: var(--ease); }
.srv, .arow, .panel, .btn, .pwr button, .tabs button, .ctabs button, .nav button, .seg button, .swb { transition-timing-function: var(--ease); }
@media (max-width: 700px), (hover: none) {
  .srv, .panel, .arow { backdrop-filter: blur(10px); -webkit-backdrop-filter: blur(10px); }
  .hero { backdrop-filter: blur(14px) saturate(150%); -webkit-backdrop-filter: blur(14px) saturate(150%); }
}
</style>
</head>
<body>
<div id="bgl" hidden aria-hidden="true"></div>
<div class="wrap">
  <h1 class="sr">Legal by @cwokece</h1>
  <p class="sr" id="sum"></p>

  <section id="v-srv">
    <div class="hero">
      <svg class="orb" viewBox="0 0 120 120" aria-hidden="true">
        <defs><radialGradient id="pg" cx="35%" cy="30%"><stop offset="0" stop-color="#bfe9ff"/><stop offset=".5" stop-color="#2f7bff"/><stop offset="1" stop-color="#0a2a7a"/></radialGradient></defs>
        <circle class="tw" cx="14" cy="22" r="1.6" fill="#dff1ff"/><circle class="tw" cx="104" cy="14" r="1.3" fill="#dff1ff"/><circle class="tw" cx="22" cy="100" r="1.4" fill="#dff1ff"/>
        <ellipse cx="60" cy="62" rx="52" ry="14" fill="none" stroke="rgba(190,225,255,.4)" stroke-width="2" transform="rotate(-18 60 62)"/>
        <circle cx="60" cy="60" r="26" fill="url(#pg)"/>
        <path d="M8 62 A52 14 0 0 0 112 62" fill="none" stroke="rgba(190,225,255,.7)" stroke-width="2.4" transform="rotate(-18 60 62)"/>
        <g class="spin"><circle cx="104" cy="60" r="4" fill="#ffd9a0"/></g>
      </svg>
      <div class="brandrow"><span class="bm"></span><b>Legal by @cwokece</b></div>
      <div class="lbl">Ringkasan server</div>
      <div class="big"><b id="h-run">0</b><span>dari <span id="h-tot">0</span> server berjalan</span></div>
      <div class="hs"><div><small>RAM terpakai</small><b id="h-ram">0 MB</b></div><div><small>CPU rata-rata</small><b id="h-cpu">0%</b></div><div><small>Disk terpakai</small><b id="h-disk">0 MB</b></div></div>
    </div>
  <div class="tabs" role="tablist">
    <button class="on" id="t-mine" role="tab" type="button"></button>
    <button id="t-all" role="tab" type="button"></button>
  </div>

  <div class="list" id="list"></div>
  </section>

  <section id="v-acc" hidden>
    <div class="tabs" id="atabs" role="tablist">
      <button class="on" data-p="acc" type="button">Akun</button>
      <button data-p="api" type="button">Kunci API</button>
      <button data-p="ssh" type="button">Kunci SSH</button>
    </div>

    <div class="pane" id="p-acc">
      <div class="panel">
        <h2>Ubah email</h2><p>Email dipakai untuk login dan notifikasi panel.</p>
        <label for="em">Alamat email</label><input class="fld" id="em" type="email" value="kruzzy@example.com" autocomplete="email">
        <label for="emp">Konfirmasi password</label><input class="fld" id="emp" type="password" autocomplete="current-password">
        <button class="btn" id="b-em" type="button">Perbarui email</button>
      </div>
      <div class="panel">
        <h2>Ubah password</h2><p>Gunakan minimal 8 karakter.</p>
        <label for="pc">Password saat ini</label><input class="fld" id="pc" type="password" autocomplete="current-password">
        <label for="pn">Password baru</label><input class="fld" id="pn" type="password" autocomplete="new-password">
        <label for="pk">Ulangi password baru</label><input class="fld" id="pk" type="password" autocomplete="new-password">
        <button class="btn" id="b-pw" type="button">Perbarui password</button>
      </div>
      <div class="panel">
        <h2>Verifikasi dua langkah</h2><p>Tambahkan lapisan keamanan dengan kode dari aplikasi autentikator.</p>
        <div class="stat"><span class="dot-s off" id="tfd"></span><span id="tft">Belum aktif</span></div>
        <button class="btn alt" id="b-2fa" type="button">Aktifkan verifikasi dua langkah</button>
      </div>
    </div>

    <div class="pane" id="p-api" hidden>
      <div class="panel">
        <h2>Buat kunci API</h2><p>Kunci API dipakai untuk mengakses panel lewat program lain.</p>
        <label for="ad">Deskripsi</label><input class="fld" id="ad" type="text" placeholder="Contoh: bot monitoring">
        <label for="ai">IP yang diizinkan</label><textarea class="fld" id="ai" placeholder="Satu IP per baris. Kosongkan untuk mengizinkan semua."></textarea>
        <button class="btn" id="b-api" type="button">Buat kunci API</button>
      </div>
      <div class="panel"><h2>Kunci API kamu</h2><div id="l-api"><div class="mute">Belum ada kunci API.</div></div></div>
    </div>

    <div class="pane" id="p-ssh" hidden>
      <div class="panel">
        <h2>Tambah kunci SSH</h2><p>Kunci SSH dipakai untuk masuk ke server lewat SFTP tanpa password.</p>
        <label for="sn">Nama kunci</label><input class="fld" id="sn" type="text" placeholder="Contoh: laptop kerja">
        <label for="sk">Kunci publik</label><textarea class="fld" id="sk" placeholder="ssh-ed25519 AAAA..."></textarea>
        <button class="btn" id="b-ssh" type="button">Tambah kunci SSH</button>
      </div>
      <div class="panel"><h2>Kunci SSH kamu</h2><div id="l-ssh"><div class="mute">Belum ada kunci SSH.</div></div></div>
    </div>
  </section>

  <section id="v-con" hidden>
    <div class="hero chero run" id="chero">
      <button class="back" id="back" type="button"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M15 6l-6 6 6 6"/></svg>Semua server</button>
      <div class="pulse" aria-hidden="true"><i></i><i></i><i></i><span class="pc"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4" width="18" height="7" rx="2"/><rect x="3" y="13" width="18" height="7" rx="2"/><path d="M7 7.5h.01M7 16.5h.01"/></svg></span></div>
      <div class="ch"><h2 id="c-name"></h2><span class="sdot" id="c-st" role="img" aria-label=""></span></div>
      <div class="hs"><div><small>Uptime</small><b id="k-up">-</b></div><div><small>CPU</small><b id="k-cpu">-</b></div><div><small>Memori</small><b id="k-ram">-</b></div></div>
    </div>
    <div class="ctabs" id="ctabs">
      <button class="on" type="button">Console</button><button type="button">Files</button><button type="button">Databases</button><button type="button">Schedules</button><button type="button">Users</button><button type="button">Backups</button>
    </div>
    <div id="con-main">
    <div class="pwr">
      <button class="go" id="p-start" type="button"><svg viewBox="0 0 24 24" fill="currentColor"><path d="M7 4l13 8-13 8z"/></svg><span class="lb">Start</span></button>
      <button class="rs" id="p-rest" type="button"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M20 12a8 8 0 1 1-2.6-5.9"/><path d="M20 4v5h-5"/></svg><span class="lb">Restart</span></button>
      <button class="sp" id="p-stop" type="button"><svg viewBox="0 0 24 24" fill="currentColor"><rect x="6" y="6" width="12" height="12" rx="2.5"/></svg><span class="lb">Stop</span></button>
    </div>
    <div class="tbar"><i></i><i></i><i></i><span id="c-tt">konsol</span><em class="live" id="c-live"></em></div>
    <div class="term" id="term" role="log" aria-live="off" aria-label="Konsol server"></div>
    <div class="cmd"><span>&raquo;</span><input id="cmd" type="text" placeholder="Ketik perintah..." autocomplete="off" autocapitalize="off" spellcheck="false" aria-label="Perintah konsol"><button id="send" type="button" aria-label="Kirim perintah"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M22 2L11 13M22 2l-7 20-4-9-9-4z"/></svg></button></div>
    <div class="stats" id="stats"></div>
    <div class="cht"><h3>Beban CPU</h3><span class="cv" id="cv-cpu"></span><svg id="sv-cpu" viewBox="0 0 300 100" preserveAspectRatio="none"></svg></div>
    <div class="cht"><h3>Memori</h3><span class="cv" id="cv-ram"></span><svg id="sv-ram" viewBox="0 0 300 100" preserveAspectRatio="none"></svg></div>
    <div class="cht"><h3>Jaringan</h3><span class="cv" id="cv-net"></span><svg id="sv-net" viewBox="0 0 300 100" preserveAspectRatio="none"></svg></div>
    </div>
    <div id="con-pane" hidden></div>
  </section>
  <section id="v-adm" hidden>
    <div class="hero"><div class="brandrow"><span class="bm"></span><b>Administrator</b></div><div class="lbl">Kelola server, node, dan pengguna panel</div></div>
    <div class="dd" id="admdd"><button class="ddb" id="ddb" type="button" aria-haspopup="listbox" aria-expanded="false" aria-controls="admtabs"><span id="ddt">Ikhtisar</span><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M6 9l6 6 6-6"/></svg></button><div class="ddl" id="admtabs" role="listbox" hidden></div></div>
    <div id="adm-body"></div>
  </section>
  <section id="v-set" hidden>
    <div class="hero"><div class="brandrow"><span class="bm"></span><b>Pengaturan tampilan</b></div><div class="lbl">Sesuaikan warna dan gaya panel kamu</div></div>
    <div class="panel"><h2>Warna tema</h2><p>Pilih warna siap pakai atau atur sendiri.</p>
      <div class="sw" id="sw-col"></div>
      <div class="two"><div><label for="c1">Warna utama</label><input class="clr" id="c1" type="color"></div><div><label for="c2">Warna kedua</label><input class="clr" id="c2" type="color"></div></div>
    </div>
    <div class="panel"><h2>Latar belakang</h2><p>Warna dasar halaman.</p><div class="sw" id="sw-bg"></div></div>
    <div class="panel"><h2>Kaca dan efek</h2><p>Atur seberapa bening kartu dan animasinya.</p>
      <label for="ga">Transparansi kartu: <span id="gav"></span></label><input class="mr" id="ga" type="range" min="25" max="85" step="1">
      <button class="btn alt" id="b-calm" type="button"></button>
    </div>
    <div class="panel"><h2>Latar kustom</h2><p>Pakai gambar atau video sebagai latar. Suara video bisa dinyalakan lewat pemutar musik.</p>
      <div class="seg" id="bg-mode"><button data-m="none" type="button">Bawaan</button><button data-m="img" type="button">Gambar</button><button data-m="vid" type="button">Video</button></div>
      <label for="bgu">Link gambar atau video</label><input class="fld" id="bgu" type="url" inputmode="url" autocomplete="off" placeholder="https://.../latar.mp4">
      <button class="btn alt" id="b-bgu" type="button">Pakai link</button>
      <label for="bgf">Atau pilih dari perangkat</label><input class="fld" id="bgf" type="file" accept="image/*,video/*">
      <label for="bgd">Gelapkan latar: <span id="bgdv"></span></label><input class="mr" id="bgd" type="range" min="0" max="80">
      <p class="note">File dari perangkat hanya berlaku sampai halaman ditutup. Pakai link supaya tersimpan.</p>
    </div>
    <div class="panel"><h2>Suara video</h2><p>Suara mengikuti video latar dan otomatis berputar (loop). Slider ini hanya mengatur volume video, bukan volume HP. Volume HP tetap diatur dengan tombol fisiknya.</p>
      <div class="seg" id="snd-mode"><button data-s="video" type="button">Nyala</button><button data-s="off" type="button">Mati</button></div>
      <label for="mvol">Volume video: <span id="mvv"></span></label><input class="mr" id="mvol" type="range" min="0" max="100">
    </div>
    <div class="panel" id="p-login" hidden><h2>Tampilan login (admin)</h2><p>Berlaku untuk semua orang di halaman login. Nama panel di atas diatur lewat Admin &gt; Settings &gt; Company Name.</p>
      <label for="lgl">Link video latar login</label><input class="fld" id="lgl" type="url" inputmode="url" autocomplete="off" placeholder="https://.../video.mp4 (kosong = video bawaan)">
      <label for="lgn">Teks di judul login (setelah kata Pterodactyl)</label><input class="fld" id="lgn" type="text" maxlength="40" autocomplete="off" placeholder="Kruzzy">
      <button class="btn" id="b-lg" type="button">Simpan tampilan login</button>
      <button class="btn alt" id="b-adm-set" type="button">Ubah nama panel (Admin &gt; Settings)</button>
      <p class="note">Video diputar langsung dari link itu.</p>
    </div>
    <button class="btn red" id="b-reset" type="button">Kembalikan ke bawaan</button>
  </section>
  <p class="foot">Pterodactyl&reg; &copy; 2015 - 2026</p>
</div>

<nav class="nav" aria-label="Menu utama">
  <span class="fabn" aria-hidden="true"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3l9 5-9 5-9-5z"/><path d="M3 13l9 5 9-5"/></svg></span>
  <button class="navx" id="navx" type="button" aria-label="Tutup menu"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round"><path d="M6 6l12 12M18 6L6 18"/></svg></button>
  <button class="on" data-nav="dash" type="button"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3l9 5-9 5-9-5z"/><path d="M3 13l9 5 9-5"/></svg>Server</button>
  <button data-nav="admin" type="button"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z"/><path d="M9 12l2 2 4-4"/></svg>Admin</button>
  <button data-nav="acc" type="button"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="8" r="4"/><path d="M4 21c0-4.2 3.6-7 8-7s8 2.8 8 7"/></svg>Akun</button>
  <button data-nav="set" type="button"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 0 1 0 2.83 2 2 0 0 1-2.83 0l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-2 2 2 2 0 0 1-2-2v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 0 1-2.83 0 2 2 0 0 1 0-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1-2-2 2 2 0 0 1 2-2h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 0 1 0-2.83 2 2 0 0 1 2.83 0l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 2-2 2 2 0 0 1 2 2v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 0 1 2.83 0 2 2 0 0 1 0 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 0 1 2 2 2 2 0 0 1-2 2h-.09a1.65 1.65 0 0 0-1.51 1z"/></svg>Pengaturan</button>
  <button class="out" data-nav="out" type="button"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/><path d="M16 17l5-5-5-5"/><path d="M21 12H9"/></svg>Keluar</button>
</nav>
<button class="mfab" id="mfab" type="button" aria-label="Pemutar musik"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M9 18V5l12-2v13"/><circle cx="6" cy="18" r="3"/><circle cx="18" cy="16" r="3"/><path class="slash" d="M3 3l18 18" stroke-width="2.4"/></svg></button>
<div class="mcard" id="mcard" hidden role="dialog" aria-label="Pemutar musik">
  <div class="mtop"><span class="mtag">PTERODACTYL</span><span class="mtag st pause" id="m-st"><i></i><b id="m-stt">PAUSED</b></span><button class="mx" id="m-x" type="button" aria-label="Tutup"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M6 6l12 12M18 6L6 18"/></svg></button></div>
  <div class="mtit" id="m-title"></div><div class="msub" id="m-sub"></div>
  <div class="eqb" id="m-eq"><i></i><i></i><i></i><i></i><i></i><i></i></div>
  <input class="mr" id="m-seek" type="range" min="0" max="1000" value="0" aria-label="Posisi">
  <div class="mtm"><span id="m-cur">0:00</span><span id="m-dur">0:00</span></div>
  <div class="mctl"><button class="mb" id="m-b" type="button">-10</button><button class="mp" id="m-play" type="button"></button><button class="mb" id="m-f" type="button">+10</button></div>
  <div class="mvol"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M11 5L6 9H3v6h3l5 4z"/><path d="M15.5 8.5a5 5 0 0 1 0 7M18.5 6a9 9 0 0 1 0 12"/></svg><span>VOLUME</span><input class="mr" id="m-vol" type="range" min="0" max="100" aria-label="Volume"><b id="m-vp"></b></div>
    <div class="mft">AUTO LOOP &bull; OTOMATIS BERPUTAR</div>
</div>
<div id="toast" role="status"></div>

<script>
/* Data contoh. Nanti diganti data asli dari panel. */
var SERVERS = [
  { id: 1, n: 'Kruzz Panel', d: 'Dibuat 20 November 2026 pukul 03.29 | Oleh: kruzzy', a: 'AzizX:3498', s: 'run', cpu: 0.01, base: 0.02, ram: [197, 0], disk: [319, 0], unl: true, up: Date.now() - 22900000, rx: 3.37 * 1024, tx: 11.14 * 1024, o: 'kruzzy', mine: true,
    seed: [['✘━━━━━━━━━━━━━━━━━━━━━━━━━━━━✘', 'b'], ['DEVELOPER : KRUZZY', 'b'], ['BOT NAME : Kruzzy Cpanel', 'b'], ['VERSION: 2.0', 'b'], ['✘━━━━━━━━━━━━━━━━━━━━━━━━━━━━✘', 'b'], ['', ''], ['BOT BERHASIL TERHUBUNG ✅.', 'ok'], ['(node:38) [node-telegram-bot-api] DeprecationWarning: In the future, content-type of files you send will default to "application/octet-stream".', ''], ['(Use `node --trace-deprecation ...` to show where the warning was created)', '']] },
  { id: 2, n: 'Survival SMP', d: 'Minecraft Paper 1.21', a: 'play.kruzzy.my.id:25566', s: 'run', cpu: 38, ram: [3100, 4096], disk: [5200, 10240], o: 'kruzzy', mine: true },
  { id: 3, n: 'Bot WhatsApp', d: 'Node.js 20', a: '103.12.4.8:3001', s: 'off', cpu: 0, ram: [0, 512], disk: [300, 2048], o: 'kruzzy', mine: true },
  { id: 4, n: 'Server Rafhatar', d: 'Minecraft Fabric', a: '103.12.4.8:25601', s: 'run', cpu: 71, ram: [3700, 4096], disk: [7900, 10240], o: 'rafhatar', mine: false },
  { id: 5, n: 'Discord Bot Sasa', d: 'Python 3.12', a: '103.12.4.8:3010', s: 'run', cpu: 9, ram: [240, 512], disk: [400, 1024], o: 'sasa', mine: false },
  { id: 6, n: 'Bedrock Teman', d: 'Bedrock Dedicated', a: '103.12.4.9:19132', s: 'off', cpu: 0, ram: [0, 1536], disk: [1800, 5120], o: 'dimas', mine: false }
];
var STATUS = { run: 'Berjalan', start: 'Memulai', off: 'Mati' };
var tab = 'mine';
var $ = function (id) { return document.getElementById(id); };

function size(mb) { return mb >= 1024 ? (mb / 1024).toFixed(1).replace('.0', '') + ' GB' : mb + ' MB'; }
function meter(l, v, p) { return '<div class="m"><small>' + l + '</small><b>' + v + '</b><div class="bar"><i class="' + (p > 85 ? 'hi' : '') + '" style="width:' + Math.min(p, 100) + '%"></i></div></div>'; }
var SVG = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4" width="18" height="7" rx="2"/><rect x="3" y="13" width="18" height="7" rx="2"/><path d="M7 7.5h.01M7 16.5h.01"/></svg>';
function card(s) {
  return '<article class="srv ' + s.s + '" data-id="' + s.id + '" role="button" tabindex="0" aria-label="Buka konsol ' + s.n + '"><div class="hd"><span class="ico">' + SVG + '</span>' +
    '<div class="tx"><div class="name">' + s.n + '</div><div class="desc">' + s.d + '</div></div><span class="bar-st"></span></div>' +
    '<div class="in"><div class="row"><span class="chip s">' + STATUS[s.s] + '</span>' +
    (s.mine ? '' : '<span class="chip">Pemilik: ' + s.o + '</span>') + '</div>' +
    '<div class="meters">' + meter('RAM', size(s.ram[0]), s.ram[1] ? s.ram[0] / s.ram[1] * 100 : 0) + meter('CPU', s.cpu + '%', s.cpu) + meter('Disk', size(s.disk[0]), s.disk[1] ? s.disk[0] / s.disk[1] * 100 : 0) + '</div></div></article>';
}
function render() {
  var mine = SERVERS.filter(function (s) { return s.mine; });
  $('t-mine').textContent = 'Server kamu (' + mine.length + ')';
  $('t-all').textContent = 'Semua server (' + SERVERS.length + ')';
  $('t-mine').classList.toggle('on', tab === 'mine');
  $('t-all').classList.toggle('on', tab === 'all');
  var rows = tab === 'mine' ? mine : SERVERS;
  var run = rows.filter(function (s) { return s.s === 'run'; }).length;
  $('sum').textContent = rows.length + ' server, ' + run + ' berjalan';
  var on = rows.filter(function (s) { return s.s === 'run'; }), sum = function (k, i) { return rows.reduce(function (t, s) { return t + s[k][i]; }, 0); };
  $('h-run').textContent = run; $('h-tot').textContent = rows.length;
  $('h-cpu').textContent = (on.length ? on.reduce(function (t, s) { return t + s.cpu; }, 0) / on.length : 0).toFixed(1) + '%';
  $('h-ram').textContent = size(Math.round(sum('ram', 0))); $('h-disk').textContent = size(Math.round(sum('disk', 0)));
  $('list').innerHTML = rows.length ? rows.map(card).join('') : '<div class="empty">Belum ada server di tab ini.</div>';
}
$('t-mine').addEventListener('click', function () { tab = 'mine'; render(); });
$('t-all').addEventListener('click', function () { tab = 'all'; render(); });

var tt;
function toast(t) { var e = $('toast'); e.textContent = t; e.classList.add('show'); clearTimeout(tt); tt = setTimeout(function () { e.classList.remove('show'); }, 2200); }
var MSG = { admin: 'Preview: menu Admin belum terhubung ke panel.', acc: 'Preview: halaman Akun belum terhubung ke panel.', out: 'Preview: Keluar belum terhubung ke panel.' };
var navBtns = document.querySelectorAll('[data-nav]');
/* navbar mengecil jadi bulat saat di halaman konsol, ketuk untuk membuka */
var nav = document.querySelector('.nav'), navT;
function setNav(mini) {
  nav.classList.toggle('mini', mini); nav.classList.add('incon');
  if (mini) { nav.setAttribute('role', 'button'); nav.setAttribute('aria-label', 'Buka menu'); nav.tabIndex = 0; }
  else { nav.removeAttribute('role'); nav.setAttribute('aria-label', 'Menu utama'); nav.removeAttribute('tabindex'); }
  clearTimeout(navT);
  if (!mini) { navT = setTimeout(function () { setNav(true); }, 5000); }
}
nav.addEventListener('click', function (e) { if (nav.classList.contains('mini')) { e.stopPropagation(); setNav(false); } });
nav.addEventListener('keydown', function (e) { if (nav.classList.contains('mini') && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); setNav(false); } });
$('navx').addEventListener('click', function (e) { e.stopPropagation(); setNav(true); });
document.addEventListener('click', function (e) { if (!nav.classList.contains('mini') && !nav.contains(e.target)) { setNav(true); } });
var cur = null, tick = null, admOn = false;
function show(v, srv) {
  $('v-srv').hidden = v !== 'srv'; $('v-acc').hidden = v !== 'acc'; $('v-con').hidden = v !== 'con'; $('v-adm').hidden = v !== 'adm'; $('v-set').hidden = v !== 'set';
  document.querySelector('[data-nav="dash"]').classList.toggle('on', v === 'srv' || v === 'con');
  document.querySelector('[data-nav="acc"]').classList.toggle('on', v === 'acc');
  document.querySelector('[data-nav="admin"]').classList.toggle('on', v === 'adm');
  document.querySelector('[data-nav="set"]').classList.toggle('on', v === 'set');
  if (tick) { clearInterval(tick); tick = null; }
  admOn = v === 'adm';
  if (v === 'srv') { cur = null; listSkel(); }
  else if (v === 'acc') { cur = null; $('sum').textContent = 'Kelola akun dan keamanan kamu'; }
  else if (v === 'adm') { cur = null; $('sum').textContent = 'Administrator'; admTab(0); }
  else if (v === 'set') { cur = null; $('sum').textContent = 'Pengaturan tampilan'; }
  else { openCon(srv); }
  setTimeout(function () { setNav(true); }, 450);
  window.scrollTo({ top: 0, behavior: 'smooth' });
}
navBtns.forEach(function (b) {
  b.addEventListener('click', function () {
    var k = b.getAttribute('data-nav');
    if (k === 'dash') { show('srv'); } else if (k === 'acc') { show('acc'); } else if (k === 'admin') { show('adm'); } else if (k === 'set') { show('set'); } else { toast(MSG[k]); setNav(true); }
  });
});

/* tab di halaman akun */
document.querySelectorAll('#atabs button').forEach(function (b) {
  b.addEventListener('click', function () {
    document.querySelectorAll('#atabs button').forEach(function (x) { x.classList.toggle('on', x === b); });
    ['acc', 'api', 'ssh'].forEach(function (p) { $('p-' + p).hidden = p !== b.getAttribute('data-p'); });
  });
});

/* form akun (preview, belum terhubung ke panel) */
$('b-em').addEventListener('click', function () {
  if ($('em').value.indexOf('@') < 1) { toast('Alamat email tidak valid.'); return; }
  if (!$('emp').value) { toast('Isi password untuk konfirmasi.'); return; }
  $('emp').value = ''; toast('Preview: email belum tersimpan ke panel.');
});
$('b-pw').addEventListener('click', function () {
  if (!$('pc').value) { toast('Isi password saat ini.'); return; }
  if ($('pn').value.length < 8) { toast('Password baru minimal 8 karakter.'); return; }
  if ($('pn').value !== $('pk').value) { toast('Ulangi password baru dengan sama persis.'); return; }
  $('pc').value = $('pn').value = $('pk').value = ''; toast('Preview: password belum tersimpan ke panel.');
});
var tfa = false;
$('b-2fa').addEventListener('click', function () {
  tfa = !tfa;
  $('tfd').className = 'dot-s ' + (tfa ? 'run' : 'off'); $('tft').textContent = tfa ? 'Aktif' : 'Belum aktif';
  this.textContent = tfa ? 'Nonaktifkan verifikasi dua langkah' : 'Aktifkan verifikasi dua langkah';
  this.className = 'btn ' + (tfa ? 'red' : 'alt'); toast('Preview: belum terhubung ke panel.');
});

/* daftar kunci API dan SSH */
var TRASH = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3"/></svg>';
function rnd(n) { var c = 'abcdefghijklmnopqrstuvwxyz0123456789', r = ''; while (n--) { r += c[Math.floor(Math.random() * c.length)]; } return r; }
function addItem(listId, emptyText, title, sub) {
  var list = $(listId), mute = list.querySelector('.mute'); if (mute) { mute.remove(); }
  var d = document.createElement('div'); d.className = 'item';
  var tx = document.createElement('div'); tx.className = 'tx';
  var b = document.createElement('b'); b.textContent = title;
  var sm = document.createElement('small'); sm.textContent = sub;
  tx.appendChild(b); tx.appendChild(sm);
  var x = document.createElement('button'); x.type = 'button'; x.className = 'del'; x.setAttribute('aria-label', 'Hapus'); x.innerHTML = TRASH;
  x.addEventListener('click', function () {
    d.remove();
    if (!list.querySelector('.item')) { list.innerHTML = '<div class="mute">' + emptyText + '</div>'; }
  });
  d.appendChild(tx); d.appendChild(x); list.insertBefore(d, list.firstChild);
}
$('b-api').addEventListener('click', function () {
  var desc = $('ad').value.trim(); if (!desc) { toast('Isi deskripsi kunci dulu.'); return; }
  var ips = $('ai').value.split('\n').filter(function (v) { return v.trim(); }).length;
  addItem('l-api', 'Belum ada kunci API.', desc, 'ptlc_' + rnd(8) + '... | ' + (ips ? ips + ' IP diizinkan' : 'Semua IP') + ' | Belum pernah dipakai');
  $('ad').value = ''; $('ai').value = ''; toast('Preview: kunci contoh dibuat, belum ke panel.');
});
$('b-ssh').addEventListener('click', function () {
  var n = $('sn').value.trim(), k = $('sk').value.trim();
  if (!n) { toast('Isi nama kunci dulu.'); return; }
  if (!/^(ssh-|ecdsa-|sk-)/.test(k)) { toast('Kunci publik harus diawali ssh-ed25519, ssh-rsa, dan sejenisnya.'); return; }
  addItem('l-ssh', 'Belum ada kunci SSH.', n, 'SHA256:' + rnd(20));
  $('sn').value = ''; $('sk').value = ''; toast('Preview: kunci belum tersimpan ke panel.');
});

/* ===== konsol server (simulasi, belum terhubung ke daemon asli) ===== */
function clock() { var d = new Date(); return [d.getHours(), d.getMinutes(), d.getSeconds()].map(function (n) { return ('0' + n).slice(-2); }).join(':'); }
var lnQ = [], lnRaf = 0;
function flushLines() {
  lnRaf = 0;
  var t = $('term'), near = t.scrollHeight - t.scrollTop - t.clientHeight < 40, f = document.createDocumentFragment();
  lnQ.forEach(function (l) { var d = document.createElement('div'); d.className = 'ln ' + (l[1] || ''); d.textContent = l[0]; f.appendChild(d); });
  lnQ.length = 0; t.appendChild(f);
  while (t.children.length > 200) { t.removeChild(t.firstChild); }
  if (near) { t.scrollTop = t.scrollHeight; }
}
function addLine(text, cls) { lnQ.push([text, cls]); if (lnQ.length > 400) { lnQ.shift(); } if (!lnRaf) { lnRaf = requestAnimationFrame(flushLines); } }
function logTo(s, text, cls) {
  s.log = s.log || []; s.log.push({ t: text, c: cls || '' }); if (s.log.length > 200) { s.log.shift(); }
  if (cur && cur.id === s.id) { addLine(text, cls); }
}
function later(s, ms, fn) { s.tm = s.tm || []; s.tm.push(setTimeout(fn, ms)); }
function clearT(s) { (s.tm || []).forEach(clearTimeout); s.tm = []; }
function setState(s, st) {
  s.s = st; s.stopping = false;
  if (st === 'run') { s.up = Date.now(); s.ram[0] = s.ram[1] ? Math.round(s.ram[1] * 0.35) : 180; s.cpu = s.base || 8; }
  if (st === 'off') { s.up = 0; s.cpu = 0; s.ram[0] = 0; }
  if (cur && cur.id === s.id) { paintCon(); }
}
function doStart(s) {
  if (s.s !== 'off') { return; } clearT(s); setState(s, 'start');
  logTo(s, '[Pterodactyl Daemon]: Memeriksa penggunaan disk server, mungkin butuh beberapa detik...', 'd');
  later(s, 700, function () { logTo(s, '[Pterodactyl Daemon]: Memperbarui batas sumber daya kontainer...', 'd'); });
  later(s, 1400, function () { logTo(s, '[Pterodactyl Daemon]: Memulai kontainer server, mohon tunggu...', 'd'); });
  later(s, 2200, function () { logTo(s, '[' + clock() + ' INFO]: Memuat ' + s.n + '...'); });
  later(s, 3200, function () { logTo(s, '[' + clock() + ' INFO]: Mendengarkan di ' + s.a); });
  later(s, 4000, function () { setState(s, 'run'); logTo(s, '[' + clock() + ' INFO]: Selesai! Server siap digunakan.', 'ok'); });
}
function doStop(s, again) {
  if (s.s === 'off' || s.stopping) { return; } clearT(s); s.stopping = true; paintCon();
  logTo(s, '[Pterodactyl Daemon]: Mengirim sinyal stop ke server...', 'd');
  later(s, 900, function () { logTo(s, '[' + clock() + ' INFO]: Menyimpan data lalu menghentikan server...'); });
  later(s, 2200, function () {
    setState(s, 'off'); logTo(s, '[Pterodactyl Daemon]: Server berhenti. Kontainer dimatikan.', 'd');
    if (again) { later(s, 600, function () { doStart(s); }); }
  });
}
function doKill(s) { if (s.s === 'off') { return; } clearT(s); setState(s, 'off'); logTo(s, '[Pterodactyl Daemon]: Server dihentikan paksa (kill).', 'e'); }
function runCmd(s, txt) {
  txt = txt.trim(); if (!txt) { return; }
  logTo(s, '» ' + txt, 'c');
  if (s.s !== 'run') { logTo(s, 'Server belum berjalan. Tekan Start dulu.', 'e'); return; }
  var w = txt.split(/\s+/), c = w[0].toLowerCase(), rest = w.slice(1).join(' ');
  if (c === 'help') { logTo(s, 'Perintah contoh: help, list, say <pesan>, stop'); }
  else if (c === 'list') { logTo(s, '[' + clock() + ' INFO]: Ada 0 dari maksimal 20 pemain online.'); }
  else if (c === 'say') { logTo(s, '[' + clock() + ' INFO]: [Server] ' + (rest || '')); }
  else if (c === 'stop') { doStop(s); }
  else { logTo(s, 'Perintah tidak dikenal: ' + c + '. Ketik help untuk bantuan.', 'e'); }
}
function fmtUp(ms) { var t = Math.floor(ms / 1000), h = Math.floor(t / 3600), m = Math.floor(t % 3600 / 60); return h + 'j ' + m + 'm ' + t % 60 + 'd'; }
function stat(label, val, lim, col, cls) {
  return '<div class="m"' + (col ? ' style="--a:' + col + '"' : '') + '><small>' + label + '</small><b' + (cls ? ' class="' + cls + '"' : '') + '>' + val + (lim ? '<span class="lim"> / ' + lim + '</span>' : '') + '</b></div>';
}
function area(arr, max, color) {
  var n = arr.length, pts = arr.map(function (v, i) { return (i / (n - 1 || 1) * 300).toFixed(1) + ',' + (96 - Math.min(v / max, 1) * 90).toFixed(1); }).join(' ');
  return '<polygon points="0,100 ' + pts + ' 300,100" fill="' + color + '" opacity=".16"/><polyline points="' + pts + '" fill="none" stroke="' + color + '" stroke-width="1.8" vector-effect="non-scaling-stroke"/>';
}
function paintCharts(s) {
  var h = s.h, mx = function (a, min) { return Math.max.apply(null, a.concat([min])) * 1.25; };
  var g = [25, 50, 75].map(function (y) { return '<line x1="0" x2="300" y1="' + y + '" y2="' + y + '" stroke="rgba(190,225,255,.12)" stroke-width="1" stroke-dasharray="3 4" vector-effect="non-scaling-stroke"/>'; }).join('');
  $('sv-cpu').innerHTML = g + area(h.cpu, mx(h.cpu, 0.05), '#38c6ff');
  $('sv-ram').innerHTML = g + area(h.ram, mx(h.ram, 50), '#4be3a0');
  var nm = mx(h.rin.concat(h.rout), 5);
  $('sv-net').innerHTML = g + area(h.rin, nm, '#38c6ff') + area(h.rout, nm, '#ffb347');
  $('cv-cpu').textContent = s.cpu.toFixed(2) + '%';
  $('cv-ram').textContent = size(s.ram[0]);
  $('cv-net').textContent = 'Masuk ' + (s.ri || 0).toFixed(1) + ' KB/d, keluar ' + (s.ro || 0).toFixed(1) + ' KB/d';
}
function paintCon() {
  var s = cur; if (!s || document.hidden) { return; }
  $('c-name').textContent = s.n; $('c-tt').textContent = s.n + ' · konsol'; $('c-live').className = 'live ' + (s.stopping ? 'off' : s.s);
  $('chero').className = 'hero chero ' + (s.stopping ? 'stopping' : s.s);
  var st = $('c-st'); st.setAttribute('aria-label', s.stopping ? 'Menghentikan' : STATUS[s.s]);
  $('k-up').textContent = s.up ? fmtUp(Date.now() - s.up) : 'Offline'; $('k-cpu').textContent = s.cpu.toFixed(2) + '%'; $('k-ram').textContent = size(s.ram[0]);
  $('p-start').disabled = s.s !== 'off'; $('p-rest').disabled = s.s !== 'run' || s.stopping;
  var sp = $('p-stop'); sp.disabled = s.s === 'off'; sp.querySelector('.lb').textContent = s.stopping ? 'Kill' : 'Stop';
  var col = { run: 'var(--run)', start: 'var(--start)', off: 'var(--off)' }[s.s];
  $('stats').innerHTML = stat('Alamat', s.a, '', '#8fd8ff', 'adr') + stat('Uptime', s.up ? fmtUp(Date.now() - s.up) : 'Offline', '', col) +
    stat('Beban CPU', s.cpu.toFixed(2) + '%', s.unl ? '∞' : '100%', '#38c6ff') + stat('Memori', size(s.ram[0]), s.ram[1] ? size(s.ram[1]) : '∞', '#4be3a0') +
    stat('Disk', size(s.disk[0]), s.disk[1] ? size(s.disk[1]) : '∞', '#b48cff') + stat('Jaringan (masuk)', ((s.rx || 0) / 1024).toFixed(2) + ' MB', '', '#38c6ff') +
    stat('Jaringan (keluar)', ((s.tx || 0) / 1024).toFixed(2) + ' MB', '', '#ffb347');
  paintCharts(s);
}
function jitter(v, lo, hi, d) { return Math.max(lo, Math.min(hi, v + Math.round((Math.random() * 2 - 1) * d))); }
function openCon(s) {
  cur = s; $('sum').textContent = 'Konsol server'; conTab(0);
  s.base = s.base || s.cpu || 6; s.ri = s.ri || 0; s.ro = s.ro || 0;
  if (!s.log) {
    s.log = []; s.rx = s.rx || Math.random() * 20000; s.tx = s.tx || Math.random() * 6000;
    if (s.seed) { s.seed.forEach(function (l) { logTo(s, l[0], l[1]); }); }
    else if (s.s === 'off') { logTo(s, '[Pterodactyl Daemon]: Server sedang offline. Tekan Start untuk menjalankan.', 'd'); }
    else {
      logTo(s, '[Pterodactyl Daemon]: Memulai kontainer server, mohon tunggu...', 'd');
      logTo(s, '[' + clock() + ' INFO]: Memuat ' + s.n + '...');
      logTo(s, '[' + clock() + ' INFO]: Mendengarkan di ' + s.a);
      logTo(s, '[' + clock() + ' INFO]: Selesai! Server siap digunakan.', 'ok');
    }
  }
  if (s.s === 'run' && !s.up) { s.up = Date.now() - 3600000; }
  if (!s.h) {
    s.h = { cpu: [], ram: [], rin: [], rout: [] };
    for (var k = 0; k < 60; k++) {
      var on = s.s === 'run';
      s.h.cpu.push(on ? Math.max(0.01, s.base * (0.6 + Math.random() * 0.8)) : 0); s.h.ram.push(s.ram[0]);
      s.h.rin.push(on ? Math.random() * 30 : 0); s.h.rout.push(on ? Math.random() * 10 : 0);
    }
  }
  $('term').innerHTML = ''; s.log.forEach(function (l) { addLine(l.t, l.c); }); $('term').scrollTop = $('term').scrollHeight;
  paintCon();
  tick = setInterval(function () {
    var on = s.s === 'run';
    if (on) {
      s.cpu = Math.min(95, Math.max(0.01, +(s.base * (0.6 + Math.random() * 0.8) + (Math.random() < 0.04 ? s.base * 6 : 0)).toFixed(2)));
      s.ram[0] = jitter(s.ram[0], 20, s.ram[1] ? s.ram[1] - 40 : 20000, Math.max(2, Math.round(s.ram[0] * 0.008)));
      s.ri = Math.random() * 40; s.ro = Math.random() * 15; s.rx += s.ri; s.tx += s.ro;
    } else { s.ri = 0; s.ro = 0; }
    var h = s.h; h.cpu.push(on ? s.cpu : 0); h.ram.push(s.ram[0]); h.rin.push(s.ri); h.rout.push(s.ro);
    for (var key in h) { while (h[key].length > 60) { h[key].shift(); } }
    paintCon();
  }, 1000);
}
$('list').addEventListener('click', function (e) {
  var a = e.target.closest('.srv'); if (!a) { return; }
  var id = +a.getAttribute('data-id'); show('con', SERVERS.filter(function (x) { return x.id === id; })[0]);
});
$('list').addEventListener('keydown', function (e) { if ((e.key === 'Enter' || e.key === ' ') && e.target.classList.contains('srv')) { e.preventDefault(); e.target.click(); } });
$('back').addEventListener('click', function () { show('srv'); });
$('p-start').addEventListener('click', function () { doStart(cur); });
$('p-rest').addEventListener('click', function () { doStop(cur, true); });
$('p-stop').addEventListener('click', function () { if (cur.stopping) { doKill(cur); } else { doStop(cur); } });
document.querySelectorAll('#ctabs button').forEach(function (b, i) { b.addEventListener('click', function () { conTab(i); }); });
function sendCmd() { var i = $('cmd'); if (cur && i.value.trim()) { runCmd(cur, i.value); i.value = ''; } }
$('send').addEventListener('click', sendCmd);
$('cmd').addEventListener('keydown', function (e) { if (e.key === 'Enter') { sendCmd(); } });

/* ===== daftar umum untuk tab konsol (data contoh) ===== */
var ICO = {
  folder: '<path d="M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/>',
  file: '<path d="M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8z"/><path d="M14 3v5h5"/>',
  db: '<ellipse cx="12" cy="6" rx="8" ry="3"/><path d="M4 6v6c0 1.7 3.6 3 8 3s8-1.3 8-3V6M4 12v6c0 1.7 3.6 3 8 3s8-1.3 8-3v-6"/>',
  clock: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
  user: '<circle cx="12" cy="8" r="4"/><path d="M4 21c0-4.2 3.6-7 8-7s8 2.8 8 7"/>',
  box: '<path d="M3 8l9-5 9 5v8l-9 5-9-5z"/><path d="M3 8l9 5 9-5M12 13v8"/>'
};
var CONK = ['files', 'db', 'clock', 'user', 'box'];
function ico(k, r) {
  if (!k) { return ''; }
  var p = k === 'files' ? (r[1] === 'Folder' ? ICO.folder : ICO.file) : ICO[k];
  return '<span class="ico sm"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">' + p + '</svg></span>';
}
function rowsHtml(list, add, kind) {
  return (add ? '<button class="btn pgadd" type="button">+ ' + add + '</button>' : '') +
    (list.length ? list.map(function (r) {
      return '<div class="arow ' + (r[3] || '') + '">' + ico(kind, r) + '<div class="tx"><div class="name">' + r[0] + '</div><div class="desc">' + r[1] + '</div>' +
        (r[2] && r[2].length ? '<div class="row" style="margin:10px 0 0">' + r[2].map(function (c) { return '<span class="chip">' + c + '</span>'; }).join('') + '</div>' : '') +
        '</div>' + (r[3] ? '<span class="bar-st"></span>' : '') + '</div>';
    }).join('') : '<div class="empty">Belum ada data.</div>');
}
document.addEventListener('click', function (e) { if (e.target.closest('#con-pane .pgadd, #con-pane .arow')) { toast('Preview: belum terhubung ke panel.'); } });
var CONTAB = [
  [[['plugins', 'Folder', ['Diubah baru saja']], ['world', 'Folder', ['Diubah 2 jam lalu']], ['server.properties', '2 KB', ['Diubah kemarin']], ['logs', 'Folder', ['Diubah baru saja']]], 'Buat folder'],
  [[['s1_main', 'MySQL, 127.0.0.1:3306', ['12 MB']]], 'Buat database'],
  [[['Restart harian', 'Setiap hari pukul 04.00', ['Aktif'], 'run'], ['Backup mingguan', 'Setiap Minggu pukul 02.00', ['Nonaktif'], 'off']], 'Buat jadwal'],
  [[['kruzzy', 'Pemilik server', ['Semua izin']], ['sasa', 'Subuser', ['Console', 'Files']]], 'Tambah pengguna'],
  [[['backup-2026-12-05', '320 MB, 5 Des 2026', ['Terkunci']], ['backup-2026-12-01', '305 MB, 1 Des 2026', ['Tidak terkunci']]], 'Buat backup']
];
var ctSk;
function conTab(i) {
  document.querySelectorAll('#ctabs button').forEach(function (b, k) { b.classList.toggle('on', k === i); });
  $('con-main').hidden = i > 0; $('con-pane').hidden = i === 0;
  if (i) { $('con-pane').innerHTML = skelRows(3); clearTimeout(ctSk); ctSk = setTimeout(function () { $('con-pane').innerHTML = rowsHtml(CONTAB[i - 1][0], CONTAB[i - 1][1], CONK[i - 1]); }, 280); }
}
/* ===== Admin mirip panel Pterodactyl (data contoh, tersimpan di tampilan saja) ===== */
var ADMN = ['Ikhtisar', 'Pengaturan', 'API', 'Database', 'Lokasi', 'Node', 'Server', 'Pengguna', 'Nest', 'Mount'];
var ADMG = { 0: 'Administrasi dasar', 3: 'Manajemen', 8: 'Manajemen layanan' };
var ADD = { Server: 'Buat server', Node: 'Buat node', Pengguna: 'Buat pengguna', Lokasi: 'Buat lokasi', Database: 'Tambah host database', Mount: 'Buat mount', Nest: 'Buat nest', API: 'Buat kunci API' };
var FLD = {
  Server: [['Nama server', 'n', 'text'], ['Pemilik', 'o', 'text'], ['Deskripsi', 'd', 'area'], ['Alamat (IP:port)', 'a', 'text'], ['Batas CPU (%)', 'cpu', 'num'], ['Memori (MB)', 'mem', 'num'], ['Disk (MB)', 'dsk', 'num'], ['Swap (MB)', 'swap', 'num'], ['Block IO (10-1000)', 'io', 'num']],
  Node: [['Nama', 'n', 'text'], ['FQDN', 'fqdn', 'text'], ['Lokasi', 'loc', 'text'], ['Memori (MB)', 'mem', 'num'], ['Disk (MB)', 'dsk', 'num'], ['Port daemon', 'port', 'num'], ['Port SFTP', 'sftp', 'num']],
  Pengguna: [['Username', 'n', 'text'], ['Email', 'em', 'text'], ['Nama depan', 'fn', 'text'], ['Nama belakang', 'ln', 'text'], ['Password', 'pw', 'pass'], ['Administrator', 'adm', 'sel:Tidak,Ya']],
  Lokasi: [['Kode singkat', 'n', 'text'], ['Deskripsi', 'd', 'text']],
  Database: [['Nama host', 'n', 'text'], ['Host', 'h', 'text'], ['Port', 'port', 'num'], ['Username', 'u', 'text'], ['Password', 'pw', 'pass']],
  Mount: [['Nama', 'n', 'text'], ['Sumber', 'src', 'text'], ['Target', 'tg', 'text'], ['Baca saja', 'ro', 'sel:Ya,Tidak']],
  Nest: [['Nama', 'n', 'text'], ['Deskripsi', 'd', 'area']],
  Pengaturan: [['Nama panel', 'n', 'text'], ['Bahasa', 'lang', 'sel:Indonesia,English'], ['Verifikasi dua langkah', 'tfa', 'sel:Nonaktif,Opsional,Admin,Semua pengguna'], ['Host SMTP', 'mail', 'text'], ['Port SMTP', 'port', 'num'], ['Email pengirim', 'from', 'text']],
  API: [['Deskripsi', 'n', 'text']]
};
var AD = {
  Node: [{ n: 'node-id-1', fqdn: 'node1.kruzzy.my.id', loc: 'id', mem: 8192, dsk: 102400, port: 8080, sftp: 2022 }, { n: 'node-sg-2', fqdn: 'node2.kruzzy.my.id', loc: 'sg', mem: 16384, dsk: 204800, port: 8080, sftp: 2022 }],
  Pengguna: [{ n: 'kruzzy', em: 'kruzzy@example.com', fn: 'Kruzzy', ln: '', adm: 'Ya' }, { n: 'rafhatar', em: 'rafhatar@example.com', fn: 'Rafhatar', ln: '', adm: 'Tidak' }, { n: 'sasa', em: 'sasa@example.com', fn: 'Sasa', ln: '', adm: 'Tidak' }, { n: 'dimas', em: 'dimas@example.com', fn: 'Dimas', ln: '', adm: 'Tidak' }],
  Lokasi: [{ n: 'id', d: 'Jakarta, Indonesia' }, { n: 'sg', d: 'Singapura' }],
  Database: [{ n: 'MariaDB lokal', h: '127.0.0.1', port: 3306, u: 'pterodactyl' }],
  Mount: [{ n: 'plugins-bersama', src: '/srv/mounts/plugins', tg: '/mnt/plugins', ro: 'Ya' }],
  Nest: [{ n: 'Minecraft', d: 'Java dan Bedrock' }, { n: 'Bot', d: 'Node.js dan Python' }, { n: 'Voice', d: 'TeamSpeak dan Mumble' }],
  Pengaturan: [{ n: 'Legal by @cwokece', lang: 'Indonesia', tfa: 'Opsional', mail: 'smtp.example.com', port: 587, from: 'noreply@example.com' }],
  API: []
};
var admI = 0, admEd = null, admDel = false;
function esc(v) { return String(v == null ? '' : v).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;'); }
/* subjudul dan chip tiap baris dihitung dari datanya */
function fin(k, o) {
  if (k === 'Node') { o.s = o.fqdn + ' | ' + o.loc; o.c = [size(o.mem) + ' RAM', size(o.dsk) + ' disk']; o.st = 'run'; }
  else if (k === 'Pengguna') { o.s = o.em; o.c = [o.adm === 'Ya' ? 'Admin' : 'Pengguna']; }
  else if (k === 'Lokasi' || k === 'Nest') { o.s = o.d; o.c = []; }
  else if (k === 'Database') { o.s = o.h + ':' + o.port; o.c = ['Host']; o.st = 'run'; }
  else if (k === 'Mount') { o.s = o.src + ' > ' + o.tg; o.c = [o.ro === 'Ya' ? 'Baca saja' : 'Baca-tulis']; }
  else if (k === 'API') { o.s = o.key || ''; o.c = ['Belum pernah dipakai']; }
  return o;
}
Object.keys(AD).forEach(function (k) { if (k !== 'Pengaturan') { AD[k].forEach(function (o) { fin(k, o); }); } });
function admRows(k) {
  if (k === 'Server') {
    return SERVERS.map(function (x) {
      return { n: x.n, o: x.o, d: x.d, a: x.a, cpu: x.cpu, mem: x.ram[1], dsk: x.disk[1], swap: 0, io: 500, s: 'Pemilik: ' + x.o + ' | ' + x.a, c: [STATUS[x.s]], st: x.s, ref: x };
    });
  }
  return AD[k];
}
function fld(f, v) {
  var id = 'af-' + f[1], t = f[2], lab = '<label for="' + id + '">' + f[0] + '</label>';
  if (t === 'area') { return lab + '<textarea class="fld" id="' + id + '">' + esc(v) + '</textarea>'; }
  if (t.indexOf('sel:') === 0) {
    return lab + '<select class="fld" id="' + id + '">' + t.slice(4).split(',').map(function (o) { return '<option' + (o === v ? ' selected' : '') + '>' + o + '</option>'; }).join('') + '</select>';
  }
  return lab + '<input class="fld" id="' + id + '" type="' + (t === 'num' ? 'number' : t === 'pass' ? 'password' : 'text') + '" value="' + esc(v) + '"' + (t === 'pass' ? ' autocomplete="new-password" placeholder="Kosongkan jika tidak diubah"' : '') + '>';
}
function admList(i) {
  var k = ADMN[i], rows = admRows(k);
  var h = '<button class="btn pgadd" data-a="new" type="button">+ ' + ADD[k] + '</button>';
  if (rows.length) { h += '<input class="fld srch" id="adm-q" type="search" placeholder="Cari ' + k.toLowerCase() + '..." aria-label="Cari">'; }
  rows.forEach(function (r, idx) {
    h += '<div class="arow ' + (r.st || '') + '" data-a="open" data-i="' + idx + '" style="animation-delay:' + (Math.min(idx, 8) * 0.04) + 's" data-t="' + esc((r.n + ' ' + (r.s || '')).toLowerCase()) + '" role="button" tabindex="0"><div class="tx"><div class="name">' + esc(r.n) + '</div><div class="desc">' + esc(r.s || '') + '</div>' +
      (r.c && r.c.length ? '<div class="row" style="margin:10px 0 0">' + r.c.map(function (c) { return '<span class="chip">' + esc(c) + '</span>'; }).join('') + '</div>' : '') + '</div>' + (r.st ? '<span class="bar-st"></span>' : '') + '</div>';
  });
  if (!rows.length) { h += '<div class="empty">Belum ada ' + k.toLowerCase() + '.<br>Ketuk tombol di atas untuk membuat.</div>'; }
  else { h += '<div class="empty" id="adm-none" hidden>Tidak ada hasil.</div>'; }
  return h;
}
function admForm(i, idx) {
  var k = ADMN[i], isNew = idx < 0, single = k === 'Pengaturan', r = isNew ? {} : admRows(k)[idx];
  var h = single ? '' : '<button class="back" data-a="back" type="button"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M15 6l-6 6 6 6"/></svg>' + k + '</button>';
  h += '<div class="panel"><h2>' + (single ? 'Pengaturan panel' : isNew ? ADD[k] : esc(r.n)) + '</h2><p>' + (single ? 'Pengaturan umum, keamanan, dan email panel.' : isNew ? 'Isi data lalu ketuk Buat.' : 'Ubah data lalu ketuk Simpan perubahan.') + '</p>';
  FLD[k].forEach(function (f) { h += fld(f, r[f[1]]); });
  h += '<button class="btn" data-a="save" type="button">' + (isNew ? 'Buat' : 'Simpan perubahan') + '</button>';
  if (!isNew && !single) { h += '<button class="btn red" data-a="del" type="button">Hapus ' + k.toLowerCase() + '</button>'; }
  return h + '</div>';
}
function admOpen(idx) {
  admEd = { i: admI, idx: idx }; admDel = false;
  $('adm-body').innerHTML = admForm(admI, idx); window.scrollTo({ top: 0, behavior: 'smooth' });
}
function admSave() {
  var k = ADMN[admEd.i], idx = admEd.idx, isNew = idx < 0, o = isNew ? {} : admRows(k)[idx];
  FLD[k].forEach(function (f) {
    var e = $('af-' + f[1]); if (f[2] === 'pass' && !e.value) { return; }
    o[f[1]] = f[2] === 'num' ? (+e.value || 0) : e.value.trim();
  });
  if (!o.n) { toast('Isi ' + FLD[k][0][0].toLowerCase() + ' dulu.'); return; }
  if (k === 'Pengguna' && (o.em || '').indexOf('@') < 1) { toast('Alamat email tidak valid.'); return; }
  if (k === 'Server') {
    var x = o.ref;
    if (!x) { x = { id: SERVERS.length + 1, s: 'off', cpu: 0, ram: [0, 0], disk: [0, 0], mine: true }; SERVERS.push(x); }
    x.n = o.n; x.o = o.o || 'kruzzy'; x.d = o.d; x.a = o.a; x.ram[1] = o.mem; x.disk[1] = o.dsk;
  } else if (k !== 'Pengaturan') {
    if (k === 'API' && isNew) { o.key = 'ptla_' + rnd(8) + '...'; }
    fin(k, o); if (isNew) { AD[k].push(o); }
  }
  toast(isNew ? 'Berhasil dibuat (preview, belum ke panel).' : 'Tersimpan (preview, belum ke panel).');
  if (k !== 'Pengaturan') { admTab(admI); }
}
function admDelete(btn) {
  if (!admDel) { admDel = true; btn.textContent = 'Ketuk lagi untuk menghapus'; return; }
  var k = ADMN[admEd.i], r = admRows(k)[admEd.idx];
  if (k === 'Server') { SERVERS.splice(SERVERS.indexOf(r.ref), 1); } else { AD[k].splice(admEd.idx, 1); }
  toast('Dihapus (preview).'); admTab(admI);
}
function admTab(i) {
  var t = $('admtabs'); if (!t.children.length) {
    ADMN.forEach(function (n, k) { if (ADMG[k]) { var g = document.createElement('div'); g.className = 'ddg'; g.textContent = ADMG[k]; t.appendChild(g); } var b = document.createElement('button'); b.type = 'button'; b.setAttribute('role', 'option'); b.textContent = n; b.addEventListener('click', function () { admTab(k); }); t.appendChild(b); });
  }
  [].forEach.call(t.querySelectorAll('button'), function (b, k) { b.classList.toggle('on', k === i); b.setAttribute('aria-selected', k === i); });
  $('ddt').textContent = ADMN[i]; ddClose();
  admI = i; admEd = null; admDel = false;
  var k = ADMN[i], h;
  if (k === 'Pengaturan') { admOpen(0); return; }
  if (i === 0) {
    var run = SERVERS.filter(function (x) { return x.s === 'run'; }).length, ram = 0, dk = 0;
    SERVERS.forEach(function (x) { ram += x.ram[0]; dk += x.disk[0]; });
    h = '<div class="panel"><h2>Informasi sistem</h2><p>Panel dan daemon memakai versi terbaru.</p><div class="stat"><span class="dot-s run"></span><span>Semua node terhubung</span></div></div>' +
      '<div class="stats">' + stat('Server', SERVERS.length, '', '#38c6ff') + stat('Berjalan', run, '', '#4be3a0') + stat('Node', AD.Node.length, '', '#8fd8ff') + stat('Pengguna', AD.Pengguna.length, '', '#b48cff') +
      stat('RAM terpakai', size(Math.round(ram)), '', '#4be3a0') + stat('Disk terpakai', size(Math.round(dk)), '', '#ffb347') + '</div>' +
      '<div class="panel"><h2>Pintasan</h2><p>Langsung buat data baru.</p><button class="btn" data-go="6" type="button">+ Buat server</button><button class="btn alt" data-go="7" type="button">+ Buat pengguna</button><button class="btn alt" data-go="5" type="button">+ Buat node</button></div>';
  } else { h = admList(i); }
  if (i === 0) { $('adm-body').innerHTML = h; admBind(); return; }
  $('adm-body').innerHTML = skelRows(4); clearTimeout(admSk);
  admSk = setTimeout(function () { if (admEd || admI !== i) { return; } $('adm-body').innerHTML = h; admBind(); }, 320);
}
var admSk;
function admBind() {
  var q = $('adm-q');
  if (q) {
    q.addEventListener('input', function () {
      var v = q.value.trim().toLowerCase(), n = 0;
      [].forEach.call(document.querySelectorAll('#adm-body .arow'), function (r) { var ok = r.getAttribute('data-t').indexOf(v) > -1; r.style.display = ok ? '' : 'none'; if (ok) { n++; } });
      $('adm-none').hidden = n > 0;
    });
  }
}
function ddClose() { $('admtabs').hidden = true; $('ddb').setAttribute('aria-expanded', 'false'); $('admdd').classList.remove('open'); }
$('ddb').addEventListener('click', function (e) {
  e.stopPropagation(); var open = $('admtabs').hidden;
  $('admtabs').hidden = !open; this.setAttribute('aria-expanded', open); $('admdd').classList.toggle('open', open);
});
document.addEventListener('click', function (e) { if (!$('admdd').contains(e.target)) { ddClose(); } });
document.addEventListener('keydown', function (e) { if (e.key === 'Escape') { ddClose(); } });
$('adm-body').addEventListener('click', function (e) {
  var b = e.target.closest('[data-a],[data-go]'); if (!b) { return; }
  if (b.hasAttribute('data-go')) { admTab(+b.getAttribute('data-go')); admOpen(-1); return; }
  var a = b.getAttribute('data-a');
  if (a === 'open') { admOpen(+b.getAttribute('data-i')); } else if (a === 'new') { admOpen(-1); }
  else if (a === 'back') { admTab(admI); } else if (a === 'save') { admSave(); } else if (a === 'del') { admDelete(b); }
});
$('adm-body').addEventListener('keydown', function (e) { if ((e.key === 'Enter' || e.key === ' ') && e.target.classList.contains('arow')) { e.preventDefault(); e.target.click(); } });

/* ===== Logo: huruf depan nama panel (otomatis) ===== */
function kzFirst(n) { var c = String(n || 'Kruzzy').trim().charAt(0); return /^[A-Za-z0-9\u00C0-\u024F]$/.test(c) ? c.toUpperCase() : 'K'; }
function kzIcon(l, c1, c2) {
  var s = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="' + c1 + '"/><stop offset="1" stop-color="' + c2 + '"/></linearGradient></defs><rect width="64" height="64" rx="16" fill="url(#g)"/><text x="32" y="46" font-family="Arial,Helvetica,sans-serif" font-size="38" font-weight="700" text-anchor="middle" fill="#fff">' + l + '</text></svg>';
  return 'data:image/svg+xml,' + encodeURIComponent(s);
}
function kzFav(l, c1, c2) {
  var ic = document.querySelector('link[rel="icon"]');
  if (!ic) { ic = document.createElement('link'); ic.rel = 'icon'; document.head.appendChild(ic); }
  ic.type = 'image/svg+xml'; ic.href = kzIcon(l, c1 || '#2f7bff', c2 || '#38c6ff');
}
var kzLetter = 'K';
function kzMark() {
  [].forEach.call(document.querySelectorAll('.bm'), function (b) { b.textContent = kzLetter; });
  kzFav(kzLetter, TH.b1, TH.b2);
}

/* ===== Pengaturan tampilan (tersimpan di browser) ===== */
var COLS = [['Biru', '#2f7bff', '#38c6ff'], ['Ungu', '#7c5cff', '#c77dff'], ['Hijau', '#16a36a', '#4be3a0'], ['Merah', '#e5484d', '#ff8a5c'], ['Oranye', '#f59e0b', '#ffd166'], ['Pink', '#ec4899', '#ff9ccf']];
var BGS = [['Malam biru', '#050d26', '#081d52', '#050f2e'], ['Hitam', '#000000', '#0a0e18', '#000000'], ['Galaksi', '#0d0620', '#240a52', '#0b0420'], ['Hutan', '#04140f', '#07382a', '#04120e'], ['Marun', '#16050a', '#3a0b18', '#12040a']];
var TH0 = { b1: '#2f7bff', b2: '#38c6ff', bg: 0, ga: 50, calm: false, bgm: 'none', bgu: '', dim: 35, snd: 'video', mu: '', vol: 80, v2: 1 }, TH = Object.assign({}, TH0);
try { var svt = JSON.parse(localStorage.getItem('kruzzy_theme') || 'null'); if (svt) { if (!svt.v2) { svt.snd = 'video'; svt.vol = 80; svt.v2 = 1; } TH = Object.assign({}, TH0, svt); } } catch (e) {}
function thApply() {
  var r = document.documentElement.style, b = BGS[TH.bg] || BGS[0];
  r.setProperty('--b1', TH.b1); r.setProperty('--b2', TH.b2); r.setProperty('--bg1', b[1]); r.setProperty('--bg2', b[2]); r.setProperty('--bg3', b[3]); r.setProperty('--ga', TH.ga / 100);
  document.body.classList.toggle('calm', !!TH.calm);
  kzMark();
  bgApply();
}
function thSave() { try { localStorage.setItem('kruzzy_theme', JSON.stringify(TH)); } catch (e) {} }
function thPaint() {
  $('sw-col').innerHTML = COLS.map(function (c, i) { return '<button class="swb' + (TH.b1 === c[1] && TH.b2 === c[2] ? ' on' : '') + '" data-c="' + i + '" type="button" style="--sc:linear-gradient(135deg,' + c[1] + ',' + c[2] + ');--sg:' + c[2] + '"><i></i>' + c[0] + '</button>'; }).join('');
  $('sw-bg').innerHTML = BGS.map(function (c, i) { return '<button class="swb' + (TH.bg === i ? ' on' : '') + '" data-b="' + i + '" type="button" style="--sc:linear-gradient(135deg,' + c[1] + ',' + c[2] + ');--sg:' + c[2] + '"><i></i>' + c[0] + '</button>'; }).join('');
  $('c1').value = TH.b1; $('c2').value = TH.b2; $('ga').value = TH.ga; $('gav').textContent = TH.ga + '%';
  $('b-calm').textContent = TH.calm ? 'Nyalakan animasi' : 'Matikan animasi';
  adPaint();
}
function thSet() { thApply(); thSave(); thPaint(); }
$('v-set').addEventListener('click', function (e) {
  var b = e.target.closest('[data-c],[data-b]'); if (!b) { return; }
  if (b.hasAttribute('data-c')) { var c = COLS[+b.getAttribute('data-c')]; TH.b1 = c[1]; TH.b2 = c[2]; } else { TH.bg = +b.getAttribute('data-b'); }
  thSet();
});
$('c1').addEventListener('input', function () { TH.b1 = this.value; thSet(); });
$('c2').addEventListener('input', function () { TH.b2 = this.value; thSet(); });
$('ga').addEventListener('input', function () { TH.ga = +this.value; thSet(); });
$('b-calm').addEventListener('click', function () { TH.calm = !TH.calm; thSet(); });
$('b-reset').addEventListener('click', function () { TH = Object.assign({}, TH0); bgFileUrl = ''; mPlay = true; thSet(); toast('Tampilan dikembalikan ke bawaan.'); });
/* ===== Skeleton ===== */
function skelCards(n) {
  var h = '', m = '<div><div class="sk l3"></div><div class="sk l4"></div></div>';
  while (n--) { h += '<div class="srv skc"><div class="hd"><span class="sk i"></span><div class="tx"><div class="sk l1"></div><div class="sk l2"></div></div></div><div class="in"><div class="meters">' + m + m + m + '</div></div></div>'; }
  return h;
}
function skelRows(n) {
  var h = ''; while (n--) { h += '<div class="arow skc"><div class="tx"><div class="sk l1"></div><div class="sk l2"></div></div></div>'; }
  return h;
}
var skT;
function listSkel() { $('list').innerHTML = skelCards(3); clearTimeout(skT); skT = setTimeout(render, 450); }

/* ===== Efek riak pada tombol ===== */
document.addEventListener('pointerdown', function (e) {
  var b = e.target.closest && e.target.closest('.btn, .pwr button, .swb, .mb, .mp'); if (!b || b.disabled) { return; }
  var r = b.getBoundingClientRect(), d = Math.max(r.width, r.height) * 2, s = document.createElement('span');
  s.className = 'rp'; s.style.cssText = 'width:' + d + 'px;height:' + d + 'px;left:' + (e.clientX - r.left - d / 2) + 'px;top:' + (e.clientY - r.top - d / 2) + 'px';
  b.appendChild(s); s.addEventListener('animationend', function () { s.remove(); });
});

/* ===== Latar kustom (gambar atau video) ===== */
var bgFileUrl = '', bgKey = '';
function bgSrc() { return bgFileUrl || TH.bgu; }
function bgApply() {
  var L = $('bgl'), src = bgSrc(), m = TH.bgm, key = m + '|' + src;
  L.style.setProperty('--dim', TH.dim / 100);
  if (key === bgKey) { return; }
  bgKey = key; L.innerHTML = ''; L.hidden = m === 'none' || !src;
  if (!L.hidden) {
    var e;
    if (m === 'vid') { e = document.createElement('video'); e.id = 'bgvid'; e.muted = true; e.defaultMuted = true; e.loop = true; e.autoplay = true; e.playsInline = true; e.setAttribute('playsinline', ''); e.setAttribute('webkit-playsinline', ''); e.preload = 'auto'; e.controls = false; e.disablePictureInPicture = true; e.poster = 'data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7'; e.addEventListener('canplay', function () { ok(e.play()); }); }
    else { e = document.createElement('img'); e.alt = ''; }
    e.addEventListener('error', function () { toast('Latar tidak bisa dimuat. Cek link atau file-nya.'); });
    e.src = src; L.appendChild(e);
  }
  audSync();
}
$('bg-mode').addEventListener('click', function (e) {
  var b = e.target.closest('[data-m]'); if (!b) { return; }
  TH.bgm = b.getAttribute('data-m'); if (TH.bgm === 'none') { bgFileUrl = ''; }
  else if (!bgSrc()) { toast('Isi link atau pilih file dulu.'); }
  thSet();
});
$('b-bgu').addEventListener('click', function () {
  var v = $('bgu').value.trim();
  if (!/^https?:\/\//i.test(v)) { toast('Link harus diawali http:// atau https://'); return; }
  TH.bgu = v; bgFileUrl = '';
  if (TH.bgm === 'none') { TH.bgm = /\.(mp4|webm|mov|m4v|ogv)(\?|#|$)/i.test(v) ? 'vid' : 'img'; }
  thSet();
});
$('bgf').addEventListener('change', function () {
  var f = this.files[0]; if (!f) { return; }
  if (bgFileUrl) { URL.revokeObjectURL(bgFileUrl); }
  bgFileUrl = URL.createObjectURL(f); TH.bgm = f.type.indexOf('video') === 0 ? 'vid' : 'img';
  thSet(); toast('Latar dipakai sampai halaman ditutup.');
});
$('bgd').addEventListener('input', function () { TH.dim = +this.value; thSet(); });

/* ===== Pemutar suara video ===== */
var mPlay = true, mGest = false, mSeeking = false, mTimer = null, AT = 'kz_at', audSrc = '', selfPause = false;
var AUD = new Audio(); AUD.loop = true; AUD.preload = 'auto'; AUD.setAttribute('playsinline', ''); AUD.style.display = 'none'; document.body.appendChild(AUD);
var VDEF = '/themes/kruzzy/video.mp4', AUDF = '/themes/kruzzy/audio.m4a', audOk = null;
function pickAud(src) {
  if (src !== VDEF) { return Promise.resolve(src); }
  if (audOk !== null) { return Promise.resolve(audOk ? AUDF : src); }
  return fetch(AUDF, { method: 'HEAD', cache: 'no-store' }).then(function (r) { audOk = r.ok; return r.ok ? AUDF : src; }).catch(function () { audOk = false; return src; });
}
try { var sv0 = JSON.parse(localStorage.getItem(AT) || 'null'); if (sv0 && sv0.off) { mPlay = false; } } catch (e) {}
var PLAYI = '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M8 5l12 7-12 7z"/></svg>';
var PAUSEI = '<svg viewBox="0 0 24 24" fill="currentColor"><rect x="6" y="5" width="4.5" height="14" rx="1.5"/><rect x="13.5" y="5" width="4.5" height="14" rx="1.5"/></svg>';
function vidEl() { return $('bgvid'); }
function actEl() { return TH.snd === 'off' || TH.bgm !== 'vid' || !bgSrc() ? null : AUD; }
function fmtT(t) { t = Math.max(0, Math.floor(t || 0)); return Math.floor(t / 60) + ':' + ('0' + t % 60).slice(-2); }
function rgp(el) { el.style.setProperty('--p', ((el.value - el.min) / (el.max - el.min) * 100) + '%'); }
function ok(p) { if (p && p.catch) { p.catch(function () {}); } }
function audSync() {
  /* Gambar: video selalu bisu. Suara: elemen <audio> terpisah, tetap jalan di latar belakang. */
  var v = vidEl(), a = actEl(), src = a ? bgSrc() : '';
  if (v) { v.muted = true; v.defaultMuted = true; if (!document.hidden) { ok(v.play()); } }
  if (src !== audSrc) {
    audSrc = src;
    if (src) {
      pickAud(src).then(function (u) {
        if (audSrc !== src) { return; }
        AUD.src = u;
        AUD.addEventListener('loadedmetadata', function () {
          try {
            var sv = JSON.parse(localStorage.getItem(AT) || 'null');
            if (sv && sv.s === src && AUD.duration) { AUD.currentTime = (sv.t + (sv.p ? (Date.now() - sv.ts) / 1000 : 0)) % AUD.duration; vSync(true); }
          } catch (e) {}
        }, { once: true });
        audSync();
      });
    } else { selfPause = !AUD.paused; AUD.pause(); AUD.removeAttribute('src'); AUD.load(); }
  }
  AUD.volume = 1 - Math.pow(1 - TH.vol / 100, 4.2);
  if (a && mPlay) {
    var pp = AUD.play();
    if (pp && pp.then) { pp.then(function () { if (!mGest) { mGest = true; mPaint(); } }).catch(function (err) { if (err && err.name === 'NotAllowedError') { mGest = false; mPaint(); } }); }
  } else if (!AUD.paused) { selfPause = true; AUD.pause(); }
  mPaint();
}
function mPaint() {
  var a = actEl(), on = !!(a && mPlay && mGest), wait = !!(a && mPlay && !mGest);
  $('m-title').textContent = TH.snd === 'off' ? 'Suara dimatikan' : 'Suara video latar';
  $('m-sub').textContent = TH.snd === 'off' ? 'Nyalakan lagi di Pengaturan' : vidEl() ? 'Tetap berjalan di latar belakang' : 'Pilih latar Video dulu di Pengaturan';
  $('m-st').className = 'mtag st' + (on ? '' : ' pause'); $('m-stt').textContent = on ? 'PLAYING' : wait ? 'KETUK UNTUK SUARA' : 'PAUSED';
  $('m-eq').classList.toggle('on', on); $('mfab').classList.toggle('play', on); $('mfab').classList.toggle('mute', !on);
  $('m-play').innerHTML = on ? PAUSEI : PLAYI; $('m-play').setAttribute('aria-label', on ? 'Jeda' : 'Putar');
  $('m-vol').value = TH.vol; $('m-vp').textContent = TH.vol + '%'; rgp($('m-vol')); msSync(on);
}
function mTime() {
  var a = AUD, d = audSrc && isFinite(a.duration) ? a.duration : 0, c = audSrc ? a.currentTime : 0, s = $('m-seek');
  $('m-cur').textContent = fmtT(c); $('m-dur').textContent = fmtT(d);
  if (!mSeeking) { s.value = d ? c / d * 1000 : 0; } rgp(s);
}
function mToggle() {
  if (!actEl()) { toast(TH.snd === 'off' ? 'Suara dimatikan. Nyalakan di Pengaturan.' : 'Pilih latar Video dulu di Pengaturan.'); return; }
  if (!mGest) { mGest = true; mPlay = true; } else { mPlay = !mPlay; }
  audSync();
}
function mSeek(d) { var a = AUD; if (audSrc && isFinite(a.duration)) { a.currentTime = Math.max(0, Math.min(a.duration, a.currentTime + d)); vSync(true); mTime(); } }
function setVol(n) { TH.vol = +n; thSave(); audSync(); adPaint(); }
function mOpen() { $('mcard').hidden = false; mTime(); clearInterval(mTimer); mTimer = setInterval(mTime, 400); }
function mClose() { $('mcard').hidden = true; clearInterval(mTimer); }
$('mfab').addEventListener('click', function () { if ($('mcard').hidden) { mOpen(); } else { mClose(); } });
$('m-x').addEventListener('click', mClose);
$('m-play').addEventListener('click', mToggle);
$('m-b').addEventListener('click', function () { mSeek(-10); });
$('m-f').addEventListener('click', function () { mSeek(10); });
$('m-vol').addEventListener('input', function () { setVol(this.value); });
$('mvol').addEventListener('input', function () { setVol(this.value); });
$('m-seek').addEventListener('pointerdown', function () { mSeeking = true; });
$('m-seek').addEventListener('pointerup', function () { mSeeking = false; });
$('m-seek').addEventListener('input', function () { var a = AUD; if (audSrc && isFinite(a.duration)) { a.currentTime = this.value / 1000 * a.duration; vSync(true); } rgp(this); });
$('snd-mode').addEventListener('click', function (e) { var b = e.target.closest('[data-s]'); if (b) { TH.snd = b.getAttribute('data-s'); thSet(); audSync(); } });
document.addEventListener('keydown', function (e) { if (e.key === 'Escape') { mClose(); } });
/* sentuhan pertama menyalakan suara (aturan autoplay browser) */
function onGest(e) {
  if (mGest || (e.target.closest && e.target.closest('#m-play'))) { return; }
  mGest = true; audSync();
}
['pointerup', 'touchend', 'click', 'keydown'].forEach(function (n) { document.addEventListener(n, onGest, true); });
/* kalau WebView menahan autoplay, video dinyalakan lagi saat disentuh */
document.addEventListener('pointerup', function () { var v = vidEl(); if (v && v.paused) { ok(v.play()); } }, true);
/* Saat halaman disembunyikan (pindah tab/aplikasi, layar mati) suara tetap jalan lewat elemen audio.
   Saat kembali: samakan video dengan audio dan gambar ulang konsol. */
function vSync(force) {
  var v = vidEl();
  if (v && audSrc && isFinite(AUD.duration) && isFinite(v.duration) && (force || (!AUD.paused && !document.hidden && Math.abs(v.currentTime - AUD.currentTime) > 0.6))) { try { v.currentTime = AUD.currentTime; } catch (e) {} }
}
function saveAt() {
  if (!audSrc) { return; }
  try { localStorage.setItem(AT, JSON.stringify({ s: audSrc, t: AUD.currentTime || 0, p: !AUD.paused, off: !mPlay, ts: Date.now() })); } catch (e) {}
}
function msInit() {
  if (!('mediaSession' in navigator) || typeof MediaMetadata === 'undefined') { return; }
  try {
    var ms = navigator.mediaSession;
    ms.metadata = new MediaMetadata({ title: 'Suara latar panel', artist: document.title || 'Pterodactyl', album: 'Pterodactyl' });
    ms.setActionHandler('play', function () { mPlay = true; mGest = true; audSync(); });
    ms.setActionHandler('pause', function () { mPlay = false; audSync(); });
    ms.setActionHandler('seekbackward', function () { mSeek(-10); });
    ms.setActionHandler('seekforward', function () { mSeek(10); });
  } catch (e) {}
}
function msSync(on) { if ('mediaSession' in navigator) { try { navigator.mediaSession.playbackState = on ? 'playing' : 'paused'; } catch (e) {} } }
AUD.addEventListener('pause', function () { if (selfPause) { selfPause = false; return; } if (mPlay && audSrc) { mPlay = false; mPaint(); } });
AUD.addEventListener('play', function () { if (!mPlay) { mPlay = true; mGest = true; mPaint(); } });
setInterval(function () { vSync(); saveAt(); }, 2000);
window.addEventListener('pagehide', saveAt);
document.addEventListener('visibilitychange', function () {
  if (document.hidden) { saveAt(); var v0 = vidEl(); if (v0) { v0.pause(); } return; }
  var v = vidEl(); if (v) { ok(v.play()); }
  vSync(true); if (cur) { paintCon(); } mPaint();
});
msInit();
function adPaint() {
  [].forEach.call($('bg-mode').children, function (b) { b.classList.toggle('on', b.getAttribute('data-m') === TH.bgm); });
  [].forEach.call($('snd-mode').children, function (b) { b.classList.toggle('on', (b.getAttribute('data-s') === 'off') === (TH.snd === 'off')); });
  if (document.activeElement !== $('bgu')) { $('bgu').value = TH.bgu; }
  $('bgd').value = TH.dim; $('bgdv').textContent = TH.dim + '%'; rgp($('bgd'));
  $('mvol').value = TH.vol; $('mvv').textContent = TH.vol + '%'; rgp($('mvol'));
  rgp($('ga')); mPaint();
}

thApply(); thPaint();

setNav(true);
listSkel();
</script>
<script src="kruzzy-live.js?v=1.3"></script>
</body>
</html>
KZ_EOF_DASHBOARD_HTML
  cat > "$SRC/kruzzy-live.js" <<'KZ_EOF_KRUZZY_LIVE_JS'
/* Kruzzy Theme: sambungan dashboard.html ke panel Pterodactyl asli.
   Hanya aktif kalau halaman dibuka dari /themes/kruzzy/ (di luar itu tetap preview data contoh). */
(function () {
  if (location.pathname.indexOf('/themes/kruzzy/') !== 0) { return; }
  var VIDEO = '/themes/kruzzy/video.mp4', UKEY = 'kruzzy_theme_guest', ACC = null, LOGS = [];

  /* ---------- log dan API ---------- */
  function klog(m) { LOGS.push(new Date().toISOString() + ' ' + m); if (LOGS.length > 200) { LOGS.shift(); } try { console.error('[kruzzy] ' + m); } catch (e) {} }
  window.kruzzyLog = function () { return LOGS.join('\n'); };
  function xsrf() { var m = document.cookie.match(/(?:^|; )XSRF-TOKEN=([^;]+)/); return m ? decodeURIComponent(m[1]) : ''; }
  function emsg(e) { return e && e.message ? e.message : 'Gagal'; }
  function api(method, path, body) {
    var o = { method: method, credentials: 'same-origin', headers: { 'Accept': 'application/json', 'X-Requested-With': 'XMLHttpRequest' } };
    if (body !== undefined) { o.headers['Content-Type'] = 'application/json'; o.body = JSON.stringify(body); }
    function go(again) {
      o.headers['X-XSRF-TOKEN'] = xsrf();
      return fetch('/api/client' + path, o).then(function (r) {
        if (r.status === 419 && again) { return fetch('/auth/login?classic=1', { credentials: 'same-origin' }).then(function () { return go(false); }); }
        return r.text().then(function (t) {
          var j = {}; try { j = t ? JSON.parse(t) : {}; } catch (e) {}
          if (!r.ok) {
            var d = j.errors && j.errors[0], er = new Error((d && d.detail) || ('HTTP ' + r.status));
            er.status = r.status; klog(method + ' ' + path + ' -> ' + r.status + (d && d.code ? ' ' + d.code : ''));
            if (r.status === 401) { location.href = '/auth/login'; }
            throw er;
          }
          return j;
        });
      });
    }
    return go(true);
  }
  function swap(id) { var e = $(id), c = e.cloneNode(true); e.parentNode.replaceChild(c, e); return c; }
  function busy(btn, p) { btn.disabled = true; var f = function () { btn.disabled = false; }; p.then(f, f); return p; }

  /* ---------- tema per user (disimpan di browser, kunci per akun) ---------- */
  /* config.json (diatur admin): link video bawaan + teks login */
  var CFG = {}, CFGP = fetch('/themes/kruzzy/config.json?t=' + Date.now(), { cache: 'no-store' }).then(function (r) { return r.ok ? r.json() : {}; }).catch(function () { return {}; });
  TH0.bgm = 'vid'; TH0.bgu = VIDEO; TH = Object.assign({}, TH0);
  CFGP.then(function (c) {
    CFG = c || {};
    kzLetter = kzFirst(CFG.name); kzMark();
    if (typeof CFG.video === 'string' && /^https?:\/\//i.test(CFG.video)) { TH0.bgu = CFG.video; }
    if (!ACC) { TH = Object.assign({}, TH0); thApply(); thPaint(); }
  });
  window.thSave = function () {
    var t = Object.assign({}, TH); if (t.bgu === TH0.bgu) { t.bgu = ''; }
    try { localStorage.setItem(UKEY, JSON.stringify(t)); } catch (e) { klog('simpan tema gagal'); }
  };
  function userTheme() {
    UKEY = 'kruzzy_theme_' + ACC.id; var sv = null;
    try { localStorage.setItem('kruzzy_theme_cur', UKEY); } catch (e) {}
    try { sv = JSON.parse(localStorage.getItem(UKEY) || 'null'); } catch (e) {}
    TH = Object.assign({}, TH0, sv || {}); if (!TH.bgu || TH.bgu === VIDEO) { TH.bgu = TH0.bgu; } thApply(); thPaint();
  }

  /* ---------- navbar: user biasa hanya Server, Akun, Pengaturan, Keluar ---------- */
  function logout() {
    fetch('/auth/logout', { method: 'POST', credentials: 'same-origin', headers: { 'Accept': 'application/json', 'X-Requested-With': 'XMLHttpRequest', 'X-XSRF-TOKEN': xsrf() } })
      .catch(function (e) { klog('logout: ' + e.message); }).then(function () { location.href = '/auth/login'; });
  }
  function navSetup() {
    var ab = swap2('[data-nav="admin"]'), lo = swap2('[data-nav="out"]');
    ab.addEventListener('click', function () { location.href = '/admin'; });
    lo.addEventListener('click', logout);
    if (!ACC.admin) { ab.style.display = 'none'; $('t-all').style.display = 'none'; tab = 'mine'; }
    var n = [].filter.call(nav.querySelectorAll('[data-nav]'), function (b) { return b.style.display !== 'none'; }).length;
    nav.style.gridTemplateColumns = 'repeat(' + n + ',1fr)';
  }
  function swap2(sel) { var e = document.querySelector(sel), c = e.cloneNode(true); e.parentNode.replaceChild(c, e); return c; }

  /* ---------- daftar server ---------- */
  var STM = { running: 'run', starting: 'start', stopping: 'run', offline: 'off' };
  function mapServer(a, mine) {
    var al = ((a.relationships && a.relationships.allocations && a.relationships.allocations.data) || []).map(function (x) { return x.attributes; });
    var d = al.filter(function (x) { return x.is_default; })[0] || al[0] || {}, L = a.limits || {};
    return { ident: a.identifier, n: a.name, d: a.description || a.node || '-', a: d.ip ? ((d.ip_alias || d.ip) + ':' + d.port) : '-', s: 'off', cpu: 0, ram: [0, L.memory || 0], disk: [0, L.disk || 0], unl: !L.cpu, o: a.server_owner ? ACC.username : 'pengguna lain', mine: mine, rx: 0, tx: 0, ri: 0, ro: 0 };
  }
  function fetchList(q, mine, out) {
    return (function page(p) {
      return api('GET', '?' + q + 'page=' + p).then(function (r) {
        (r.data || []).forEach(function (x) { out.push(mapServer(x.attributes, mine)); });
        var pg = r.meta && r.meta.pagination; return pg && pg.current_page < pg.total_pages ? page(p + 1) : out;
      });
    })(1);
  }
  function applyRes(s, a) {
    var r = a.resources || {};
    s.s = STM[a.current_state] || 'off'; s.stopping = a.current_state === 'stopping';
    s.cpu = +(r.cpu_absolute || 0).toFixed(2); s.ram[0] = Math.round((r.memory_bytes || 0) / 1048576); s.disk[0] = Math.round((r.disk_bytes || 0) / 1048576);
    s.rx = (r.network_rx_bytes || 0) / 1024; s.tx = (r.network_tx_bytes || 0) / 1024;
  }
  function refreshStates() {
    var q = SERVERS.slice();
    function next() { var s = q.shift(); if (!s) { return Promise.resolve(); } return api('GET', '/servers/' + s.ident + '/resources').then(function (r) { applyRes(s, r.attributes || {}); }).catch(function (e) { klog('resources ' + s.ident + ': ' + emsg(e)); }).then(next); }
    return Promise.all([next(), next(), next(), next()]).then(function () { if (!$('v-srv').hidden) { render(); } });
  }
  function loadServers() {
    var mine = [], all = [];
    return fetchList('', true, mine).then(function () { return ACC.admin ? fetchList('type=admin-all&', false, all) : null; }).then(function () {
      var seen = {}, out = [];
      mine.concat(all).forEach(function (s) { if (!seen[s.ident]) { seen[s.ident] = 1; s.id = out.length + 1; out.push(s); } });
      SERVERS.length = 0; out.forEach(function (s) { SERVERS.push(s); }); render();
      return refreshStates();
    });
  }

  /* ---------- konsol: WebSocket Wings ---------- */
  var ws = null, wsT = 0;
  function wsClose() { wsT++; if (ws) { try { ws.close(); } catch (e) {} ws = null; } }
  function send(sock, ev, args) { if (sock && sock.readyState === 1) { sock.send(JSON.stringify({ event: ev, args: args })); } }
  function setSt(s, st) {
    s.s = STM[st] || 'off'; s.stopping = st === 'stopping';
    if (s.s === 'off') { s.up = 0; s.cpu = 0; s.ram[0] = 0; }
    if (cur && cur.id === s.id) { paintCon(); }
  }
  function applyStats(s, d) {
    var now = Date.now(), n = d.network || {};
    s.cpu = +(d.cpu_absolute || 0).toFixed(2); s.ram[0] = Math.round((d.memory_bytes || 0) / 1048576); s.disk[0] = Math.round((d.disk_bytes || 0) / 1048576);
    if (s.lt) { var dt = (now - s.lt) / 1000 || 1; s.ri = Math.max(0, ((n.rx_bytes || 0) - s.lrx) / 1024 / dt); s.ro = Math.max(0, ((n.tx_bytes || 0) - s.ltx) / 1024 / dt); }
    s.lt = now; s.lrx = n.rx_bytes || 0; s.ltx = n.tx_bytes || 0; s.rx = s.lrx / 1024; s.tx = s.ltx / 1024;
    s.up = d.uptime ? now - d.uptime : 0; if (d.state) { setSt(s, d.state); }
  }
  function onEvt(s, sock, d) {
    var a = d.args || [];
    if (d.event === 'auth success') { s.log = []; if (cur && cur.id === s.id) { $('term').innerHTML = ''; } send(sock, 'send logs', [null]); send(sock, 'send stats', [null]); }
    else if (d.event === 'console output' || d.event === 'install output') { logTo(s, String(a[0] || '').replace(/\u001b\[[0-9;?]*[A-Za-z]/g, '').replace(/\r/g, ''), ''); }
    else if (d.event === 'daemon message') { logTo(s, '[Pterodactyl Daemon]: ' + String(a[0] || '').replace(/\u001b\[[0-9;?]*[A-Za-z]/g, ''), 'd'); }
    else if (d.event === 'status') { setSt(s, a[0]); }
    else if (d.event === 'stats') { try { applyStats(s, JSON.parse(a[0])); } catch (e) { klog('stats: ' + e.message); } }
    else if (d.event === 'token expiring') { api('GET', '/servers/' + s.ident + '/websocket').then(function (r) { send(sock, 'auth', [r.data.token]); }).catch(function (e) { klog('token: ' + emsg(e)); }); }
    else if (d.event === 'daemon error' || d.event === 'jwt error') { logTo(s, 'Kesalahan daemon: ' + a[0], 'e'); klog(d.event + ' ' + a[0]); }
  }
  function wsHint(s) { if (!s.hint) { s.hint = 1; logTo(s, 'Kalau konsol tetap tidak terhubung, buka konsol bawaan: ' + location.origin + '/server/' + s.ident + '?classic=1', 'e'); } }
  function wsOpen(s) {
    var my = ++wsT;
    api('GET', '/servers/' + s.ident + '/websocket').then(function (r) {
      if (my !== wsT) { return; }
      var sock = new WebSocket(r.data.socket); ws = sock;
      sock.onopen = function () { send(sock, 'auth', [r.data.token]); };
      sock.onmessage = function (m) { var d; try { d = JSON.parse(m.data); } catch (e) { return; } onEvt(s, sock, d); };
      sock.onerror = function () { klog('websocket error ' + s.ident); };
      sock.onclose = function () {
        if (my === wsT && cur && cur.id === s.id) { logTo(s, '[Pterodactyl Daemon]: Koneksi terputus, mencoba lagi...', 'e'); wsHint(s); setTimeout(function () { if (my === wsT) { wsOpen(s); } }, 3000); }
      };
    }).catch(function (e) { logTo(s, 'Gagal terhubung ke konsol: ' + emsg(e), 'e'); wsHint(s); });
  }
  window.openCon = function (s) {
    cur = s; $('sum').textContent = 'Konsol server'; conTab(0); s.log = s.log || [];
    if (!s.h) { s.h = { cpu: [], ram: [], rin: [], rout: [] }; for (var k = 0; k < 60; k++) { s.h.cpu.push(0); s.h.ram.push(s.ram[0]); s.h.rin.push(0); s.h.rout.push(0); } }
    $('term').innerHTML = ''; s.log.forEach(function (l) { addLine(l.t, l.c); }); paintCon();
    wsClose(); wsOpen(s);
    tick = setInterval(function () {
      var h = s.h; h.cpu.push(s.cpu); h.ram.push(s.ram[0]); h.rin.push(s.ri || 0); h.rout.push(s.ro || 0);
      for (var key in h) { while (h[key].length > 60) { h[key].shift(); } }
      paintCon();
    }, 1000);
  };
  function pw(s, sig) { return api('POST', '/servers/' + s.ident + '/power', { signal: sig }).catch(function (e) { toast('Gagal: ' + emsg(e)); logTo(s, 'Gagal mengirim ' + sig + ': ' + emsg(e), 'e'); }); }
  window.doStart = function (s) { if (s.s !== 'off') { return; } s.s = 'start'; paintCon(); pw(s, 'start'); };
  window.doStop = function (s, again) { if (s.s === 'off' || s.stopping) { return; } s.stopping = true; paintCon(); pw(s, again ? 'restart' : 'stop'); };
  window.doKill = function (s) { pw(s, 'kill'); };
  window.runCmd = function (s, txt) {
    txt = txt.trim(); if (!txt) { return; } logTo(s, '» ' + txt, 'c');
    if (!ws || ws.readyState !== 1) { logTo(s, 'Konsol belum terhubung.', 'e'); return; }
    send(ws, 'send command', [txt]);
  };
  /* tab Files, Databases, Schedules, Users, Backups memakai halaman bawaan panel */
  var _conTab = conTab;
  window.conTab = function (i) {
    if (i > 0 && cur) { location.href = '/server/' + cur.ident + '/' + ['', 'files', 'databases', 'schedules', 'users', 'backups'][i] + '?classic=1'; return; }
    return _conTab(i);
  };
  var _show = show;
  window.show = function (v) {
    if (v !== 'con') { wsClose(); }
    var r = _show.apply(this, arguments);
    if (v === 'srv') { refreshStates(); } else if (v === 'acc') { loadAcc(); }
    return r;
  };

  /* ---------- akun: email, password, 2FA, kunci API, kunci SSH ---------- */
  function listDraw(id, empty, rows) {
    var el = $(id); el.innerHTML = '';
    if (!rows.length) { el.innerHTML = '<div class="mute">' + empty + '</div>'; return; }
    rows.forEach(function (r) {
      var d = document.createElement('div'); d.className = 'item';
      var tx = document.createElement('div'), b = document.createElement('b'), sm = document.createElement('small'); tx.className = 'tx';
      b.textContent = r.t; sm.textContent = r.s; tx.appendChild(b); tx.appendChild(sm);
      var x = document.createElement('button'); x.type = 'button'; x.className = 'del'; x.setAttribute('aria-label', 'Hapus'); x.innerHTML = TRASH;
      x.addEventListener('click', function () { busy(x, r.del()).then(function () { d.remove(); if (!el.querySelector('.item')) { el.innerHTML = '<div class="mute">' + empty + '</div>'; } }).catch(function (e) { toast(emsg(e)); }); });
      d.appendChild(tx); d.appendChild(x); el.appendChild(d);
    });
  }
  function loadKeys() {
    api('GET', '/account/api-keys').then(function (r) {
      listDraw('l-api', 'Belum ada kunci API.', (r.data || []).map(function (x) {
        var a = x.attributes; return { t: a.description || a.identifier, s: a.identifier + ' | ' + (a.allowed_ips && a.allowed_ips.length ? a.allowed_ips.length + ' IP diizinkan' : 'Semua IP') + ' | ' + (a.last_used_at ? 'Terakhir dipakai ' + new Date(a.last_used_at).toLocaleString('id-ID') : 'Belum pernah dipakai'), del: function () { return api('DELETE', '/account/api-keys/' + a.identifier); } };
      }));
    }).catch(function (e) { klog('api-keys: ' + emsg(e)); });
    api('GET', '/account/ssh-keys').then(function (r) {
      listDraw('l-ssh', 'Belum ada kunci SSH.', (r.data || []).map(function (x) {
        var a = x.attributes; return { t: a.name, s: a.fingerprint, del: function () { return api('POST', '/account/ssh-keys/remove', { fingerprint: a.fingerprint }); } };
      }));
    }).catch(function (e) { klog('ssh-keys: ' + emsg(e)); });
  }
  var tfaOn = false;
  function tfaPaint() { $('tfd').className = 'dot-s ' + (tfaOn ? 'run' : 'off'); $('tft').textContent = tfaOn ? 'Aktif' : 'Belum aktif'; var b = $('b-2fa'); b.textContent = tfaOn ? 'Nonaktifkan verifikasi dua langkah' : 'Aktifkan verifikasi dua langkah'; b.className = 'btn ' + (tfaOn ? 'red' : 'alt'); }
  function tfBox() { var b = $('tf-box'); if (!b) { b = document.createElement('div'); b.id = 'tf-box'; $('b-2fa').parentNode.appendChild(b); } return b; }
  function loadAcc() {
    $('em').value = ACC.email || ''; loadKeys();
    api('GET', '/account/two-factor').then(function () { tfaOn = false; tfaPaint(); }).catch(function (e) { if (e.status === 412) { tfaOn = true; } tfaPaint(); });
  }
  function wireAcc() {
    swap('b-em').addEventListener('click', function () {
      var em = $('em').value.trim(), pwd = $('emp').value;
      if (em.indexOf('@') < 1) { toast('Alamat email tidak valid.'); return; }
      if (!pwd) { toast('Isi password untuk konfirmasi.'); return; }
      busy(this, api('PUT', '/account/email', { email: em, password: pwd })).then(function () { ACC.email = em; $('emp').value = ''; toast('Email diperbarui.'); }).catch(function (e) { toast(emsg(e)); });
    });
    swap('b-pw').addEventListener('click', function () {
      if (!$('pc').value) { toast('Isi password saat ini.'); return; }
      if ($('pn').value.length < 8) { toast('Password baru minimal 8 karakter.'); return; }
      if ($('pn').value !== $('pk').value) { toast('Ulangi password baru dengan sama persis.'); return; }
      busy(this, api('PUT', '/account/password', { current_password: $('pc').value, password: $('pn').value, password_confirmation: $('pk').value })).then(function () { $('pc').value = $('pn').value = $('pk').value = ''; toast('Password diperbarui.'); }).catch(function (e) { toast(emsg(e)); });
    });
    swap('b-api').addEventListener('click', function () {
      var desc = $('ad').value.trim(); if (!desc) { toast('Isi deskripsi kunci dulu.'); return; }
      var ips = $('ai').value.split('\n').map(function (v) { return v.trim(); }).filter(Boolean);
      busy(this, api('POST', '/account/api-keys', { description: desc, allowed_ips: ips })).then(function (r) {
        var tok = ((r.attributes && r.attributes.identifier) || '') + ((r.meta && r.meta.secret_token) || '');
        $('ad').value = ''; $('ai').value = ''; var old = $('secret-box'); if (old) { old.remove(); }
        var p = document.createElement('div'); p.className = 'panel'; p.id = 'secret-box';
        p.innerHTML = '<h2>Kunci API baru</h2><p>Salin sekarang. Kunci ini tidak ditampilkan lagi.</p><input class="fld" readonly value="' + esc(tok) + '" aria-label="Kunci API baru">';
        $('p-api').insertBefore(p, $('p-api').firstChild); p.querySelector('input').select(); loadKeys();
      }).catch(function (e) { toast(emsg(e)); });
    });
    swap('b-ssh').addEventListener('click', function () {
      var n = $('sn').value.trim(), k = $('sk').value.trim();
      if (!n) { toast('Isi nama kunci dulu.'); return; }
      if (!/^(ssh-|ecdsa-|sk-)/.test(k)) { toast('Kunci publik harus diawali ssh-ed25519, ssh-rsa, dan sejenisnya.'); return; }
      busy(this, api('POST', '/account/ssh-keys', { name: n, public_key: k })).then(function () { $('sn').value = ''; $('sk').value = ''; loadKeys(); toast('Kunci SSH ditambahkan.'); }).catch(function (e) { toast(emsg(e)); });
    });
    swap('b-2fa').addEventListener('click', function () {
      var box = tfBox();
      if (tfaOn) {
        box.innerHTML = '<label for="tf-pw">Password</label><input class="fld" id="tf-pw" type="password" autocomplete="current-password"><button class="btn red" id="tf-go" type="button">Nonaktifkan</button>';
        $('tf-go').addEventListener('click', function () { busy(this, api('DELETE', '/account/two-factor', { password: $('tf-pw').value })).then(function () { tfaOn = false; tfaPaint(); box.innerHTML = ''; toast('Verifikasi dua langkah dinonaktifkan.'); }).catch(function (e) { toast(emsg(e)); }); });
        return;
      }
      busy(this, api('GET', '/account/two-factor')).then(function (r) {
        var a = r.data || {};
        box.innerHTML = '<p class="note">Pindai kode QR dengan aplikasi autentikator, atau masukkan kode rahasia: <b>' + esc(a.secret || '') + '</b></p>' + (a.image_url_data ? '<img alt="Kode QR" style="width:180px;height:180px;background:#fff;border-radius:12px;padding:6px;margin:8px 0" src="' + esc(a.image_url_data) + '">' : '') +
          '<label for="tf-c">Kode 6 digit</label><input class="fld" id="tf-c" inputmode="numeric" autocomplete="one-time-code"><label for="tf-pw">Password</label><input class="fld" id="tf-pw" type="password" autocomplete="current-password"><button class="btn" id="tf-go" type="button">Konfirmasi</button>';
        $('tf-go').addEventListener('click', function () {
          busy(this, api('POST', '/account/two-factor', { code: $('tf-c').value.trim(), password: $('tf-pw').value })).then(function (r2) {
            tfaOn = true; tfaPaint(); var t = (r2.attributes && r2.attributes.tokens) || [];
            box.innerHTML = '<p class="note">Simpan kode pemulihan ini di tempat aman:</p><div class="fld" style="height:auto;padding:12px;font-family:ui-monospace,Menlo,monospace;font-size:13px;line-height:1.7;user-select:all">' + t.map(esc).join('<br>') + '</div>';
          }).catch(function (e) { toast(emsg(e)); });
        });
      }).catch(function (e) { toast(emsg(e)); });
    });
  }

  /* ---------- nama panel: ikut Admin > Settings > Company Name ---------- */
  var NK = 'kz_name';
  function setName(n) {
    if (!n) { return; }
    var b = document.querySelector('#v-srv .brandrow b'), h = document.querySelector('h1.sr');
    if (b) { b.textContent = n; } if (h) { h.textContent = n; }
    document.title = n;
    if (AD && AD.Pengaturan && AD.Pengaturan[0]) { AD.Pengaturan[0].n = n; }
    if (window.msInit) { window.msInit(); }
  }
  function panelName() {
    return fetch('/auth/login?classic=1', { credentials: 'same-origin' }).then(function (r) { return r.text(); }).then(function (t) {
      var n = '', m = t.match(/SiteConfiguration\s*=\s*\{\s*"name"\s*:\s*("(?:[^"\\]|\\.)*")/);
      if (m) { try { n = JSON.parse(m[1]); } catch (e) {} }
      if (!n) { var tm = t.match(/<title>([^<]*)<\/title>/i); if (tm) { var ta = document.createElement('textarea'); ta.innerHTML = tm[1]; n = ta.value.trim(); } }
      return n;
    });
  }
  try { setName(localStorage.getItem(NK)); } catch (e) {}
  panelName().then(function (n) { if (n) { try { localStorage.setItem(NK, n); } catch (e) {} setName(n); } }).catch(function (e) { klog('nama panel: ' + emsg(e)); });

  /* ---------- admin: link video dan teks login ---------- */
  function wireLogin() {
    if (!ACC.admin) { return; }
    $('p-login').hidden = false;
    $('lgl').value = CFG.video || ''; $('lgn').value = CFG.name || 'Kruzzy';
    $('b-adm-set').addEventListener('click', function () { location.href = '/admin/settings'; });
    $('b-lg').addEventListener('click', function () {
      var v = $('lgl').value.trim(), n = $('lgn').value.trim() || 'Kruzzy';
      if (v && !/^https?:\/\//i.test(v)) { toast('Link harus diawali http:// atau https://'); return; }
      busy(this, fetch('/themes/kruzzy/kz-config.php', { method: 'POST', credentials: 'same-origin', headers: { 'Content-Type': 'application/json', 'Accept': 'application/json', 'X-Requested-With': 'XMLHttpRequest' }, body: JSON.stringify({ video: v, name: n }) })
        .then(function (r) { return r.json().catch(function () { throw new Error('kz-config.php tidak aktif. Pakai: sudo bash thema.sh login --link=... --name=...'); }); })
        .then(function (j) { if (!j.ok) { throw new Error(j.error || 'Gagal menyimpan'); } CFG = { video: j.video, name: j.name }; $('lgl').value = j.video; $('lgn').value = j.name; toast('Tersimpan. Halaman login memakai pengaturan baru.'); })
      ).catch(function (e) { toast(emsg(e)); });
    });
  }

  /* ---------- mulai ---------- */
  SERVERS.length = 0; clearTimeout(skT); $('list').innerHTML = skelCards(3);
  api('GET', '/account').then(function (r) {
    ACC = r.attributes || (r.data && r.data.attributes) || {};
    if (!ACC.id) { throw new Error('data akun tidak terbaca'); }
    return CFGP.then(function () { userTheme(); navSetup(); wireAcc(); wireLogin(); return loadServers(); });
  }).then(function () {
    try { localStorage.removeItem('kz_off'); } catch (e) {}
    var h = location.hash;
    if (h.indexOf('#s=') === 0) { var s = SERVERS.filter(function (x) { return x.ident === h.slice(3); })[0]; if (s) { show('con', s); } else { toast('Server tidak ditemukan.'); } }
    else if (h === '#akun') { show('acc'); }
  }).catch(function (e) {
    klog('mulai gagal: ' + emsg(e));
    if (e && e.status === 401) { return; }
    try { localStorage.setItem('kz_off', String(Date.now())); } catch (x) {}
    $('list').innerHTML = '<div class="empty">Tema tidak bisa memuat data panel (' + esc(emsg(e)) + ').<br>Mengalihkan ke <a href="/?classic=1" style="color:#8fd8ff">tampilan bawaan panel</a>...</div>';
    setTimeout(function () { location.replace('/?classic=1'); }, 3500);
  });
})();
KZ_EOF_KRUZZY_LIVE_JS
  cat > "$SRC/redirect.js" <<'KZ_EOF_REDIRECT_JS'
(function () {
  var p = location.pathname, q = location.search, B = '/themes/kruzzy/', V = '?v=1.3';
  if (q.indexOf('classic=1') > -1 || p.indexOf('/themes/') === 0) { return; }
  try { var off = +localStorage.getItem('kz_off') || 0; if (off && Date.now() - off < 900000) { return; } } catch (e) {}
  var m;
  if (p === '/auth/login' || p === '/auth/login/') { location.replace(B + 'login.html' + V); }
  else if (p === '/' || p === '') { location.replace(B + 'dashboard.html' + V); }
  else if ((m = p.match(/^\/server\/([^\/]+)\/?$/))) { location.replace(B + 'dashboard.html' + V + '#s=' + m[1]); }
  else if (/^\/account(\/|$)/.test(p)) { location.replace(B + 'dashboard.html' + V + '#akun'); }
})();
KZ_EOF_REDIRECT_JS
  cat > "$SRC/kz-config.php" <<'KZ_EOF_KZ_CONFIG_PHP'
<?php
/* Kruzzy Theme: simpan pengaturan login (config.json). Hanya untuk admin panel. */
header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');

function kz_out($code, $arr) {
    http_response_code($code);
    echo json_encode($arr, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

if (($_SERVER['REQUEST_METHOD'] ?? '') !== 'POST') {
    header('Allow: POST');
    kz_out(405, ['ok' => false, 'error' => 'Gunakan POST.']);
}
if (strtolower($_SERVER['HTTP_X_REQUESTED_WITH'] ?? '') !== 'xmlhttprequest') {
    kz_out(400, ['ok' => false, 'error' => 'Permintaan tidak valid.']);
}
if (stripos($_SERVER['CONTENT_TYPE'] ?? '', 'application/json') !== 0) {
    kz_out(400, ['ok' => false, 'error' => 'Harus JSON.']);
}
if (!function_exists('curl_init')) {
    kz_out(500, ['ok' => false, 'error' => 'Ekstensi curl PHP tidak ada. Pakai: sudo bash thema.sh login --link=URL --name=TEKS']);
}

/* Cek admin: tanya panel sendiri lewat loopback memakai cookie sesi yang sama. */
function kz_is_admin() {
    $cookie = $_SERVER['HTTP_COOKIE'] ?? '';
    $host = $_SERVER['HTTP_HOST'] ?? '';
    if ($cookie === '' || !preg_match('/^[A-Za-z0-9.\-]+(:\d+)?$/', $host)) {
        return false;
    }
    $https = !empty($_SERVER['HTTPS']) && strtolower($_SERVER['HTTPS']) !== 'off';
    $port = preg_match('/:(\d+)$/', $host, $m) ? (int) $m[1] : ($https ? 443 : 80);
    $name = preg_replace('/:\d+$/', '', $host);
    $ch = curl_init(($https ? 'https://' : 'http://') . $host . '/api/client/account');
    curl_setopt_array($ch, [
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_TIMEOUT => 10,
        CURLOPT_CONNECTTIMEOUT => 5,
        CURLOPT_SSL_VERIFYPEER => false,
        CURLOPT_SSL_VERIFYHOST => 0,
        CURLOPT_RESOLVE => [$name . ':' . $port . ':127.0.0.1'],
        CURLOPT_HTTPHEADER => ['Accept: application/json', 'X-Requested-With: XMLHttpRequest', 'Cookie: ' . $cookie],
    ]);
    $body = curl_exec($ch);
    $code = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
    curl_close($ch);
    if ($body === false || $code !== 200) {
        return false;
    }
    $j = json_decode($body, true);
    return is_array($j) && !empty($j['attributes']['admin']);
}

if (!kz_is_admin()) {
    kz_out(403, ['ok' => false, 'error' => 'Hanya admin yang boleh mengubah ini (atau sesi login tidak terbaca).']);
}

$in = json_decode(file_get_contents('php://input'), true);
if (!is_array($in)) {
    kz_out(400, ['ok' => false, 'error' => 'Data tidak terbaca.']);
}
$video = trim((string) ($in['video'] ?? ''));
$name = trim((string) ($in['name'] ?? ''));

if (preg_match('~^https://github\.com/([^/]+)/([^/]+)/blob/(.+)$~', $video, $m)) {
    $video = 'https://raw.githubusercontent.com/' . $m[1] . '/' . $m[2] . '/' . $m[3];
}
if ($video !== '' && (strlen($video) > 600 || !preg_match('~^https?://[^\s"\'<>\\\\]+$~', $video))) {
    kz_out(400, ['ok' => false, 'error' => 'Link video harus diawali http:// atau https:// dan tidak boleh berisi spasi atau tanda kutip.']);
}
if ($name === '') {
    $name = 'Kruzzy';
}
if (mb_strlen($name) > 40 || preg_match('/[<>\x00-\x1f]/', $name)) {
    kz_out(400, ['ok' => false, 'error' => 'Teks login maksimal 40 karakter dan tanpa < atau >.']);
}

$file = __DIR__ . '/config.json';
$tmp = $file . '.' . bin2hex(random_bytes(4)) . '.tmp';
$json = json_encode(['video' => $video, 'name' => $name], JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE) . "\n";
if (@file_put_contents($tmp, $json, LOCK_EX) === false) {
    kz_out(500, ['ok' => false, 'error' => 'Folder tema tidak bisa ditulis. Jalankan: sudo bash thema.sh doctor']);
}
@chmod($tmp, 0644);
if (!@rename($tmp, $file)) {
    @unlink($tmp);
    kz_out(500, ['ok' => false, 'error' => 'Gagal menyimpan config.json.']);
}
kz_out(200, ['ok' => true, 'video' => $video, 'name' => $name]);
KZ_EOF_KZ_CONFIG_PHP
  cat > "$SRC/admin.css" <<'KZ_EOF_ADMIN_CSS'
/* Kruzzy Theme: halaman Administrator (/admin) Pterodactyl 1.x (AdminLTE).
   Warna, latar, dan kaca mengikuti pengaturan tema user (lihat admin.js). */
:root {
  --b1: #2f7bff; --b2: #38c6ff; --bg1: #050d26; --bg2: #081d52; --bg3: #050f2e; --ga: .5; --dim: .35;
  --kz-text: #eef4ff; --kz-muted: #96aedb; --kz-line: rgba(165,205,255,.22);
  --kz-glass: rgba(12,28,72,var(--ga));
  --kz-ok: #4be3a0; --kz-warn: #ffb347; --kz-bad: #ff5d5d;
}
html, body {
  min-height: 100%;
  background: radial-gradient(ellipse at 20% -5%, color-mix(in srgb, var(--b2) 20%, transparent), transparent 55%),
              radial-gradient(ellipse at 100% 40%, color-mix(in srgb, var(--b1) 14%, transparent), transparent 50%),
              linear-gradient(170deg, var(--bg1), var(--bg2) 60%, var(--bg3)) fixed !important;
  color: var(--kz-text) !important;
  font-family: 'Inter', 'Roboto', 'Segoe UI', system-ui, -apple-system, sans-serif !important;
  -webkit-font-smoothing: antialiased;
}
body * { font-family: inherit; }
i, .fa, .glyphicon, [class^="fa-"], [class*=" fa-"] { font-family: FontAwesome, 'Glyphicons Halflings', inherit; }
.fa { font-family: FontAwesome !important; }
.glyphicon { font-family: 'Glyphicons Halflings' !important; }

/* ===== latar (gambar atau video dari pengaturan user) ===== */
#kz-bg { position: fixed; inset: 0; z-index: 0; overflow: hidden; pointer-events: none; }
#kz-bg[hidden] { display: none; }
#kz-bg img, #kz-bg video { width: 100%; height: 100%; object-fit: cover; }
#kz-bg::after { content: ""; position: absolute; inset: 0; background: rgba(3,8,24,var(--dim)); }
.wrapper, .skin-blue .wrapper, .skin-black .wrapper { position: relative; z-index: 1; background: transparent !important; overflow: visible; }
.content-wrapper, .right-side, .skin-blue .content-wrapper, .skin-blue .right-side { background: transparent !important; }
.layout-boxed, .layout-boxed .wrapper { background: transparent !important; }

/* ===== header ===== */
.main-header, .skin-blue .main-header { max-height: none; }
.skin-blue .main-header .navbar, .main-header .navbar {
  background: linear-gradient(150deg, color-mix(in srgb, var(--b2) 24%, transparent), color-mix(in srgb, var(--b1) 38%, rgba(5,14,40,.6))) !important;
  -webkit-backdrop-filter: blur(18px); backdrop-filter: blur(18px);
  border-bottom: 1px solid var(--kz-line);
}
.skin-blue .main-header .logo, .main-header .logo {
  background: linear-gradient(135deg, var(--b1), var(--b2)) !important; color: #fff !important; font-weight: 700; letter-spacing: .3px; border: 0 !important;
}
.skin-blue .main-header .logo:hover { filter: brightness(1.08); }
.skin-blue .main-header .navbar .nav > li > a, .skin-blue .main-header .navbar .sidebar-toggle { color: #eaf2ff !important; transition: background .2s; }
.skin-blue .main-header .navbar .nav > li > a:hover, .skin-blue .main-header .navbar .nav > li > a:focus, .skin-blue .main-header .navbar .sidebar-toggle:hover { background: rgba(255,255,255,.14) !important; color: #fff !important; }
.skin-blue .main-header .navbar .nav > .active > a { background: rgba(255,255,255,.18) !important; }

/* ===== sidebar ===== */
.skin-blue .main-sidebar, .skin-blue .left-side, .main-sidebar {
  background: rgba(6,16,48,.74) !important; -webkit-backdrop-filter: blur(22px); backdrop-filter: blur(22px);
  border-right: 1px solid var(--kz-line); box-shadow: 8px 0 30px rgba(2,10,50,.35);
}
.skin-blue .sidebar a { color: #bcd5ff !important; }
.skin-blue .sidebar-menu > li.header { color: var(--kz-muted) !important; background: rgba(255,255,255,.04) !important; font-size: 11.5px; letter-spacing: 1.5px; }
.skin-blue .sidebar-menu > li > a { border-left: 3px solid transparent; transition: background .2s, color .2s; }
.skin-blue .sidebar-menu > li:hover > a, .skin-blue .sidebar-menu > li.active > a, .skin-blue .sidebar-menu > li.menu-open > a {
  color: #fff !important; background: linear-gradient(90deg, color-mix(in srgb, var(--b1) 38%, transparent), transparent) !important; border-left-color: var(--b2);
}
.skin-blue .sidebar-menu > li > .treeview-menu, .skin-blue .sidebar-menu .treeview-menu { background: rgba(0,6,30,.35) !important; margin: 0; }
.skin-blue .treeview-menu > li > a { color: #9db8e6 !important; }
.skin-blue .treeview-menu > li.active > a, .skin-blue .treeview-menu > li > a:hover { color: #fff !important; }
.skin-blue .user-panel > .info, .skin-blue .user-panel > .info > a { color: #fff !important; }
.skin-blue .sidebar-form { border-color: var(--kz-line) !important; }

/* ===== judul halaman dan breadcrumb ===== */
.content-header > h1 { color: #fff !important; font-weight: 600; text-shadow: 0 1px 10px rgba(0,0,0,.45); }
.content-header > h1 > small { color: #b9cdf0 !important; }
.content-header > .breadcrumb { background: transparent !important; }
.content-header > .breadcrumb > li > a { color: #bcd5ff !important; }
.content-header > .breadcrumb > li.active, .breadcrumb > .active { color: var(--kz-muted) !important; }
.breadcrumb > li + li::before { color: var(--kz-muted); }

/* ===== box (kartu kaca) ===== */
.box, .info-box, .well, .panel, .panel-default, .list-group-item, .nav-tabs-custom, .small-box-footer, .box.box-solid {
  background: var(--kz-glass) !important; color: var(--kz-text) !important;
  border: 1px solid var(--kz-line) !important; border-radius: 22px !important;
  -webkit-backdrop-filter: blur(18px); backdrop-filter: blur(18px);
  box-shadow: 0 12px 34px rgba(2,12,55,.45), inset 0 1px 0 rgba(255,255,255,.12) !important;
}
.box { border-top: 3px solid var(--b2) !important; overflow: hidden; }
.box.box-primary { border-top-color: var(--b2) !important; }
.box.box-info { border-top-color: #38c6ff !important; }
.box.box-success { border-top-color: var(--kz-ok) !important; }
.box.box-warning { border-top-color: var(--kz-warn) !important; }
.box.box-danger { border-top-color: var(--kz-bad) !important; }
.box.box-default { border-top-color: rgba(190,225,255,.45) !important; }
.box-header, .box-header.with-border { border-bottom: 1px solid var(--kz-line) !important; color: #fff; }
.box-header .box-title, .box-title { color: #fff !important; font-weight: 600; }
.box-header > .fa, .box-header > .glyphicon, .box-header > .ion { color: var(--b2); }
.box-body { color: var(--kz-text); }
.box-footer { background: rgba(255,255,255,.04) !important; border-top: 1px solid var(--kz-line) !important; }
.box-header .box-tools .btn { box-shadow: none; }
.nav-tabs-custom { overflow: hidden; }
.nav-tabs-custom > .tab-content { background: transparent !important; color: var(--kz-text); }
.callout, .alert { background: rgba(10,24,64,.72) !important; color: #eef4ff !important; border: 1px solid var(--kz-line) !important; border-left: 5px solid var(--b2) !important; border-radius: 16px !important; }
.callout.callout-danger, .alert-danger { border-left-color: var(--kz-bad) !important; }
.callout.callout-warning, .alert-warning { border-left-color: var(--kz-warn) !important; }
.callout.callout-success, .alert-success { border-left-color: var(--kz-ok) !important; }
.callout.callout-info, .alert-info { border-left-color: #38c6ff !important; }
.callout h4, .alert h4 { color: #fff !important; }
.callout a, .alert a { color: #8fd8ff !important; }

/* ===== kotak statistik (overview) ===== */
.small-box { border-radius: 22px !important; overflow: hidden; border: 1px solid rgba(255,255,255,.18); box-shadow: 0 12px 34px rgba(2,12,55,.45), inset 0 1px 0 rgba(255,255,255,.25); }
.small-box.bg-aqua, .bg-aqua, .bg-light-blue { background: linear-gradient(135deg, color-mix(in srgb, var(--b1) 80%, #000), var(--b2)) !important; }
.small-box.bg-green, .bg-green { background: linear-gradient(135deg, #12915d, #3ad39a) !important; }
.small-box.bg-yellow, .bg-yellow { background: linear-gradient(135deg, #d98400, #ffb347) !important; }
.small-box.bg-red, .bg-red { background: linear-gradient(135deg, #d93636, #ff6a6a) !important; }
.small-box > .small-box-footer { background: rgba(0,0,0,.18) !important; border: 0 !important; border-radius: 0 !important; box-shadow: none !important; color: rgba(255,255,255,.9) !important; }
.info-box-text, .info-box-number { color: #fff !important; }

/* ===== tabel ===== */
.table, .table > tbody > tr > td, .table > tbody > tr > th, .table > tfoot > tr > td, .table > thead > tr > td, .table > thead > tr > th { color: var(--kz-text); border-color: var(--kz-line) !important; }
.table > thead > tr > th { background: rgba(255,255,255,.06); color: #cfe3ff; font-weight: 600; border-bottom: 1px solid var(--kz-line) !important; }
.table-striped > tbody > tr:nth-of-type(odd), .table-striped > tbody > tr:nth-child(odd) > td { background: rgba(255,255,255,.03) !important; }
.table-hover > tbody > tr:hover, .table-hover > tbody > tr:hover > td { background: rgba(255,255,255,.08) !important; }
.table a:not(.btn) { color: #8fd8ff; }
.table-bordered, .table-bordered > thead > tr > th, .table-bordered > tbody > tr > td { border-color: var(--kz-line) !important; }
.table-responsive { border: 0 !important; }
.table > tbody > tr.active > td, .table > tbody > tr > td.active { background: rgba(255,255,255,.1) !important; }

/* ===== form ===== */
label, .control-label { color: #cfe3ff; font-weight: 600; }
.help-block, .text-muted, small.text-muted, .form-group .help-block { color: var(--kz-muted) !important; }
.form-control, .input-group-addon, textarea.form-control, select.form-control {
  background: rgba(255,255,255,.08) !important; color: #fff !important; border: 1px solid rgba(190,225,255,.26) !important;
  border-radius: 14px !important; box-shadow: inset 0 2px 8px rgba(0,20,80,.25) !important; transition: border-color .2s, box-shadow .2s;
}
.input-group .form-control:not(:first-child):not(:last-child), .input-group .form-control:first-child { border-radius: 14px 0 0 14px !important; }
.input-group .form-control:last-child { border-radius: 0 14px 14px 0 !important; }
.input-group-addon:first-child { border-radius: 14px 0 0 14px !important; }
.input-group-addon:last-child { border-radius: 0 14px 14px 0 !important; }
.form-control:focus { border-color: #6cc8ff !important; box-shadow: 0 0 0 3px rgba(80,170,255,.28), inset 0 2px 8px rgba(0,20,80,.25) !important; outline: 0; }
.form-control::placeholder { color: rgba(190,210,245,.55) !important; }
.form-control[disabled], .form-control[readonly], fieldset[disabled] .form-control { background: rgba(255,255,255,.04) !important; color: var(--kz-muted) !important; opacity: 1; }
select.form-control option, select option { background: #0a1d52; color: #fff; }
.has-error .form-control { border-color: var(--kz-bad) !important; }
.has-error .help-block, .has-error .control-label { color: #ff9a9a !important; }
.has-success .form-control { border-color: var(--kz-ok) !important; }
.checkbox label, .radio label { font-weight: 500; }
input[type=checkbox], input[type=radio] { accent-color: var(--b2); }
.select2-container--default .select2-selection--single, .select2-container--default .select2-selection--multiple {
  background: rgba(255,255,255,.08) !important; border: 1px solid rgba(190,225,255,.26) !important; border-radius: 14px !important; min-height: 34px;
}
.select2-container--default .select2-selection--single .select2-selection__rendered { color: #fff !important; }
.select2-container--default .select2-selection--multiple .select2-selection__choice { background: color-mix(in srgb, var(--b1) 55%, transparent) !important; border: 0 !important; color: #fff !important; border-radius: 10px; }
.select2-dropdown { background: #0a1d52 !important; border: 1px solid var(--kz-line) !important; border-radius: 14px !important; overflow: hidden; color: #fff; }
.select2-container--default .select2-results__option { color: #dbe8ff; }
.select2-container--default .select2-results__option--highlighted[aria-selected] { background: color-mix(in srgb, var(--b1) 60%, transparent) !important; color: #fff !important; }
.select2-container--default .select2-search--dropdown .select2-search__field { background: rgba(255,255,255,.08); color: #fff; border: 1px solid var(--kz-line); border-radius: 10px; }

/* ===== tombol ===== */
.btn { border: 0 !important; border-radius: 12px !important; font-weight: 600; transition: transform .15s, filter .2s, box-shadow .2s; text-shadow: 0 1px 2px rgba(0,0,0,.25); }
.btn:active { transform: scale(.97); }
.btn:hover { filter: brightness(1.1); }
.btn-primary, .btn-info { background: linear-gradient(135deg, var(--b1), var(--b2)) !important; color: #fff !important; box-shadow: 0 8px 22px color-mix(in srgb, var(--b1) 45%, transparent), inset 0 1px 0 rgba(255,255,255,.35); }
.btn-success { background: linear-gradient(135deg, #14935f, #3ad39a) !important; color: #fff !important; box-shadow: 0 8px 22px rgba(30,180,120,.35), inset 0 1px 0 rgba(255,255,255,.3); }
.btn-warning { background: linear-gradient(135deg, #d98400, #ffb347) !important; color: #fff !important; }
.btn-danger { background: linear-gradient(135deg, #d93636, #ff6a6a) !important; color: #fff !important; box-shadow: 0 8px 22px rgba(224,58,58,.35), inset 0 1px 0 rgba(255,255,255,.3); }
.btn-default, .btn-link.btn { background: rgba(255,255,255,.1) !important; color: #eaf2ff !important; border: 1px solid var(--kz-line) !important; box-shadow: none; }
.btn[disabled], .btn.disabled { opacity: .45 !important; }
.btn-group > .btn:not(:first-child):not(:last-child) { border-radius: 0 !important; }
.btn-group > .btn:first-child:not(:last-child) { border-radius: 12px 0 0 12px !important; }
.btn-group > .btn:last-child:not(:first-child) { border-radius: 0 12px 12px 0 !important; }
.btn:focus-visible, .form-control:focus-visible, a:focus-visible { outline: 2px solid #8fd8ff !important; outline-offset: 2px; }

/* ===== label, badge, progress ===== */
.label, .badge { border-radius: 999px !important; padding: .35em .85em; font-weight: 600; }
.label-default, .badge { background: rgba(255,255,255,.14) !important; color: #eaf2ff !important; }
.label-primary { background: linear-gradient(135deg, var(--b1), var(--b2)) !important; }
.label-success { background: linear-gradient(135deg, #14935f, #3ad39a) !important; }
.label-warning { background: linear-gradient(135deg, #d98400, #ffb347) !important; }
.label-danger { background: linear-gradient(135deg, #d93636, #ff6a6a) !important; }
.label-info { background: linear-gradient(135deg, #1f6fe0, #38c6ff) !important; }
.progress { background: rgba(255,255,255,.12) !important; border-radius: 999px !important; box-shadow: none; }
.progress-bar, .progress-bar-primary { background: linear-gradient(90deg, var(--b1), var(--b2)) !important; }
.progress-bar-success { background: linear-gradient(90deg, #14935f, #3ad39a) !important; }
.progress-bar-danger { background: linear-gradient(90deg, #d93636, #ff6a6a) !important; }
.progress-bar-warning { background: linear-gradient(90deg, #d98400, #ffb347) !important; }

/* ===== tab dan pill ===== */
.nav-tabs { border-bottom: 1px solid var(--kz-line) !important; }
.nav-tabs-custom > .nav-tabs { margin: 0; border-bottom-color: var(--kz-line) !important; background: rgba(5,14,44,.35); }
.nav-tabs > li > a, .nav-tabs-custom > .nav-tabs > li > a { color: #b9cdf0 !important; border-radius: 0 !important; border-color: transparent !important; background: transparent !important; }
.nav-tabs > li > a:hover { color: #fff !important; background: rgba(255,255,255,.08) !important; }
.nav-tabs > li.active > a, .nav-tabs > li.active > a:hover, .nav-tabs-custom > .nav-tabs > li.active > a {
  color: #fff !important; background: color-mix(in srgb, var(--b1) 38%, transparent) !important; border: 0 !important; border-top: 3px solid var(--b2) !important; font-weight: 600;
}
.nav-tabs-custom > .nav-tabs > li { margin-bottom: 0; }
.nav-pills > li > a { color: #bcd5ff !important; border-radius: 12px !important; }
.nav-pills > li.active > a, .nav-pills > li.active > a:hover { background: linear-gradient(135deg, var(--b1), var(--b2)) !important; color: #fff !important; }
.nav > li > a:hover, .nav > li > a:focus { background: rgba(255,255,255,.08); }

/* ===== modal, dropdown, popover ===== */
.modal-content { background: rgba(8,18,52,.97) !important; color: #eef4ff !important; border: 1px solid var(--kz-line) !important; border-radius: 22px !important; box-shadow: 0 24px 70px rgba(0,5,40,.7) !important; }
.modal-header, .modal-footer { border-color: var(--kz-line) !important; }
.modal-title { color: #fff; }
.modal-backdrop.in { opacity: .6; }
.close { color: #fff !important; opacity: .8; text-shadow: none; }
.dropdown-menu { background: rgba(8,20,60,.97) !important; border: 1px solid var(--kz-line) !important; border-radius: 16px !important; box-shadow: 0 18px 46px rgba(0,5,40,.7) !important; overflow: hidden; }
.dropdown-menu > li > a { color: #cfe3ff !important; }
.dropdown-menu > li > a:hover, .dropdown-menu > li > a:focus { background: color-mix(in srgb, var(--b1) 45%, transparent) !important; color: #fff !important; }
.dropdown-menu .divider { background: var(--kz-line) !important; }
.popover, .tooltip-inner { background: rgba(8,20,60,.97) !important; color: #fff !important; border: 1px solid var(--kz-line); border-radius: 12px; }
.sweet-alert { background: rgba(8,18,52,.98) !important; color: #eef4ff !important; border: 1px solid var(--kz-line); border-radius: 22px !important; }
.sweet-alert h2, .sweet-alert p { color: #eef4ff !important; }

/* ===== pagination ===== */
.pagination > li > a, .pagination > li > span { background: var(--kz-glass) !important; color: #cfe3ff !important; border: 1px solid var(--kz-line) !important; margin: 0 2px; border-radius: 10px !important; }
.pagination > li > a:hover { background: rgba(255,255,255,.14) !important; color: #fff !important; }
.pagination > .active > a, .pagination > .active > span, .pagination > .active > a:hover { background: linear-gradient(135deg, var(--b1), var(--b2)) !important; color: #fff !important; border-color: transparent !important; }
.pagination > .disabled > span, .pagination > .disabled > a { opacity: .45; }

/* ===== teks, link, kode ===== */
a { color: #8fd8ff; }
a:hover, a:focus { color: #fff; }
h1, h2, h3, h4, h5, h6, .h1, .h2, .h3, .h4, .h5, .h6 { color: #fff; }
hr { border-top-color: var(--kz-line) !important; }
code { background: rgba(255,255,255,.1) !important; color: #8fd8ff !important; border-radius: 8px; border: 0; }
pre { background: rgba(2,7,24,.82) !important; color: #d6e4ff !important; border: 1px solid var(--kz-line) !important; border-radius: 14px !important; }
kbd { background: rgba(255,255,255,.14); color: #fff; }
.text-black, .text-dark { color: var(--kz-text) !important; }
.text-gray { color: var(--kz-muted) !important; }
.bg-gray, .bg-gray-light { background: rgba(255,255,255,.08) !important; color: var(--kz-text) !important; }
.main-footer { background: rgba(6,16,48,.6) !important; color: var(--kz-muted) !important; border-top: 1px solid var(--kz-line) !important; -webkit-backdrop-filter: blur(14px); backdrop-filter: blur(14px); }
.main-footer a { color: #8fd8ff !important; }
.description-block, .info-box-content { color: var(--kz-text); }
.list-group-item { border-radius: 0 !important; }
.list-group-item:first-child { border-radius: 22px 22px 0 0 !important; } .list-group-item:last-child { border-radius: 0 0 22px 22px !important; }

/* ===== scrollbar ===== */
* { scrollbar-width: thin; scrollbar-color: rgba(120,180,255,.4) transparent; }
::-webkit-scrollbar { width: 8px; height: 8px; } ::-webkit-scrollbar-thumb { background: rgba(120,180,255,.4); border-radius: 8px; }

/* ===== layar kecil ===== */
@media (max-width: 767px) {
  .box, .info-box, .well, .nav-tabs-custom, .modal-content { border-radius: 18px !important; }
  .content-wrapper { padding-top: 4px; }
  .table-responsive { border-radius: 14px; }
  .content-header > .breadcrumb { display: none; }
}
@media (prefers-reduced-motion: reduce) { #kz-bg video { display: none; } * { transition: none !important; } }

/* ===== logo huruf depan nama panel ===== */
.main-header .logo .kz-mark { display: inline-grid; place-items: center; width: 30px; height: 30px; margin-right: 8px; border-radius: 10px; background: rgba(255,255,255,.22); font-weight: 800; font-size: 17px; line-height: 1; vertical-align: middle; box-shadow: inset 0 1px 0 rgba(255,255,255,.4); }
.sidebar-collapse .main-header .logo .kz-mark { margin-right: 0; }

/* ===== widget suara latar (otomatis berputar) ===== */
.kz-mfab { position: fixed; right: 18px; bottom: 18px; z-index: 1030; display: grid; place-items: center; width: 52px; height: 52px; border-radius: 50%; border: 1px solid rgba(255,255,255,.4) !important; color: #fff; cursor: pointer; background: linear-gradient(135deg, var(--b1), var(--b2)); box-shadow: 0 8px 26px color-mix(in srgb, var(--b1) 55%, transparent), inset 0 1px 0 rgba(255,255,255,.45); transition: transform .3s cubic-bezier(.3,1.5,.5,1); }
.kz-mfab svg { width: 23px; height: 23px; }
.kz-mfab:active { transform: scale(.9); }
.kz-mfab::after { content: ""; position: absolute; inset: -6px; border-radius: 50%; border: 2px solid color-mix(in srgb, var(--b2) 60%, transparent); animation: kzping 2.4s ease-out infinite; pointer-events: none; }
.kz-mfab.kz-on svg { animation: kzbob 1.2s ease-in-out infinite; }
.kz-mfab .kz-slash { display: none; } .kz-mfab.kz-mute .kz-slash { display: block; }
@keyframes kzping { from { transform: scale(.9); opacity: .9; } to { transform: scale(1.35); opacity: 0; } }
@keyframes kzbob { 50% { transform: translateY(-3px) rotate(-8deg); } }
.kz-mcard { position: fixed; right: 16px; bottom: 80px; z-index: 1030; width: min(88vw, 340px); padding: 16px 16px 14px; border-radius: 24px; border: 1px solid color-mix(in srgb, var(--b1) 55%, transparent); background: linear-gradient(160deg, rgba(18,22,52,.97), rgba(10,12,34,.98)); box-shadow: 0 24px 60px rgba(0,0,0,.6), 0 0 40px color-mix(in srgb, var(--b1) 25%, transparent); color: #eef4ff; animation: kzpop .35s cubic-bezier(.2,1.3,.4,1) both; transform-origin: right bottom; }
.kz-mcard[hidden] { display: none; }
@keyframes kzpop { from { opacity: 0; transform: translateY(14px) scale(.92); } }
.kz-mtop { display: flex; align-items: center; gap: 8px; margin-bottom: 12px; }
.kz-tag { padding: 5px 11px; border-radius: 999px; font-size: 11px; font-weight: 700; letter-spacing: 1.4px; color: #fff; background: linear-gradient(90deg, var(--b1), var(--b2)); }
.kz-st { padding: 5px 11px; border-radius: 999px; font-size: 11px; font-weight: 700; letter-spacing: 1.1px; color: var(--kz-muted); border: 1px solid var(--kz-line); background: rgba(255,255,255,.05); }
.kz-st.kz-live { color: #4be3a0; border-color: rgba(75,227,160,.45); background: rgba(75,227,160,.1); }
.kz-x { margin-left: auto; width: 30px; height: 30px; border: 0 !important; background: none !important; color: #cfe3ff !important; font-size: 22px; line-height: 1; cursor: pointer; box-shadow: none !important; }
.kz-mtit { font-size: 17px; font-weight: 700; color: #fff; } .kz-msub { margin-top: 2px; font-size: 12.5px; color: var(--kz-muted); }
.kz-eq { display: flex; align-items: flex-end; gap: 4px; height: 20px; margin: 10px 0; }
.kz-eq i { width: 5px; height: 35%; border-radius: 3px; background: linear-gradient(180deg, var(--b2), var(--b1)); }
.kz-eq.kz-on i { animation: kzeq .9s ease-in-out infinite; }
.kz-eq i:nth-child(2) { animation-delay: .15s; } .kz-eq i:nth-child(3) { animation-delay: .3s; } .kz-eq i:nth-child(4) { animation-delay: .45s; } .kz-eq i:nth-child(5) { animation-delay: .6s; } .kz-eq i:nth-child(6) { animation-delay: .75s; }
@keyframes kzeq { 0%, 100% { height: 25%; } 50% { height: 100%; } }
.kz-mrow { display: flex; align-items: center; gap: 14px; }
.kz-pp { flex: none; display: grid; place-items: center; width: 58px; height: 58px; border-radius: 50%; border: 0 !important; color: #fff; cursor: pointer; background: linear-gradient(135deg, var(--b1), var(--b2)) !important; box-shadow: 0 10px 26px color-mix(in srgb, var(--b1) 55%, transparent) !important; }
.kz-pp svg { width: 24px; height: 24px; }
.kz-vol { flex: 1; min-width: 0; padding: 8px 12px; border-radius: 16px; background: rgba(255,255,255,.06); }
.kz-vol span { display: block; font-size: 10.5px; letter-spacing: 2px; color: var(--kz-muted); margin-bottom: 6px; }
.kz-vol b { display: block; margin-top: 4px; text-align: right; font-size: 13px; color: #fff; }
.kz-vol input { -webkit-appearance: none; appearance: none; width: 100%; height: 6px; padding: 0; border: 0; border-radius: 3px; outline: 0; cursor: pointer; background: linear-gradient(90deg, var(--b1), var(--b2)) 0 0 / var(--p, 0%) 100% no-repeat, rgba(255,255,255,.16); }
.kz-vol input::-webkit-slider-thumb { -webkit-appearance: none; width: 20px; height: 20px; border-radius: 50%; background: #fff; border: 4px solid var(--b1); }
.kz-vol input::-moz-range-thumb { width: 12px; height: 12px; border-radius: 50%; background: #fff; border: 4px solid var(--b1); }
@media (prefers-reduced-motion: reduce) { .kz-mfab::after, .kz-mfab.kz-on svg, .kz-eq.kz-on i, .kz-mcard { animation: none !important; } }
KZ_EOF_ADMIN_CSS
  cat > "$SRC/admin.js" <<'KZ_EOF_ADMIN_JS'
/* Kruzzy Theme: halaman Administrator (/admin). Mengikuti pengaturan tema user (warna, latar, suara)
   dan nama/logo dari config.json. Tidak mengubah apa pun di panel selain tampilan. */
(function () {
  if (window.__kzAdmin) { return; }
  window.__kzAdmin = 1;
  var DEFV = '/themes/kruzzy/video.mp4', AUDF = '/themes/kruzzy/audio.m4a', AT = 'kz_at';
  var BGS = [['#050d26', '#081d52', '#050f2e'], ['#000000', '#0a0e18', '#000000'], ['#0d0620', '#240a52', '#0b0420'], ['#04140f', '#07382a', '#04120e'], ['#16050a', '#3a0b18', '#12040a']];
  var T = { b1: '#2f7bff', b2: '#38c6ff', bg: 0, ga: 50, bgm: 'vid', bgu: '', dim: 35, snd: 'video', vol: 80 };
  try {
    var key = localStorage.getItem('kruzzy_theme_cur'), sv = key && JSON.parse(localStorage.getItem(key) || 'null');
    if (sv) { for (var p in sv) { if (Object.prototype.hasOwnProperty.call(sv, p)) { T[p] = sv[p]; } } }
  } catch (e) {}

  /* warna dan kaca langsung dipasang (sebelum halaman selesai dimuat supaya tidak berkedip) */
  var rs = document.documentElement.style, bgc = BGS[T.bg] || BGS[0];
  rs.setProperty('--b1', T.b1); rs.setProperty('--b2', T.b2);
  rs.setProperty('--bg1', bgc[0]); rs.setProperty('--bg2', bgc[1]); rs.setProperty('--bg3', bgc[2]);
  rs.setProperty('--ga', T.ga / 100); rs.setProperty('--dim', T.dim / 100);

  function ready(fn) { if (document.body) { fn(); } else { document.addEventListener('DOMContentLoaded', fn); } }
  function el(tag, cls, html) { var e = document.createElement(tag); if (cls) { e.className = cls; } if (html) { e.innerHTML = html; } return e; }
  function ok(p) { if (p && p.catch) { p.catch(function () {}); } }

  /* ---------- logo: huruf depan nama di form login ---------- */
  function first(n) { var c = String(n || 'Kruzzy').trim().charAt(0); return /^[A-Za-z0-9\u00C0-\u024F]$/.test(c) ? c.toUpperCase() : 'K'; }
  function iconUrl(l) {
    var s = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="' + T.b1 + '"/><stop offset="1" stop-color="' + T.b2 + '"/></linearGradient></defs><rect width="64" height="64" rx="16" fill="url(#g)"/><text x="32" y="46" font-family="Arial,Helvetica,sans-serif" font-size="38" font-weight="700" text-anchor="middle" fill="#fff">' + l + '</text></svg>';
    return 'data:image/svg+xml,' + encodeURIComponent(s);
  }
  function brand(name) {
    var l = first(name), ic = document.querySelector('link[rel="icon"]');
    if (!ic) { ic = document.createElement('link'); ic.rel = 'icon'; document.head.appendChild(ic); }
    ic.type = 'image/svg+xml'; ic.href = iconUrl(l);
    var lg = document.querySelector('.main-header .logo');
    if (lg) {
      var m = lg.querySelector('.kz-mark');
      if (!m) { m = el('span', 'kz-mark'); lg.insertBefore(m, lg.firstChild); }
      m.textContent = l;
    }
  }

  /* ---------- latar (gambar atau video) ---------- */
  var cfg = {}, bgSrc = '', audOn = false, want = true, AUD = null, gesture = false;
  function mountBg() {
    if (T.bgm === 'none' || !bgSrc || document.getElementById('kz-bg')) { return; }
    var box = el('div'); box.id = 'kz-bg'; box.setAttribute('aria-hidden', 'true');
    var m;
    if (T.bgm === 'vid') {
      m = document.createElement('video'); m.id = 'kz-vid'; m.muted = true; m.defaultMuted = true; m.loop = true; m.autoplay = true;
      m.playsInline = true; m.setAttribute('playsinline', ''); m.preload = 'auto'; m.disablePictureInPicture = true; m.controls = false;
      m.poster = 'data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7';
      m.addEventListener('error', function () { box.hidden = true; });
    } else { m = document.createElement('img'); m.alt = ''; m.addEventListener('error', function () { box.hidden = true; }); }
    m.src = bgSrc; box.appendChild(m); document.body.insertBefore(box, document.body.firstChild);
    if (T.bgm === 'vid') {
      ok(m.play());
      document.addEventListener('visibilitychange', function () { if (document.hidden) { m.pause(); } else { ok(m.play()); sync(); } });
    }
  }

  /* ---------- suara: audio terpisah (andal di latar belakang), lanjut dari posisi terakhir ---------- */
  var ui = {};
  function curve() { return 1 - Math.pow(1 - T.vol / 100, 4.2); }
  function saved() { try { return JSON.parse(localStorage.getItem(AT) || 'null'); } catch (e) { return null; } }
  function save() {
    if (!audOn) { return; }
    try { localStorage.setItem(AT, JSON.stringify({ s: bgSrc, t: AUD.currentTime || 0, p: !AUD.paused, off: !want, ts: Date.now() })); } catch (e) {}
  }
  function sync() {
    var v = document.getElementById('kz-vid');
    if (v && audOn && !AUD.paused && !document.hidden && isFinite(v.duration) && isFinite(AUD.duration) && Math.abs(v.currentTime - AUD.currentTime) > 0.6) { try { v.currentTime = AUD.currentTime; } catch (e) {} }
  }
  function paint() {
    if (!ui.fab) { return; }
    var playing = audOn && !AUD.paused, wait = audOn && want && AUD.paused;
    ui.fab.classList.toggle('kz-on', playing); ui.fab.classList.toggle('kz-mute', !playing);
    ui.st.textContent = playing ? 'PLAYING' : wait ? 'KETUK UNTUK SUARA' : 'PAUSED';
    ui.st.className = 'kz-st' + (playing ? ' kz-live' : '');
    ui.btn.innerHTML = playing ? '<svg viewBox="0 0 24 24" fill="currentColor"><rect x="6" y="5" width="4.5" height="14" rx="1.5"/><rect x="13.5" y="5" width="4.5" height="14" rx="1.5"/></svg>' : '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M8 5l12 7-12 7z"/></svg>';
    ui.vol.value = T.vol; ui.vp.textContent = T.vol + '%'; ui.vol.style.setProperty('--p', T.vol + '%');
    ui.eq.classList.toggle('kz-on', playing);
  }
  function play() { want = true; AUD.volume = curve(); var p = AUD.play(); if (p && p.then) { p.then(paint).catch(paint); } paint(); save(); }
  function pause() { want = false; AUD.pause(); paint(); save(); }
  function mountAudio() {
    if (T.bgm !== 'vid' || T.snd === 'off' || !bgSrc) { return; }
    var sv = saved(); want = !(sv && sv.off);
    AUD = new Audio(); AUD.loop = true; AUD.preload = 'auto'; AUD.setAttribute('playsinline', ''); AUD.style.display = 'none'; document.body.appendChild(AUD);
    var pick = bgSrc === DEFV ? fetch(AUDF, { method: 'HEAD', cache: 'no-store' }).then(function (r) { return r.ok ? AUDF : bgSrc; }).catch(function () { return bgSrc; }) : Promise.resolve(bgSrc);
    pick.then(function (u) {
      AUD.src = u; audOn = true; AUD.volume = curve();
      AUD.addEventListener('loadedmetadata', function () {
        try { var s = saved(); if (s && s.s === bgSrc && AUD.duration) { AUD.currentTime = (s.t + (s.p ? (Date.now() - s.ts) / 1000 : 0)) % AUD.duration; } } catch (e) {}
      }, { once: true });
      AUD.addEventListener('play', paint); AUD.addEventListener('pause', paint);
      if (want) { play(); }
      paint();
    });
    var go = function () { if (!gesture) { gesture = true; if (audOn && want && AUD.paused) { play(); } } };
    ['pointerup', 'touchend', 'click', 'keydown'].forEach(function (n) { document.addEventListener(n, go, true); });
    setInterval(function () { sync(); save(); }, 2000);
    window.addEventListener('pagehide', save);
    buildUi();
  }
  function buildUi() {
    var fab = el('button', 'kz-mfab kz-mute', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M9 18V5l12-2v13"/><circle cx="6" cy="18" r="3"/><circle cx="18" cy="16" r="3"/><path class="kz-slash" d="M3 3l18 18" stroke-width="2.4"/></svg>');
    fab.type = 'button'; fab.setAttribute('aria-label', 'Suara latar');
    var card = el('div', 'kz-mcard', '<div class="kz-mtop"><span class="kz-tag">PTERODACTYL</span><span class="kz-st" id="kz-st">PAUSED</span><button type="button" class="kz-x" aria-label="Tutup">&times;</button></div>' +
      '<div class="kz-mtit">Suara latar</div><div class="kz-msub">Mengikuti video latar, otomatis berputar</div>' +
      '<div class="kz-eq"><i></i><i></i><i></i><i></i><i></i><i></i></div>' +
      '<div class="kz-mrow"><button type="button" class="kz-pp" aria-label="Putar atau jeda"></button><div class="kz-vol"><span>VOLUME</span><input type="range" min="0" max="100" aria-label="Volume"><b></b></div></div>');
    card.hidden = true; document.body.appendChild(fab); document.body.appendChild(card);
    ui = { fab: fab, card: card, st: card.querySelector('.kz-st'), btn: card.querySelector('.kz-pp'), vol: card.querySelector('input'), vp: card.querySelector('.kz-vol b'), eq: card.querySelector('.kz-eq') };
    fab.addEventListener('click', function () { card.hidden = !card.hidden; });
    card.querySelector('.kz-x').addEventListener('click', function () { card.hidden = true; });
    ui.btn.addEventListener('click', function () { if (!AUD.paused) { pause(); } else { play(); } });
    ui.vol.addEventListener('input', function () {
      T.vol = +this.value; AUD.volume = curve(); paint();
      try { var k = localStorage.getItem('kruzzy_theme_cur'), o = k && JSON.parse(localStorage.getItem(k) || 'null'); if (o) { o.vol = T.vol; localStorage.setItem(k, JSON.stringify(o)); } } catch (e) {}
    });
    paint();
  }

  /* ---------- mulai ---------- */
  ready(function () {
    brand('Kruzzy');
    fetch('/themes/kruzzy/config.json?t=' + Date.now(), { cache: 'no-store' }).then(function (r) { return r.ok ? r.json() : {}; }).catch(function () { return {}; }).then(function (c) {
      cfg = c || {};
      brand(typeof cfg.name === 'string' ? cfg.name : 'Kruzzy');
      var def = typeof cfg.video === 'string' && /^https?:\/\//i.test(cfg.video) ? cfg.video : DEFV;
      bgSrc = T.bgm === 'none' ? '' : (T.bgu && T.bgu !== DEFV ? T.bgu : def);
      mountBg(); mountAudio();
    });
  });
})();
KZ_EOF_ADMIN_JS
  cat > "$SRC/SHA256SUMS" <<'KZ_EOF_SUMS'
bff34c7ada609d7245b153fc0e95f07579cc868bc668254b60e6d50c7d809a43  login.html
0b43b58710dfbeabc38e5586863ecf6e3b36c46c2e4ecc8da14a7f0ed7128be4  dashboard.html
90eb1fc20c2a78eb1d60ba4544a9bd7d394b69469f31e58c5da939661a7066ae  kruzzy-live.js
b3264454eaf6422e387fb31d420ce9d62072c2e572e1201c4fb1f8d8b9695eb8  redirect.js
546ec8e28ba114affba15ba9f61f4d7552df607e20514c1a274fff0c19945136  kz-config.php
b77862d617449b2eac51e81ec711b0b800ca8d6507115644e763813c74b81167  admin.css
23c80c897599042dd4c322c38d65854ac35a04f8448c5520feac3cb7c848977e  admin.js
KZ_EOF_SUMS
  (cd "$SRC" && sha256sum -c SHA256SUMS >> "$LOG" 2>&1) || die "Isi thema.sh tidak utuh (terpotong, diedit, atau berubah karena copy-paste/CRLF). Upload ulang thema.sh lewat SFTP/scp."
  ok "isi tema terverifikasi"
}

# ---------------------------------------------------------------------------
# Video
# ---------------------------------------------------------------------------
norm_url() { printf '%s' "$1" | sed -E 's#^https?://github\.com/([^/]+)/([^/]+)/blob/(.+)$#https://raw.githubusercontent.com/\1/\2/\3#'; }
fetch_video() { # $1 = link; hasil di $VIDEO
  local url f="$TMPD/video.mp4"
  url="$(norm_url "$1")"
  say "Mengunduh video dari $url"
  if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
    say "curl/wget tidak ada, memasang curl otomatis"
    pm_install curl || die "Gagal memasang curl. Pasang manual, atau taruh video.mp4 sefolder dengan thema.sh."
  fi
  if command -v curl >/dev/null 2>&1; then curl -fL -s --retry 3 --connect-timeout 20 -m 900 -o "$f" "$url" 2>> "$LOG" || die "Gagal mengunduh video dari $url (cek link dan koneksi server). Alternatif: taruh video.mp4 sefolder dengan thema.sh."
  else wget -q -T 30 -t 3 -O "$f" "$url" 2>> "$LOG" || die "Gagal mengunduh video dari $url (cek link dan koneksi server). Alternatif: taruh video.mp4 sefolder dengan thema.sh."; fi
  [ -s "$f" ] || die "File video yang diunduh kosong."
  VIDEO="$f"
}
check_video() {
  if [ "$(head -c 600 "$VIDEO" | grep -aciE '<html|<!doctype')" != 0 ]; then die "Link video mengembalikan halaman web, bukan file mp4. Pakai link 'raw' (raw.githubusercontent.com/...)."; fi
  [ "$(dd if="$VIDEO" bs=1 skip=4 count=4 2>/dev/null)" = "ftyp" ] || warn "video bukan mp4 standar (tidak ada header ftyp), tetap dilanjutkan"
  ok "video siap: $(du -h "$VIDEO" | cut -f1)"
}

hd_video() { # video kecil diperbesar ke HD: di-scale (lanczos) + dipertajam. Ini bukan detail asli, hanya lebih tajam di layar besar.
  [ "$HD" = 1 ] || { log INFO "HD dilewati (default: video dipakai apa adanya)"; return 0; }
  [ "$DRY" = 1 ] && { log INFO "(dry-run) HD dilewati"; return 0; }
  if ! command -v ffmpeg >/dev/null 2>&1 || ! command -v ffprobe >/dev/null 2>&1; then
    say "ffmpeg belum ada, mencoba memasang untuk fitur HD otomatis"
    pm_install ffmpeg || { warn "ffmpeg tidak bisa dipasang, video dipakai apa adanya (tanpa HD otomatis)"; return 0; }
    command -v ffprobe >/dev/null 2>&1 || { warn "ffprobe tidak ada, HD otomatis dilewati"; return 0; }
  fi
  local dim w h short vf TO="" out="$TMPD/hd.mp4"
  dim="$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=s=x:p=0 "$VIDEO" 2>> "$LOG" | head -n1 | tr -d '\r')"
  w="${dim%%x*}"; h="${dim#*x}"
  case "$w$h" in ''|*[!0-9]*) warn "resolusi video tidak terbaca, HD otomatis dilewati"; return 0 ;; esac
  if [ "$w" -le "$h" ]; then short=$w; else short=$h; fi
  if [ "$short" -ge "$HD_TARGET" ]; then ok "resolusi video ${w}x${h} sudah HD"; return 0; fi
  say "Video ${w}x${h} kurang HD, diperbesar ke ${HD_TARGET}p (bisa beberapa menit)"
  if [ "$w" -ge "$h" ]; then vf="scale=-2:${HD_TARGET}:flags=lanczos"; else vf="scale=${HD_TARGET}:-2:flags=lanczos"; fi
  vf="$vf,unsharp=5:5:0.8:5:5:0.0"
  command -v timeout >/dev/null 2>&1 && TO="timeout 1800"
  # shellcheck disable=SC2086
  if step $TO ffmpeg -y -v error -i "$VIDEO" -vf "$vf" -c:v libx264 -preset veryfast -crf 20 -pix_fmt yuv420p -c:a aac -b:a 160k -movflags +faststart "$out" && [ -s "$out" ]; then
    VIDEO="$out"; ok "video di-HD-kan ke ${HD_TARGET}p ($(du -h "$out" | cut -f1))"
  else
    warn "proses HD gagal, video asli dipakai (lihat log)"
  fi
}

make_audio() { # pisahkan suara dari video jadi audio.m4a (audio murni lebih andal diputar di latar belakang HP)
  [ "$DRY" = 1 ] && return 0
  if ! command -v ffmpeg >/dev/null 2>&1; then
    say "ffmpeg belum ada, mencoba memasang untuk memisahkan suara (agar musik jalan di latar belakang)"
    pm_install ffmpeg || { warn "ffmpeg tidak bisa dipasang: musik latar belakang memakai suara dari video (kurang andal di HP)"; return 0; }
  fi
  local out="$TMPD/audio.m4a"
  if step ffmpeg -y -v error -i "$DEST/video.mp4" -vn -c:a aac -b:a 128k -movflags +faststart "$out" && [ -s "$out" ]; then
    cp "$out" "$DEST/audio.m4a" && chown "$(web_user)":"$(web_group)" "$DEST/audio.m4a" 2>> "$LOG"; chmod 644 "$DEST/audio.m4a"
    ok "audio.m4a dibuat ($(du -h "$DEST/audio.m4a" | cut -f1))"
  else
    rm -f "$DEST/audio.m4a"; warn "video tidak punya suara atau gagal diekstrak, audio.m4a tidak dibuat"
  fi
}

# Pengaturan login (config.json): link video + teks "Kruzzy"
cfg_get() { php -r '$j=@json_decode(@file_get_contents($argv[1]),true); echo (is_array($j)&&isset($j[$argv[2]]))?$j[$argv[2]]:"";' -- "$DEST/config.json" "$1" 2>/dev/null; }
cfg_set() { # $1 = link, $2 = teks
  if php -r 'echo json_encode(["video"=>$argv[1],"name"=>$argv[2]], JSON_UNESCAPED_SLASHES|JSON_UNESCAPED_UNICODE), "\n";' -- "$1" "$2" > "$DEST/config.json.tmp" 2>> "$LOG" && [ -s "$DEST/config.json.tmp" ]; then
    mv "$DEST/config.json.tmp" "$DEST/config.json" || return 1
    chown "$(web_user)":"$(web_group)" "$DEST/config.json" 2>> "$LOG" || true
    chmod 644 "$DEST/config.json"
  else rm -f "$DEST/config.json.tmp"; return 1; fi
}
cfg_check() {
  local l="$LINK_ARG" n="$NAME_ARG"
  if [ "$LINK_SET" = 1 ]; then
    case "$l" in ''|http://*|https://*) ;; *) die "Link video harus diawali http:// atau https:// (atau kosong untuk memakai video bawaan)." ;; esac
    case "$l" in *[[:space:]\"\'\<\>\\]*) die "Link video mengandung spasi atau karakter yang tidak boleh." ;; esac
    [ "${#l}" -le 600 ] || die "Link video terlalu panjang (maksimal 600 karakter)."
  fi
  if [ "$NAME_SET" = 1 ]; then
    [ -n "$n" ] || die "Teks login tidak boleh kosong."
    [ "${#n}" -le 40 ] || die "Teks login maksimal 40 karakter."
    case "$n" in *[\<\>]*) die "Teks login tidak boleh berisi < atau >." ;; esac
  fi
}
apply_cfg() {
  local l n
  l="$(cfg_get video)"; n="$(cfg_get name)"; n="${n:-Kruzzy}"
  if [ "$LINK_SET" = 1 ]; then l="$LINK_ARG"; fi
  if [ "$NAME_SET" = 1 ]; then n="$NAME_ARG"; fi
  cfg_set "$l" "$n" || die "Gagal menulis config.json."
  ok "login: video=${l:-(bawaan)} | teks=$n"
}
find_video() {
  local n
  VIDEO=""
  if [ -n "$VIDEO_ARG" ]; then VIDEO="$VIDEO_ARG"
  elif [ -n "$VIDEO_URL_ARG" ]; then fetch_video "$VIDEO_URL_ARG"
  elif [ -s "$HERE/video.mp4" ]; then VIDEO="$HERE/video.mp4"
  else
    n="$(ls -1 "$HERE"/*.mp4 2>/dev/null | wc -l)"
    if [ "$n" = 1 ]; then VIDEO="$(ls -1 "$HERE"/*.mp4)"
    elif [ -s "$DEST/video.mp4" ]; then VIDEO="$DEST/video.mp4"; log INFO "memakai video.mp4 yang sudah terpasang"
    elif [ -n "$VIDEO_URL" ]; then fetch_video "$VIDEO_URL"; fi
  fi
  { [ -n "$VIDEO" ] && [ -s "$VIDEO" ]; } || die "Video tidak ada. Isi VIDEO_URL di bagian atas thema.sh, atau taruh video.mp4 sefolder dengan thema.sh, atau pakai --video=/lokasi/video.mp4"
  check_video
  hd_video
}

app_url() { grep -E '^APP_URL=' "$PANEL_DIR/.env" 2>/dev/null | head -n1 | cut -d= -f2- | tr -d "\"' \r"; }
local_code() { # cek URL lewat server ini sendiri (127.0.0.1), melewati DNS/CDN
  local url="$1" scheme rest hp host port
  scheme="${url%%://*}"; rest="${url#*://}"; hp="${rest%%/*}"; host="${hp%%:*}"
  if [ "$hp" = "$host" ]; then if [ "$scheme" = https ]; then port=443; else port=80; fi; else port="${hp##*:}"; fi
  curl -skL --max-redirs 5 -o /dev/null -m 20 -w '%{http_code}' --resolve "$host:$port:127.0.0.1" "$url" 2>/dev/null
}
check_urls() { # URL dari --url atau APP_URL; hanya 404 = gagal, selain itu peringatan
  local base code lc f fail=0
  [ "$SKIP_CHECK" = 1 ] && { warn "cek HTTP dilewati (--skip-check)"; return 0; }
  base="${URL_ARG:-$(app_url)}"; base="${base%/}"
  [ -n "$base" ] || { log INFO "cek HTTP dilewati (APP_URL kosong)"; return 0; }
  command -v curl >/dev/null 2>&1 || { log INFO "cek HTTP dilewati (curl tidak ada)"; return 0; }
  for f in login.html dashboard.html kruzzy-live.js redirect.js admin.css admin.js config.json video.mp4; do
    code="$(curl -skL --max-redirs 5 -o /dev/null -m 20 -w '%{http_code}' "$base/themes/kruzzy/$f" 2>/dev/null)"
    [ -n "$code" ] || code=000
    case "$code" in
      200) ok "HTTP 200  $base/themes/kruzzy/$f" ;;
      000*) warn "tidak bisa menghubungi $base dari server ini, cek HTTP dilewati"; return 0 ;;
      404|410)
        lc="$(local_code "$base/themes/kruzzy/$f")"
        if [ "$lc" = 200 ]; then warn "HTTP $code lewat $base, tapi 200 lewat server ini sendiri untuk $f (kemungkinan DNS/CDN/cache, tidak dianggap gagal)"
        else bad "HTTP $code  $base/themes/kruzzy/$f (file tidak ditemukan oleh web server)"; fail=1; fi ;;
      *) warn "HTTP $code untuk $base/themes/kruzzy/$f (bisa karena proteksi Cloudflare/firewall, tidak dianggap gagal)" ;;
    esac
  done
  code="$(curl -sk -o /dev/null -m 20 -w '%{http_code}' "$base/themes/kruzzy/kz-config.php" 2>/dev/null)"
  case "$code" in
    405) ok "kz-config.php aktif (admin bisa ubah link video dan teks login dari panel)" ;;
    000*|'') : ;;
    *) warn "kz-config.php membalas HTTP $code (seharusnya 405). Simpan dari panel mungkin tidak jalan; pakai: sudo bash thema.sh login --link=URL --name=TEKS" ;;
  esac
  return $fail
}

probe_captcha() { # info saja: apakah panel memakai reCAPTCHA di halaman login
  local base html
  base="${URL_ARG:-$(app_url)}"; base="${base%/}"
  { [ -n "$base" ] && command -v curl >/dev/null 2>&1; } || return 0
  html="$(curl -skL --max-redirs 5 -m 20 "$base/auth/login?classic=1" 2>/dev/null)" || return 0
  if printf '%s' "$html" | grep -Eq '"recaptcha"[[:space:]]*:[[:space:]]*\{[^}]*"enabled"[[:space:]]*:[[:space:]]*true'; then
    warn "reCAPTCHA AKTIF di panel. Login tema akan memakai reCAPTCHA Google; kalau gagal dimuat, otomatis dialihkan ke login bawaan. Agar login tema mulus, matikan di Admin > Settings > Advanced > reCAPTCHA."
  fi
  return 0
}

preflight() {
  say "Memeriksa persyaratan..."
  cfg_check
  [ "$(id -u)" = 0 ] || die "Jalankan dengan sudo/root."
  detect_panel
  is_panel "$PANEL_DIR" || die "Panel Pterodactyl tidak ditemukan di $PANEL_DIR${MULTI:+ (ditemukan lebih dari satu: $MULTI)}. Pakai --panel=/lokasi/panel"
  grep -q '<head>' "$WRAP" || die "Tag <head> tidak ditemukan di wrapper.blade.php, struktur panel tidak dikenali."
  [ -f "$PANEL_DIR/routes/api-client.php" ] || warn "routes/api-client.php tidak ditemukan, pastikan ini Pterodactyl 1.x"
  ok "panel ditemukan: $PANEL_DIR (user web: $(web_user))"
  ensure_deps
  write_files
  find_video
}


ask_install() { # tanya link video dan teks login saat install (hanya kalau terminal interaktif)
  [ "$NO_ASK" = 1 ] && return 0
  [ -t 0 ] || return 0
  detect_panel
  local ans cur
  if [ -z "$VIDEO_ARG$VIDEO_URL_ARG" ]; then
    echo
    echo "Link video untuk latar login (mp4 / link raw GitHub). Video dipakai apa adanya."
    read -r -p "Link video [Enter = pakai video.mp4 sefolder / yang sudah terpasang]: " ans || ans=""
    ans="$(printf '%s' "$ans" | tr -d '\r' | sed -E 's/^[[:space:]]+|[[:space:]]+$//g')"
    if [ -n "$ans" ]; then
      case "$ans" in http://*|https://*) VIDEO_URL_ARG="$ans" ;; *) [ -f "$ans" ] && VIDEO_ARG="$ans" || echo "  (diabaikan: bukan link http dan bukan file)" ;; esac
    fi
  fi
  if [ "$NAME_SET" = 0 ]; then
    cur="$(cfg_get name 2>/dev/null)"; cur="${cur:-Kruzzy}"
    read -r -p "Teks setelah kata Pterodactyl di judul login [$cur]: " ans || ans=""
    ans="$(printf '%s' "$ans" | tr -d '\r' | sed -E 's/^[[:space:]]+|[[:space:]]+$//g')"
    if [ -n "$ans" ]; then NAME_ARG="$ans"; NAME_SET=1; fi
  fi
}

do_install() {
  local already=0 f ADM_OK=0
  ask_install
  preflight
  grep -q "$MB" "$WRAP" && already=1
  BK="$BK_ROOT/$(date +%Y%m%d-%H%M%S)"

  say "1/6 Backup wrapper.blade.php ke $BK"
  if [ "$DRY" = 0 ]; then
    mkdir -p "$BK" && cp -p "$WRAP" "$BK/wrapper.blade.php" || die "Backup gagal."
    [ -s "$BK/wrapper.blade.php" ] || die "File backup kosong."
  fi
  ok "backup"

  say "2/6 Menyiapkan folder tema"
  [ -d "$DEST" ] || CREATED_DEST=1
  step mkdir -p "$DEST" || die "Gagal membuat $DEST."
  ok "folder $DEST"

  say "3/6 Menyalin file tema"
  if [ "$DRY" = 0 ]; then
    for f in login.html dashboard.html kruzzy-live.js redirect.js kz-config.php admin.css admin.js; do cp "$SRC/$f" "$DEST/$f" || die "Gagal menyalin $f."; done
    [ "$VIDEO" -ef "$DEST/video.mp4" ] || cp "$VIDEO" "$DEST/video.mp4" || die "Gagal menyalin video.mp4."
    grep -q 'themes/kruzzy/video.mp4' "$DEST/login.html" || die "login.html tidak memakai video.mp4."
    grep -q 'kruzzy-live.js' "$DEST/dashboard.html" || die "dashboard.html tidak memuat kruzzy-live.js."
    make_audio
    [ -s "$DEST/config.json" ] || printf '{"video":"","name":"Kruzzy"}\n' > "$DEST/config.json"
    if [ "$LINK_SET" = 1 ] || [ "$NAME_SET" = 1 ]; then apply_cfg; fi
    chown -R "$(web_user)":"$(web_group)" "$DEST" 2>> "$LOG" || warn "chown gagal (dilanjutkan)"
    chmod 755 "$DEST"; chmod 644 "$DEST"/*
    if command -v restorecon >/dev/null 2>&1; then restorecon -R "$DEST" >> "$LOG" 2>&1 || true; fi
  fi
  ok "login.html, dashboard.html, kruzzy-live.js, redirect.js, kz-config.php, admin.css, admin.js, config.json, video.mp4"

  say "4/6 Memasang pengalihan di wrapper.blade.php"
  if [ "$DRY" = 1 ]; then log CMD "sisipkan blok KRUZZY-THEME ke $WRAP"; ok "(dry-run) pengalihan"
  else
    if [ "$already" = 1 ]; then
      sed "/$MB/,/$ME/d" "$WRAP" > "$WRAP.kz.tmp" && cat "$WRAP.kz.tmp" > "$WRAP" || { rm -f "$WRAP.kz.tmp"; die "Gagal memperbarui blok lama di wrapper."; }
      rm -f "$WRAP.kz.tmp"; log INFO "blok lama diganti"
    fi
    awk -v b="$MB" -v s="<script src=\"/themes/kruzzy/redirect.js?v=$KZ_VER\"></script>" -v e="$ME" '{print} !d && /<head>/ {print b; print s; print e; d=1}' "$WRAP" > "$WRAP.kz.tmp" \
      && grep -q "$MB" "$WRAP.kz.tmp" && cat "$WRAP.kz.tmp" > "$WRAP" || { rm -f "$WRAP.kz.tmp"; die "Gagal mengubah wrapper.blade.php."; }
    rm -f "$WRAP.kz.tmp"
    grep -q "$MB" "$WRAP" || die "Penanda tema tidak ditemukan setelah mengubah wrapper.blade.php."
    grep -q '<head>' "$WRAP" || die "Tag <head> hilang setelah mengubah wrapper.blade.php."
    ok "pengalihan dipasang"
  fi

  say "4b Memasang tema Administrator (/admin)"
  if [ "$DRY" = 1 ]; then ok "(dry-run) tema Administrator"
  elif [ ! -f "$ALAYOUT" ]; then warn "layouts/admin.blade.php tidak ditemukan, tema Administrator dilewati"
  elif ! grep -q '</head>' "$ALAYOUT"; then warn "tag </head> tidak ada di layouts/admin.blade.php, tema Administrator dilewati"
  elif ! cp -p "$ALAYOUT" "$BK/admin.blade.php"; then warn "backup layouts/admin.blade.php gagal, tema Administrator dilewati"
  else
    if grep -q "$AB" "$ALAYOUT"; then
      sed "/$AB/,/$AE/d" "$ALAYOUT" > "$ALAYOUT.kz.tmp" && cat "$ALAYOUT.kz.tmp" > "$ALAYOUT"; rm -f "$ALAYOUT.kz.tmp"; log INFO "blok admin lama diganti"
    fi
    awk -v b="$AB" -v e="$AE" -v v="$KZ_VER" '!d && /<\/head>/ {print b; print "<link rel=\"stylesheet\" href=\"/themes/kruzzy/admin.css?v=" v "\">"; print "<script src=\"/themes/kruzzy/admin.js?v=" v "\"></script>"; print e; d=1} {print}' "$ALAYOUT" > "$ALAYOUT.kz.tmp" \
      && grep -q "$AB" "$ALAYOUT.kz.tmp" && grep -q '</head>' "$ALAYOUT.kz.tmp" && cat "$ALAYOUT.kz.tmp" > "$ALAYOUT" && ADM_OK=1
    rm -f "$ALAYOUT.kz.tmp"
    if [ "$ADM_OK" = 1 ]; then ok "tema Administrator dipasang"
    else cat "$BK/admin.blade.php" > "$ALAYOUT"; warn "tema Administrator gagal dipasang, layouts/admin.blade.php dikembalikan (pemasangan lain dilanjutkan)"; fi
  fi

  say "5/6 Membersihkan cache tampilan"
  if step artisan view:clear; then ok "cache dibersihkan"; else warn "php artisan view:clear gagal (dilanjutkan, cache tampilan diperbarui otomatis oleh Laravel)"; fi

  say "6/6 Verifikasi"
  if [ "$DRY" = 0 ]; then
    for f in login.html dashboard.html kruzzy-live.js redirect.js kz-config.php admin.css admin.js config.json video.mp4; do [ -s "$DEST/$f" ] || die "Verifikasi gagal: $f tidak ada di $DEST."; done
    grep -q "$MB" "$WRAP" || die "Verifikasi gagal: pengalihan tidak ada di wrapper."
    check_urls || die "File tema tidak bisa diakses lewat web (HTTP 404). Cek konfigurasi nginx/apache, atau ulangi dengan --skip-check kalau kamu yakin web server sudah benar."
    probe_captcha
  fi
  ok "semua file dan pengalihan terverifikasi"
  echo
  if [ "$DRY" = 1 ]; then say "Dry-run selesai. Tidak ada yang diubah."
  else
    say "Selesai. Buka panel kamu lalu login ulang."
    echo "  Jalan keluar kalau ada masalah: /auth/login?classic=1  atau  /?classic=1"
    echo "  Log: $LOG    Backup: $BK"
  fi
}

do_uninstall() {
  [ "$(id -u)" = 0 ] || die "Jalankan dengan sudo/root."
  detect_panel; is_panel "$PANEL_DIR" || die "Panel tidak ditemukan di $PANEL_DIR."
  BK="$BK_ROOT/uninstall-$(date +%Y%m%d-%H%M%S)"
  mkdir -p "$BK" && cp -p "$WRAP" "$BK/wrapper.blade.php" || die "Backup sebelum uninstall gagal."
  sed "/$MB/,/$ME/d" "$WRAP" > "$WRAP.kz.tmp" && cat "$WRAP.kz.tmp" > "$WRAP" || { rm -f "$WRAP.kz.tmp"; die "Gagal menghapus blok tema dari wrapper."; }
  rm -f "$WRAP.kz.tmp"
  grep -q "$MB" "$WRAP" && die "Blok tema masih ada di wrapper."
  if [ -f "$ALAYOUT" ] && grep -q "$AB" "$ALAYOUT"; then
    cp -p "$ALAYOUT" "$BK/admin.blade.php" 2>/dev/null
    sed "/$AB/,/$AE/d" "$ALAYOUT" > "$ALAYOUT.kz.tmp" && cat "$ALAYOUT.kz.tmp" > "$ALAYOUT" || warn "gagal menghapus blok tema admin"
    rm -f "$ALAYOUT.kz.tmp"; grep -q "$AB" "$ALAYOUT" && warn "blok tema admin masih ada di layouts/admin.blade.php"
  fi
  case "$DEST" in */public/themes/kruzzy) rm -rf "$DEST" ;; *) die "Lokasi tema tidak aman untuk dihapus: $DEST" ;; esac
  step artisan view:clear || warn "view:clear gagal"
  say "Tema dicopot. Panel kembali seperti semula."
}

do_video() {
  local v="${POS:-$VIDEO_ARG}"
  [ "$(id -u)" = 0 ] || die "Jalankan dengan sudo/root."
  [ -n "$v" ] || die "Pakai: sudo bash thema.sh video /lokasi/video.mp4  (atau link http...)"
  detect_panel; [ -d "$DEST" ] || die "Tema belum terpasang."
  TMPD="$(mktemp -d /tmp/kruzzy.XXXXXX)" || die "Gagal membuat folder sementara."
  trap 'rm -rf "$TMPD"' EXIT
  case "$v" in http://*|https://*) fetch_video "$v" ;; *) VIDEO="$v" ;; esac
  { [ -n "$VIDEO" ] && [ -s "$VIDEO" ]; } || die "File video tidak ditemukan: $v"
  check_video
  hd_video
  cp "$VIDEO" "$DEST/video.mp4" || die "Gagal menyalin video."
  make_audio
  chown "$(web_user)":"$(web_group)" "$DEST/video.mp4" 2>> "$LOG" || true; chmod 644 "$DEST/video.mp4"
  say "Video diganti."
}

do_login() {
  [ "$(id -u)" = 0 ] || die "Jalankan dengan sudo/root."
  detect_panel; [ -d "$DEST" ] || die "Tema belum terpasang."
  if [ "$LINK_SET" = 0 ] && [ "$NAME_SET" = 0 ]; then
    echo "Link video login : $(cfg_get video | grep . || echo '(kosong: memakai video.mp4 bawaan)')"
    echo "Teks login       : $(cfg_get name)"
    echo "Ubah: sudo bash thema.sh login --link=https://.../video.mp4 --name=\"Teks\""
    return 0
  fi
  cfg_check; apply_cfg
  say "Pengaturan login disimpan. Muat ulang halaman login (Ctrl+F5)."
}

do_status() {
  detect_panel
  echo "Panel : $PANEL_DIR"
  if [ -f "$WRAP" ] && grep -q "$MB" "$WRAP"; then echo "Tema  : TERPASANG (pengalihan aktif)"; else echo "Tema  : tidak terpasang"; fi
  for f in login.html dashboard.html kruzzy-live.js redirect.js kz-config.php admin.css admin.js config.json video.mp4; do if [ -s "$DEST/$f" ]; then echo "  ada    $f"; else echo "  HILANG $f"; fi; done
  if [ -f "$ALAYOUT" ] && grep -q "$AB" "$ALAYOUT"; then echo "Admin : tema Administrator TERPASANG"; else echo "Admin : tema Administrator tidak terpasang"; fi
  echo "Backup: $(ls -1 "$BK_ROOT" 2>/dev/null | tail -n 3 | tr '\n' ' ')"
  echo "Log   : $LOG"
}

do_doctor() {
  local fail=0 f
  chk() { if eval "$2" >/dev/null 2>&1; then printf '  [OK]    %s\n' "$1"; else printf '  [GAGAL] %s\n' "$1"; fail=1; fi; }
  detect_panel
  echo "Pemeriksaan tema Kruzzy:"
  chk "folder panel ($PANEL_DIR)" "[ -f '$PANEL_DIR/artisan' ]"
  chk "php tersedia" "command -v php"
  chk "wrapper.blade.php ada" "[ -f '$WRAP' ]"
  chk "tema Administrator terpasang (layouts/admin.blade.php)" "[ ! -f '$ALAYOUT' ] || grep -q '$AB' '$ALAYOUT'"
  chk "pengalihan terpasang di wrapper" "grep -q '$MB' '$WRAP'"
  for f in login.html dashboard.html kruzzy-live.js redirect.js kz-config.php admin.css admin.js config.json video.mp4; do chk "file $f" "[ -s '$DEST/$f' ]"; done
  chk "login memakai video.mp4 bawaan" "grep -q 'themes/kruzzy/video.mp4' '$DEST/login.html'"
  chk "config.json bisa ditulis user web (simpan dari panel)" "[ '$(web_user)' = root ] || su -s /bin/sh -c 'test -w $DEST/config.json' '$(web_user)'"
  chk "php lint kz-config.php" "php -l '$DEST/kz-config.php'"
  chk "dashboard memuat kruzzy-live.js" "grep -q 'kruzzy-live.js' '$DEST/dashboard.html'"
  chk "file bisa dibaca user web ($(web_user))" "[ '$(web_user)' = root ] || su -s /bin/sh -c 'test -r $DEST/video.mp4' '$(web_user)'"
  if check_urls; then :; else fail=1; fi
  probe_captcha
  echo; echo "Log terakhir:"; tail -n 8 "$LOG" 2>/dev/null
  if [ $fail = 0 ]; then echo; echo "Semua baik."; else echo; echo "Ada yang gagal. Lihat: $LOG"; return 1; fi
}

cmd="${1:-install}"; [ $# -gt 0 ] && shift
for a in "$@"; do
  case "$a" in
    --dry-run)     DRY=1 ;;
    --video=*)     VIDEO_ARG="${a#--video=}" ;;
    --video-url=*) VIDEO_URL_ARG="${a#--video-url=}" ;;
    --panel=*)     PANEL_DIR="${a#--panel=}" ;;
    --url=*)       URL_ARG="${a#--url=}" ;;
    --skip-check)  SKIP_CHECK=1 ;;
    --link=*)      LINK_ARG="$(norm_url "${a#--link=}")"; LINK_SET=1 ;;
    --name=*)      NAME_ARG="${a#--name=}"; NAME_SET=1 ;;
    --no-hd)       HD=0 ;;
    --no-ask)      NO_ASK=1 ;;
    --hd)          HD=1 ;;
    --hd=*)        HD=1; HD_TARGET="${a#--hd=}"
                   case "$HD_TARGET" in ''|*[!0-9]*) echo "--hd= harus angka, contoh --hd=1080"; exit 1 ;; esac
                   if [ "$HD_TARGET" -lt 480 ] || [ "$HD_TARGET" -gt 2160 ]; then echo "--hd= harus antara 480 dan 2160"; exit 1; fi ;;
    *) POS="$a" ;;
  esac
done
log INFO "=== thema.sh $cmd (dry=$DRY) ==="
case "$cmd" in
  install)   do_install ;;
  uninstall) do_uninstall ;;
  video)     do_video ;;
  login)     do_login ;;
  status)    do_status ;;
  doctor)    do_doctor ;;
  log)       tail -n 60 "$LOG" ;;
  *) echo "Pakai: sudo bash thema.sh {install [--dry-run]|uninstall|status|doctor|log|video FILE|login [--link=URL] [--name=TEKS]}"; exit 1 ;;
esac
exit $?
