#!/usr/bin/env bash
# Update v5. Jalankan setelah thema-update2.sh: bash update5.sh
set -e

cd "${PANEL_DIR:-/var/www/pterodactyl}"
T=public/themes/liquid
V=resources/views/liquid
C=app/Http/Controllers/Admin/LiquidThemeController.php

[ "$(id -u)" = 0 ] || { echo "Jalankan sebagai root"; exit 1; }
[ -f "$T/liquid4.js" ] || { echo "Pasang thema-update2.sh dulu"; exit 1; }

B="storage/liquid-backup-v5-$(date +%s)"
mkdir -p "$B"
for p in "$T/liquid3.js" "$V" "$C"; do
  [ -e "$p" ] && cp -r "$p" "$B/"
done

# judul login yang bisa diedit
if [ -f "$C" ]; then
  if ! grep -q "'title'" "$C"; then
    sed -i "s/'enabled' => true, 'color' => 'aurora'/'enabled' => true, 'title' => \"WELCOME TO\\nPTERODACTYL\\nKRUZZYCPANEL\", 'color' => 'aurora'/" "$C"
    sed -i "/\\$s\['color'\] = \\$r->input('color');/a\    \\$s['title'] = mb_substr(trim((string) \\$r->input('title')), 0, 120) ?: \\$s['title'];" "$C"
  fi
fi

if [ -f "$V/admin.blade.php" ]; then
  grep -q 'name="title"' "$V/admin.blade.php" || sed -i '\#box-title">Warna<#i\<div class="box lq-wide"><div class="box-header"><h3 class="box-title">Teks halaman login</h3></div><div class="box-body"><textarea name="title" rows="3" maxlength="120" class="form-control">{{ $s["title"] }}</textarea><p class="text-muted">Satu baris teks untuk satu baris tampilan.</p></div></div>' "$V/admin.blade.php"
fi

# status jadi dropdown
if [ -f "$T/liquid3.js" ]; then
  sed -i "/box\.innerHTML = /c\    box.innerHTML = '<details><summary>STATUS</summary><nav><button type=\"button\">Data VPS</button><button type=\"button\">Data Panel</button></nav><div class=\"in\" hidden>Memuat...</div><div class=\"in\" hidden>Memuat...</div></details>';" "$T/liquid3.js"
  sed -i "s/querySelector('\.in:not(\[hidden\])')/querySelector('details[open] .in:not([hidden])')/" "$T/liquid3.js"
fi

mkdir -p "$T" "$V"

cat > "$T/liquid5.js" <<'JS'
(() => {
  const el = (tag, cls, html = '') => Object.assign(document.createElement(tag), { className: cls, innerHTML: html });
  const login = () => {
    if (!location.pathname.startsWith('/auth/login')) return;
    const form = document.querySelector('#app form');
    const img = form && form.querySelector('img');
    if (!img || form.querySelector('.lq-welcome')) return;
    const title = el('div', 'lq-welcome');
    (window.LQ.title || '').split(/\r?\n/).forEach(line => title.appendChild(el('span', '')).textContent = line);
    img.parentElement.before(title);
    img.parentElement.style.display = 'none';
    const head = form.parentElement.querySelector('h2');
    if (head) head.style.display = 'none';
    // teks ini wajib ada kalau lencana reCAPTCHA disembunyikan
    form.appendChild(el('p', 'lq-legal', 'Dilindungi reCAPTCHA. Berlaku <a href="https://policies.google.com/privacy">Kebijakan Privasi</a> dan <a href="https://policies.google.com/terms">Persyaratan</a> Google.'));
  };
  new MutationObserver(login).observe(document.body, { childList: true, subtree: true });
  login();

  // indikator proses lalu berhasil
  const pill = el('div', '');
  pill.id = 'lq-proses';
  let timer;
  const show = (text, ms) => {
    pill.textContent = text;
    document.body.appendChild(pill);
    clearTimeout(timer);
    timer = setTimeout(() => pill.remove(), ms);
  };
  document.addEventListener('submit', () => {
    if (location.pathname.startsWith('/auth/login')) show('Memproses...', 15000);
  }, true);
  const open = XMLHttpRequest.prototype.open;
  XMLHttpRequest.prototype.open = function (method, url, ...rest) {
    if (String(url).endsWith('/auth/login') && String(method).toUpperCase() === 'POST') {
      this.addEventListener('loadend', () => {
        let ok = false;
        try { ok = this.status === 200 && JSON.parse(this.responseText).data.complete; } catch (e) {}
        if (ok) show('Berhasil masuk', 4000);
        else pill.remove();
      });
    }
    return open.call(this, method, url, ...rest);
  };
})();
JS

cat > "$T/liquid5.css" <<'CSS'
#lq-bg{pointer-events:none}
.grecaptcha-badge{visibility:hidden!important}
.lq-welcome{display:flex;flex-direction:column;justify-content:center;text-align:center;gap:4px;margin:0 16px 24px 0;color:#fff;font-size:17px;letter-spacing:4px}
.lq-welcome span:nth-child(2){font-size:30px;font-weight:700;letter-spacing:2px}
.lq-welcome span:nth-child(3){font-size:24px;font-weight:700;color:var(--a)}
.lq-legal{text-align:center;font-size:11px;margin-top:12px;color:#c3cbe6}
.lq-legal a{color:var(--a)}
#lq-proses{position:fixed;left:50%;bottom:90px;transform:translateX(-50%);z-index:9999;pointer-events:none;padding:12px 24px;border-radius:30px;background:linear-gradient(135deg,var(--a),var(--b));color:#0b1020;font-weight:700}
/* Status dropdown */
#lq-stats{width:calc(100% - 30px)!important;padding:0!important;border-radius:16px!important}
#lq-stats summary{display:flex!important;justify-content:space-between;align-items:center;padding:14px 18px;font-weight:700}
#lq-stats summary::after{content:"▾";transition:transform .2s}
#lq-stats details[open] summary::after{transform:rotate(180deg)}
#lq-stats nav{display:block!important;padding:0 10px 10px}
#lq-stats nav button{display:block;width:100%;text-align:left;margin-top:6px}
#lq-stats .in{padding:0 18px 16px!important}
/* Navbar tanpa cahaya */
#app div:has(>div>#logo){background:rgba(14,18,36,.8)!important;border-bottom:1px solid var(--l)!important}
#app div:has(>div>#logo) svg,#logo a{filter:none!important;text-shadow:none!important}
/* Ikon baru */
#app svg[data-icon="search"],#app svg[data-icon="layer-group"],#app svg[data-icon="cogs"],#app svg[data-icon="sign-out-alt"]{width:21px!important;height:21px;background:currentColor;-webkit-mask:var(--i) center/contain no-repeat;mask:var(--i) center/contain no-repeat}
#app svg[data-icon="search"] path,#app svg[data-icon="layer-group"] path,#app svg[data-icon="cogs"] path,#app svg[data-icon="sign-out-alt"] path{display:none}
svg[data-icon="search"]{--i:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='black' stroke-width='2.4' stroke-linecap='round'%3E%3Ccircle cx='10' cy='10' r='7'/%3E%3Cpath d='M15.5 15.5L21 21'/%3E%3C/svg%3E")}
svg[data-icon="layer-group"]{--i:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='black' stroke-width='2' stroke-linecap='round'%3E%3Crect x='3' y='3' width='18' height='7' rx='2'/%3E%3Crect x='3' y='14' width='18' height='7' rx='2'/%3E%3Cpath d='M7 6.5h.1M7 17.5h.1'/%3E%3C/svg%3E")}
svg[data-icon="cogs"]{--i:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='black' stroke-width='2.2' stroke-linecap='round'%3E%3Cpath d='M4 7h9M19 7h1M4 17h1M11 17h9'/%3E%3Ccircle cx='16' cy='7' r='2.5'/%3E%3Ccircle cx='8' cy='17' r='2.5'/%3E%3C/svg%3E")}
svg[data-icon="sign-out-alt"]{--i:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='black' stroke-width='2.2' stroke-linecap='round' stroke-linejoin='round'%3E%3Cpath d='M12 3v9M7 6a8 8 0 1 0 10 0'/%3E%3C/svg%3E")}
CSS

if [ -f "$V/inject.blade.php" ]; then
  grep -q 'liquid5' "$V/inject.blade.php" || sed -i '/liquid4\.js/a <link rel="stylesheet" href="/themes/liquid/liquid5.css">\n<script defer src="/themes/liquid/liquid5.js"></script>' "$V/inject.blade.php"
  sed -i 's/liquid3\.js?v=4/liquid3.js?v=5/' "$V/inject.blade.php"
fi

for target in "$T" "$V" "$C"; do
  [ -e "$target" ] && chown -R "$(stat -c '%U:%G' storage)" "$target"
done

php artisan view:clear
echo "Selesai. Bersihkan cache browser. Backup: $B"
