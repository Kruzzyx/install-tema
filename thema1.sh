#!/usr/bin/env bash
# Update v4. Jalankan setelah thema-update.sh: bash thema-update2.sh
set -e
cd "${PANEL_DIR:-/var/www/pterodactyl}"
T=public/themes/liquid
V=resources/views/liquid
[ "$(id -u)" = 0 ] || { echo "Jalankan sebagai root"; exit 1; }
[ -f $T/liquid3.js ] || { echo "Pasang thema-update.sh dulu"; exit 1; }
B="storage/liquid-backup-v4-$(date +%s)"; mkdir -p "$B"; cp -r $T/liquid3.js $V "$B/"

# 1. satu kotak STATUS dengan 2 tombol
sed -i "/box\.innerHTML = /c\\  box.innerHTML = '<h3>STATUS</h3><nav><button type=\"button\">Data VPS</button><button type=\"button\">Data Panel</button></nav><div class=\"in\" hidden>Memuat...</div><div class=\"in\" hidden>Memuat...</div>';" $T/liquid3.js
sed -i "/box\.addEventListener('toggle'/c\\  box.onclick = e => { const t = [...box.querySelectorAll('nav button')], i = t.indexOf(e.target); if (i < 0) return; [vps, srv].forEach((p, n) => { p.hidden = n !== i || !p.hidden; t[n].setAttribute('aria-expanded', !p.hidden); }); load(); };" $T/liquid3.js
sed -i "s/box\.querySelector('\[open\]')/box.querySelector('.in:not([hidden])')/" $T/liquid3.js

# 2. ganti alert bawaan Chrome
sed -i 's/onclick="return confirm([^"]*)"/data-ask="Background dan musik akan dihapus, lalu panel memakai tema bawaan."/' $V/admin.blade.php

cat > $T/liquid4.js <<'JS'
(() => {
  document.addEventListener('click', e => {
    const btn = e.target.closest('[data-ask]');
    if (!btn) return;
    e.preventDefault();
    const d = document.createElement('dialog');
    d.id = 'lq-ask';
    d.innerHTML = '<h3>Pakai tema bawaan?</h3><p></p><div><button type="button">Batal</button><button type="button">Ya, hapus tema</button></div>';
    d.querySelector('p').textContent = btn.dataset.ask;
    const [no, yes] = d.querySelectorAll('button');
    no.onclick = () => d.close();
    yes.onclick = () => { d.close(); btn.form.requestSubmit(btn); };
    d.onclose = () => d.remove();
    document.body.appendChild(d);
    d.showModal();
  });
})();
JS

cat > $T/liquid4.css <<'CSS'
/* 3. warna lebih hidup */
#lq-bg{filter:brightness(.72) saturate(1.35)}
.box,#lq-stats{background:linear-gradient(150deg,color-mix(in srgb,var(--a) 20%,transparent),rgba(14,18,36,.5) 45%,color-mix(in srgb,var(--b) 26%,transparent))!important;border-color:color-mix(in srgb,var(--a) 45%,transparent)!important}
.box-title,.content-header>h1{font-weight:700}

/* Navbar client dan admin */
#app div:has(>div>#logo),.main-header .navbar,.main-header .logo{background:linear-gradient(100deg,color-mix(in srgb,var(--a) 28%,#0c1024),color-mix(in srgb,var(--b) 40%,#0c1024))!important}
#app div:has(>div>#logo),.main-header .navbar{border-bottom:2px solid var(--a)}
#app div:has(>div>#logo) svg,.main-header .navbar i{color:#fff!important;filter:drop-shadow(0 0 6px var(--a))}
#logo a{background:none!important;color:#fff!important;text-shadow:0 0 14px var(--a)}

/* Status */
#lq-stats{display:block!important;border:1px solid;border-radius:22px;padding:16px;backdrop-filter:blur(18px)}
#lq-stats h3{margin:0 0 12px;text-align:center;font-size:18px;font-weight:700;letter-spacing:3px}
#lq-stats nav{display:grid;grid-template-columns:1fr 1fr;gap:10px}
#lq-stats nav button{padding:12px;border-radius:14px;border:1px solid var(--l);background:rgba(255,255,255,.08);color:#fff;font-weight:600}
#lq-stats nav button[aria-expanded=true]{background:linear-gradient(135deg,var(--a),var(--b));color:#0b1020}
#lq-stats .in{padding:8px 2px 0}
#lq-stats .in[hidden]{display:none}

/* Posisi warna dan baris bawah (hilangkan kotak kosong dari Bootstrap) */
.lq-colors::before,.lq-colors::after,.lq-bento .box-body::before,.lq-bento .box-body::after{display:none!important}
.lq-bento .lq-wide:last-child .box-body{display:grid!important;grid-template-columns:1fr 1fr;gap:12px;padding:12px}
.lq-bento .lq-switch{grid-column:1/-1;display:flex;align-items:center;gap:12px;margin:0;padding:14px;border-radius:14px;background:rgba(0,0,0,.25)}
.lq-bento .lq-switch i{order:2;flex:0 0 46px;margin:0 0 0 auto}
.lq-bento .lq-wide:last-child .btn{width:100%;height:46px;margin:0}

/* Alert */
#lq-ask{width:min(90vw,380px);padding:22px;border:1px solid var(--a);border-radius:22px;background:linear-gradient(150deg,color-mix(in srgb,var(--b) 35%,#12162e),#12162e);color:#fff;text-align:center;box-shadow:0 0 40px color-mix(in srgb,var(--a) 45%,transparent)}
#lq-ask::backdrop{background:rgba(5,7,18,.7);backdrop-filter:blur(6px)}
#lq-ask h3{margin:0 0 10px;font-weight:700;color:#fff!important}
#lq-ask div{display:grid;grid-template-columns:1fr 1fr;gap:10px;margin-top:18px}
#lq-ask button{padding:11px;border-radius:12px;border:1px solid var(--l);background:transparent;color:#fff;font-weight:600}
#lq-ask button:last-child{border:0;background:linear-gradient(135deg,var(--a),var(--b));color:#0b1020}
CSS

grep -q 'liquid4' $V/inject.blade.php || sed -i '/liquid3\.js/a <link rel="stylesheet" href="/themes/liquid/liquid4.css">\n<script defer src="/themes/liquid/liquid4.js"></script>' $V/inject.blade.php
sed -i 's/liquid3\.js?v=3/liquid3.js?v=4/' $V/inject.blade.php

chown -R "$(stat -c '%U:%G' storage)" $T $V
php artisan view:clear
echo "Selesai. Tekan Ctrl+F5 atau bersihkan cache browser HP. Backup: $B"
