#!/usr/bin/env bash
# Update v5. Jalankan setelah thema-update2.sh: bash thema-update3.sh
set -e
cd "${PANEL_DIR:-/var/www/pterodactyl}"
T=public/themes/liquid
V=resources/views/liquid
[ "$(id -u)" = 0 ] || { echo "Jalankan sebagai root"; exit 1; }
[ -f $T/liquid4.js ] || { echo "Pasang thema-update2.sh dulu"; exit 1; }
B="storage/liquid-backup-v5-$(date +%s)"; mkdir -p "$B"; cp -r $T $V routes/admin.php "$B/"

# 1. teks login (bisa diedit di admin > tema)
[ -f $T/login.json ] || printf '{"text":"WELCOME TO\\nPTERODACTYL\\nKRUZZYCPANEL"}' > $T/login.json

grep -q 'liquid-login' routes/admin.php || cat >> routes/admin.php <<'PHP'

Route::post('/liquid-login', function (\Illuminate\Http\Request $r) {
    file_put_contents(public_path('themes/liquid/login.json'), json_encode(['text' => mb_substr(trim((string) $r->input('login_text')), 0, 200)], JSON_UNESCAPED_UNICODE));
    return back();
})->name('admin.liquid.login');
PHP

cat > "$B/box.blade" <<'HTML'
@php $lqText = json_decode((string) @file_get_contents(public_path('themes/liquid/login.json')), true)['text'] ?? "WELCOME TO\nPTERODACTYL\nKRUZZYCPANEL"; @endphp
<div class="row"><div class="col-xs-12"><div class="box">
  <div class="box-header with-border"><h3 class="box-title">Teks Halaman Login</h3></div>
  <form method="POST" action="/admin/liquid-login">@csrf
    <div class="box-body">
      <textarea name="login_text" class="form-control" rows="3" maxlength="200">{{ $lqText }}</textarea>
      <p class="text-muted" style="margin:8px 0 0">Satu baris = satu teks. Baris 1 kecil, baris berikutnya besar.</p>
    </div>
    <div class="box-footer"><button class="btn btn-primary" type="submit">Simpan</button></div>
  </form>
</div></div></div>
HTML
grep -q 'liquid-login' $V/admin.blade.php || BOX="$B/box.blade" perl -0777 -pi -e 'open F,"<",$ENV{BOX}; local $/; $b=<F>; s/(.*)\@endsection/$1$b\@endsection/s' $V/admin.blade.php

cat > $T/liquid5.js <<'JS'
(() => {
  // Ganti ikon navbar di sini (stroke 24x24). Kunci = data-icon bawaan FontAwesome.
  const P = d => `<svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">${d}</svg>`;
  const ICONS = {
    'search': P('<circle cx="11" cy="11" r="7"/><path d="m21 21-4.3-4.3"/>'),
    'layer-group': P('<rect x="3" y="4" width="18" height="6" rx="2"/><rect x="3" y="14" width="18" height="6" rx="2"/><path d="M7 7h.01M7 17h.01"/>'),
    'cogs': P('<circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M4.9 4.9l2.1 2.1M17 17l2.1 2.1M2 12h3M19 12h3M4.9 19.1 7 17M17 7l2.1-2.1"/>'),
    'sign-out-alt': P('<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4M16 17l5-5-5-5M21 12H9"/>')
  };
  let text = 'WELCOME TO\nPTERODACTYL\nKRUZZYCPANEL', st = '', seen = false;

  const icons = () => document.querySelectorAll('#app div:has(>div>#logo) svg[data-icon]').forEach(s => {
    const h = ICONS[s.getAttribute('data-icon')];
    if (!h) return;
    s.insertAdjacentHTML('afterend', h);
    s.remove();
  });

  const login = () => {
    if (!location.pathname.startsWith('/auth/login')) return;
    const img = document.querySelector('form img');
    if (img && !document.querySelector('.lq-welcome')) {
      const w = document.createElement('div');
      w.className = 'lq-welcome';
      text.split('\n').forEach(l => { const s = document.createElement('span'); s.textContent = l.trim(); w.append(s); });
      img.style.display = 'none';
      img.parentElement.prepend(w);
    }
    const b = document.querySelector('form button[type=submit]');
    if (!b || st !== 'proses') return;
    if (b.disabled) { seen = true; return; }
    if (!seen) return;
    seen = false;
    setTimeout(() => {
      const bad = document.querySelector('form [class*=MessageBox], form [role=alert], form input[name=code]');
      st = bad ? '' : 'ok';
      bad ? b.removeAttribute('data-lq') : b.dataset.lq = 'ok';
    }, 500);
  };

  const start = () => { st = 'proses'; seen = false; const b = document.querySelector('form button[type=submit]'); if (b) b.dataset.lq = 'proses'; };
  document.addEventListener('click', e => { if (e.target.closest('form button[type=submit]') && location.pathname.startsWith('/auth/login')) start(); });
  document.addEventListener('submit', () => { if (location.pathname.startsWith('/auth/login') && st !== 'proses') start(); }, true);

  // STATUS dropdown
  document.addEventListener('click', e => { const h = e.target.closest('#lq-stats h3'); if (h) h.parentElement.classList.toggle('open'); });

  let q = 0;
  const run = () => { cancelAnimationFrame(q); q = requestAnimationFrame(() => { icons(); login(); }); };
  fetch('/themes/liquid/login.json?' + Date.now()).then(r => r.json()).then(j => { if (j.text) text = j.text; }).catch(() => {}).finally(() => {
    new MutationObserver(run).observe(document.body, { childList: true, subtree: true });
    run();
  });
})();
JS

cat > $T/liquid5.css <<'CSS'
/* reCAPTCHA disembunyikan */
.grecaptcha-badge{visibility:hidden!important}

/* Teks pengganti gambar login */
.lq-welcome{display:flex;flex-direction:column;align-items:center;text-align:center;width:100%;padding:6px 0 12px}
.lq-welcome span{font-size:clamp(22px,8vw,32px);font-weight:800;line-height:1.15;background:linear-gradient(135deg,var(--a),var(--b));-webkit-background-clip:text;background-clip:text;color:transparent}
.lq-welcome span:first-child{font-size:13px;letter-spacing:6px;background:none;color:#fff;opacity:.8}

/* Tombol login: LOGIN -> PROSES -> BERHASIL MASUK */
form button[type=submit][data-lq]{font-size:0!important}
form button[type=submit][data-lq]>*{display:none!important}
form button[type=submit][data-lq]::after{font-size:14px;font-weight:700;letter-spacing:1px}
form button[type=submit][data-lq=proses]::after{content:'PROSES...'}
form button[type=submit][data-lq=ok]::after{content:'BERHASIL MASUK'}

/* STATUS dropdown */
#lq-stats{padding:0!important;overflow:hidden;border-radius:18px}
#lq-stats h3{margin:0;padding:14px 18px;display:flex;justify-content:space-between;align-items:center;text-align:left;font-size:15px;letter-spacing:2px;cursor:pointer}
#lq-stats h3::after{content:'';width:8px;height:8px;border:solid currentColor;border-width:0 2px 2px 0;transform:rotate(45deg);transition:transform .2s}
#lq-stats.open h3::after{transform:rotate(-135deg)}
#lq-stats:not(.open) :is(nav,.in){display:none!important}
#lq-stats.open nav{grid-template-columns:1fr;padding:0 12px 6px}
#lq-stats .in{padding:6px 18px 14px}

/* Navbar: tanpa cahaya, hanya ikon */
#app div:has(>div>#logo),.main-header .navbar,.main-header .logo{background:rgba(10,13,28,.92)!important;border-bottom:1px solid rgba(255,255,255,.12)!important}
#app div:has(>div>#logo) a,.main-header .navbar a{background:none!important;box-shadow:none!important;text-shadow:none!important}
#app div:has(>div>#logo) svg,.main-header .navbar i,#logo a{filter:none!important;text-shadow:none!important}
#app div:has(>div>#logo) a.active svg{color:var(--a)!important}
CSS

grep -q 'liquid5' $V/inject.blade.php || sed -i '/liquid4\.js/a <link rel="stylesheet" href="/themes/liquid/liquid5.css?v=5">\n<script defer src="/themes/liquid/liquid5.js?v=5"></script>' $V/inject.blade.php

chown -R "$(stat -c '%U:%G' storage)" $T $V routes/admin.php
php artisan view:clear
echo "Selesai. Ctrl+F5 / bersihkan cache browser. Backup: $B"
