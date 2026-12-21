#!/bin/bash
# =====================================================================
#  GABUNG: menyisipkan Kronos v5 ke dalam thema.sh (jadi 1 file)
#    bash gabung.sh            (thema.sh ada di folder yang sama)
#    bash gabung.sh /path/thema.sh
#  Hasil: thema.sh sudah berisi v5. Asli disimpan sebagai thema.sh.asli
#  Lalu pasang seperti biasa:  bash thema.sh   |   bash thema.sh uninstall
# =====================================================================
set -e
F="${1:-thema.sh}"
[ -f "$F" ] || { echo "File $F tidak ditemukan"; exit 1; }
grep -q 'KRONOS_V5_DEFS' "$F" && { echo "$F sudah digabung."; exit 0; }
c1=$(grep -c '^cd "\$PTERO"$' "$F" || true)
c2=$(grep -c '^  say "Uninstall Kronos\.\.\."$' "$F" || true)
c3=$(grep -c '^# -* PERMISSION & CACHE' "$F" || true)
[ "$c1" = 1 ] && [ "$c2" = 1 ] && [ "$c3" = 1 ] || { echo "Format $F tidak dikenali (penanda: $c1/$c2/$c3). Pakai thema.sh Kronos asli."; exit 1; }
D="$(mktemp)"; I="$(mktemp)"; U="$(mktemp)"

cat > "$D" <<'KZ_BLOCK_DEFS'

# ===== KRONOS_V5_DEFS =====
P="$PTERO"; CATATAN="$PTERO/storage/kronos-frame"; POLA="X-Frame-Options[ \"']+"
KZ_BLOCK_DEFS
cat >> "$D" <<'KZ_BLOCK_DEFS2'
# ---- bingkai: nginx bawaan panduan Pterodactyl melarang frame (DENY); ubah ke SAMEORIGIN (hanya domain sendiri)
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
# Pterodactyl juga mengirim DENY dari PHP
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
segarkan() { php artisan view:clear >/dev/null 2>&1 || true; }
KZ_BLOCK_DEFS2

cat > "$U" <<'KZ_BLOCK_UNI'
  # --- Kronos v5: kembalikan header bingkai ---
  frame_panel SAMEORIGIN DENY
  if [ -f "$CATATAN" ]; then atur_frame SAMEORIGIN DENY; rm -f "$CATATAN"; fi
KZ_BLOCK_UNI

cat > "$I" <<'KZ_BLOCK_INSTALL'

# ===== KRONOS_V5_INSTALL =====
say "Memasang Kronos v5 (musik tanpa putus, kartu admin, ping)..."
H="resources/views/kronos/head.blade.php"
T="public/themes/kronos"
# ------------------------------ ping.txt ------------------------------
echo ok > "$T/ping.txt"

# ------------------------------ frame.js ------------------------------
cat > "$T/frame.js" <<'KZ_EOF_FRAME'
/* Kronos: pindahkan musik ke "shell" supaya tidak putus saat pindah halaman */
(function () {
  var K = window.KRONOS = window.KRONOS || {}, d = document.documentElement;
  var M = K.music || {};
  K.shellMusic = { on: !!M.on, src: M.src || '', vol: M.vol == null ? 0.4 : M.vol };
  var path = location.pathname;
  if (/\/themes\/kronos\/shell\.html$/.test(path)) return;

  /* di dalam shell: jangan putar musik sendiri, teruskan sentuhan ke shell */
  if (window !== window.parent) {
    d.classList.add('k-framed');
    if (K.music) K.music.on = false;
    ['click', 'touchend', 'keydown'].forEach(function (n) {
      document.addEventListener(n, function () { try { parent.kzGesture(); } catch (e) {} }, true);
    });
    document.addEventListener('click', function (e) {
      var a = e.target.closest && e.target.closest('a[href]');
      if (a && /^https?:$/.test(a.protocol) && a.origin !== location.origin) { a.target = '_blank'; a.rel = 'noopener'; }
    }, true);
    return;
  }

  /* halaman biasa: masuk ke shell (hanya jika musik aktif) */
  if (!K.shellMusic.on || !K.shellMusic.src) return;
  var no = 0; try { no = +sessionStorage.getItem('kz_noframe') || 0; } catch (e) {}
  if (Date.now() - no < 60000) return; /* server menolak bingkai: pakai mode biasa */
  location.replace('/themes/kronos/shell.html#' + encodeURIComponent(path + location.search + location.hash));
})();
KZ_EOF_FRAME

# ------------------------------ shell.html ----------------------------
cat > "$T/shell.html" <<'KZ_EOF_SHELL'
<!DOCTYPE html>
<html lang="id">
<head>
<meta charset="UTF-8">
<title>Pterodactyl</title>
<meta name="robots" content="noindex">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="theme-color" content="#040a16">
<style>
:root{--a:#22d3ee;--b:#3b82f6}
html,body{margin:0;height:100%;overflow:hidden;background:#040a16}
#f{position:fixed;inset:0;width:100%;height:100%;border:0;background:transparent}
#k-music{position:fixed;right:16px;bottom:calc(16px + env(safe-area-inset-bottom,0px));z-index:9;width:48px;height:48px;border-radius:50%;border:0;cursor:pointer;background:linear-gradient(135deg,var(--a),var(--b));color:#03101f;font:800 15px/1 system-ui,sans-serif;display:grid;place-items:center;box-shadow:0 10px 30px -8px var(--a);transition:transform .25s}
#k-music[hidden]{display:none}
#k-music:hover{transform:scale(1.1)}
#k-music::before{content:"";position:absolute;inset:-5px;border-radius:50%;border:2px dashed var(--a);opacity:0;transition:opacity .3s}
#k-music.playing::before{opacity:.8;animation:s 6s linear infinite}
#k-music.muted{filter:grayscale(.9) brightness(.7)}
@keyframes s{to{transform:rotate(360deg)}}
</style>
</head>
<body>
<iframe id="f" title="Panel" allow="clipboard-read; clipboard-write; fullscreen"></iframe>
<button id="k-music" type="button" title="Musik" hidden>P</button>
<script src="shell.js"></script>
</body>
</html>
KZ_EOF_SHELL

# ------------------------------ shell.js ------------------------------
cat > "$T/shell.js" <<'KZ_EOF_SHELLJS'
(function () {
  var f = document.getElementById('f'), btn = document.getElementById('k-music'), a = new Audio();
  a.loop = true; a.preload = 'auto';
  var cur = { on: false, src: '', vol: 0.4 }, last = '', seeked = false, start = 0;
  function lsGet(k) { try { return JSON.parse(localStorage.getItem(k) || 'null'); } catch (e) { return null; } }
  function lsSet(k, v) { try { localStorage.setItem(k, JSON.stringify(v)); } catch (e) {} }
  var paused = !!lsGet('k_paused');
  function want() { return cur.on && !!cur.src && !paused; }
  function ui() { btn.classList.toggle('playing', !a.paused); btn.classList.toggle('muted', a.paused); }
  function play() { if (want() && a.paused) a.play().then(ui).catch(function () {}); }
  window.kzGesture = play;
  a.addEventListener('play', ui); a.addEventListener('pause', ui);
  a.addEventListener('loadedmetadata', function () {
    if (!seeked && start > 0 && isFinite(a.duration)) { a.currentTime = start % a.duration; seeked = true; }
  });
  btn.onclick = function () {
    if (a.paused) { paused = false; lsSet('k_paused', 0); a.play().catch(function () {}); }
    else { paused = true; lsSet('k_paused', 1); a.pause(); }
  };
  function save() { if (a.currentTime > 0 && cur.src) lsSet('k_pos', { src: cur.src, t: a.currentTime, ts: Date.now(), paused: a.paused }); }
  setInterval(save, 500); addEventListener('pagehide', save);

  /* baca pengaturan musik dari halaman di dalam bingkai */
  function apply(k) {
    var m = k && k.shellMusic; if (!m) return;
    cur = m;
    var ok = !!(m.on && m.src);
    btn.hidden = !ok; btn.textContent = k.ini || 'P';
    a.volume = Math.max(0, Math.min(1, +m.vol || 0));
    if (!ok) { if (a.getAttribute('src')) { a.pause(); a.removeAttribute('src'); } return; }
    if (a.getAttribute('src') !== m.src) {
      var p = lsGet('k_pos'); seeked = false; start = 0;
      if (p && p.src === m.src && Date.now() - p.ts < 60000) start = p.t + (p.paused ? 0 : (Date.now() - p.ts) / 1000);
      a.src = m.src; play();
    }
  }
  function theme(w) {
    try {
      var s = w.getComputedStyle(w.document.documentElement), r = document.documentElement.style;
      var x = s.getPropertyValue('--k-a').trim(), y = s.getPropertyValue('--k-a2').trim();
      if (x) r.setProperty('--a', x); if (y) r.setProperty('--b', y);
    } catch (e) {}
  }
  /* samakan alamat di bar browser dengan halaman di dalam bingkai */
  function sync() {
    try {
      var w = f.contentWindow, l = w.location; if (l.href === 'about:blank') return;
      var p = l.pathname + l.search + l.hash;
      if (p !== last) { last = p; history.replaceState(null, '', p); }
      if (w.document.title) document.title = w.document.title;
      apply(w.KRONOS); theme(w);
    } catch (e) {}
  }
  function wanted() {
    var p = '/'; try { p = decodeURIComponent(location.hash.slice(1)) || '/'; } catch (e) {}
    return /^\/(?![\/\\])/.test(p) && p.indexOf('/themes/kronos/shell.html') !== 0 ? p : '/';
  }
  var first = wanted();
  try { history.replaceState(null, '', first); } catch (e) {}
  function start2() { f.src = first; f.onload = sync; setInterval(sync, 500); }
  fetch('/auth/login', { credentials: 'same-origin' }).then(function (r) {
    var x = r.headers.get('x-frame-options') || '', c = r.headers.get('content-security-policy') || '';
    if (/deny/i.test(x) || /frame-ancestors\s+'none'/i.test(c)) { sessionStorage.setItem('kz_noframe', Date.now()); location.replace(first); return; }
    sessionStorage.removeItem('kz_noframe'); start2();
  }).catch(start2);
})();
KZ_EOF_SHELLJS

# ------------------------------ kronos-v5.css -------------------------
cat > "$T/kronos-v5.css" <<'KZ_EOF_CSS'
/* ===== Kronos v5 ===== */
:root{--k5-r:16px}

/* ---------- toolbar: judul di atas, Search + tombol 1 baris, tinggi sama ---------- */
.box-header,.box-header.with-border{display:flex!important;flex-direction:column!important;align-items:stretch!important;gap:12px!important;padding:16px 18px!important}
.box-header>.box-title{float:none!important;width:100%;margin:0!important;font-size:16px!important}
.box-header .box-tools,.box-header .box-tools form{display:block!important;width:100%!important;max-width:none!important;margin:0!important;float:none!important;position:static!important}
.box-header .box-tools .input-group,.box-header .box-tools .input-group.input-group-sm{display:flex!important;flex-wrap:nowrap!important;align-items:center;gap:10px;width:100%!important}
.box-header .box-tools .input-group .form-control,.box-header .box-tools .form-control.pull-right{flex:1 1 auto;width:auto!important;min-width:0;height:44px!important;padding:0 16px!important;border-radius:14px!important;float:none!important}
.box-header .box-tools .input-group-btn{display:flex!important;flex:none;gap:10px;width:auto!important;white-space:nowrap}
.box-header .box-tools .btn{display:inline-flex!important;align-items:center;justify-content:center;height:44px!important;padding:0 18px!important;margin:0!important;border-radius:14px!important;font-weight:700;font-size:13px;float:none!important}
.box-header .box-tools .btn.btn-default{width:44px;padding:0!important}

/* ---------- tabel admin -> kartu, 2 kotak per baris ---------- */
.box-body.table-responsive,.table-responsive{border:0!important;overflow:visible!important;background:transparent!important}
.table-responsive:has(.table.k-cards){padding:14px!important}
.table.k-cards,.table.k-cards>tbody{display:block;width:100%;border:0!important;background:transparent!important}
.table.k-cards>thead{display:none}
.table.k-cards>tbody{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:12px}
.table.k-cards>tbody>tr{display:flex;flex-direction:column;gap:9px;min-width:0;padding:14px;border-radius:var(--k5-r);border:1px solid var(--k-line)!important;background:rgba(255,255,255,.04)!important;transition:transform .25s,border-color .25s,box-shadow .25s}
.table.k-cards>tbody>tr:hover{transform:translateY(-2px);border-color:color-mix(in srgb,var(--k-a) 55%,transparent)!important;box-shadow:0 16px 36px -20px var(--k-a)}
.table.k-cards>tbody>tr>td{display:block;min-width:0;padding:0!important;border:0!important;background:transparent!important;font-size:13px;line-height:1.45;overflow-wrap:anywhere;word-break:break-word}
.table.k-cards>tbody>tr>td::before{content:attr(data-l);display:block;margin-bottom:2px;font-size:10px;font-weight:800;letter-spacing:.14em;text-transform:uppercase;color:var(--k-muted)}
.table.k-cards>tbody>tr>td[data-l=""]::before,.table.k-cards>tbody>tr>td.k-t::before{display:none}
.table.k-cards>tbody>tr>td.k-t{order:-1;font-size:15px;font-weight:800}
.table.k-cards>tbody>tr>td.k-t a{color:var(--k-a)!important}
.table.k-cards>tbody>tr>td[data-l=""]{order:9;display:flex;flex-wrap:wrap;align-items:center;gap:6px}
.table.k-cards>tbody>tr>td:empty{display:none}
.table.k-cards code{display:inline-block;max-width:100%;white-space:normal;word-break:break-all;font-size:11px;padding:3px 7px}
@media (max-width:340px){.table.k-cards>tbody{grid-template-columns:1fr}}

/* ---------- menu hamburger berikon ---------- */
#k-menu a svg,#k-menu button svg{width:18px;height:18px;flex:none;fill:none;stroke:currentColor;stroke-width:1.9;stroke-linecap:round;stroke-linejoin:round;color:var(--k-a)}
#k-menu .k-out svg{color:#fb7185}

/* ---------- sidebar client: buang item kosong ("°") ---------- */
#k-side .k-item:has(>span:empty){display:none!important}

/* ---------- hamburger kiri & kanan seimbang (HP, halaman admin) ---------- */
@media (max-width:767px){
  .main-header .logo{height:68px!important;line-height:68px!important;padding:0 68px!important;text-align:center}
  .main-header .navbar{height:0!important;min-height:0!important;margin:0!important;padding:0!important;border:0!important;background:transparent!important}
  .main-header .sidebar-toggle{position:fixed!important;top:12px;left:12px;z-index:9995;float:none!important;width:44px;height:44px;padding:0!important;display:grid!important;place-items:center;font-size:0;border-radius:14px;border:1px solid var(--k-line);background:var(--k-panel2)!important;backdrop-filter:blur(16px);-webkit-backdrop-filter:blur(16px);transition:transform .25s,border-color .25s}
  .main-header .sidebar-toggle:hover{border-color:var(--k-a);transform:scale(1.06)}
  .main-header .sidebar-toggle:before{content:"";display:block;width:18px;height:14px;font-family:inherit;background:linear-gradient(var(--k-text),var(--k-text)) 0 0/100% 2px no-repeat,linear-gradient(var(--k-text),var(--k-text)) 0 50%/100% 2px no-repeat,linear-gradient(var(--k-text),var(--k-text)) 0 100%/100% 2px no-repeat}
  .fixed .content-wrapper,.fixed .right-side,.fixed .main-sidebar{padding-top:68px!important}
}

/* ---------- tile Ping (console server) ---------- */
.k-sig{display:inline-flex;align-items:flex-end;gap:2px;height:16px;margin-right:8px;vertical-align:-2px}
.k-sig i{display:block;width:3px;border-radius:2px;background:currentColor;opacity:.22}
.k-sig i:nth-child(1){height:5px}.k-sig i:nth-child(2){height:8px}.k-sig i:nth-child(3){height:11px}.k-sig i:nth-child(4){height:15px}
.k-sig[data-s="1"] i:nth-child(-n+1),.k-sig[data-s="2"] i:nth-child(-n+2),.k-sig[data-s="3"] i:nth-child(-n+3),.k-sig[data-s="4"] i{opacity:1}

/* ---------- penyelarasan umum ---------- */
.btn,.form-control{border-radius:14px!important}
.box,.small-box,.info-box,.nav-tabs-custom{border-radius:20px!important}
.content-header>h1>small{display:block;margin-top:6px}
KZ_EOF_CSS

# ------------------------------ kronos-v5.js --------------------------
cat > "$T/kronos-v5.js" <<'KZ_EOF_JS'
/* Kronos v5: menu berikon, kartu tabel, tile ping */
(function () {
  'use strict';
  var $ = function (s, r) { return (r || document).querySelector(s); };
  function svg(p) { return '<svg viewBox="0 0 24 24">' + p + '</svg>'; }
  var IC = {
    server: '<path d="M12 3l9 5-9 5-9-5zM3 12l9 5 9-5M3 16l9 5 9-5"/>',
    user: '<circle cx="12" cy="8" r="4"/><path d="M4 21a8 8 0 0 1 16 0"/>',
    shield: '<path d="M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z"/>',
    out: '<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4M16 17l5-5-5-5M21 12H9"/>'
  };

  /* 1) dropdown hamburger: hapus "Tema Kronos", tambah ikon */
  function menu() {
    var m = $('#k-menu'); if (!m || m.dataset.k5) return; m.dataset.k5 = '1';
    [].forEach.call(m.querySelectorAll('a'), function (a) {
      var h = a.getAttribute('href') || '';
      if (h === '/admin/kronos') { a.remove(); return; }
      a.insertAdjacentHTML('afterbegin', svg(h === '/' ? IC.server : /^\/account/.test(h) ? IC.user : IC.shield));
    });
    var o = m.querySelector('.k-out'); if (o) o.insertAdjacentHTML('afterbegin', svg(IC.out));
  }

  /* 2) tabel daftar admin -> kartu (2 kolom, teks panjang turun ke bawah) */
  function cards() {
    [].forEach.call(document.querySelectorAll('.box .table.table-hover'), function (t) {
      if (t.dataset.k5) return;
      var tb = t.tBodies[0];
      if (!tb || !tb.rows.length) return;
      if (t.querySelector('tbody input:not([type=hidden]),tbody select,tbody textarea')) return; /* tabel yang bisa diedit: biarkan */
      t.dataset.k5 = '1'; t.classList.add('k-cards');
      var hs = [].map.call(t.querySelectorAll('thead th'), function (h) { return h.textContent.trim(); });
      [].forEach.call(tb.rows, function (r) {
        var tds = r.cells; if (tds.length < 2) return; /* baris "tidak ada data" */
        var title = null;
        [].forEach.call(tds, function (c, i) {
          c.setAttribute('data-l', hs[i] || '');
          if (!title && hs[i] && c.querySelector('a')) title = c;
        });
        (title || tds[0]).classList.add('k-t');
      });
    });
  }

  /* 3) tile Ping di console server */
  var ping = { ms: null, ok: true };
  function measure() {
    var t0 = performance.now();
    fetch('/themes/kronos/ping.txt?' + Date.now(), { method: 'HEAD', cache: 'no-store', credentials: 'omit' })
      .then(function () {
        var v = Math.max(1, Math.round(performance.now() - t0));
        ping.ms = ping.ms == null ? v : Math.round(ping.ms * 0.6 + v * 0.4); ping.ok = true; paint();
      }).catch(function () { ping.ok = false; paint(); });
  }
  function findTile() {
    var c = $('#k-ping'); if (c) return c;
    if (!/^\/server\//.test(location.pathname)) return null;
    var els = document.querySelectorAll('#app p,#app span,#app div'), ttl = null;
    for (var i = 0; i < els.length; i++) {
      if (!els[i].children.length && els[i].textContent.trim() === 'Network (Outbound)') { ttl = els[i]; break; }
    }
    if (!ttl) return null;
    var tile = ttl;
    while (tile.parentElement && tile.parentElement.children.length < 4) tile = tile.parentElement;
    if (!tile.parentElement) return null;
    c = tile.cloneNode(true); c.id = 'k-ping';
    var title = null, all = c.querySelectorAll('*');
    for (var j = 0; j < all.length; j++) { if (!all[j].children.length && all[j].textContent.trim() === 'Network (Outbound)') { title = all[j]; break; } }
    if (!title) return null;
    title.textContent = 'Ping (sinyal kamu)';
    c._v = title.nextElementSibling || title.parentElement.lastElementChild;
    var ic = c.querySelector('svg'); if (ic) ic.remove();
    tile.after(c);
    return c;
  }
  function paint() {
    var c = findTile(); if (!c || !c._v) return;
    var lv, col, txt;
    if (!ping.ok || ping.ms == null) { lv = 0; col = '#64748b'; txt = ping.ok ? '...' : 'Offline'; }
    else {
      lv = ping.ms < 50 ? 4 : ping.ms < 100 ? 3 : ping.ms < 200 ? 2 : 1;
      col = lv >= 3 ? '#34d399' : lv === 2 ? '#fbbf24' : '#fb7185'; txt = ping.ms + ' ms';
    }
    c._v.innerHTML = '<span class="k-sig" data-s="' + lv + '" style="color:' + col + '"><i></i><i></i><i></i><i></i></span>' + txt;
  }

  var tmr;
  function run() { menu(); cards(); paint(); }
  function init() {
    run(); measure(); setInterval(measure, 3000);
    new MutationObserver(function () { clearTimeout(tmr); tmr = setTimeout(run, 120); })
      .observe(document.body, { childList: true, subtree: true });
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init); else init();
})();
KZ_EOF_JS

# ------------------------------ sambungkan ke head --------------------
S1="$(cat <<'EOS'
<link rel="stylesheet" href="/themes/kronos/kronos-v5.css?v={{ @filemtime(public_path('themes/kronos/kronos-v5.css')) }}">
<script src="/themes/kronos/frame.js?v={{ @filemtime(public_path('themes/kronos/frame.js')) }}"></script>
EOS
)"
S2="$(cat <<'EOS'
<script src="/themes/kronos/kronos-v5.js?v={{ @filemtime(public_path('themes/kronos/kronos-v5.js')) }}" defer></script>
EOS
)"
if ! grep -q 'kronos/frame.js' "$H"; then
  S1="$S1" perl -0777 -i -pe 's#(<script src="/themes/kronos/kronos\.js)#$ENV{S1}\n$1#' "$H"
  S2="$S2" perl -0777 -i -pe 's#(<script src="/themes/kronos/kronos\.js[^\n]*\n)#$1$ENV{S2}\n#' "$H"
fi
grep -q 'kronos/frame.js' "$H" && grep -q 'kronos-v5.js' "$H" || { echo "Gagal menyisipkan ke $H"; exit 1; }

chown -R "$OWNER" "$T" resources/views/kronos 2>/dev/null || true
chmod 644 "$T"/frame.js "$T"/shell.html "$T"/shell.js "$T"/kronos-v5.css "$T"/kronos-v5.js "$T"/ping.txt

atur_frame DENY SAMEORIGIN
frame_panel DENY SAMEORIGIN
segarkan
sleep 2
cek_frame
ok "Kronos v5 aktif. Muat ulang panel (tutup tab lalu buka lagi)."
KZ_BLOCK_INSTALL

cp "$F" "$F.asli"
DEFS="$D" INST="$I" UNI="$U" perl -0777 -i -pe '
  sub rd { local $/; open my $h, "<", $_[0] or die; my $s = <$h>; close $h; return $s; }
  my $d = rd($ENV{DEFS}); my $i = rd($ENV{INST}); my $u = rd($ENV{UNI});
  s/(\ncd "\$PTERO"\n)/$1$d/;
  s/(\n  say "Uninstall Kronos\.\.\."\n)/$1$u/;
  s/(\n# -* PERMISSION & CACHE -*\n)/\n$i$1/;
' "$F"
rm -f "$D" "$I" "$U"
grep -q 'KRONOS_V5_DEFS' "$F" && grep -q 'KRONOS_V5_INSTALL' "$F" && grep -q 'Kronos v5: kembalikan' "$F" || { cp "$F.asli" "$F"; echo "Gagal menyisipkan, file dikembalikan."; exit 1; }
bash -n "$F" || { cp "$F.asli" "$F"; echo "Syntax error setelah gabung, file dikembalikan."; exit 1; }
echo "Berhasil: $F sudah berisi Kronos v5 (asli: $F.asli)."
echo "Pasang sekarang:  bash $F"
