#!/usr/bin/env bash
# =====================================================================
#  thema.sh - Tema Claymorphism untuk Pterodactyl Panel 1.x
#  Pasang   : sudo bash thema.sh
#  Copot    : sudo bash thema.sh uninstall
#  Lokasi panel lain: sudo PTERO_DIR=/path/panel bash thema.sh
# =====================================================================
set -euo pipefail

PANEL="${PTERO_DIR:-/var/www/pterodactyl}"
MODE="${1:-install}"
ASSET="$PANEL/public/themes/clay"

info() { printf '\033[1;36m[clay]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[!]\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31m[x]\033[0m %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "Jalankan sebagai root: sudo bash thema.sh"
[ -f "$PANEL/artisan" ] || die "Panel tidak ditemukan di $PANEL (pakai PTERO_DIR=...)"
command -v php >/dev/null || die "PHP tidak ditemukan"
case "$MODE" in install|uninstall) ;; *) die "Perintah: install | uninstall" ;; esac

VER="$(grep -oP "'version'\s*=>\s*'\K[^']+" "$PANEL/config/app.php" || echo '?')"
info "Panel: $PANEL (versi $VER)"
case "$VER" in 2.*) die "Tema ini untuk Panel 1.x. Versi 2.x belum didukung." ;; esac

OWNER="$(stat -c '%U:%G' "$PANEL/storage")"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

clear_cache() {
    cd "$PANEL"
    php artisan view:clear >/dev/null || warn "view:clear gagal"
    php artisan route:clear >/dev/null || warn "route:clear gagal"
    chown -R "$OWNER" "$PANEL/storage" "$PANEL/bootstrap/cache"
}

cat > "$TMP/patch.php" <<'__CLAY_PATCH__'
<?php
// php patch.php <panel_dir> <install|remove> [--check]
[$panel, $mode] = [$argv[1], $argv[2]];
$check = in_array('--check', $argv, true);
$files = [
    'wrapper' => "$panel/resources/views/templates/wrapper.blade.php",
    'admin' => "$panel/resources/views/layouts/admin.blade.php",
    'routes' => "$panel/routes/admin.php",
];
$out = [];
foreach ($files as $key => $path) {
    $src = @file_get_contents($path);
    if ($src === false) {
        fwrite(STDERR, "File tidak ditemukan: $path\n");
        exit(1);
    }
    // bersihkan pemasangan lama
    $src = preg_replace('~[ \t]*\{\{-- clay:start --\}\}.*?\{\{-- clay:end --\}\}\r?\n~s', '', $src);
    $src = preg_replace('~\r?\n// clay:start.*?// clay:end\r?\n~s', '', $src);
    if ($mode === 'install') {
        $head = "        {{-- clay:start --}}\n        @include('partials.clay.head')\n        {{-- clay:end --}}\n";
        if ($key !== 'routes') {
            $pos = strpos($src, '</head>');
            if ($pos === false) {
                fwrite(STDERR, "Tag </head> tidak ada di $path\n");
                exit(1);
            }
            $pos = strrpos(substr($src, 0, $pos), "\n") + 1;
            $src = substr_replace($src, $head, $pos, 0);
        }
        if ($key === 'admin') {
            $menu = <<<'BLADE'
                        {{-- clay:start --}}
                        <li class="{{ ! starts_with(Route::currentRouteName(), 'admin.clay') ?: 'active' }}">
                            <a href="{{ route('admin.clay') }}">
                                <i class="fa fa-paint-brush"></i> <span>Thema</span>
                            </a>
                        </li>
                        {{-- clay:end --}}

BLADE;
            if (preg_match('~^[ \t]*<li class="header">MANAGEMENT</li>~m', $src, $m, PREG_OFFSET_CAPTURE)) {
                $src = substr_replace($src, $menu, $m[0][1], 0);
            } else {
                fwrite(STDERR, "Peringatan: menu sidebar tidak disisipkan (Thema tetap ada di menu garis 3).\n");
            }
        }
        if ($key === 'routes') {
            $src .= "\n// clay:start\n"
                . "Route::get('/theme', [\\Pterodactyl\\Http\\Controllers\\Admin\\ClayThemeController::class, 'index'])->name('admin.clay');\n"
                . "Route::post('/theme', [\\Pterodactyl\\Http\\Controllers\\Admin\\ClayThemeController::class, 'update'])->name('admin.clay.update');\n"
                . "// clay:end\n";
        }
    }
    $out[$path] = $src;
}
if (!$check) {
    foreach ($out as $path => $src) {
        if (file_put_contents($path, $src) === false) {
            fwrite(STDERR, "Gagal menulis $path\n");
            exit(1);
        }
    }
}
__CLAY_PATCH__

if [ "$MODE" = "uninstall" ]; then
    php "$TMP/patch.php" "$PANEL" remove
    rm -rf "$ASSET" "$PANEL/resources/views/admin/clay" "$PANEL/resources/views/partials/clay"
    rm -f "$PANEL/app/Http/Controllers/Admin/ClayThemeController.php" "$PANEL/storage/app/clay-theme.json"
    clear_cache
    info "Tema sudah dicopot. Tampilan kembali ke bawaan."
    exit 0
fi

# pastikan semua titik sisip ada sebelum mengubah apa pun
php "$TMP/patch.php" "$PANEL" install --check || die "Panel berbeda dari aslinya (mungkin ada tema lain). Tidak ada yang diubah."

BACKUP="$PANEL/storage/clay-backup/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BACKUP"
cp "$PANEL/resources/views/templates/wrapper.blade.php" "$PANEL/resources/views/layouts/admin.blade.php" "$BACKUP/"
cp "$PANEL/routes/admin.php" "$BACKUP/routes-admin.php"
info "Backup: $BACKUP"

if ! command -v ffmpeg >/dev/null || ! command -v ffprobe >/dev/null; then
    info "Memasang ffmpeg..."
    if command -v apt-get >/dev/null; then
        { apt-get update -y && DEBIAN_FRONTEND=noninteractive apt-get install -y ffmpeg; } || warn "ffmpeg gagal dipasang"
    elif command -v dnf >/dev/null; then
        dnf install -y ffmpeg || dnf install -y ffmpeg-free || warn "ffmpeg gagal dipasang"
    else
        warn "Pasang ffmpeg secara manual"
    fi
fi

mkdir -p "$ASSET/vendor" "$ASSET/media" "$PANEL/resources/views/admin/clay" "$PANEL/resources/views/partials/clay"

info "Menulis file tema..."
cat > "$ASSET/clay.css" <<'__CLAY_CSS__'
/* Clay Theme for Pterodactyl 1.x */
:root{
 --h:255;--a:#a78bfa;--a2:#c4b5fd;--on:#17122b;
 --bg:hsl(var(--h) 26% 9%);--card:hsl(var(--h) 22% 17%);--raise:hsl(var(--h) 21% 23%);
 --inset:hsl(var(--h) 27% 12%);--line:hsl(var(--h) 24% 72% / .16);
 --text:hsl(var(--h) 35% 93%);--mute:hsl(var(--h) 18% 72%);
 --clay:9px 11px 24px rgba(0,0,0,.40),inset 3px 3px 7px rgba(255,255,255,.07),inset -5px -6px 12px rgba(0,0,0,.26);
 --clay-sm:4px 5px 11px rgba(0,0,0,.34),inset 2px 2px 4px rgba(255,255,255,.09),inset -3px -3px 6px rgba(0,0,0,.24);
 --press:inset 4px 4px 9px rgba(0,0,0,.40),inset -3px -3px 7px rgba(255,255,255,.05);
 --pop:6px 7px 16px rgba(0,0,0,.36),inset 3px 3px 6px rgba(255,255,255,.45),inset -4px -5px 9px rgba(0,0,0,.20);
 --r:22px;--r-sm:14px;
}
[data-clay-color="samudra"]{--h:214;--a:#60a5fa;--a2:#93c5fd;--on:#0b1b33}
[data-clay-color="mint"]{--h:166;--a:#34d399;--a2:#6ee7b7;--on:#06261b}
[data-clay-color="peach"]{--h:20;--a:#fb923c;--a2:#fdba74;--on:#2f1503}
[data-clay-color="sakura"]{--h:325;--a:#f472b6;--a2:#f9a8d4;--on:#35091f}
[data-clay-color="madu"]{--h:42;--a:#fbbf24;--a2:#fde68a;--on:#2b1d02}

/* ===== dasar, latar, grain ===== */
html{background:var(--bg)!important}
html body{background:transparent!important;color:var(--text)!important;min-height:100vh}
#clay-bg{position:fixed;inset:0;z-index:-1;overflow:hidden;pointer-events:none;
 background:radial-gradient(900px 600px at 10% -5%,hsl(var(--h) 60% 30% / .55),transparent 60%),
 radial-gradient(800px 600px at 105% 105%,hsl(calc(var(--h) + 50) 55% 28% / .45),transparent 60%),var(--bg)}
#clay-bg img,#clay-bg video{width:100%;height:100%;object-fit:cover}
#clay-bg.has-media::after{content:"";position:absolute;inset:0;background:hsl(var(--h) 30% 7% / var(--dim,.55))}
#clay-grain{position:fixed;inset:0;z-index:2147483000;pointer-events:none;opacity:.075;
 background-image:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='180' height='180'%3E%3Cfilter id='n'%3E%3CfeTurbulence type='fractalNoise' baseFrequency='.85' numOctaves='3' stitchTiles='stitch'/%3E%3C/filter%3E%3Crect width='100%25' height='100%25' filter='url(%23n)'/%3E%3C/svg%3E")}
::selection{background:var(--a);color:var(--on)}
::-webkit-scrollbar{width:11px!important;height:11px!important}
::-webkit-scrollbar-thumb{background:hsl(var(--h) 25% 40%)!important;border-radius:99px!important;border:2px solid var(--bg)!important;box-shadow:none!important}
::-webkit-scrollbar-track,::-webkit-scrollbar-corner{background:transparent!important}

/* ===== teks tidak boleh keluar kotak ===== */
td,th,p,h1,h2,h3,h4,h5,li,label,code,pre,.box,.alert,.callout,[data-clay],[data-clay-srv] *{overflow-wrap:anywhere}
th,.btn,button,.label,.badge{overflow-wrap:normal;word-break:keep-all}
pre{white-space:pre-wrap}
h1,h2,h3,h4{color:var(--text)!important}
a{color:var(--a2)}a:hover,a:focus{color:var(--a)}

/* ===== input ===== */
html body input:not([type=checkbox]):not([type=radio]):not([type=range]):not([type=file]):not([type=submit]):not([type=button]),
html body textarea,html body select,html body .form-control{
 background:var(--inset)!important;color:var(--text)!important;border:1px solid var(--line)!important;
 border-radius:var(--r-sm)!important;box-shadow:var(--press)!important;transition:border-color .2s,box-shadow .2s}
html body input:focus,html body textarea:focus,html body select:focus{border-color:var(--a)!important;outline:none!important;box-shadow:var(--press),0 0 0 3px hsl(var(--h) 80% 70% / .25)!important}
html body input::placeholder,html body textarea::placeholder{color:hsl(var(--h) 14% 60%)!important}
html body input:-webkit-autofill{-webkit-text-fill-color:var(--text);transition:background-color 999999s}
html body input[disabled],html body input[readonly],html body .form-control[disabled],html body textarea[readonly]{opacity:.75}
html body input.form-control,html body select.form-control{height:40px;padding:8px 13px!important}
html body .input-sm,html body .input-group-sm>.form-control{height:36px!important}
html body input[type=file]{color:var(--mute);max-width:100%}
html body input[type=file]::file-selector-button{border:0;border-radius:10px;padding:7px 13px;margin-right:10px;background:var(--a);color:var(--on);font-weight:600;box-shadow:var(--pop);cursor:pointer}
option{background:var(--card);color:var(--text)}

/* ===== tombol ===== */
html body button:not(.close):not(.sidebar-toggle):not([role=switch]):not([class*=clay-]):not([class^=select2]),
html body .btn,html body a[class*="Button"]{
 border-radius:var(--r-sm)!important;box-shadow:var(--clay-sm);transition:transform .18s cubic-bezier(.3,1.6,.5,1),filter .18s,box-shadow .18s}
html body button:not(.close):not([class*=clay-]):hover:not(:disabled),html body .btn:hover{transform:translateY(-2px);filter:brightness(1.1)}
html body button:not(.close):not([class*=clay-]):active:not(:disabled),html body .btn:active{transform:translateY(1px) scale(.97);box-shadow:var(--press)}
html body .btn{border:0!important;font-weight:600;padding:8px 15px;white-space:normal;line-height:1.35}
html body .btn-xs{padding:3px 9px;border-radius:9px!important}
html body .btn-sm{padding:7px 13px}
html body .btn-primary,html body .btn.btn-primary:hover,html body .btn-info{background:var(--a)!important;color:var(--on)!important}
html body .btn-success,html body .btn.btn-success:hover{background:#4ade80!important;color:#06230f!important}
html body .btn-danger,html body .btn.btn-danger:hover{background:#fb7185!important;color:#35040d!important}
html body .btn-warning,html body .btn.btn-warning:hover{background:#fbbf24!important;color:#2b1d02!important}
html body .btn-default,html body .btn.btn-default:hover{background:var(--raise)!important;color:var(--text)!important}
html body .btn.active,html body .btn.btn-primary.active{background:var(--a)!important;color:var(--on)!important;box-shadow:var(--press)!important}
html body [data-toggle=buttons] .btn:not(.active){background:var(--inset)!important;color:var(--mute)!important}
html body .btn[disabled],html body .btn.disabled{opacity:.45}
html body [data-toggle=buttons],html body .box-footer .btn-group{display:flex;flex-wrap:wrap;gap:6px}

/* ===== KLIEN (React) ===== */
html body [data-clay="page"]{background:transparent!important;box-shadow:none!important}
html body [data-clay="card"],html body [data-clay="light"]{background:hsl(var(--h) 22% 17% / .94)!important;color:var(--text)!important;border-radius:var(--r)!important;box-shadow:var(--clay)!important;border-color:var(--line)!important}
html body [data-clay="deep"]{background:hsl(var(--h) 26% 13% / .95)!important;border-radius:var(--r-sm)!important;box-shadow:var(--clay-sm)!important;border-color:var(--line)!important}
html body [data-clay="raised"]{background:var(--raise)!important;border-radius:var(--r-sm)!important;box-shadow:var(--clay-sm)!important;border-color:var(--line)!important}
html body [data-clay="chip"]{background:hsl(var(--h) 20% 34%)!important;border-radius:12px!important;box-shadow:var(--clay-sm)!important}
html body [data-clay="console"]{background:hsl(var(--h) 30% 7%)!important;border-radius:var(--r-sm)!important;box-shadow:var(--press)!important}
html body [data-clay="light"],html body [data-clay="light"] :is(p,span,label,h1,h2,h3,h4,li,td,th,div,small){color:var(--text)!important}
html body [data-clay="card"] [data-clay="card"]{box-shadow:var(--clay-sm)!important;background:var(--raise)!important;border-radius:var(--r-sm)!important}
html body [data-clay="card"]>[data-clay="deep"]:first-child{border-radius:var(--r) var(--r) 0 0!important;box-shadow:none!important;border-bottom:1px dashed var(--line)!important}
.xterm{mix-blend-mode:lighten;padding:6px}
.xterm-viewport{background:transparent!important}
.CodeMirror,.CodeMirror-gutters{background:hsl(var(--h) 30% 9%)!important;border-color:var(--line)!important}
.CodeMirror{border-radius:var(--r);box-shadow:var(--press)}
[role="menu"],[role="listbox"],[role="tooltip"]{border-radius:var(--r-sm)!important}
[role="dialog"] [data-clay="light"],[role="menu"] *{color:var(--text)}
html body [class*="ModalMask"],html body #modal-portal>div{backdrop-filter:blur(5px)}
input[type=checkbox]:not(.clay-raw),input[type=range]{accent-color:var(--a)}
html body [data-clay="accent"]{background:var(--a)!important;border-color:transparent!important}
html body [data-clay="accent"],html body [data-clay="accent"] *{color:var(--on)!important}
html body #app input[type=checkbox]:checked{background-color:var(--a)!important}

/* bar atas klien */
html body [data-clay-nav]{background:transparent!important;box-shadow:none!important;overflow:visible}
html body [data-clay-navrow]{background:hsl(var(--h) 24% 15% / .93);border-radius:var(--r);box-shadow:var(--clay);margin-top:10px!important;width:calc(100% - 20px)!important;padding-right:118px;min-height:58px}
html body [data-clay-rnav]>:not(.navigation-link){display:none!important}
html body [data-clay-rnav] .navigation-link{box-shadow:none!important;background:transparent!important}
html body [data-clay-sub]{display:none!important}

/* dashboard server: bento */
html body [data-clay-bento]{display:flex!important;flex-wrap:wrap;gap:18px;align-items:stretch}
html body [data-clay-bento]>:not([data-clay-srv]){flex:1 0 100%}
html body [data-clay-bento]>[data-clay-srv]{flex:1 1 330px;margin:0!important;display:flex!important;flex-direction:column;align-items:stretch!important;gap:14px!important;padding:20px!important;min-width:0}
html body [data-clay-srv]>div:not(.status-bar){margin:0!important;width:100%;min-width:0}
html body [data-clay-srv]>div:nth-child(1){display:flex!important;padding-right:24px}
html body [data-clay-srv]>div:nth-child(2){display:block!important;border-top:1px dashed var(--line);border-bottom:1px dashed var(--line);padding:9px 0}
html body [data-clay-srv]>div:nth-child(3){display:flex!important;margin-top:auto!important}
html body [data-clay-srv]>div:nth-child(3)>div{display:block!important;margin:0!important;border-left:1px solid var(--line);padding:0 4px}
html body [data-clay-srv]>div:nth-child(3)>div:first-child{border-left:0}
html body [data-clay-srv] .status-bar{width:14px!important;height:14px!important;top:18px;right:18px;bottom:auto;margin:0!important;border-radius:50%!important;opacity:1!important;box-shadow:var(--pop)}

/* ===== login ===== */
.clay-auth [data-clay-login]{display:block!important;max-width:430px;margin:0 auto!important;padding:28px!important;width:100%}
.clay-auth [data-clay-login] img{display:none!important}
.clay-auth [data-clay-login]>div:has(>img){display:none!important}
.clay-auth form button:not(.clay-eye){width:100%;background:var(--a)!important;color:var(--on)!important;border:0!important;font-weight:700}
.clay-brand{width:74px;height:74px;margin:0 auto 18px;border-radius:26px;display:grid;place-items:center;background:var(--a);color:var(--on)!important;font-size:27px;font-weight:800;box-shadow:var(--pop),0 14px 30px hsl(var(--h) 80% 50% / .28)}
html body .grecaptcha-badge{visibility:hidden!important;opacity:0!important;pointer-events:none!important}

.clay-eye{position:absolute;right:8px;width:30px;height:30px;border:0;border-radius:10px;background:var(--raise);color:var(--text);display:grid;place-items:center;cursor:pointer;z-index:5;box-shadow:var(--clay-sm);padding:0}
.clay-eye svg{width:17px;height:17px}
html body input[data-clay-pw]{padding-right:48px!important}

#clay-flow{position:fixed;inset:0;z-index:2147482000;display:grid;place-items:center;background:hsl(var(--h) 30% 6% / .72);backdrop-filter:blur(8px);opacity:0;visibility:hidden;transition:.25s}
#clay-flow.on{opacity:1;visibility:visible}
.clay-flow-box{background:var(--card);border-radius:30px;box-shadow:var(--clay);padding:30px 38px;text-align:center;min-width:240px;color:var(--text)}
.clay-orb{width:70px;height:70px;margin:0 auto 14px;border-radius:50%;box-shadow:var(--pop);background:var(--a);color:var(--on);display:grid;place-items:center;font-size:32px;font-weight:800}
#clay-flow[data-s="load"] .clay-orb{background:conic-gradient(var(--a),transparent 80%,var(--a));animation:clay-spin .9s linear infinite;box-shadow:none}
#clay-flow[data-s="ok"] .clay-orb{background:#4ade80;animation:clay-pop .45s cubic-bezier(.3,1.8,.5,1)}
#clay-flow[data-s="fail"] .clay-orb{background:#fb7185;animation:clay-shake .4s}
@keyframes clay-spin{to{transform:rotate(360deg)}}
@keyframes clay-pop{from{transform:scale(.2)}}
@keyframes clay-shake{25%{transform:translateX(-9px)}75%{transform:translateX(9px)}}

/* ===== menu garis 3 ===== */
.clay-fabs{position:fixed;top:17px;right:max(18px,calc((100vw - 1200px)/2 + 10px));z-index:10050;display:flex;gap:10px}
.clay-fab{width:44px;height:44px;border:0;border-radius:16px;background:var(--a);color:var(--on);display:grid;place-items:center;cursor:pointer;box-shadow:var(--pop);font-weight:800;font-size:13px;padding:0;transition:transform .2s cubic-bezier(.3,1.8,.5,1)}
.clay-fab:hover{transform:translateY(-2px) rotate(-3deg)}.clay-fab:active{transform:scale(.92)}
.clay-fab svg{width:22px;height:22px}
.clay-fab.off{background:var(--raise);color:var(--mute)}
#clay-veil{position:fixed;inset:0;z-index:10040;background:rgba(5,3,12,.55);backdrop-filter:blur(5px);opacity:0;visibility:hidden;transition:.22s}
#clay-menu{position:fixed;z-index:10041;top:72px;right:max(12px,calc((100vw - 1200px)/2 + 10px));width:min(440px,calc(100vw - 24px));max-height:calc(100dvh - 86px);overflow-y:auto;overscroll-behavior:contain;background:hsl(var(--h) 24% 14% / .98);border-radius:28px;box-shadow:var(--clay);padding:16px;visibility:hidden;opacity:0;transform:translateY(-10px) scale(.96);transform-origin:top right;transition:.24s cubic-bezier(.3,1.4,.5,1)}
.clay-open #clay-veil,.clay-open #clay-menu{opacity:1;visibility:visible;transform:none}
.clay-sec{margin:14px 4px 9px;font-size:11px;font-weight:800;letter-spacing:.14em;text-transform:uppercase;color:var(--a2);display:flex;align-items:center;gap:10px}
.clay-sec::after{content:"";flex:1;border-top:1px dashed var(--line)}
.clay-sec:first-child{margin-top:2px}
.clay-grid{display:grid;grid-template-columns:repeat(6,1fr);gap:10px}
.clay-item{grid-column:span 2;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:7px;min-height:74px;padding:10px 5px;border:0;border-radius:18px;background:var(--card);color:var(--text)!important;font-size:12px;line-height:1.25;text-align:center;box-shadow:var(--clay-sm);cursor:pointer;text-decoration:none!important;transition:transform .2s cubic-bezier(.3,1.8,.5,1),background .2s}
.clay-item:hover{transform:translateY(-3px);background:var(--raise)}
.clay-item svg{width:21px;height:21px;color:var(--a2)}
.clay-item.on{background:var(--a);color:var(--on)!important}.clay-item.on svg{color:var(--on)}
/* isi baris terakhir supaya tidak ada kolom kosong */
.clay-item:last-child:nth-child(3n+1){grid-column:span 6}
.clay-item:nth-last-child(2):nth-child(3n+1),.clay-item:last-child:nth-child(3n+2){grid-column:span 3}

/* ===== ADMIN (Blade / AdminLTE) ===== */
html body .wrapper,html body .content-wrapper,html body.skin-blue .wrapper{background:transparent!important;box-shadow:none!important}
html body .main-sidebar,html body .sidebar-toggle,html body .main-header .navbar-custom-menu{display:none!important}
html body .content-wrapper,html body .main-footer{margin-left:0!important}
html body .main-header{background:transparent!important;box-shadow:none!important;max-height:none;padding:10px 10px 0;pointer-events:none}
html body .main-header .logo{pointer-events:auto;float:left;width:auto!important;max-width:calc(100% - 128px);overflow:hidden;text-overflow:ellipsis;white-space:nowrap;border-radius:18px;background:hsl(var(--h) 24% 15% / .95)!important;color:var(--text)!important;box-shadow:var(--clay-sm);padding:0 22px;display:block!important;font-weight:700}
html body .main-header .navbar{display:none}
html body.fixed .content-wrapper{padding-top:70px!important}
html body .content-header,html body .content{max-width:1300px;margin:0 auto}
html body .content-header>h1>small{color:var(--mute)!important;display:block;margin-top:5px;padding:0;line-height:1.5}
html body .content-header>.breadcrumb{position:static!important;float:none!important;background:var(--inset)!important;border-radius:var(--r-sm)!important;box-shadow:var(--press);display:inline-flex;flex-wrap:wrap;margin:12px 0 0!important;padding:8px 14px!important}
.breadcrumb a,.breadcrumb>.active{color:var(--mute)!important}
html body .main-footer{background:hsl(var(--h) 26% 12% / .9)!important;border:0!important;border-top:1px dashed var(--line)!important;color:var(--mute)!important;margin-top:20px}

html body .box,html body .info-box,html body .small-box,html body .panel,html body .nav-tabs-custom{
 background:hsl(var(--h) 22% 17% / .94)!important;border:0!important;border-radius:var(--r)!important;box-shadow:var(--clay)!important;color:var(--text)!important;margin-bottom:22px}
html body .box.box-primary,html body .box.box-success,html body .box.box-danger,html body .box.box-info,html body .box.box-warning{border-top:4px solid var(--a)!important}
html body .box.box-success{border-top-color:#4ade80!important}
html body .box.box-danger{border-top-color:#fb7185!important}
html body .box.box-warning{border-top-color:#fbbf24!important}
html body .box-header{background:transparent!important;color:var(--text)!important;display:flex;flex-wrap:wrap;align-items:center;gap:10px;padding:15px 17px}
html body .box-header::before,html body .box-header::after{display:none}
html body .box-header.with-border{border-bottom:1px dashed var(--line)!important}
html body .box-header .box-title{flex:1 1 auto;min-width:0;line-height:1.4}
html body .box-header>.box-tools{position:static!important;margin-left:auto;padding:0!important;display:flex;flex-wrap:wrap;gap:8px;align-items:center;max-width:100%}
html body .box-header>.form-group{flex:1 1 100%}
html body .box-body{padding:17px}
html body .box-body.no-padding{padding:4px 8px 10px!important}
html body .box-body.row{margin:0}
html body .box-footer{background:transparent!important;border-top:1px dashed var(--line)!important;border-radius:0 0 var(--r) var(--r);padding:13px 17px}
html body .box .overlay,html body .overlay-wrapper .overlay{background:hsl(var(--h) 30% 8% / .72)!important;border-radius:var(--r)}
html body .box .overlay>.fa{color:var(--a)}

/* search + create */
html body .search01{width:auto!important;flex:0 1 460px}
html body .box-tools form{width:100%;margin:0}
html body .box-tools .input-group{display:flex;flex-wrap:wrap;gap:8px;width:100%!important;align-items:center}
html body .box-tools .input-group>.form-control{flex:1 1 150px;width:auto!important;float:none;margin:0;border-radius:99px!important;padding-left:17px!important}
html body .box-tools .input-group-btn{display:flex;gap:8px;width:auto;flex:0 0 auto;font-size:inherit;white-space:nowrap}
html body .box-tools .input-group-btn>*,html body .box-tools .input-group-btn .btn{margin:0!important;border-radius:var(--r-sm)!important}
html body .clay-filter{border-radius:99px!important;height:36px;width:220px;max-width:100%;padding:6px 16px!important}

/* tabel */
html body .table{color:var(--text);margin-bottom:0;background:transparent!important}
html body .table>thead>tr>th,html body .table>tbody>tr>th{border-color:var(--line)!important;color:var(--a2);font-size:11.5px;letter-spacing:.07em;text-transform:uppercase;white-space:nowrap;padding:12px 10px}
html body .table>tbody>tr>td,html body .table>tr>td{border-top:1px solid var(--line)!important;padding:12px 10px}
html body .table-hover>tbody>tr:hover,html body tr:hover+tr.server-description{background:hsl(var(--h) 30% 60% / .09)!important}
html body .table-responsive{border:0!important;overflow-x:auto!important;margin:0}
html body .table tr>td:last-child .btn{white-space:nowrap}
html body .table code{white-space:nowrap}

/* tab */
html body .nav-tabs-custom>.nav-tabs{display:flex;flex-wrap:wrap;gap:8px;border:0!important;padding:10px;margin:0}
html body .nav-tabs-custom>.nav-tabs::before,html body .nav-tabs-custom>.nav-tabs::after{display:none}
html body .nav-tabs-custom>.nav-tabs>li{float:none;margin:0!important;border:0!important}
html body .nav-tabs-custom>.nav-tabs>li>a{border:0!important;border-radius:var(--r-sm)!important;background:var(--inset)!important;color:var(--mute)!important;margin:0;box-shadow:var(--press)}
html body .nav-tabs-custom>.nav-tabs>li.active>a,html body .nav-tabs-custom>.nav-tabs>li:hover>a{background:var(--a)!important;color:var(--on)!important;box-shadow:var(--pop)}
html body .nav-tabs-custom>.nav-tabs>li.tab-danger>a{color:#fda4af!important}
html body .nav-tabs-custom>.nav-tabs>li.tab-danger.active>a,html body .nav-tabs-custom>.nav-tabs>li.tab-danger:hover>a{background:#fb7185!important;color:#35040d!important}
html body .tab-content{background:transparent!important;color:var(--text)}

/* modal, dropdown, select2, sweetalert, pagination */
html body .modal-content,html body .dropdown-menu,html body .sweet-alert,html body .popover,html body .autocomplete-suggestions{background:var(--card)!important;color:var(--text)!important;border:1px solid var(--line)!important;border-radius:var(--r)!important;box-shadow:var(--clay)!important}
html body .modal-header,html body .modal-body,html body .modal-footer{background:transparent!important;border-color:var(--line)!important;color:var(--text)}
html body .modal-header,html body .modal-footer{border-style:dashed!important}
html body .modal-backdrop.in{opacity:.7;backdrop-filter:blur(5px)}
html body .close{color:var(--text)!important;text-shadow:none;opacity:.8}
html body .dropdown-menu{padding:8px}
html body .dropdown-menu>li>a{color:var(--text)!important;border-radius:10px;padding:8px 12px}
html body .dropdown-menu>li>a:hover{background:var(--raise)!important}
html body .sweet-alert h2{color:var(--text)!important}html body .sweet-alert p{color:var(--mute)!important}
html body .sweet-alert .sa-icon.sa-success .sa-fix,html body .sweet-alert .sa-icon.sa-success::before,html body .sweet-alert .sa-icon.sa-success::after{background:transparent!important}
html body .sweet-alert fieldset input{display:none}
html body .sweet-alert.show-input fieldset input{display:block}
html body .sweet-alert button{border:0}
html body .select2-container--default .select2-selection--single,html body .select2-container--default .select2-selection--multiple,html body .select2-selection{background:var(--inset)!important;border:1px solid var(--line)!important;border-radius:var(--r-sm)!important;box-shadow:var(--press);min-height:40px!important;height:auto!important}
html body .select2-container .select2-selection__rendered{color:var(--text)!important;line-height:36px!important}
html body .select2-container .select2-selection--multiple .select2-selection__rendered{display:flex!important;flex-wrap:wrap;gap:6px;line-height:1.6!important;padding:6px 8px!important}
html body .select2-container .select2-selection__choice{background:var(--a)!important;color:var(--on)!important;border:0!important;border-radius:9px!important;margin:0!important;padding:2px 9px!important}
html body .select2-selection__choice__remove{color:var(--on)!important}
html body .select2-selection__arrow{height:38px!important}
html body .select2-dropdown{background:var(--card)!important;border:1px solid var(--line)!important;border-radius:var(--r-sm)!important;box-shadow:var(--clay)!important;overflow:hidden;z-index:10060}
html body .select2-results__option,html body .select2-results__group{background:transparent!important;color:var(--text)!important}
html body .select2-results__option[aria-selected=true]{background:var(--raise)!important}
html body .select2-container--default .select2-results__option--highlighted[aria-selected]{background:var(--a)!important;color:var(--on)!important}
html body .select2-results__option--highlighted *{color:var(--on)!important}
html body .select2-results__option .user-block .username a,html body .select2-results__option .user-block .description{color:inherit!important}
html body .select2-search--dropdown{padding:9px}
html body .select2-search__field{background:var(--inset)!important;color:var(--text)!important}
html body .select2-search--inline .select2-search__field{box-shadow:none!important;border:0!important;background:transparent!important}
html body .pagination{display:flex;flex-wrap:wrap;justify-content:center;gap:7px;margin:6px 0}
html body .pagination>li>a,html body .pagination>li>span{background:var(--raise)!important;color:var(--text)!important;border:0!important;border-radius:11px!important;box-shadow:var(--clay-sm);margin:0;padding:6px 13px!important}
html body .pagination>.active>a,html body .pagination>.active>span{background:var(--a)!important;color:var(--on)!important}

/* form lain */
html body .input-group-addon{background:var(--raise)!important;color:var(--text)!important;border:1px solid var(--line)!important;border-radius:var(--r-sm)}
html body .input-group:not(.input-group-sm){border-collapse:separate;border-spacing:4px 0}
html body .checkbox label::before,html body .radio label::before{background:var(--inset)!important;border:1px solid var(--line)!important;box-shadow:var(--press)}
html body .checkbox input:checked+label::before{background:var(--a)!important}
html body .checkbox input:checked+label::after{color:var(--on)!important}
html body .radio input:checked+label::before{border-color:var(--a)!important}
html body .radio label::after{background:var(--a)!important}
html body .form-group{margin-bottom:18px}
html body label,html body .control-label,html body .strong{color:var(--text)}
html body .text-muted,html body .help-block,html body .text-gray{color:var(--mute)!important}
html body code{background:var(--inset)!important;color:var(--a2)!important;border:1px solid var(--line);border-radius:8px;padding:2px 7px}
html body pre,html body .well{background:var(--inset)!important;color:var(--text)!important;border:1px solid var(--line)!important;border-radius:var(--r-sm)!important;box-shadow:var(--press)}
html body pre code{border:0;background:transparent!important}
html body .bg-gray,html body .bg-gray-light,html body .bg-white{background:var(--inset)!important;color:var(--text)!important}
html body .label,html body .badge{border-radius:9px!important;padding:4px 9px;box-shadow:var(--clay-sm)}
html body .label-default{background:var(--raise)!important;color:var(--text)!important}
html body .label-success{background:#4ade80!important;color:#06230f!important}
html body .label-warning{background:#fbbf24!important;color:#2b1d02!important}
html body .label-danger,html body .bg-maroon{background:#fb7185!important;color:#35040d!important}
html body .label-primary,html body .label-info{background:var(--a)!important;color:var(--on)!important}
html body .alert,html body .callout{border-radius:var(--r-sm)!important;border:0!important;box-shadow:var(--clay-sm);color:var(--text)!important;background:var(--raise)!important;border-left:5px solid var(--a)!important}
html body .alert-success,html body .callout-success{border-left-color:#4ade80!important}
html body .alert-danger,html body .callout-danger{border-left-color:#fb7185!important}
html body .alert-warning,html body .callout-warning{border-left-color:#fbbf24!important}
html body .callout.callout-slim{color:var(--text)!important;background:var(--inset)!important}
html body .callout-slim a{color:var(--a2)!important}
html body .progress{background:var(--inset)!important;border-radius:99px;box-shadow:var(--press)}
html body hr{border-top:1px dashed var(--line)}
html body .ace_editor{background:hsl(var(--h) 30% 9%)!important;color:var(--text)!important;border-radius:var(--r-sm);box-shadow:var(--press)}
html body .ace_gutter{background:var(--card)!important;color:var(--mute)!important}
html body .ace_active-line,html body .ace_gutter-active-line{background:hsl(var(--h) 40% 70% / .09)!important}
html body .ace_cursor{color:var(--a)!important}
html body .ace_string{color:#86efac!important}html body .ace_keyword,html body .ace_storage{color:#f9a8d4!important}
html body .ace_comment{color:#8e8aa8!important}html body .ace_constant,html body .ace_support{color:#93c5fd!important}
html body .ace_variable{color:#fcd34d!important}

/* bento overview admin & halaman Thema */
.clay-bento{display:grid;grid-template-columns:repeat(4,1fr);gap:16px;margin-bottom:22px}
.clay-bento a{display:flex;flex-direction:column;justify-content:space-between;gap:18px;min-height:112px;padding:18px;border-radius:var(--r);background:hsl(var(--h) 22% 17% / .94);box-shadow:var(--clay);color:var(--text)!important;font-weight:700;transition:transform .22s cubic-bezier(.3,1.8,.5,1)}
.clay-bento a:hover{transform:translateY(-4px)}
.clay-bento svg{width:28px;height:28px;color:var(--a2)}
.clay-bento a:nth-child(7),.clay-bento a:nth-child(8){grid-column:span 2}
.clay-bento a:nth-child(1),.clay-bento a:nth-child(6){grid-column:span 2;background:linear-gradient(140deg,hsl(var(--h) 45% 30% / .96),hsl(var(--h) 22% 17% / .96))}
.ct-grid{display:grid;grid-template-columns:repeat(6,1fr);gap:20px}
.ct-grid>.box{margin:0}
.ct-3{grid-column:span 3}.ct-6{grid-column:span 6}
.ct-colors{display:grid;grid-template-columns:repeat(6,1fr);gap:12px}
.ct-color{margin:0;cursor:pointer;text-align:center}
.ct-color input{position:absolute;opacity:0;pointer-events:none}
.ct-color span{display:flex;flex-direction:column;align-items:center;gap:9px;padding:13px 4px;border-radius:18px;background:var(--inset);box-shadow:var(--press);font-size:12px;font-weight:600;border:2px solid transparent;transition:.2s}
.ct-color i{width:42px;height:42px;border-radius:15px;box-shadow:var(--pop)}
.ct-color input:checked+span{border-color:var(--a);background:var(--raise);transform:translateY(-3px);box-shadow:var(--clay-sm)}
.ct-color input:focus-visible+span{outline:2px solid var(--a2)}
.ct-preview{width:100%;height:170px;object-fit:cover;border-radius:var(--r-sm);box-shadow:var(--clay-sm);margin-bottom:14px}
.ct-empty{height:170px;display:grid;place-items:center;border-radius:var(--r-sm);background:var(--inset);box-shadow:var(--press);color:var(--mute);margin-bottom:14px;text-align:center;padding:10px}
.ct-switch{display:flex;align-items:center;gap:14px;cursor:pointer;margin:0}
.ct-switch input{position:absolute;opacity:0}
.ct-switch i{flex:0 0 62px;height:34px;border-radius:99px;background:var(--inset);box-shadow:var(--press);position:relative;transition:.25s}
.ct-switch i::after{content:"";position:absolute;width:26px;height:26px;top:4px;left:4px;border-radius:50%;background:var(--mute);box-shadow:var(--pop);transition:.25s cubic-bezier(.3,1.6,.5,1)}
.ct-switch input:checked+i{background:var(--a)}
.ct-switch input:checked+i::after{left:32px;background:#fff}
.ct-switch input:disabled+i{opacity:.5}

@media (max-width:991px){
 .clay-bento{grid-template-columns:repeat(2,1fr)}
 .ct-3{grid-column:span 6}
}
@media (max-width:640px){
 .ct-colors{grid-template-columns:repeat(3,1fr)}
 .clay-fabs{right:18px}
 html body .box-header>.box-tools,html body .search01{width:100%!important;flex:1 1 100%}
 html body [data-clay-navrow]{padding-right:112px}
 html body .content-header>h1{font-size:21px}
}
@media (prefers-reduced-motion:reduce){*{animation-duration:.01ms!important;transition-duration:.01ms!important}}
html body div.clay-brand.clay-brand{color:var(--on)!important}
html body.clay-auth form input:not([type=checkbox]){height:46px;padding-left:14px!important;padding-right:14px}
html body.clay-auth form input[data-clay-pw]{padding-right:48px!important}
__CLAY_CSS__
cat > "$ASSET/clay.js" <<'__CLAY_JS__'
/* Clay Theme for Pterodactyl 1.x */
(function () {
  'use strict';
  var C = window.ClayConfig || {};
  var D = document, W = window;
  var reduce = W.matchMedia && W.matchMedia('(prefers-reduced-motion: reduce)').matches;
  var $ = function (s, r) { return (r || D).querySelector(s); };
  var $$ = function (s, r) { return Array.prototype.slice.call((r || D).querySelectorAll(s)); };
  var el = function (tag, cls, html) { var e = D.createElement(tag); if (cls) e.className = cls; if (html) e.innerHTML = html; return e; };
  var store = {
    get: function (k) { try { return localStorage.getItem(k); } catch (e) { return null; } },
    set: function (k, v) { try { localStorage.setItem(k, v); } catch (e) {} }
  };
  var isAdmin = false;

  var P = {
    menu: 'M4 7h16M4 12h16M4 17h16', close: 'M6 6l12 12M18 6L6 18',
    home: 'M3 11l9-8 9 8M5 10v10h14V10', term: 'M4 5h16v14H4zM8 9l3 3-3 3M13 15h3',
    folder: 'M3 6h6l2 2h10v11H3z', db: 'M4 6c0-4 16-4 16 0s-16 4-16 0v12c0 4 16 4 16 0V6M4 12c0 4 16 4 16 0',
    clock: 'M12 3a9 9 0 100 18 9 9 0 000-18zM12 7v5l3 2', users: 'M9 11a4 4 0 100-8 4 4 0 000 8zM2 21c0-8 14-8 14 0M17 4a4 4 0 010 7M18 15c3 .5 4 3 4 6',
    archive: 'M3 4h18v4H3zM5 8v12h14V8M10 12h4', net: 'M9 3h6v5H9zM2 16h6v5H2zM16 16h6v5h-6zM12 8v4M5 16v-4h14v4',
    play: 'M8 5l11 7-11 7z', gear: 'M12 9a3 3 0 100 6 3 3 0 000-6zM12 2v3M12 19v3M2 12h3M19 12h3M5 5l2 2M17 17l2 2M19 5l-2 2M7 17l-2 2',
    pulse: 'M3 12h4l3-8 4 16 3-8h4', user: 'M12 12a4 4 0 100-8 4 4 0 000 8zM4 21c0-8 16-8 16 0',
    key: 'M8 11a4 4 0 100 8 4 4 0 000-8zM11 12l9-9M16 7l3 3', lock: 'M5 11h14v10H5zM8 11V7a4 4 0 018 0v4',
    pin: 'M12 22s7-6 7-12a7 7 0 10-14 0c0 6 7 12 7 12zM12 8a2 2 0 100 4 2 2 0 000-4z', server: 'M3 4h18v6H3zM3 14h18v6H3zM7 7h1M7 17h1',
    nodes: 'M12 3l8 4.5v9L12 21l-8-4.5v-9zM4 7.5l8 4.5 8-4.5M12 12v9', mount: 'M12 3v12M7 10l5 5 5-5M4 20h16',
    nest: 'M4 4h7v7H4zM13 4h7v7h-7zM4 13h7v7H4zM13 13h7v7h-7z', palette: 'M12 3a9 9 0 100 18c2 0 2-2 1-3s0-3 2-3h3c5 0 2-12-6-12zM7.5 11h.1M10 7.5h.1M15 7.5h.1',
    out: 'M10 4H4v16h6M16 8l4 4-4 4M9 12h11', eye: 'M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12zM12 9a3 3 0 100 6 3 3 0 000-6z',
    eyeoff: 'M3 3l18 18M10 5c7-1 12 7 12 7l-3 4M6 6c-3 2-4 6-4 6s4 7 10 7l4-1'
  };
  function icon(n) {
    return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="' + P[n] + '"/></svg>';
  }

  /* inisial: "Kruzzy" -> K, "Kruzzy cpanel" -> KC */
  function initials() {
    var w = String(C.name || 'Pterodactyl').trim().split(/\s+/).filter(Boolean);
    var s = Array.from(w[0] || 'P')[0] + (w[1] ? Array.from(w[1])[0] : '');
    return s.toUpperCase();
  }

  /* ---------- latar belakang ---------- */
  function background() {
    var box = el('div'); box.id = 'clay-bg';
    if (C.bg) {
      var m;
      if (C.bgType === 'video') {
        m = el('video'); m.muted = true; m.defaultMuted = true; m.loop = true; m.autoplay = true;
        m.setAttribute('muted', ''); m.setAttribute('playsinline', ''); m.src = C.bg;
      } else { m = el('img'); m.alt = ''; m.src = C.bg; }
      box.className = 'has-media'; box.appendChild(m);
    }
    D.body.appendChild(box);
    var v = $('video', box); if (v) { var p = v.play(); if (p) p.catch(function () {}); }
    var g = el('div'); g.id = 'clay-grain'; D.body.appendChild(g);
  }

  /* ---------- pewarnaan otomatis: tidak ada kotak putih / abu tertinggal ---------- */
  var tones = {};
  function buildTones() {
    var map = {
      'hsl(210,24%,16%)': 'deep', 'hsl(209,20%,25%)': 'g800', 'hsl(209,18%,30%)': 'card',
      'hsl(209,14%,37%)': 'raised', 'hsl(211,12%,43%)': 'chip', '#131a20': 'console',
      'hsl(216,33%,97%)': 'light', 'hsl(214,15%,91%)': 'light', '#ffffff': 'light'
    };
    var probe = el('i'); D.body.appendChild(probe);
    Object.keys(map).forEach(function (k) {
      probe.style.backgroundColor = k;
      tones[getComputedStyle(probe).backgroundColor] = map[k];
    });
    probe.remove();
  }
  var SKIP = 'INPUT TEXTAREA SELECT OPTION BUTTON CANVAS VIDEO IMG SVG PATH SCRIPT STYLE LINK BR I CODE'.split(' ');
  var OWN = '#clay-bg,#clay-grain,#clay-menu,#clay-veil,#clay-flow,.clay-fabs,.xterm,.CodeMirror,.ace_editor,.clay-brand,.ct-grid';
  /* tombol biru bawaan panel mengikuti warna tema */
  var BLUE = ['rgb(59, 130, 246)', 'rgb(37, 99, 235)'];
  function accent(n) {
    var had = n.hasAttribute('data-clay'), oldT = n.style.transition;
    n.style.transition = 'none';
    if (had) n.removeAttribute('data-clay');
    if (BLUE.indexOf(getComputedStyle(n).backgroundColor) > -1) n.setAttribute('data-clay', 'accent');
    n.style.transition = oldT;
  }
  function paint(n) {
    if (n.nodeType === 1 && (n.tagName === 'BUTTON' || n.tagName === 'A') && n.closest('#app,#modal-portal') && !/clay-/.test(n.className)) {
      accent(n);
      if (n.getAttribute('data-clay') === 'accent' || n.tagName === 'BUTTON') return;
    }
    if (n.nodeType !== 1 || SKIP.indexOf(String(n.tagName).toUpperCase()) > -1 || n === D.body || n.closest(OWN)) return;
    var had = n.getAttribute('data-clay'), oldT = n.style.transition;
    n.style.transition = 'none';
    if (had) n.removeAttribute('data-clay');
    var cs = getComputedStyle(n), bg = cs.backgroundColor, kind = tones[bg];
    if (!kind) {
      var m = bg.match(/[\d.]+/g);
      if (m && (m[3] === undefined || +m[3] > 0.5) && +m[0] > 215 && +m[1] > 215 && +m[2] > 215 && !/label|badge|btn/.test(n.className)) kind = 'light';
    }
    if (kind) {
      var w = n.offsetWidth, h = n.offsetHeight;
      if (w && (w < 40 || h < 20)) kind = null;
      else if (kind === 'g800') {
        var floating = n.closest('#modal-portal,[role="dialog"],[role="menu"]');
        kind = floating || (w && w < W.innerWidth * 0.9) ? 'card' : 'page';
      }
    }
    if (kind) n.setAttribute('data-clay', kind);
    n.style.transition = oldT;
  }

  /* ---------- tanda khusus React ---------- */
  function mark() {
    var logo = D.getElementById('logo');
    if (logo && logo.parentElement) {
      logo.parentElement.setAttribute('data-clay-navrow', '');
      logo.parentElement.parentElement.setAttribute('data-clay-nav', '');
      if (logo.nextElementSibling) logo.nextElementSibling.setAttribute('data-clay-rnav', '');
    }
    $$('#app a[href^="/server/"], #app a[href="/account/api"]').forEach(function (a) {
      var href = a.getAttribute('href');
      if (a.querySelector('.status-bar')) {
        a.setAttribute('data-clay-srv', '');
        a.parentElement.setAttribute('data-clay-bento', '');
      } else if (href === '/account/api' || (a.textContent.trim() === 'Console' && /^\/server\/[^/]+\/?$/.test(href))) {
        var row = a.parentElement;
        if (row && row.parentElement) row.parentElement.setAttribute('data-clay-sub', '');
      }
    });
    var auth = /^\/auth/.test(location.pathname);
    D.body.classList.toggle('clay-auth', auth);
    if (auth) {
      var form = $('#app form');
      var box = form && form.firstElementChild;
      if (box && !box.hasAttribute('data-clay-login')) {
        box.setAttribute('data-clay-login', '');
        var b = el('div', 'clay-brand'); b.textContent = initials(); box.insertBefore(b, box.firstChild);
      }
    }
  }

  /* ---------- tombol lihat password ---------- */
  function passwords() {
    $$('input[type="password"]:not([data-clay-pw])').forEach(function (inp) {
      var host = inp.parentElement; if (!host) return;
      inp.setAttribute('data-clay-pw', '');
      if (getComputedStyle(host).position === 'static') host.style.position = 'relative';
      var btn = el('button', 'clay-eye', icon('eye'));
      btn.type = 'button'; btn.setAttribute('aria-label', 'Lihat password');
      host.appendChild(btn);
      var place = function () {
        if (!inp.offsetHeight) return;
        btn.style.top = (inp.offsetTop + (inp.offsetHeight - 30) / 2) + 'px';
        btn.style.right = Math.max(8, host.clientWidth - inp.offsetLeft - inp.offsetWidth + 8) + 'px';
      };
      place();
      if (W.ResizeObserver) new ResizeObserver(place).observe(inp);
      btn.addEventListener('click', function (e) {
        e.preventDefault();
        var show = inp.type === 'password';
        inp.type = show ? 'text' : 'password';
        btn.innerHTML = icon(show ? 'eyeoff' : 'eye');
        btn.setAttribute('aria-label', show ? 'Sembunyikan password' : 'Lihat password');
      });
    });
  }

  /* ---------- LOGIN -> PROSES -> BERHASIL ---------- */
  var flowBox, flowTimer;
  function flow(state, text) {
    if (!flowBox) {
      flowBox = el('div', '', '<div class="clay-flow-box" role="status"><div class="clay-orb"></div><b></b></div>');
      flowBox.id = 'clay-flow'; D.body.appendChild(flowBox);
    }
    clearTimeout(flowTimer);
    if (!state) { flowBox.classList.remove('on'); return; }
    flowBox.setAttribute('data-s', state);
    $('.clay-orb', flowBox).textContent = state === 'ok' ? '✓' : state === 'fail' ? '✕' : '';
    $('b', flowBox).textContent = text;
    flowBox.classList.add('on');
  }
  function hookLogin() {
    var open = XMLHttpRequest.prototype.open, send = XMLHttpRequest.prototype.send;
    XMLHttpRequest.prototype.open = function (m, url) {
      this._clayLogin = String(m).toUpperCase() === 'POST' && /\/auth\/login(\/checkpoint)?(\?|$)/.test(String(url));
      return open.apply(this, arguments);
    };
    XMLHttpRequest.prototype.send = function () {
      var x = this;
      if (x._clayLogin) {
        flow('load', 'Memproses login…');
        x.addEventListener('loadend', function () {
          var d = {};
          try { d = typeof x.response === 'object' && x.response ? x.response : JSON.parse(x.responseText); } catch (e) {}
          d = d.data || d;
          if (x.status >= 200 && x.status < 300 && d.complete) {
            flow('ok', 'Berhasil masuk!');
            try { sessionStorage.setItem('clay-welcome', '1'); } catch (e) {}
          } else if (x.status >= 200 && x.status < 300) {
            flow(null);
          } else {
            flow('fail', 'Login gagal');
            flowTimer = setTimeout(function () { flow(null); }, 1100);
          }
        });
      }
      return send.apply(this, arguments);
    };
  }
  function welcome() {
    try {
      if (sessionStorage.getItem('clay-welcome') && !/^\/auth/.test(location.pathname)) {
        sessionStorage.removeItem('clay-welcome');
        flow('ok', 'Berhasil masuk!');
        flowTimer = setTimeout(function () { flow(null); }, 1100);
      }
    } catch (e) {}
  }

  /* ---------- menu garis 3 (server + akun + admin) ---------- */
  var menu, grid;
  function go(path) {
    toggleMenu(false);
    var live = !isAdmin && !/^\/admin/.test(path);
    if (!live) { location.href = path; return; }
    var a = $$('#app a[href="' + path + '"]')[0];
    if (a) a.click();
    else { history.pushState({}, '', path); W.dispatchEvent(new PopStateEvent('popstate', { state: {} })); }
  }
  function logout() {
    var t = $('meta[name="csrf-token"]') || $('meta[name="_token"]');
    fetch('/auth/logout', { method: 'POST', credentials: 'same-origin', headers: { 'X-CSRF-TOKEN': t ? t.content : '', 'X-Requested-With': 'XMLHttpRequest' } })
      .then(function () { location.href = '/'; }, function () { location.href = '/'; });
  }
  function section(title, items) {
    var h = el('div', 'clay-sec'); h.textContent = title; grid.appendChild(h);
    var g = el('div', 'clay-grid');
    items.forEach(function (it) {
      var here = location.pathname.replace(/\/$/, '') || '/';
      var on = it[1] && (it[1] === here || (it[3] && here.indexOf(it[1] + '/') === 0));
      var n = el(it[1] ? 'a' : 'button', 'clay-item' + (on ? ' on' : ''), icon(it[2]) + '<span></span>');
      n.querySelector('span').textContent = it[0];
      if (it[1]) n.href = it[1]; else n.type = 'button';
      n.addEventListener('click', function (e) {
        if (e.metaKey || e.ctrlKey) return;
        e.preventDefault();
        if (it[1]) go(it[1]); else logout();
      });
      g.appendChild(n);
    });
    grid.appendChild(g);
  }
  function fillMenu() {
    grid.innerHTML = '';
    var m = location.pathname.match(/^\/server\/([^/]+)/);
    if (m && !isAdmin) {
      var base = '/server/' + m[1];
      var icons = { Console: 'term', Files: 'folder', Databases: 'db', Schedules: 'clock', Users: 'users', Backups: 'archive', Network: 'net', Startup: 'play', Settings: 'gear', Activity: 'pulse' };
      /* ambil dari tab asli agar izin subuser tetap dihormati */
      var live = $$('#app [data-clay-sub] a[href^="/server/"]').map(function (a) {
        var name = a.textContent.trim(), href = a.getAttribute('href').replace(/\/$/, '');
        return icons[name] ? [name, href, icons[name], name !== 'Console'] : null;
      }).filter(Boolean);
      var adm = $('#app [data-clay-sub] a[href^="/admin/servers/view/"]');
      if (adm) live.push(['Kelola di Admin', adm.getAttribute('href'), 'gear', false]);
      if (live.length) section('Server ini', live);
    }
    section('Server', [['Daftar Server', '/', 'server']]);
    section('Akun', [['Account', '/account', 'user'], ['API Credentials', '/account/api', 'key'], ['SSH Keys', '/account/ssh', 'lock'], ['Activity', '/account/activity', 'pulse']]);
    if (C.admin) {
      section('Admin', adminLinks().map(function (l) { return [l[0], l[1], l[2], l[1] !== '/admin']; }));
    }
    section('Sesi', [['Logout', null, 'out']]);
  }
  function adminLinks() {
    return [['Overview', '/admin', 'home'], ['Settings', '/admin/settings', 'gear'], ['Application API', '/admin/api', 'key'], ['Thema', '/admin/theme', 'palette'],
      ['Databases', '/admin/databases', 'db'], ['Locations', '/admin/locations', 'pin'], ['Nodes', '/admin/nodes', 'nodes'], ['Servers', '/admin/servers', 'server'],
      ['Users', '/admin/users', 'users'], ['Mounts', '/admin/mounts', 'mount'], ['Nests & Eggs', '/admin/nests', 'nest']];
  }
  function toggleMenu(open) {
    var root = D.documentElement;
    if (open === undefined) open = !root.classList.contains('clay-open');
    if (open) fillMenu();
    root.classList.toggle('clay-open', open);
    var b = $('#clay-burger');
    if (b) { b.innerHTML = icon(open ? 'close' : 'menu'); b.setAttribute('aria-expanded', open); }
    if (lenis) lenis[open ? 'stop' : 'start']();
    if (open && W.Motion && W.Motion.animate && !reduce) {
      $$('.clay-item', menu).forEach(function (n, i) {
        W.Motion.animate(n, { opacity: [0, 1], scale: [0.8, 1] }, { delay: i * 0.018, duration: 0.3 });
      });
    }
  }
  var fabs;
  function buildMenu() {
    fabs = el('div', 'clay-fabs'); D.body.appendChild(fabs);
    if (!C.user) return;
    var veil = el('div'); veil.id = 'clay-veil'; veil.onclick = function () { toggleMenu(false); };
    menu = el('nav'); menu.id = 'clay-menu'; menu.setAttribute('data-lenis-prevent', '');
    grid = el('div'); menu.appendChild(grid);
    var b = el('button', 'clay-fab', icon('menu')); b.id = 'clay-burger'; b.type = 'button';
    b.setAttribute('aria-label', 'Menu'); b.setAttribute('aria-expanded', 'false');
    b.onclick = function () { toggleMenu(); };
    fabs.appendChild(b); D.body.appendChild(veil); D.body.appendChild(menu);
    D.addEventListener('keydown', function (e) { if (e.key === 'Escape') toggleMenu(false); });
    W.addEventListener('popstate', function () { toggleMenu(false); });
  }

  /* ---------- musik latar ---------- */
  function artwork() {
    var c = el('canvas'); c.width = c.height = 512;
    var x = c.getContext('2d'), st = getComputedStyle(D.documentElement);
    x.fillStyle = st.getPropertyValue('--a').trim() || '#a78bfa'; x.fillRect(0, 0, 512, 512);
    x.fillStyle = st.getPropertyValue('--on').trim() || '#17122b';
    var t = initials();
    x.font = '800 ' + (t.length > 1 ? 230 : 300) + 'px system-ui, sans-serif';
    x.textAlign = 'center'; x.textBaseline = 'middle'; x.fillText(t, 256, 274);
    return c.toDataURL('image/png');
  }
  function music() {
    if (!C.music) return;
    var audio = null;
    var btn = el('button', 'clay-fab'); btn.type = 'button'; btn.textContent = initials();
    fabs.insertBefore(btn, fabs.firstChild);
    var wanted = function () { return store.get('clay-music-off') !== '1'; };
    var paintBtn = function () {
      btn.classList.toggle('off', !wanted());
      btn.title = wanted() ? 'Matikan musik' : 'Putar musik';
      btn.setAttribute('aria-label', btn.title);
    };
    var waiting = false;
    var unlock = function () {
      ['pointerdown', 'keydown', 'touchend'].forEach(function (ev) { D.removeEventListener(ev, unlock, true); });
      waiting = false; apply();
    };
    function apply() {
      paintBtn();
      if (!audio) return;
      if (!wanted()) { audio.pause(); return; }
      var p = audio.play();
      if (p) p.catch(function () {
        /* browser menahan autoplay: jalan otomatis pada sentuhan pertama */
        if (waiting) return; waiting = true;
        ['pointerdown', 'keydown', 'touchend'].forEach(function (ev) { D.addEventListener(ev, unlock, true); });
      });
    }
    btn.onclick = function () {
      var playing = audio && !audio.paused;
      store.set('clay-music-off', wanted() && (playing || !audio) ? '1' : '0');
      apply();
    };
    W.addEventListener('storage', function (e) { if (e.key === 'clay-music-off') apply(); });
    function start() {
      audio = new Audio(C.music); audio.loop = true; audio.preload = 'auto'; audio.volume = 0.6;
      var at = parseFloat(store.get('clay-music-time') || '0');
      audio.addEventListener('loadedmetadata', function () { if (at > 0 && at < audio.duration - 1) audio.currentTime = at; }, { once: true });
      var save = function () { if (audio.currentTime) store.set('clay-music-time', String(audio.currentTime)); };
      setInterval(save, 2000); W.addEventListener('pagehide', save);
      audio.addEventListener('playing', function () {
        if (!('mediaSession' in navigator)) return;
        var art = artwork();
        navigator.mediaSession.metadata = new MediaMetadata({ title: C.name || 'Pterodactyl', artist: 'Musik latar', artwork: [{ src: art, sizes: '512x512', type: 'image/png' }] });
        navigator.mediaSession.setActionHandler('play', function () { store.set('clay-music-off', '0'); apply(); });
        navigator.mediaSession.setActionHandler('pause', function () { store.set('clay-music-off', '1'); apply(); });
      });
      apply();
    }
    paintBtn();
    /* hanya satu tab yang memutar; tab lain mengambil alih bila ditutup */
    if (navigator.locks) navigator.locks.request('clay-music', function () { start(); return new Promise(function () {}); });
    else start();
  }

  /* ---------- admin: bento overview + kolom cari ---------- */
  function adminExtras() {
    var path = location.pathname.replace(/\/$/, '');
    if (path === '/admin') {
      var content = $('.content');
      var bento = el('div', 'clay-bento');
      [['Servers', 'servers', 'server'], ['Nodes', 'nodes', 'nodes'], ['Users', 'users', 'users'], ['Locations', 'locations', 'pin'],
        ['Databases', 'databases', 'db'], ['Thema', 'theme', 'palette'], ['Nests & Eggs', 'nests', 'nest'], ['Mounts', 'mounts', 'mount']].forEach(function (i) {
        var a = el('a', '', icon(i[2]) + '<span></span>'); a.href = '/admin/' + i[1]; a.lastChild.textContent = i[0]; bento.appendChild(a);
      });
      if (content) content.insertBefore(bento, content.firstChild);
    }
    if (/^\/admin\/theme/.test(path)) return;
    $$('.content .box').forEach(function (box) {
      var head = $('.box-header', box), table = $('table', box);
      if (!head || !table || $('.box-header input, .box-header select', box) || $$('tr', table).length < 2) return;
      if ($('td input:not([type=checkbox]), td select, td textarea', table) && !/allocation/.test(path)) return;
      var tools = $('.box-tools', head);
      if (!tools) { tools = el('div', 'box-tools'); head.appendChild(tools); }
      var inp = el('input', 'form-control clay-filter'); inp.type = 'search'; inp.placeholder = 'Cari di tabel…';
      inp.setAttribute('aria-label', 'Cari di tabel');
      tools.insertBefore(inp, tools.firstChild);
      inp.addEventListener('input', function () {
        var q = inp.value.toLowerCase();
        $$('tr', table).forEach(function (tr) {
          if (tr.querySelector('th')) return;
          var v = tr.textContent + ' ' + $$('input', tr).map(function (i) { return i.value; }).join(' ');
          tr.style.display = v.toLowerCase().indexOf(q) > -1 ? '' : 'none';
        });
      });
    });
  }

  /* ---------- animasi: GSAP + Motion + Lenis ---------- */
  var lenis = null;
  function smooth() {
    if (reduce || !W.Lenis) return;
    var keep = '.xterm,.CodeMirror,.ace_editor,.select2-dropdown,.modal,#modal-portal,[role="dialog"],[role="listbox"],textarea,.table-responsive,#clay-menu,.sweet-alert';
    lenis = new W.Lenis({ lerp: 0.11, smoothWheel: true, prevent: function (n) { return n.matches && n.matches(keep); } });
    var raf = function (t) { lenis.raf(t); requestAnimationFrame(raf); };
    requestAnimationFrame(raf);
    if (W.ResizeObserver) new ResizeObserver(function () { lenis.resize(); }).observe(D.body);
  }
  var seen = new WeakSet();
  function enter() {
    if (reduce || !W.gsap) return;
    var list = $$('.content .box, .clay-bento a, [data-clay="card"], [data-clay-srv], [data-clay-login]').filter(function (n) {
      if (seen.has(n)) return false;
      seen.add(n);
      return !n.closest('#modal-portal,.modal,[role="dialog"],[role="menu"]') && n.offsetWidth > 80;
    }).slice(0, 24);
    if (list.length) W.gsap.from(list, { y: 22, opacity: 0, scale: 0.97, duration: 0.55, ease: 'back.out(1.5)', stagger: 0.045, clearProps: 'transform,opacity' });
  }

  /* ---------- pengamat perubahan ---------- */
  var queue = new Set(), pending = false;
  function add(n) {
    if (n.nodeType !== 1) return;
    queue.add(n); $$('*', n).forEach(function (c) { queue.add(c); });
  }
  function flush() {
    pending = false;
    var list = Array.from(queue); queue.clear();
    list.forEach(function (n) { if (n.isConnected) paint(n); });
    mark(); passwords(); enter();
  }
  function schedule() { if (!pending) { pending = true; requestAnimationFrame(flush); } }
  function watch() {
    add(D.body); flush();
    new MutationObserver(function (muts) {
      muts.forEach(function (m) {
        if (m.type === 'attributes') { if (m.target !== D.body) queue.add(m.target); }
        else m.addedNodes.forEach(add);
      });
      schedule();
    }).observe(D.body, { childList: true, subtree: true, attributes: true, attributeFilter: ['class'] });
  }

  function init() {
    isAdmin = !!$('.content-wrapper');
    buildTones(); background(); buildMenu(); welcome();
    if (isAdmin) adminExtras();
    watch(); music(); smooth();
  }
  hookLogin();
  if (D.readyState === 'loading') D.addEventListener('DOMContentLoaded', init); else init();
})();
__CLAY_JS__
cat > "$PANEL/app/Http/Controllers/Admin/ClayThemeController.php" <<'__CLAY_CTRL__'
<?php

namespace Pterodactyl\Http\Controllers\Admin;

use Illuminate\View\View;
use Illuminate\Http\Request;
use Illuminate\Http\UploadedFile;
use Illuminate\Http\RedirectResponse;
use Prologue\Alerts\AlertsMessageBag;
use Symfony\Component\Process\Process;
use Pterodactyl\Http\Controllers\Controller;
use Symfony\Component\Process\ExecutableFinder;
use Illuminate\Validation\ValidationException;

class ClayThemeController extends Controller
{
    public const COLORS = [
        'lavender' => ['Lavender', '#a78bfa'],
        'samudra' => ['Samudra', '#60a5fa'],
        'mint' => ['Mint', '#34d399'],
        'peach' => ['Peach', '#fb923c'],
        'sakura' => ['Sakura', '#f472b6'],
        'madu' => ['Madu', '#fbbf24'],
    ];

    /* Format yang boleh dibaca ffmpeg (playlist/concat sengaja ditolak). */
    private const FORMATS = ['mp3', 'wav', 'ogg', 'flac', 'aac', 'mov,mp4,m4a,3gp,3g2,mj2', 'matroska,webm', 'avi', 'asf', 'amr'];

    public function __construct(private AlertsMessageBag $alert)
    {
    }

    public static function settings(): array
    {
        $defaults = ['color' => 'lavender', 'bg' => null, 'bg_type' => null, 'music' => null, 'dim' => 55, 'owner_only' => true];
        $file = storage_path('app/clay-theme.json');
        $saved = is_file($file) ? json_decode((string) file_get_contents($file), true) : [];

        return array_merge($defaults, is_array($saved) ? $saved : []);
    }

    public static function publicConfig(): array
    {
        $s = self::settings();
        $url = fn ($f) => $f ? '/themes/clay/media/' . $f : null;

        return [
            'name' => config('app.name', 'Pterodactyl'),
            'color' => $s['color'],
            'bg' => $url($s['bg']),
            'bgType' => $s['bg_type'],
            'music' => $url($s['music']),
            'dim' => $s['dim'] / 100,
            'user' => auth()->check(),
            'admin' => (bool) optional(auth()->user())->root_admin,
        ];
    }

    public function index(Request $request): View
    {
        $settings = self::settings();

        return view('admin.clay.index', [
            'settings' => $settings,
            'colors' => self::COLORS,
            'canEdit' => $this->canEdit($request, $settings),
            'isOwner' => $request->user()->id === 1,
        ]);
    }

    public function update(Request $request): RedirectResponse
    {
        $settings = self::settings();
        abort_unless($this->canEdit($request, $settings), 403, 'Hanya Admin ID 1 yang boleh mengubah tema.');

        $request->validate([
            'color' => 'required|in:' . implode(',', array_keys(self::COLORS)),
            'dim' => 'required|integer|min:0|max:90',
            'background' => 'nullable|file|max:97280',
            'music' => 'nullable|file|max:97280',
        ]);

        @set_time_limit(0);
        $old = $settings;
        $settings['color'] = $request->input('color');
        $settings['dim'] = (int) $request->input('dim');

        if ($request->boolean('remove_bg')) {
            $settings['bg'] = $settings['bg_type'] = null;
        }
        if ($request->boolean('remove_music')) {
            $settings['music'] = null;
        }
        if ($file = $request->file('background')) {
            [$settings['bg'], $settings['bg_type']] = $this->storeBackground($file);
        }
        if ($file = $request->file('music')) {
            $settings['music'] = $this->storeMusic($file);
        }
        // Saklar ini hanya bisa diubah oleh Admin ID 1.
        if ($request->user()->id === 1) {
            $settings['owner_only'] = $request->boolean('owner_only');
        }

        if (file_put_contents(storage_path('app/clay-theme.json'), json_encode($settings), LOCK_EX) === false) {
            $this->fail('color', 'Gagal menyimpan. Cek izin folder storage/app.');
        }

        foreach (['bg', 'music'] as $key) {
            if ($old[$key] && $old[$key] !== $settings[$key]) {
                @unlink($this->dir() . '/' . basename($old[$key]));
            }
        }

        $this->alert->success('Tema berhasil disimpan.')->flash();

        return redirect()->route('admin.clay');
    }

    private function canEdit(Request $request, array $settings): bool
    {
        return $request->user()->id === 1 || !$settings['owner_only'];
    }

    private function dir(): string
    {
        $dir = public_path('themes/clay/media');
        if (!is_dir($dir)) {
            mkdir($dir, 0755, true);
        }

        return $dir;
    }

    private function fail(string $field, string $message): never
    {
        throw ValidationException::withMessages([$field => $message]);
    }

    private function bin(string $name): string
    {
        $path = (new ExecutableFinder())->find($name, null, ['/usr/bin', '/usr/local/bin', '/bin']);
        if (!$path) {
            $this->fail('music', "$name belum terpasang di server (apt install ffmpeg).");
        }

        return $path;
    }

    private function probe(UploadedFile $file, string $field): array
    {
        $p = new Process([$this->bin('ffprobe'), '-v', 'error', '-protocol_whitelist', 'file', '-show_entries', 'format=format_name:stream=codec_type,codec_name,pix_fmt', '-of', 'json', $file->getRealPath()]);
        $p->setTimeout(60);
        $p->run();
        $info = json_decode($p->getOutput(), true);
        if (!$p->isSuccessful() || !in_array($info['format']['format_name'] ?? '', self::FORMATS, true)) {
            $this->fail($field, 'Format file tidak didukung.');
        }

        return $info['streams'] ?? [];
    }

    private function ffmpeg(UploadedFile $file, array $args, string $out, string $field): void
    {
        $p = new Process(array_merge([$this->bin('ffmpeg'), '-y', '-nostdin', '-v', 'error', '-protocol_whitelist', 'file', '-i', $file->getRealPath()], $args, [$out]));
        $p->setTimeout(280);
        try {
            $p->run();
        } catch (\Throwable $e) {
            @unlink($out);
            $this->fail($field, 'Proses ffmpeg terlalu lama. Pakai file yang lebih kecil.');
        }
        if (!$p->isSuccessful()) {
            @unlink($out);
            $this->fail($field, 'ffmpeg gagal memproses file.');
        }
    }

    private function storeBackground(UploadedFile $file): array
    {
        $types = [IMAGETYPE_JPEG => 'jpg', IMAGETYPE_PNG => 'png', IMAGETYPE_WEBP => 'webp', IMAGETYPE_GIF => 'gif'];
        $image = @getimagesize($file->getRealPath());
        if ($image && isset($types[$image[2]])) {
            $name = 'bg-' . bin2hex(random_bytes(8)) . '.' . $types[$image[2]];
            if (!copy($file->getRealPath(), $this->dir() . '/' . $name)) {
                $this->fail('background', 'Gagal menyimpan gambar.');
            }
            @chmod($this->dir() . '/' . $name, 0644);

            return [$name, 'image'];
        }

        $video = null;
        foreach ($this->probe($file, 'background') as $stream) {
            if (($stream['codec_type'] ?? '') === 'video') {
                $video = $stream;
                break;
            }
        }
        if (!$video) {
            $this->fail('background', 'Pilih file gambar atau video.');
        }

        // -an: suara video latar selalu dibuang.
        $fast = ($video['codec_name'] ?? '') === 'h264' && ($video['pix_fmt'] ?? '') === 'yuv420p';
        $codec = $fast
            ? ['-c:v', 'copy']
            : ['-c:v', 'libx264', '-preset', 'veryfast', '-crf', '26', '-pix_fmt', 'yuv420p', '-vf', "scale='trunc(min(1920,iw)/2)*2':-2"];
        $name = 'bg-' . bin2hex(random_bytes(8)) . '.mp4';
        $this->ffmpeg($file, array_merge(['-map', '0:v:0', '-an'], $codec, ['-movflags', '+faststart']), $this->dir() . '/' . $name, 'background');

        return [$name, 'video'];
    }

    private function storeMusic(UploadedFile $file): string
    {
        $types = array_column($this->probe($file, 'music'), 'codec_type');
        if (!in_array('audio', $types, true)) {
            $this->fail('music', 'File ini tidak punya suara.');
        }
        // Hanya suara yang diambil, termasuk bila sumbernya video.
        $name = 'music-' . bin2hex(random_bytes(8)) . '.mp3';
        $this->ffmpeg($file, ['-map', '0:a:0', '-vn', '-c:a', 'libmp3lame', '-b:a', '160k'], $this->dir() . '/' . $name, 'music');

        return $name;
    }
}
__CLAY_CTRL__
cat > "$PANEL/resources/views/admin/clay/index.blade.php" <<'__CLAY_VIEW__'
@extends('layouts.admin')

@section('title')
    Thema
@endsection

@section('content-header')
    <h1>Thema<small>Atur latar belakang, warna, dan musik panel.</small></h1>
    <ol class="breadcrumb">
        <li><a href="{{ route('admin.index') }}">Admin</a></li>
        <li class="active">Thema</li>
    </ol>
@endsection

@section('content')
@if(!$canEdit)
    <div class="alert alert-warning">Tema dikunci. Hanya Admin ID 1 yang boleh mengubahnya.</div>
@endif
<form action="{{ route('admin.clay.update') }}" method="POST" enctype="multipart/form-data" id="ctForm">
    {!! csrf_field() !!}
    <fieldset @if(!$canEdit) disabled @endif>
    <div class="ct-grid">
        <div class="box box-primary ct-6">
            <div class="box-header with-border"><h3 class="box-title">Warna Tema</h3></div>
            <div class="box-body">
                <div class="ct-colors">
                    @foreach($colors as $key => [$label, $hex])
                        <label class="ct-color">
                            <input type="radio" name="color" value="{{ $key }}" @if($settings['color'] === $key) checked @endif>
                            <span><i style="background:{{ $hex }}"></i>{{ $label }}</span>
                        </label>
                    @endforeach
                </div>
            </div>
        </div>

        <div class="box box-primary ct-3">
            <div class="box-header with-border"><h3 class="box-title">Latar Belakang</h3></div>
            <div class="box-body">
                @if($settings['bg'] && $settings['bg_type'] === 'video')
                    <video class="ct-preview" src="/themes/clay/media/{{ $settings['bg'] }}" muted autoplay loop playsinline></video>
                @elseif($settings['bg'])
                    <img class="ct-preview" src="/themes/clay/media/{{ $settings['bg'] }}" alt="Latar saat ini">
                @else
                    <div class="ct-empty">Belum ada latar. Memakai gradasi warna tema.</div>
                @endif
                <div class="form-group">
                    <label class="control-label" for="ctBg">Pilih gambar atau video (maks 95 MB)</label>
                    <input type="file" id="ctBg" name="background" class="form-control ct-file" accept="image/png,image/jpeg,image/webp,image/gif,video/*">
                    <p class="text-muted small">Suara video latar otomatis dibuang.</p>
                </div>
                <div class="form-group">
                    <label class="control-label" for="ctDim">Gelapkan latar: <b id="ctDimVal">{{ $settings['dim'] }}</b>%</label>
                    <input type="range" id="ctDim" name="dim" min="0" max="90" value="{{ $settings['dim'] }}" style="width:100%">
                </div>
                @if($settings['bg'])
                    <label class="ct-switch"><input type="checkbox" name="remove_bg" value="1"><i></i><span>Hapus latar</span></label>
                @endif
            </div>
        </div>

        <div class="box box-primary ct-3">
            <div class="box-header with-border"><h3 class="box-title">Musik Latar</h3></div>
            <div class="box-body">
                @if($settings['music'])
                    <div class="ct-empty"><audio controls preload="metadata" src="/themes/clay/media/{{ $settings['music'] }}" style="width:100%"></audio></div>
                @else
                    <div class="ct-empty">Belum ada musik.</div>
                @endif
                <div class="form-group">
                    <label class="control-label" for="ctMusic">Pilih file audio atau video (maks 95 MB)</label>
                    <input type="file" id="ctMusic" name="music" class="form-control ct-file" accept="audio/*,video/*">
                    <p class="text-muted small">Dari video hanya diambil suaranya (ffmpeg). Ikon musik memakai inisial nama di Settings.</p>
                </div>
                @if($settings['music'])
                    <label class="ct-switch"><input type="checkbox" name="remove_music" value="1"><i></i><span>Hapus musik</span></label>
                @endif
            </div>
        </div>

        <div class="box box-warning ct-6">
            <div class="box-header with-border"><h3 class="box-title">Hak Akses</h3></div>
            <div class="box-body">
                <label class="ct-switch">
                    <input type="checkbox" name="owner_only" value="1" @if($settings['owner_only']) checked @endif @if(!$isOwner) disabled @endif>
                    <i></i>
                    <span><b>Hanya Admin ID 1 yang boleh edit thema</b><br><small class="text-muted">Saklar ini hanya bisa diubah oleh Admin ID 1.</small></span>
                </label>
            </div>
            <div class="box-footer">
                <button type="submit" class="btn btn-primary pull-right" id="ctSave">Simpan Thema</button>
            </div>
        </div>
    </div>
    </fieldset>
</form>
@endsection

@section('footer-scripts')
    @parent
    <script>
        $('#ctDim').on('input', function () { $('#ctDimVal').text(this.value); });
        $('.ct-file').on('change', function () {
            if (this.files[0] && this.files[0].size > 95 * 1024 * 1024) {
                swal('File terlalu besar', 'Maksimal 95 MB.', 'warning');
                this.value = '';
            }
        });
        $('input[name="color"]').on('change', function () {
            document.documentElement.setAttribute('data-clay-color', this.value);
        });
        $('#ctForm').on('submit', function () {
            $('#ctSave').prop('disabled', true).html('<i class="fa fa-refresh fa-spin"></i> Mengunggah & memproses…');
        });
    </script>
@endsection
__CLAY_VIEW__
cat > "$PANEL/resources/views/partials/clay/head.blade.php" <<'__CLAY_HEAD__'
@php
    $clay = \Pterodactyl\Http\Controllers\Admin\ClayThemeController::publicConfig();
    $clayAsset = function (string $path, ?string $cdn = null) {
        $file = public_path('themes/clay/' . $path);
        return is_file($file) && filesize($file) > 0 ? '/themes/clay/' . $path . '?v=' . filemtime($file) : $cdn;
    };
@endphp
<script>
    window.ClayConfig = {!! json_encode($clay, JSON_HEX_TAG | JSON_HEX_AMP | JSON_HEX_APOS | JSON_HEX_QUOT) !!};
    document.documentElement.setAttribute('data-clay-color', window.ClayConfig.color);
    document.documentElement.style.setProperty('--dim', window.ClayConfig.dim);
</script>
<link rel="stylesheet" href="{{ $clayAsset('clay.css') }}">
<script defer src="{{ $clayAsset('vendor/gsap.min.js', 'https://cdn.jsdelivr.net/npm/gsap@3.12.5/dist/gsap.min.js') }}"></script>
<script defer src="{{ $clayAsset('vendor/motion.js', 'https://cdn.jsdelivr.net/npm/motion@11.11.17/dist/motion.js') }}"></script>
<script defer src="{{ $clayAsset('vendor/lenis.min.js', 'https://cdn.jsdelivr.net/npm/lenis@1.1.18/dist/lenis.min.js') }}"></script>
<script defer src="{{ $clayAsset('clay.js') }}"></script>
__CLAY_HEAD__

info "Mengunduh GSAP, Motion, Lenis..."
fetch() {
    if curl -fsSL --max-time 60 "$2" -o "$TMP/lib.js"; then
        mv "$TMP/lib.js" "$ASSET/vendor/$1"
    else
        warn "Gagal unduh $1 (akan dimuat dari CDN)"
    fi
}
fetch gsap.min.js  https://cdn.jsdelivr.net/npm/gsap@3.12.5/dist/gsap.min.js
fetch motion.js    https://cdn.jsdelivr.net/npm/motion@11.11.17/dist/motion.js
fetch lenis.min.js https://cdn.jsdelivr.net/npm/lenis@1.1.18/dist/lenis.min.js

php "$TMP/patch.php" "$PANEL" install

find "$ASSET" "$PANEL/resources/views/admin/clay" "$PANEL/resources/views/partials/clay" -type d -exec chmod 755 {} +
find "$ASSET" "$PANEL/resources/views/admin/clay" "$PANEL/resources/views/partials/clay" -type f -exec chmod 644 {} +
chmod 644 "$PANEL/app/Http/Controllers/Admin/ClayThemeController.php"
chown -R "$OWNER" "$ASSET" "$PANEL/resources/views/admin/clay" "$PANEL/resources/views/partials/clay" \
    "$PANEL/app/Http/Controllers/Admin/ClayThemeController.php"

# batas unggah PHP (nginx resmi Pterodactyl sudah 100M)
for d in /etc/php/*/fpm/conf.d; do
    [ -d "$d" ] || continue
    printf 'upload_max_filesize=100M\npost_max_size=100M\n' > "$d/99-clay-theme.ini"
    v="$(echo "$d" | cut -d/ -f4)"
    systemctl reload "php$v-fpm" 2>/dev/null || true
done
if command -v nginx >/dev/null && ! nginx -T 2>/dev/null | grep -q 'client_max_body_size'; then
    warn "Tambahkan 'client_max_body_size 100m;' di config nginx panel, lalu reload nginx."
fi

clear_cache
info "SELESAI! Refresh browser (Ctrl+Shift+R)."
info "Atur tema di: Admin > Thema  (/admin/theme)"
info "Setelah update panel, jalankan lagi: sudo bash thema.sh"
