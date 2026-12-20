#!/usr/bin/env bash
# =====================================================================
#  KruzzyX Neobrutalism Theme v3.5 - Pterodactyl Panel 1.x
#  Pasang  : sudo bash thema.sh
#  Hapus   : sudo bash thema.sh uninstall
#  Path    : PANEL_DIR=/path/panel sudo -E bash thema.sh
# =====================================================================
set -euo pipefail

P="${PANEL_DIR:-/var/www/pterodactyl}"
MODE="${1:-install}"
say(){ printf '\033[1;33m[KruzzyX]\033[0m %s\n' "$*"; }
die(){ printf '\033[1;31m[GAGAL]\033[0m %s\n' "$*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "Jalankan sebagai root (sudo)."
[[ -f "$P/artisan" && -f "$P/resources/views/layouts/admin.blade.php" && -f "$P/resources/views/templates/wrapper.blade.php" ]] \
  || die "Panel Pterodactyl 1.x tidak ditemukan di $P (versi 2.0 beta tidak didukung)."
command -v php >/dev/null || die "PHP tidak ditemukan."

WEBUSER="$(stat -c '%U' "$P/storage")"
WEBGROUP="$(stat -c '%G' "$P/storage")"
PATCHER="$(mktemp)"
trap 'rm -f "$PATCHER"' EXIT

# ---------- bingkai: nginx/PHP bawaan melarang frame (DENY); ubah ke SAMEORIGIN agar musik tidak terpotong ----------
CATATAN="$P/storage/kx-frame"
POLA="X-Frame-Options[ \"']+"
daftar_nginx() { nginx -T 2>/dev/null | sed -n 's/^# configuration file \(.*\):$/\1/p' || true; }
atur_frame() {
  local dari="$1" ke="$2" f
  command -v nginx >/dev/null 2>&1 || return 0
  for f in $(daftar_nginx); do
    f="$(readlink -f "$f")"
    grep -qiE "$POLA$dari" "$f" || continue
    cp -p "$f" "$f.kxbak"
    sed -i -E "s/($POLA)$dari/\1$ke/Ig" "$f"
    if nginx -t >/dev/null 2>&1; then rm -f "$f.kxbak"; echo "nginx: $f -> $ke"; echo "$f" >> "$CATATAN"; else mv "$f.kxbak" "$f"; fi
  done
  nginx -s reload >/dev/null 2>&1 || systemctl reload nginx >/dev/null 2>&1 || true
}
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
  if [ -z "$kepala" ]; then say "CEK BINGKAI: tidak bisa mengakses panel dari VPS."
  elif echo "$kepala" | grep -qiE "x-frame-options: *deny|frame-ancestors +'none'"; then say "CEK BINGKAI: GAGAL, server masih menolak (DENY). Musik tetap jalan tapi putus saat pindah halaman."
  else say "CEK BINGKAI: OK, musik tidak akan terpotong."; fi
}

# ---------- patcher (idempotent, pakai penanda KX) ----------
cat > "$PATCHER" <<'PHP'
<?php
[$me, $root, $mode] = $argv;
$admin = "$root/resources/views/layouts/admin.blade.php";
$wrap  = "$root/resources/views/templates/wrapper.blade.php";
$route = "$root/routes/admin.php";

function strip_kx(string $s): string {
    $s = preg_replace('~[ \t]*\{\{-- KX:START --\}\}.*?\{\{-- KX:END --\}\}\r?\n?~s', '', $s);
    return preg_replace('~\r?\n?// KX:START.*?// KX:END\r?\n?~s', '', $s);
}
$files = [];
foreach ([$admin, $wrap, $route] as $f) $files[$f] = strip_kx(file_get_contents($f));

if ($mode === 'install') {
    $inc = "    {{-- KX:START --}}\n    @include('kx.assets')\n    {{-- KX:END --}}\n";
    foreach ([$admin, $wrap] as $f) {
        $pos = strripos($files[$f], '</head>');
        if ($pos === false) { fwrite(STDERR, "Tag </head> tidak ada di $f\n"); exit(1); }
        $files[$f] = substr_replace($files[$f], $inc, $pos, 0);
    }
    $li = "\n                        {{-- KX:START --}}\n"
        . "                        <li class=\"{{ Route::currentRouteName() === 'admin.kxtheme' ? 'active' : '' }}\">\n"
        . "                            <a href=\"{{ route('admin.kxtheme') }}\"><i class=\"fa fa-paint-brush\"></i> <span>Themes</span></a>\n"
        . "                        </li>\n"
        . "                        {{-- KX:END --}}\n";
    $a = strpos($files[$admin], "route('admin.api.index')");
    $end = $a === false ? false : strpos($files[$admin], '</li>', $a);
    if ($end === false) { fwrite(STDERR, "Menu Application API tidak ditemukan\n"); exit(1); }
    $files[$admin] = substr_replace($files[$admin], $li, $end + 5, 0);

    $files[$route] = rtrim($files[$route]) . "\n\n// KX:START\n"
        . "Route::get('/kx-theme', [\\Pterodactyl\\Http\\Controllers\\Admin\\KxThemeController::class, 'index'])->name('admin.kxtheme');\n"
        . "Route::post('/kx-theme', [\\Pterodactyl\\Http\\Controllers\\Admin\\KxThemeController::class, 'update'])->name('admin.kxtheme.update');\n"
        . "// KX:END\n";
}
foreach ($files as $f => $s) file_put_contents($f, $s);
PHP

clear_cache(){
  cd "$P"
  php artisan view:clear >/dev/null
  php artisan route:clear >/dev/null
  php artisan config:clear >/dev/null
  chown -R "$WEBUSER:$WEBGROUP" storage bootstrap/cache
  for s in $(systemctl list-units --type=service --no-legend 2>/dev/null | grep -o 'php[0-9.]*-fpm\.service' || true); do
    systemctl restart "$s"
  done
}

if [[ "$MODE" == "uninstall" ]]; then
  php "$PATCHER" "$P" uninstall
  rm -rf "$P/public/kx" "$P/resources/views/kx" "$P/resources/views/admin/kx" \
         "$P/app/Http/Controllers/Admin/KxThemeController.php" "$P/storage/app/kx-theme.json"
  frame_panel SAMEORIGIN DENY
  if [[ -f "$CATATAN" ]]; then atur_frame SAMEORIGIN DENY; rm -f "$CATATAN"; fi
  clear_cache
  say "Tema dihapus. Panel kembali ke tampilan asli."
  exit 0
fi

# ---------- dependensi ----------
if ! command -v ffmpeg >/dev/null; then
  say "Memasang ffmpeg..."
  apt-get update -qq && apt-get install -y -qq ffmpeg || die "Gagal memasang ffmpeg."
fi

BK="/var/backups/kx-theme/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BK"
cp "$P/resources/views/layouts/admin.blade.php" "$P/resources/views/templates/wrapper.blade.php" "$P/routes/admin.php" "$BK/"
say "Backup: $BK"

mkdir -p "$P/public/kx/uploads" "$P/public/kx/vendor" "$P/resources/views/kx" "$P/resources/views/admin/kx"

fetch(){ curl -fsSL --max-time 40 "$2" -o "$P/public/kx/vendor/$1" || { say "Lewati $1 (tidak terunduh, tema tetap jalan)"; : > "$P/public/kx/vendor/$1"; }; }
fetch gsap.js   "https://cdn.jsdelivr.net/npm/gsap@3.12.5/dist/gsap.min.js"
fetch lenis.js  "https://cdn.jsdelivr.net/npm/lenis@1.1.13/dist/lenis.min.js"
fetch motion.js "https://cdn.jsdelivr.net/npm/motion@11.11.13/dist/motion.js"

# ---------- controller ----------
cat > "$P/app/Http/Controllers/Admin/KxThemeController.php" <<'PHP'
<?php

namespace Pterodactyl\Http\Controllers\Admin;

use Illuminate\Http\Request;
use Illuminate\Http\UploadedFile;
use Symfony\Component\Process\Process;
use Pterodactyl\Http\Controllers\Controller;
use Illuminate\Validation\ValidationException;

class KxThemeController extends Controller
{
    // bg, card, card2, ink, line, primary, accent, on-accent
    public const PALETTES = [
        'klasik' => ['Klasik Merah', '#f1e6d0', '#f8f0df', '#ecdcb6', '#1a1613', '#1a1613', '#d6291e', '#efc048', '#1a1613'],
        'laut'   => ['Biru Samudra', '#e8efff', '#f8faff', '#d3e0ff', '#111a33', '#111a33', '#2f55e0', '#ffd23f', '#111a33'],
        'daun'   => ['Mint Segar', '#e2f3ea', '#f6fcf8', '#c6e9d7', '#10231b', '#10231b', '#0f7f62', '#ffb84d', '#10231b'],
        'anggur' => ['Lavender', '#efeaff', '#fbf9ff', '#dcd1ff', '#1d1535', '#1d1535', '#6842e0', '#b8f25a', '#1d1535'],
        'senja'  => ['Sakura', '#ffeaf0', '#fff8fa', '#ffd2de', '#2b1220', '#2b1220', '#cc2862', '#7ee0d2', '#2b1220'],
        'malam'  => ['Midnight', '#141726', '#1f2336', '#2c3250', '#eef0ff', '#05060c', '#6d4df2', '#ffd166', '#141726'],
    ];

    public const DEFAULTS = [
        'welcome' => 'WELCOME TO DASHBOARD', 'brand' => 'PTERODACTYL', 'palette' => 'klasik', 'bg' => null, 'bg_type' => null, 'overlay' => 70,
        'music' => null, 'volume' => 60, 'autoplay' => true, 'owner_only' => true,
        'tg_install' => '', 'tg_dev' => '', 'tg_channel' => '',
        'footer_text' => '', 'footer_size' => 16, 'footer_align' => 'center',
    ];

    public static function settings(): array
    {
        $file = storage_path('app/kx-theme.json');
        $data = is_file($file) ? json_decode(file_get_contents($file), true) : [];

        return array_merge(self::DEFAULTS, is_array($data) ? $data : []);
    }

    private function canEdit(Request $request, array $s): bool
    {
        return (bool) $request->user()->root_admin && (!$s['owner_only'] || $request->user()->id === 1);
    }

    public function index(Request $request)
    {
        $s = self::settings();

        return view('admin.kx.index', [
            's' => $s,
            'palettes' => self::PALETTES,
            'canEdit' => $this->canEdit($request, $s),
            'isOwner' => $request->user()->id === 1,
        ]);
    }

    public function update(Request $request)
    {
        $s = self::settings();
        abort_unless($this->canEdit($request, $s), 403, 'Hanya admin ID 1 yang boleh mengubah tema.');

        $tg = 'nullable|string|max:100';
        $data = $request->validate([
            'welcome' => 'nullable|string|max:40',
            'brand' => 'required|string|max:24',
            'palette' => 'required|in:' . implode(',', array_keys(self::PALETTES)),
            'overlay' => 'required|integer|between:0,95',
            'volume' => 'required|integer|between:0,100',
            'tg_install' => $tg, 'tg_dev' => $tg, 'tg_channel' => $tg,
            'footer_text' => 'nullable|string|max:40',
            'footer_size' => 'required|integer|between:10,40',
            'footer_align' => 'required|in:left,center,right',
            'bg_file' => 'nullable|file|max:102400',
            'music_file' => 'nullable|file|max:102400',
        ]);

        foreach (['welcome', 'brand', 'palette', 'overlay', 'volume', 'tg_install', 'tg_dev', 'tg_channel', 'footer_text', 'footer_size', 'footer_align'] as $k) {
            $s[$k] = $data[$k] ?? '';
        }
        $s['welcome'] = $s['welcome'] ?: self::DEFAULTS['welcome'];
        $s['footer_size'] = (int) $s['footer_size'];
        $s['footer_text'] = trim(strip_tags((string) $s['footer_text']));
        foreach (['tg_install', 'tg_dev', 'tg_channel'] as $k) {
            $v = preg_replace('~^\s*(https?://)?((t|telegram)\.me/)?@?~i', '', (string) $s[$k]);
            $s[$k] = substr(preg_replace('/[^A-Za-z0-9_]/', '', $v), 0, 32);
        }
        $s['autoplay'] = $request->boolean('autoplay');
        if ($request->user()->id === 1) {
            $s['owner_only'] = $request->boolean('owner_only');
        }

        $old = [];
        if ($request->boolean('remove_bg')) {
            $old[] = $s['bg'];
            $s['bg'] = $s['bg_type'] = null;
        }
        if ($request->boolean('remove_music')) {
            $old[] = $s['music'];
            $s['music'] = null;
        }
        if ($file = $request->file('bg_file')) {
            $old[] = $s['bg'];
            [$s['bg'], $s['bg_type']] = $this->storeBackground($file);
        }
        if ($file = $request->file('music_file')) {
            $old[] = $s['music'];
            $s['music'] = $this->storeMusic($file);
        }

        file_put_contents(storage_path('app/kx-theme.json'), json_encode($s, JSON_PRETTY_PRINT), LOCK_EX);
        foreach (array_filter($old) as $name) {
            @unlink(public_path('kx/uploads/' . basename($name)));
        }

        return redirect()->route('admin.kxtheme')->with('kx_ok', 'Tema tersimpan.');
    }

    private const VIDEO_EXT = ['mp4', 'webm', 'mov', 'mkv', 'm4v', 'avi', '3gp', '3g2', 'flv', 'wmv', 'mpg', 'mpeg', 'ts', 'mts', 'm2ts', 'ogv', 'f4v'];

    private function storeBackground(UploadedFile $file): array
    {
        $ext = strtolower($file->getClientOriginalExtension());
        $mime = strtolower((string) $file->getMimeType());
        $name = 'bg-' . bin2hex(random_bytes(8));

        if (str_starts_with($mime, 'image/')) {
            if (in_array($ext, ['jpg', 'jpeg', 'png', 'webp', 'gif', 'avif'], true)) {
                $file->move(public_path('kx/uploads'), "$name.$ext");

                return ["$name.$ext", 'image'];
            }
            $this->ffmpeg('bg_file', $file->getRealPath(), public_path("kx/uploads/$name.webp"), ['-vf', "scale='min(1920,iw)':-2", '-q:v', '80']);

            return ["$name.webp", 'image'];
        }
        if (!str_starts_with($mime, 'video/') && !in_array($ext, self::VIDEO_EXT, true)) {
            $this->fail('bg_file', 'Format latar tidak didukung.');
        }
        $this->ffmpeg('bg_file', $file->getRealPath(), public_path("kx/uploads/$name.mp4"), [
            '-an', '-vf', "scale='min(1280,iw)':-2", '-c:v', 'libx264', '-preset', 'veryfast',
            '-crf', '28', '-pix_fmt', 'yuv420p', '-movflags', '+faststart',
        ]);

        return ["$name.mp4", 'video'];
    }

    private function storeMusic(UploadedFile $file): string
    {
        $ext = strtolower($file->getClientOriginalExtension());
        $mime = strtolower((string) $file->getMimeType());
        $okExt = array_merge(['mp3', 'wav', 'ogg', 'm4a', 'aac', 'flac', 'opus', 'weba', 'wma', 'amr', 'mka'], self::VIDEO_EXT);
        if (!str_starts_with($mime, 'audio/') && !str_starts_with($mime, 'video/') && !in_array($ext, $okExt, true)) {
            $this->fail('music_file', 'Format audio/video tidak didukung.');
        }
        $name = 'music-' . bin2hex(random_bytes(8)) . '.mp3';
        $this->ffmpeg('music_file', $file->getRealPath(), public_path("kx/uploads/$name"), [
            '-map', '0:a:0', '-vn', '-c:a', 'libmp3lame', '-b:a', '128k',
        ]);

        return $name;
    }

    private function ffmpeg(string $field, string $in, string $out, array $args): void
    {
        set_time_limit(300);
        $p = new Process(array_merge(['ffmpeg', '-y', '-nostdin', '-protocol_whitelist', 'file,pipe', '-i', $in], $args, [$out]));
        $p->setTimeout(280);
        $p->run();
        if (!$p->isSuccessful()) {
            @unlink($out);
            $this->fail($field, 'Gagal diproses: file rusak atau videonya tidak punya suara.');
        }
    }

    private function fail(string $field, string $message): never
    {
        throw ValidationException::withMessages([$field => $message]);
    }
}
PHP

# ---------- partial aset (login, dashboard, admin) ----------
cat > "$P/resources/views/kx/assets.blade.php" <<'BLADE'
@php
    $kx = \Pterodactyl\Http\Controllers\Admin\KxThemeController::settings();
    $c = \Pterodactyl\Http\Controllers\Admin\KxThemeController::PALETTES[$kx['palette']] ?? \Pterodactyl\Http\Controllers\Admin\KxThemeController::PALETTES['klasik'];
    $u = auth()->user();
    $stats = null;
    if ($u && $u->root_admin && request()->is('admin')) {
        $stats = [
            'Servers' => \Pterodactyl\Models\Server::count(), 'Users' => \Pterodactyl\Models\User::count(),
            'Nodes' => \Pterodactyl\Models\Node::count(), 'Locations' => \Pterodactyl\Models\Location::count(),
        ];
    }
    $cfg = array_merge($kx, ['user' => $u ? trim($u->name_first . ' ' . $u->name_last) : null,
        'isAdmin' => (bool) ($u->root_admin ?? false), 'app' => config('app.name'), 'stats' => $stats,
        'pal' => ['bg' => $c[1], 'card' => $c[2], 'ink' => $c[4], 'line' => $c[5], 'pri' => $c[6], 'acc' => $c[7], 'on' => $c[8]]]);
    $ver = @filemtime(public_path('kx/theme.js'));
@endphp
@if(!empty($kx['music']))
<script>(function(){try{if(window!==window.top)return;if(location.pathname.indexOf('/kx/')===0)return;var n=+sessionStorage.getItem('kx_noframe')||0;if(Date.now()-n<60000)return;location.replace('/kx/shell.html#'+encodeURIComponent(location.pathname+location.search+location.hash));}catch(e){}})();</script>
@endif
<meta name="viewport" content="width=device-width, initial-scale=1">
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Archivo+Black&family=Barlow+Condensed:wght@800&family=Space+Grotesk:wght@400;500;700&family=Space+Mono:wght@400;700&display=swap">
<style>:root{--bg:{{ $c[1] }};--card:{{ $c[2] }};--card2:{{ $c[3] }};--ink:{{ $c[4] }};--line:{{ $c[5] }};--pri:{{ $c[6] }};--acc:{{ $c[7] }};--on-acc:{{ $c[8] }};--overlay:{{ (int) $kx['overlay'] / 100 }}}</style>
<link rel="stylesheet" href="/kx/theme.css?v={{ $ver }}">
<script>window.KX = {!! json_encode($cfg, JSON_HEX_TAG | JSON_HEX_AMP | JSON_HEX_APOS | JSON_HEX_QUOT) !!};</script>
<script src="/kx/vendor/gsap.js" defer></script>
<script src="/kx/vendor/lenis.js" defer></script>
<script src="/kx/vendor/motion.js" defer></script>
<script src="/kx/theme.js?v={{ $ver }}" defer></script>
BLADE

# ---------- halaman admin tema ----------
cat > "$P/resources/views/admin/kx/index.blade.php" <<'BLADE'
@extends('layouts.admin')

@section('title') Themes @endsection

@section('content-header')
    <h1>Themes<small>Warna, latar belakang, dan musik panel.</small></h1>
@endsection

@section('content')
@if(session('kx_ok'))<div class="alert alert-success">{{ session('kx_ok') }}</div>@endif
@unless($canEdit)<div class="alert alert-warning">Mode lihat saja: hanya admin ID 1 yang boleh mengubah tema.</div>@endunless
<form action="{{ route('admin.kxtheme.update') }}" method="POST" enctype="multipart/form-data" id="kx-form">
    {!! csrf_field() !!}
    <fieldset @unless($canEdit) disabled @endunless>
    <div class="kx-bento">
        <div class="box kx-wide">
            <div class="box-header with-border"><h3 class="box-title">Warna</h3></div>
            <div class="box-body kx-swatches">
                @foreach($palettes as $key => $p)
                    <label class="kx-swatch">
                        <input type="radio" name="palette" value="{{ $key }}" @if($s['palette'] === $key) checked @endif>
                        <span><i style="background:{{ $p[6] }}"></i><i style="background:{{ $p[7] }}"></i><i style="background:{{ $p[1] }}"></i></span>
                        {{ $p[0] }}
                    </label>
                @endforeach
            </div>
        </div>
        <div class="box">
            <div class="box-header with-border"><h3 class="box-title">Latar belakang</h3></div>
            <div class="box-body">
                <label>Pilih gambar atau video dari Galeri</label>
                <input type="file" name="bg_file" id="kx-bgin" accept="image/*,video/*" class="kx-hide">
                <div class="kx-pick">
                    <button type="button" class="btn" data-kx-pick="kx-bgin" data-accept="image/*,video/*">Pilih dari Galeri</button>
                    <span class="text-muted kx-fname" id="kx-name-bg_file">Belum ada file</span>
                </div>
                <p class="text-muted">Maks 100 MB. Gambar atau video format apa saja. Suara video otomatis dibuang.</p>
                <div class="kx-prev" id="kx-bgprev" @unless($s['bg']) style="display:none" @endunless>
                    @if($s['bg'] && $s['bg_type'] === 'video')<video src="/kx/uploads/{{ $s['bg'] }}" muted loop autoplay playsinline></video>
                    @elseif($s['bg'])<img src="/kx/uploads/{{ $s['bg'] }}" alt="">@endif
                </div>
                <label>Lapisan penutup</label>
                <input type="range" name="overlay" min="0" max="95" value="{{ $s['overlay'] }}">
                @if($s['bg'])<label><input type="checkbox" name="remove_bg" value="1"> Hapus latar sekarang</label>@endif
            </div>
        </div>
        <div class="box">
            <div class="box-header with-border"><h3 class="box-title">Musik</h3></div>
            <div class="box-body">
                <label>Pilih sumber musik</label>
                <input type="file" name="music_file" id="kx-muin" accept="audio/*,video/*" class="kx-hide">
                <div class="kx-pick">
                    <button type="button" class="btn" data-kx-pick="kx-muin" data-accept="video/*">Dari Galeri</button>
                    <button type="button" class="btn" data-kx-pick="kx-muin" data-accept="audio/*,.mp3,.m4a,.wav,.ogg,.aac,.flac,.opus">Dari File</button>
                    <span class="text-muted kx-fname" id="kx-name-music_file">Belum ada file</span>
                </div>
                <p class="text-muted">Maks 100 MB. "Dari Galeri" untuk video (diambil suaranya saja), "Dari File" untuk mp3 dan sejenisnya. Disimpan sebagai mp3.</p>
                <div class="kx-prev" id="kx-auprev" @unless($s['music']) style="display:none" @endunless>
                    @if($s['music'])<audio controls src="/kx/uploads/{{ $s['music'] }}"></audio>@endif
                </div>
                <label>Volume</label>
                <input type="range" name="volume" min="0" max="100" value="{{ $s['volume'] }}">
                <label class="kx-switch"><input type="checkbox" name="autoplay" value="1" @if($s['autoplay']) checked @endif><span></span>Putar otomatis</label>
                @if($s['music'])<label><input type="checkbox" name="remove_music" value="1"> Hapus musik sekarang</label>@endif
            </div>
        </div>
        <div class="box">
            <div class="box-header with-border"><h3 class="box-title">Banner dan Telegram</h3></div>
            <div class="box-body">
                <label>Teks atas banner</label>
                <input class="form-control" name="welcome" maxlength="40" placeholder="WELCOME TO DASHBOARD" value="{{ old('welcome', $s['welcome']) }}">
                <label>Nama besar di banner</label>
                <input class="form-control" name="brand" maxlength="24" required value="{{ old('brand', $s['brand']) }}">
                @foreach(['tg_install' => 'Install panel/tema', 'tg_dev' => 'Hubungi dev', 'tg_channel' => 'Channel info'] as $k => $label)
                    <label>{{ $label }}</label>
                    <input class="form-control" name="{{ $k }}" placeholder="username atau link, boleh kosong" value="{{ old($k, $s[$k]) }}">
                @endforeach
            </div>
        </div>
        <div class="box">
            <div class="box-header with-border"><h3 class="box-title">Teks footer</h3></div>
            <div class="box-body">
                <label>Teks footer ("Panel by ...")</label>
                <input class="form-control" name="footer_text" maxlength="40" placeholder="Panel by KruzzyX" value="{{ old('footer_text', $s['footer_text']) }}">
                <label>Ukuran teks (<span id="kx-fsv">{{ $s['footer_size'] }}</span>px)</label>
                <input type="range" name="footer_size" id="kx-fs" min="10" max="40" value="{{ $s['footer_size'] }}">
                <label>Posisi teks</label>
                <select class="form-control" name="footer_align">
                    @foreach(['left' => 'Kiri', 'center' => 'Tengah', 'right' => 'Kanan'] as $v => $l)
                        <option value="{{ $v }}" @if($s['footer_align'] === $v) selected @endif>{{ $l }}</option>
                    @endforeach
                </select>
                <p class="text-muted">Kosongkan teks untuk memakai "Panel by KruzzyX".</p>
            </div>
        </div>
        <div class="box">
            <div class="box-header with-border"><h3 class="box-title">Hak akses</h3></div>
            <div class="box-body">
                <label class="kx-switch"><input type="checkbox" name="owner_only" value="1" @if($s['owner_only']) checked @endif @unless($isOwner) disabled @endunless><span></span>Hanya admin ID 1 yang boleh edit tema</label>
                <p class="text-muted">Tombol ini hanya bisa diubah admin ID 1.</p>
            </div>
        </div>
    </div>
    <button type="submit" class="btn btn-primary kx-save">Simpan tema</button>
    </fieldset>
</form>
@endsection
BLADE

# ---------- CSS ----------
cat > "$P/public/kx/theme.css" <<'CSS'
html,body{background:var(--bg)!important;color:var(--ink)!important;font-family:'Space Grotesk',system-ui,sans-serif!important}
body :where(:not(i,svg,svg *,code,code *,pre,pre *,.fa,.glyphicon,.xterm,.xterm *,.CodeMirror,.CodeMirror *,.ace_editor,.ace_editor *)){font-family:'Space Grotesk',system-ui,sans-serif!important}
body{background-image:radial-gradient(color-mix(in srgb,var(--ink) 13%,transparent) 1.5px,transparent 1.5px)!important;background-size:22px 22px!important}
body::after{content:"";position:fixed;inset:0;z-index:99990;pointer-events:none;opacity:.16;mix-blend-mode:multiply;background-image:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='160' height='160'%3E%3Cfilter id='n'%3E%3CfeTurbulence baseFrequency='.9' numOctaves='2' stitchTiles='stitch'/%3E%3CfeColorMatrix type='saturate' values='0'/%3E%3C/filter%3E%3Crect width='100%25' height='100%25' filter='url(%23n)'/%3E%3C/svg%3E")}
#kx-bg{position:fixed;inset:0;z-index:-2}
#kx-bg>*{width:100%;height:100%;object-fit:cover}
#kx-bg::after{content:"";position:absolute;inset:0;background:var(--bg);opacity:var(--overlay)}
body.kx-has-bg{background:transparent!important}
h1,h2,h3,h4,.box-title{font-family:'Archivo Black',sans-serif!important;color:var(--ink)!important}

/* ===== kartu ===== */
.box,.nav-tabs-custom,.info-box,.well,.panel,.modal-content,.sweet-alert,.callout,.dropdown-menu,.select2-dropdown,.kx-card,.kx-surface.kx-box{background:var(--card)!important;color:var(--ink)!important;border:2.5px solid var(--line)!important;border-radius:18px!important;box-shadow:0 5px 0 var(--line)!important}
.kx-surface{background-color:var(--card)!important}
.kx-surface .kx-surface{background-color:var(--card2)!important}
.kx-text,.kx-text::placeholder{color:var(--ink)!important}
.kx-clear{background:transparent!important;box-shadow:none!important}
.kx-gone,.kx-gone *{display:none!important;visibility:hidden!important;opacity:0!important;pointer-events:none!important;height:0!important;max-height:0!important;margin:0!important;padding:0!important;border:0!important;box-shadow:none!important}
[data-kxnuke],[data-kxnuke] *{display:none!important;visibility:hidden!important;pointer-events:none!important}

/* ===== tombol ===== */
.btn,#app button:not([role=switch]):not(.kx-plain),#app a[class*="Button"],.sweet-alert button,input[type=submit],::file-selector-button,.kx-btn{font-family:'Space Grotesk',sans-serif!important;font-weight:700!important;text-transform:none!important;border:2px solid var(--line)!important;border-radius:12px!important;box-shadow:0 3px 0 var(--line)!important;background-image:none!important;transition:transform .12s,box-shadow .12s}
.btn:active,#app button:active,.kx-btn:active{transform:translateY(3px);box-shadow:0 0 0 var(--line)!important}
#app button:disabled,.btn[disabled]{opacity:.5}
.btn{background-color:var(--card2)!important;color:var(--ink)!important}
#app .kx-acc{background-color:var(--acc)!important;color:var(--on-acc)!important}
.btn-primary,#app .kx-pri,.pagination>.active>a,.pagination>.active>span{background-color:var(--pri)!important;color:#fff!important}
.btn-success,#app .kx-ok{background-color:#2f9a5f!important;color:#fff!important}
.btn-danger,#app .kx-danger{background-color:#c4241a!important;color:#fff!important}
.btn-warning,.btn-info,.btn-default,::file-selector-button{background-color:var(--acc)!important;color:var(--on-acc)!important}
.kx-pri *,.kx-danger *,.kx-ok *,.btn-primary *,.btn-success *,.btn-danger *{color:#fff!important}
:focus-visible{outline:3px solid var(--pri)!important;outline-offset:2px}

/* ===== input ===== */
input:not([type=checkbox]):not([type=radio]):not([type=range]),textarea,select,.form-control,.select2-selection,.input-group-addon{background-color:var(--card)!important;color:var(--ink)!important;border:2px solid var(--line)!important;border-radius:12px!important;font-family:'Space Grotesk',sans-serif!important}
input[type=file].form-control{height:auto}
input[type=range]{width:100%;accent-color:var(--pri)}
.select2-selection__rendered,.select2-selection__choice,.select2-results__option{color:var(--ink)!important}
.select2-selection__choice{background:var(--acc)!important;color:var(--on-acc)!important;border:1.5px solid var(--line)!important}
.select2-results__option--highlighted{background:var(--pri)!important;color:#fff!important}
label,.text-muted,.help-block,.small{color:color-mix(in srgb,var(--ink) 78%,transparent)!important}

/* ===== admin AdminLTE (semua halaman) ===== */
.wrapper,.content-wrapper,.right-side,.main-footer{background:transparent!important;color:var(--ink)!important;border:0!important}
.main-header .logo,.main-header .navbar{background:var(--bg)!important;border:0!important}
.main-header .logo span{display:block;margin-top:5px;line-height:40px;background:var(--pri);color:#fff;border:2px solid var(--line);border-radius:14px;box-shadow:0 4px 0 var(--line)}
.main-header .sidebar-toggle,.kx-icon{width:44px;height:44px;margin:3px;padding:0!important;display:inline-grid!important;place-items:center;border:2px solid var(--line)!important;border-radius:14px!important;box-shadow:0 4px 0 var(--line);background:var(--card)!important;color:var(--ink)!important;font-size:18px;text-align:center}
.main-header .navbar-custom-menu{display:none!important}
.kx-top{float:right;padding:0 8px;display:flex}
.kx-icon.kx-yellow{background:var(--acc)!important;color:var(--on-acc)!important}
.main-sidebar,.left-side{background:var(--card)!important;border-right:4px solid var(--line)}
.sidebar-menu>li.header{background:transparent!important;color:color-mix(in srgb,var(--ink) 55%,transparent)!important;font:700 11px 'Space Mono',monospace;letter-spacing:.08em}
.sidebar-menu>li>a{color:var(--ink)!important;font-weight:700;margin:3px 10px;border:2px solid transparent!important;border-radius:14px}
.sidebar-menu>li.active>a,.sidebar-menu>li>a:hover{background:var(--pri)!important;color:#fff!important;border-color:var(--line)!important;box-shadow:0 4px 0 var(--line)}
.sidebar-menu .treeview-menu{background:var(--card2)!important}
.content-header>h1{background:var(--card);border:2.5px solid var(--line);border-radius:18px;box-shadow:0 5px 0 var(--line);padding:14px 20px;font-size:22px}
.content-header>h1>small{display:block;margin-top:4px;color:color-mix(in srgb,var(--ink) 60%,transparent)!important;font-family:'Space Grotesk',sans-serif}
.content-header>.breadcrumb{display:none}
.box-header,.box-body,.box-footer,.tab-content,.tab-pane,.modal-header,.modal-body,.modal-footer,.panel-body,.panel-heading,.panel-footer{background:transparent!important;color:var(--ink)!important;border-color:var(--line)!important}
.box-header.with-border{border-bottom:2.5px solid var(--line)!important}
.box-footer{border-top:2px dashed color-mix(in srgb,var(--line) 35%,transparent)!important}
.box.box-primary,.box.box-success,.box.box-danger,.box.box-warning,.box.box-info{border-top-width:2.5px!important}
.box.box-danger>.box-header{background:color-mix(in srgb,#c4241a 18%,transparent)!important}
.table,.table>tbody>tr,.table>tbody>tr>td,.table>tbody>tr>th,.table>thead>tr>th,.table>tfoot>tr>td{background:transparent!important;color:var(--ink)!important;border-color:color-mix(in srgb,var(--line) 20%,transparent)!important}
.table-hover>tbody>tr:hover{background:var(--card2)!important}
.table a,.content a:not(.btn){color:var(--pri);font-weight:700}
code,pre,kbd,.code{background:color-mix(in srgb,var(--acc) 30%,var(--card))!important;color:var(--ink)!important;border:1.5px solid color-mix(in srgb,var(--line) 40%,transparent)!important;border-radius:8px!important;font-family:'Space Mono',monospace!important;word-break:break-all}
.nav-tabs-custom>.nav-tabs{border-bottom:2.5px solid var(--line)!important;display:flex;overflow-x:auto;padding:6px}
.nav-tabs-custom>.nav-tabs>li{border:0!important;margin:0 3px!important;flex:none}
.nav-tabs-custom>.nav-tabs>li>a{background:transparent!important;color:var(--ink)!important;border:2px solid transparent!important;border-radius:999px;font-weight:700}
.nav-tabs-custom>.nav-tabs>li.active>a{background:var(--pri)!important;color:#fff!important;border-color:var(--line)!important}
.pagination>li>a,.pagination>li>span{background:var(--card)!important;color:var(--ink)!important;border:2px solid var(--line)!important}
.label,.badge{border:1.5px solid var(--line);border-radius:8px;font-family:'Space Mono',monospace}
.alert,.callout{border:2.5px solid var(--line)!important;border-radius:16px!important;background:var(--card2)!important;color:var(--ink)!important}
.alert-success,.callout-success{border-left:10px solid #2f9a5f!important}
.alert-danger,.callout-danger{border-left:10px solid #c4241a!important}
.alert-warning,.callout-warning,.alert-info,.callout-info{border-left:10px solid var(--acc)!important}
.info-box-content,.info-box-icon,.small-box,.list-group-item,.input-group-btn{color:var(--ink)!important}
.list-group-item{background:var(--card2)!important;border-color:var(--line)!important}
.dropdown-menu>li>a,.sweet-alert h2,.sweet-alert p,.close{color:var(--ink)!important}
.overlay{background:color-mix(in srgb,var(--card) 80%,transparent)!important}
.checkbox label::before,.radio label::before{background:var(--card)!important;border:2px solid var(--line)!important}
.checkbox input:checked+label::before{background:var(--pri)!important}

/* ===== client React ===== */
.kx-nav{background:transparent!important;box-shadow:none!important;padding:8px 10px;overflow:visible!important}
.kx-nav>div{display:flex;align-items:center;gap:6px;height:auto!important}
.kx-nav .kx-right{display:none!important}
.kx-nav [id=logo]{flex:1;min-width:0}
.kx-nav [id=logo] a{display:block;background:var(--pri);color:#fff!important;border:2px solid var(--line);border-radius:14px;box-shadow:0 4px 0 var(--line);padding:8px 20px!important;font:700 20px 'Space Grotesk',sans-serif!important;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
#app [class*="SubNavigation"]{background:var(--card2)!important;border-bottom:3px solid var(--line);box-shadow:none}
#app [class*="SubNavigation"] a{color:var(--ink)!important;font-weight:700;border:2px solid transparent;border-radius:999px;margin:8px 3px;box-shadow:none!important}
#app [class*="SubNavigation"] a.active{background:var(--pri);color:#fff!important;border-color:var(--line)}
#app a[class*="GreyRowBox"],#app [class*="GreyRowBox"]{background:var(--card2)!important;border:2px solid var(--line)!important;border-radius:16px!important;box-shadow:0 4px 0 var(--line)!important;color:var(--ink)!important}
#app [class*="GreyRowBox"] *{color:var(--ink)}
#app [class*="TitledGreyBox"],#app [class*="ContentBox"]>div{border-radius:18px}
#app [role=switch],#app input[type=checkbox]{accent-color:var(--pri)}
.CodeMirror,.CodeMirror *,.cm-editor,.cm-editor *,.ace_editor,.ace_editor *{font-family:'Space Mono',ui-monospace,monospace!important;box-shadow:none}
.CodeMirror,.ace_editor,.kx-term{border:3px solid var(--line)!important;border-radius:14px!important;overflow:hidden}
.kx-term,.xterm-viewport{background:#1c1c1c!important}
#app button [class*="SpinnerComponent"]{width:1rem!important;height:1rem!important;margin:0!important;border-width:2px!important;border-radius:50%!important}
.kx-servers{display:grid!important;grid-template-columns:repeat(auto-fill,minmax(min(100%,340px),1fr));gap:14px}
.kx-servers>*{margin:0!important}

/* ===== login (kartu: header berwarna + form pil) ===== */
body.kx-auth .kx-foot,body.kx-auth .kx-player{display:none!important}
body.kx-auth #app .kx-lcont{width:100%!important;max-width:440px!important;margin:0 auto!important;padding:30px 16px 40px!important;box-sizing:border-box}
body.kx-auth #app form{width:100%!important;max-width:100%!important;margin:0!important;padding:0!important}
body.kx-auth #app .kx-logincard{display:block!important;position:relative;padding:0!important;margin:0!important;background:var(--card)!important;border:2.5px solid var(--line)!important;border-radius:30px!important;box-shadow:0 8px 0 var(--line)!important;overflow:hidden}
.kx-lhead{position:relative;overflow:hidden;text-align:center;padding:34px 16px 28px;background:linear-gradient(135deg,var(--pri),var(--acc));border-bottom:2.5px solid var(--line)}
.kx-ld{position:absolute;border:2.5px solid var(--line)}
.kx-ld1{top:-30px;right:-24px;width:96px;height:96px;border-radius:50%;background:var(--pri)}
.kx-ld2{bottom:-20px;left:-14px;width:60px;height:60px;border-radius:16px;background:var(--acc);transform:rotate(16deg)}
.kx-lock{position:relative;z-index:1;width:60px;height:60px;margin:0 auto 12px;display:grid;place-items:center;border:2.5px solid var(--line);border-radius:20px;box-shadow:0 4px 0 var(--line);background:var(--card);color:var(--ink);transform:rotate(-6deg)}
.kx-lock svg{width:28px;height:28px}
.kx-lhead b,.kx-lhead strong{position:relative;display:block;font-family:'Barlow Condensed',sans-serif!important;font-weight:800;color:#fff;text-shadow:2px 3px 0 #1a1613}
.kx-lhead b{font-size:15px;letter-spacing:.14em}
.kx-lhead strong{font-size:clamp(34px,11vw,54px);line-height:1.05;color:#ffd45c;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.kx-lhead .kx-pill{position:relative;margin-top:10px}
.kx-loginbody{padding:22px 20px 24px!important}
.kx-loginbody.kx-flexbody{display:flex;flex-direction:column}
.kx-lbwrap{order:3;margin-top:8px!important}
.kx-lkwrap{order:2;margin-top:12px!important;text-align:right!important}
.kx-wel b{display:block;font:700 18px 'Space Grotesk',sans-serif!important}
.kx-wel span{display:block;margin-top:2px;font-size:13px;color:color-mix(in srgb,var(--ink) 70%,transparent)}
body.kx-auth #app .kx-loginbody label{display:block;margin:16px 0 7px 10px;font:700 11px/1 'Space Mono',monospace!important;letter-spacing:.08em;text-transform:uppercase}
body.kx-auth #app input[name=username],body.kx-auth #app input[name=password]{border-radius:999px!important;padding:14px 18px 14px 56px!important;font-size:15px!important;background-color:color-mix(in srgb,#fff 55%,var(--card))!important;background-repeat:no-repeat!important;background-size:18px 18px,auto!important;background-position:18px center,0 0!important}
body.kx-auth #app input[name=password]{padding-right:52px!important}
html body.kx-auth #app input[name=username],html body.kx-auth #app input[name=password]{background-image:none!important}
body.kx-auth #app input:-webkit-autofill,body.kx-auth #app input:-webkit-autofill:focus{-webkit-box-shadow:0 0 0 1000px var(--card) inset!important;-webkit-text-fill-color:var(--ink)!important;caret-color:var(--ink)}
.kx-ico{position:absolute;z-index:2;width:30px;height:30px;display:grid;place-items:center;border:2px solid var(--line);border-radius:50%;background:var(--acc);color:var(--ink)!important;pointer-events:none}
.kx-ico svg{width:16px;height:16px}
body.kx-auth #app input[name=username]{background-image:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='%231a1613' stroke-width='2.5' stroke-linecap='round' stroke-linejoin='round'%3E%3Cpath d='M12 4a4 4 0 1 0 0 8 4 4 0 0 0 0-8M4 21c1-5 15-5 16 0'/%3E%3C/svg%3E"),radial-gradient(circle at 27px 50%,var(--acc) 0 14px,var(--line) 14px 16px,transparent 16px)!important}
body.kx-auth #app input[name=password]{background-image:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='%231a1613' stroke-width='2.5' stroke-linecap='round' stroke-linejoin='round'%3E%3Cpath d='M6 11h12v9H6zM8 11V8a4 4 0 0 1 8 0v3M12 15v2'/%3E%3C/svg%3E"),radial-gradient(circle at 27px 50%,var(--acc) 0 14px,var(--line) 14px 16px,transparent 16px)!important}
.kx-eye{position:absolute;width:34px;height:34px;display:grid;place-items:center;padding:0;border:0!important;background:transparent!important;box-shadow:none!important;color:var(--ink)!important;cursor:pointer}
.kx-eye svg{width:20px;height:20px}
body.kx-auth #app button[type=submit]{width:100%;background:var(--pri)!important;color:#fff!important;padding:15px!important;font-size:16px!important;border-radius:999px!important;box-shadow:0 5px 0 var(--line)!important}
body.kx-auth #app button[type=submit] *{color:#fff}
body.kx-auth #app .kx-loginbody a{color:var(--ink)!important;font-size:12px;text-decoration:underline;text-transform:uppercase;letter-spacing:.04em}
.kx-stickers{position:fixed;inset:0;z-index:-1;pointer-events:none;overflow:hidden}
.kx-stick{position:absolute;border:3px solid var(--line);box-shadow:0 6px 0 var(--line);transform:rotate(var(--r,0deg));animation:kx-float 5s ease-in-out infinite}
@keyframes kx-float{50%{transform:translateY(-14px) rotate(var(--r,0deg))}}
body.kx-auth #app button.kx-lbtn{display:flex!important;align-items:center;justify-content:center;overflow:hidden}
body.kx-auth #app button.kx-lbtn:not([data-kxs])::after{content:"\2192";margin-left:12px;font-size:22px;line-height:1}

/* ===== bar upload (hanya Servers > Files): sebaris di bawah tab ===== */
#kx-up{display:none;justify-content:center;padding:12px 16px 0}
#kx-up .kx-card{width:100%;padding:12px 16px;text-align:center;border-radius:20px!important}
#kx-up p{margin:0;font-weight:700}
#kx-up .kx-lb{display:block!important;position:relative;width:100%!important;height:28px!important;margin:10px 0 0!important;border:2.5px solid var(--line)!important;border-radius:99px!important;background:var(--card)!important;box-shadow:0 3px 0 var(--line);overflow:hidden;animation:none!important}
#kx-up .kx-lb>:not(i):not(b){display:none!important}
#kx-up .kx-lb i{position:absolute;left:0;top:0;bottom:0;width:0;background:var(--pri);transition:width .15s}
#kx-up .kx-lb b{position:absolute;inset:0;display:grid;place-items:center;font:700 13px 'Space Mono',monospace!important;color:var(--ink);text-shadow:0 0 3px var(--card),0 0 3px var(--card)}

/* ===== banner, footer, menu ===== */
.kx-banner{margin:10px 12px 16px;padding:20px 10px 16px;text-align:center;border:3px solid var(--line);border-radius:26px;box-shadow:0 7px 0 var(--line);background:linear-gradient(135deg,var(--pri),var(--acc));overflow:hidden}
.kx-banner b,.kx-banner strong{display:block;font:800 clamp(22px,6vw,34px)/1.1 'Barlow Condensed',sans-serif;font-family:'Barlow Condensed',sans-serif!important;color:#fff;text-shadow:2px 3px 0 #1a1613;letter-spacing:.03em}
.kx-banner strong{font-size:clamp(34px,11vw,68px);color:#ffd45c;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.kx-pill{display:inline-block;margin-top:8px;padding:4px 18px;border:2px solid #1a1613;border-radius:999px;box-shadow:0 3px 0 #1a1613;background:#f8f0df;color:#1a1613;font-weight:700;font-size:13px}
.kx-foot{margin:22px 12px 90px;padding:14px;text-align:center;border:3px solid var(--line);border-radius:18px;box-shadow:0 5px 0 var(--line);background:var(--pri);color:#fff}
.kx-foot nav{display:flex;flex-wrap:wrap;gap:8px;justify-content:center;margin-top:10px}
.kx-foot nav a{flex:1 1 150px;padding:8px;border:2px solid #1a1613;border-radius:14px;box-shadow:0 3px 0 #1a1613;background:#f8f0df;color:#1a1613!important;font-weight:700}
.kx-foot nav a small{display:block;font-size:11px;font-weight:500}
.kx-menu{position:fixed;top:64px;right:10px;z-index:9000;width:240px;padding:10px;display:none}
.kx-menu.open{display:block}
.kx-menu .kx-btn{display:block;width:100%;text-align:left;padding:11px 14px;margin:6px 0;cursor:pointer}

/* ===== admin: bento, swatch, switch ===== */
.kx-bento{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,320px),1fr));gap:32px;margin-bottom:32px;align-items:start}
.kx-bento>.box{margin:0}.kx-bento>.kx-wide{grid-column:1/-1}
.kx-bento .box-body>label,.kx-bento .form-control{display:block;margin-bottom:10px}
.kx-bento .box-body>label{margin-top:18px}.kx-bento .box-body>label:first-child{margin-top:0}
.kx-bento .box-body>p{margin:0 0 6px}
.kx-stats{display:grid;grid-template-columns:repeat(4,1fr);gap:14px;margin-bottom:22px}
.kx-stats>div{padding:16px;min-width:0}
.kx-stats>div:first-child{grid-column:span 2;grid-row:span 2;background:var(--pri)!important;color:#fff!important}
.kx-stats>div:nth-child(2){grid-column:span 2;background:var(--acc)!important;color:var(--on-acc)!important}
.kx-stats strong{display:block;font-size:34px;font-family:'Archivo Black',sans-serif!important}
.kx-stats>div:first-child strong{font-size:72px}
.kx-swatches{display:grid;grid-template-columns:repeat(auto-fill,minmax(130px,1fr));gap:12px}
.kx-swatch{cursor:pointer;text-align:center}
.kx-swatch input{position:absolute;opacity:0}
.kx-swatch span{display:flex;height:46px;margin-bottom:6px;overflow:hidden;border:2.5px solid var(--line);border-radius:14px}
.kx-swatch i{flex:1}
.kx-swatch input:checked+span{box-shadow:0 0 0 4px var(--pri)}
.kx-swatch input:focus-visible+span{outline:3px dashed var(--ink)}
.kx-switch{display:flex!important;align-items:center;gap:10px;cursor:pointer;margin:10px 0}
.kx-switch input{position:absolute;opacity:0}
.kx-switch span{flex:none;width:58px;height:30px;border:2px solid var(--line);border-radius:99px;background:var(--card2);position:relative}
.kx-switch span::after{content:"";position:absolute;top:3px;left:3px;width:20px;height:20px;border-radius:50%;border:2px solid var(--line);background:#fff;transition:left .2s}
.kx-switch input:checked+span{background:#2f9a5f}
.kx-switch input:checked+span::after{left:31px}
.kx-pick{display:flex;flex-wrap:wrap;gap:10px;align-items:center;margin-bottom:10px}
.kx-pick .btn{flex:1 1 140px;padding:12px}
.kx-pick .kx-fname{flex:1 1 100%;font-size:13px;overflow-wrap:anywhere}

/* ===== tombol musik: pojok kiri atas, ikut header ===== */
.kx-player{flex:none;display:flex;align-items:center;gap:4px;padding:3px;background:var(--card);border:2px solid var(--line);border-radius:99px;box-shadow:0 3px 0 var(--line)}
.kx-player button{display:grid;place-items:center;width:34px;height:34px;padding:0;border-radius:50%!important;border:2px solid var(--line)!important;box-shadow:0 2px 0 var(--line)!important;background:var(--acc)!important;color:var(--on-acc)!important;cursor:pointer}
.kx-player button.kx-disc{background:var(--pri)!important;color:#fff!important}
.kx-player svg{width:18px;height:18px}
.kx-player .on{animation:kx-spin 4s linear infinite}
@keyframes kx-spin{to{transform:rotate(360deg)}}
.main-header .kx-player{margin:3px 6px 3px 2px}
@media(min-width:768px){.main-header .kx-player{position:absolute;left:300px;top:8px;margin:0;z-index:5}}

/* ===== splash ===== */
#kx-splash{position:fixed;inset:0;z-index:99980;display:grid;place-items:center;padding:24px;cursor:pointer;background:repeating-linear-gradient(90deg,var(--bg) 0 70px,var(--card2) 70px 140px)}
#kx-splash .kx-card{width:min(100%,420px);padding:30px 24px;text-align:center}
#kx-splash h2{font-size:30px;overflow-wrap:anywhere}
.kx-bar{height:20px;margin:18px 0 8px;border:2px solid var(--line);border-radius:99px;overflow:hidden;background:#fff}
.kx-bar i{display:block;height:100%;width:0;background:var(--pri)}
.kx-shape{position:absolute;border:3px solid var(--line);box-shadow:0 7px 0 var(--line)}

/* ===== HP: tabel admin jadi kartu ===== */
@media(max-width:767px){
 .table.kx-cards,.kx-cards>tbody,.kx-cards>thead{display:block;width:100%}
 .kx-cards>tbody{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:14px;padding:12px}
 .kx-cards tr.kx-head,.kx-cards>thead{display:none}
 .kx-cards>tbody>tr{display:block;min-width:0;padding:12px;border:2.5px solid var(--line);border-radius:18px;box-shadow:0 5px 0 var(--line);background:var(--card)!important}
 .kx-cards>tbody>tr>td{display:block;width:auto!important;border:0!important;padding:4px 0!important;text-align:left!important;white-space:normal;overflow-wrap:anywhere}
 .kx-cards td[data-label]::before{content:attr(data-label);display:block;font:700 10px 'Space Mono',monospace;text-transform:uppercase;opacity:.55}
 .kx-stats{grid-template-columns:repeat(2,1fr)}
 .main-header{display:flex;align-items:center;padding:4px;background:var(--bg)}
 .main-header .logo{order:2;flex:1;width:auto!important;min-width:0;float:none;padding:0 4px!important}
 .main-header .navbar{display:contents}
 .main-header .sidebar-toggle{order:1}.main-header .kx-top{order:3;padding:0}
 .main-sidebar{padding-top:60px!important}
}
/* sakelar */
#app .kx-toggle input+label{background:var(--card2)!important;border:2px solid var(--line)!important;box-shadow:0 3px 0 var(--line)}
#app .kx-toggle input:checked+label{background:#2f9a5f!important}
#app .kx-toggle input+label::before{background:var(--acc)!important;border:2px solid var(--line)!important}
#app .kx-togglerow{justify-content:space-between;padding:12px 16px;margin-bottom:14px;background:var(--card);border:2.5px solid var(--line);border-radius:18px;box-shadow:0 5px 0 var(--line);font-weight:700}
/* daftar file berwarna */
#app .kx-file{margin-bottom:10px;background:var(--card)!important;border:2px solid var(--line)!important;border-radius:14px!important;box-shadow:0 4px 0 var(--line)}
#app .kx-file.kx-dir{background:color-mix(in srgb,var(--acc) 42%,var(--card))!important}
#app .kx-file.kx-zip{background:color-mix(in srgb,var(--pri) 22%,var(--card))!important}
#app .kx-file.kx-doc{background:color-mix(in srgb,#2f9a5f 20%,var(--card))!important}
#app .kx-file>a,#app .kx-file>a *{background:transparent!important}
#app .kx-file input[type=checkbox]{border:2px solid var(--line)!important}
/* console modern: jendela terminal, selebar sama dengan kartu di bawahnya */
.kx-term{margin:0;box-sizing:border-box;max-width:100%}
#app .kx-term,#app .kx-termwrap{height:48vh!important;height:48dvh!important;min-height:280px!important;max-height:none!important}
#app .kx-term{position:relative;border:2.5px solid var(--line)!important;border-radius:26px!important;box-shadow:0 6px 0 var(--line)!important;background:#16161c!important;overflow:hidden}
#app .kx-term::before{content:"";position:absolute;left:0;right:0;top:0;height:38px;z-index:3;pointer-events:none;background:radial-gradient(circle at 22px 19px,#ff5f57 6px,transparent 7px),radial-gradient(circle at 42px 19px,#febc2e 6px,transparent 7px),radial-gradient(circle at 62px 19px,#28c840 6px,transparent 7px),#25252d;border-bottom:1.5px solid rgba(255,255,255,.1)}
.xterm{padding:50px 16px 14px!important}
.xterm-viewport{background:transparent!important}
#app .kx-cmd{margin:16px 0 18px;width:100%;max-width:100%;box-sizing:border-box;border-radius:999px!important;overflow:hidden}
#app .kx-cmd input{padding-top:14px!important;padding-bottom:14px!important;border-radius:999px!important}
.kx-conroot{width:100%!important;max-width:100%!important;margin-left:0!important;margin-right:0!important;box-sizing:border-box!important;min-width:0!important}
.kx-conroot>*{box-sizing:border-box;max-width:100%!important;margin-left:0!important;margin-right:0!important}
/* kartu statistik server: grid 2 kolom (Address selebar penuh), selebar console */
#app .kx-statgrid{display:grid!important;grid-template-columns:repeat(2,minmax(0,1fr))!important;gap:12px!important;width:100%!important;margin:16px 0!important;box-sizing:border-box}
#app .kx-statgrid>*{grid-column:auto!important;width:auto!important;max-width:none!important;min-width:0!important}
#app .kx-statgrid>.kx-stat:first-child{grid-column:1/-1!important}
#app .kx-stat{background:var(--card)!important;border:2.5px solid var(--line)!important;border-radius:22px!important;box-shadow:0 5px 0 var(--line)!important;padding:14px 16px!important;margin:0!important;min-width:0;overflow:hidden}
#app .kx-stat::before,#app .kx-stat::after{display:none!important}
#app .kx-stat p{font:700 11px 'Space Mono',monospace!important;text-transform:uppercase;letter-spacing:.04em;opacity:.7}
#app .kx-statgrid>.kx-stat:nth-child(2){background:color-mix(in srgb,var(--acc) 45%,var(--card))!important}
#app .kx-statgrid>.kx-stat:nth-child(3){background:color-mix(in srgb,var(--pri) 16%,var(--card))!important}
#app .kx-statgrid>.kx-stat:nth-child(4){background:color-mix(in srgb,#2f9a5f 22%,var(--card))!important}
#app .kx-statgrid>.kx-stat:nth-child(5){background:color-mix(in srgb,#3f7bdc 20%,var(--card))!important}
#app .kx-statgrid>.kx-stat:nth-child(6){background:color-mix(in srgb,var(--acc) 30%,var(--card))!important}
#app .kx-statgrid>.kx-stat:nth-child(7){background:color-mix(in srgb,var(--pri) 10%,var(--card))!important}
#app [class*="SubNavigation"],#app [class*="SubNavigation"] *{scrollbar-width:none}
#app [class*="SubNavigation"] ::-webkit-scrollbar,#app [class*="SubNavigation"]::-webkit-scrollbar{display:none}
/* footer menempel di paling bawah */
body.kx-client{min-height:100vh;min-height:100dvh;display:flex;flex-direction:column}
body.kx-client>#app{flex:1 0 auto}
.kx-hide{display:none!important}
.kx-foot{clear:both;margin:16px 12px 12px;padding:16px 24px;background:linear-gradient(135deg,var(--pri),color-mix(in srgb,var(--pri) 55%,var(--acc)))}
.kx-foot>b{font-size:17px}
.kx-foot p{margin:10px 0 0;font-size:12px;color:#fff}
.kx-foot p a{color:#fff;font-weight:700}
.kx-foot nav a:nth-child(1){background:#d9f3e1}.kx-foot nav a:nth-child(3){background:#ffe39a}
/* pencarian dan tombol buat (admin) */
.box-header .box-tools.kx-search{position:static!important;float:none;width:100%;margin-top:12px}
.kx-search .input-group{display:flex!important;width:100%!important;gap:10px}
.box-header .kx-search .form-control{flex:1;min-width:0;float:none;width:auto!important;height:48px!important;font-size:16px}
.kx-search .input-group-btn{display:flex;width:auto;gap:8px}
.kx-search .input-group-btn .btn{min-width:50px;height:48px;margin:0!important;border-radius:14px!important;background:var(--acc)!important;color:var(--on-acc)!important}
.content a.kx-create{display:block}
.content .kx-big{display:flex!important;align-items:center;justify-content:center;gap:12px;width:100%;float:none;margin:0 0 18px!important;padding:14px!important;font-size:17px!important;background:var(--pri)!important;color:#fff!important;border-radius:18px!important}
.kx-big i{width:30px;height:30px;border-radius:50%;background:var(--acc);color:var(--on-acc);border:2px solid var(--line);font:700 18px/26px sans-serif}
/* kartu: selalu 2 kolom, teks panjang turun ke bawah */
@media(max-width:767px){
 .table.kx-cards>tbody{grid-template-columns:repeat(2,minmax(0,1fr));gap:12px;padding:10px 4px}
 .table.kx-cards>tbody>tr:not(.kx-head){border:2.5px solid var(--line)!important}
 .table.kx-cards>tbody>tr>td{white-space:normal!important;overflow-wrap:anywhere;word-break:break-word;min-width:0}
 .table.kx-cards code{display:inline-block;max-width:100%;white-space:normal;word-break:break-all}
}
.kx-swatches::before,.kx-swatches::after{display:none!important}
.kx-menu .kx-btn{background:var(--card2);color:var(--ink)}
.kx-icon svg{width:22px;height:22px}
.main-header .sidebar-toggle::before{display:none!important}
.main-header .sidebar-toggle svg{width:22px;height:22px}
.kx-menu .kx-btn{display:flex;align-items:center;gap:12px}
.kx-menu .kx-btn svg{flex:none;width:20px;height:20px}
.kx-menu .kx-i-logout{background:var(--pri);color:#fff}
/* ===== v2 ===== */
#kx-form fieldset{min-width:0;border:0;padding:0;margin:0}
.kx-bento>.box{height:auto!important;min-height:0!important;overflow:visible}
.kx-save{display:block!important;width:100%;margin:8px 0 48px;padding:15px!important;font-size:17px!important}
.kx-prev{margin:10px 0;border:2.5px solid var(--line);border-radius:14px;overflow:hidden;background:var(--card2)}
.kx-prev img,.kx-prev video{display:block;width:100%;max-height:220px;object-fit:cover}
.kx-prev audio{display:block;width:100%}
#kx-saving{position:fixed;inset:0;z-index:99995;display:grid;place-items:center;padding:20px;background:color-mix(in srgb,var(--bg) 75%,transparent)}
#kx-saving .kx-card{padding:26px;text-align:center;width:min(100%,380px)}
.grecaptcha-badge{visibility:hidden!important;opacity:0!important;pointer-events:none!important}
body.kx-auth #app button.kx-lbtn[data-kxs]{position:relative;font-size:0!important}
body.kx-auth #app button.kx-lbtn[data-kxs] *{visibility:hidden!important}
body.kx-auth #app button.kx-lbtn[data-kxs]::after{content:attr(data-kxt);position:absolute;inset:0;display:grid;place-items:center;font-size:16px;font-weight:700;color:#fff}
body.kx-auth #app button.kx-lbtn[data-kxs=s]{background:#2f9a5f!important}
@media(prefers-reduced-motion:reduce){*{animation:none!important;transition:none!important}}
CSS

# ---------- JS ----------
cat > "$P/public/kx/theme.js" <<'JS'
(() => {
  const K = window.KX || {}, d = document, b = d.body;
  const calm = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const isAdmin = !!d.querySelector('.main-sidebar');
  const $ = (s, r = d) => r.querySelector(s);
  const h = (tag, cls, text) => { const e = d.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; return e; };
  const store = (k, v) => { try { if (v === undefined) return localStorage.getItem(k); localStorage.setItem(k, v); } catch (e) { return null; } };
  const tgUrl = (n) => 'https://t.me/' + encodeURIComponent(n);
  const open = (n) => window.open(tgUrl(n), '_blank', 'noopener');
  let playerEl = null;

  /* latar belakang */
  if (K.bg) {
    const wrap = h('div'); wrap.id = 'kx-bg';
    const m = h(K.bg_type === 'video' ? 'video' : 'img');
    if (K.bg_type === 'video') Object.assign(m, { muted: true, autoplay: !calm, loop: true, playsInline: true });
    else m.alt = '';
    m.src = '/kx/uploads/' + K.bg; wrap.append(m); b.prepend(wrap); b.classList.add('kx-has-bg');
  }

  /* menu garis tiga + tombol atas */
  const PATHS = {
    menu: 'M4 6h16M4 12h16M4 18h16', cari: 'M10.5 4a6.5 6.5 0 1 0 0 13 6.5 6.5 0 0 0 0-13M15.5 15.5 21 21',
    support: 'M4 14v-2a8 8 0 0 1 16 0v2M4 14h3v5H4zM17 14h3v5h-3z', akun: 'M12 4a4 4 0 1 0 0 8 4 4 0 0 0 0-8M4 21c1-5 15-5 16 0',
    home: 'M3 11l9-8 9 8M5 10v10h14V10', admin: 'M12 3l8 3v6c0 5-4 8-8 9-4-1-8-4-8-9V6z', tema: 'M14 4l6 6-9 9H5v-6z',
    exit: 'M10 6l-6 6 6 6M4 12h16', logout: 'M10 4H4v16h6M14 8l4 4-4 4M9 12h9', grid: 'M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4zM14 14h6v6h-6z',
    vol: 'M4 9v6h4l5 4V5L8 9zM16 9a4 4 0 0 1 0 6M18.5 6.5a8 8 0 0 1 0 11', mute: 'M4 9v6h4l5 4V5L8 9zM17 9l5 6M22 9l-5 6', note: 'M9 18V5l11-2v13M9 18a3 3 0 1 1-6 0 3 3 0 0 1 6 0M20 16a3 3 0 1 1-6 0 3 3 0 0 1 6 0',
    lock: 'M6 11h12v9H6zM8 11V8a4 4 0 0 1 8 0v3M12 15v2',
    eye: 'M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6',
    eyeoff: 'M3 3l18 18M10.6 6.1A9.7 9.7 0 0 1 12 6c6 0 10 6 10 6a17 17 0 0 1-3.2 3.7M6.6 6.7C3.7 8.5 2 12 2 12s4 7 10 7c1.7 0 3.2-.4 4.5-1.1',
  };
  const svg = (n) => '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="' + PATHS[n] + '"/></svg>';
  const menu = h('div', 'kx-menu kx-card'); b.append(menu);
  d.addEventListener('click', (e) => { if (!e.target.closest('.kx-menu,.kx-more')) menu.classList.remove('open'); });
  const icon = (cls, label, name, fn) => {
    const btn = h('button', 'kx-icon kx-plain ' + cls);
    btn.type = 'button'; btn.innerHTML = svg(name); btn.title = label; btn.setAttribute('aria-label', label); btn.onclick = fn; return btn;
  };
  const item = (name, label, fn) => {
    const x = h('button', 'kx-btn kx-plain kx-i-' + name); x.type = 'button'; x.innerHTML = svg(name); x.append(h('span', '', label));
    x.onclick = () => { menu.classList.remove('open'); fn(); }; menu.append(x);
  };
  const topButtons = (entries) => {
    const box = h('div', 'kx-top');
    if (K.tg_dev) box.append(icon('kx-yellow', 'Support', 'support', () => open(K.tg_dev)));
    box.append(icon('kx-more', 'Menu', 'menu', () => {
      menu.textContent = '';
      entries().forEach(([n, l, f]) => item(n, l, f));
      if (K.tg_dev) item('support', 'Support', () => open(K.tg_dev));
      menu.classList.toggle('open');
    }));
    return box;
  };

  const footer = () => {
    const f = h('div', 'kx-foot'), t = h('b', '', K.footer_text || 'Panel by KruzzyX');
    const al = ['left', 'center', 'right'].includes(K.footer_align) ? K.footer_align : 'center';
    t.style.display = 'block'; t.style.fontSize = Math.max(10, Math.min(40, parseInt(K.footer_size, 10) || 16)) + 'px';
    f.style.textAlign = al; f.append(t);
    const nav = h('nav'); nav.style.justifyContent = { left: 'flex-start', center: 'center', right: 'flex-end' }[al];
    [['Install panel/tema', K.tg_install], ['Hubungi dev', K.tg_dev], ['Channel info', K.tg_channel]].forEach(([l, n]) => {
      if (!n) return;
      const a = h('a'); a.href = tgUrl(n); a.target = '_blank'; a.rel = 'noopener';
      a.append(h('small', '', l), '@' + n); nav.append(a);
    });
    f.append(nav);
    return f;
  };
  const banner = (title) => {
    const e = h('div', 'kx-banner');
    e.append(h('b', '', (title || K.welcome || 'WELCOME TO DASHBOARD').toUpperCase()), h('strong', '', (K.brand || 'PTERODACTYL').toUpperCase()), h('span', 'kx-pill', 'Dev by KruzzyX'));
    return e;
  };

  /* tombol musik di pojok kiri atas (ikut header, ikut tergulung) */
  function placePlayer() {
    if (!playerEl) return;
    if (isAdmin) {
      const hd = $('.main-header');
      if (hd && playerEl.parentElement !== hd) hd.prepend(playerEl);
    } else {
      const row = $('.kx-top')?.parentElement;
      if (row && playerEl.parentElement !== row) row.prepend(playerEl);
    }
  }
  function kxArt(n, p) {
    try {
      const w = String(n || 'P').trim().split(/\s+/).filter(Boolean);
      const t = (w.length > 1 ? w[0][0] + w[1][0] : (w[0] || 'P')[0]).toUpperCase();
      const c = d.createElement('canvas'); c.width = c.height = 512; const x = c.getContext('2d'); p = p || {};
      x.fillStyle = p.pri || '#d6291e'; x.fillRect(0, 0, 512, 512);
      x.lineWidth = 24; x.strokeStyle = p.ink || '#1a1613'; x.strokeRect(12, 12, 488, 488);
      x.fillStyle = p.acc || '#efc048'; x.font = 'bold ' + (t.length > 1 ? 230 : 300) + 'px Arial,sans-serif';
      x.textAlign = 'center'; x.textBaseline = 'middle'; x.fillText(t, 256, 276);
      return c.toDataURL('image/png');
    } catch (e) { return ''; }
  }
  function mountPlayer(ctl) {
    const box = h('div', 'kx-player'), vol = h('button', 'kx-plain'), disc = h('button', 'kx-plain kx-disc');
    vol.type = disc.type = 'button';
    vol.setAttribute('aria-label', 'Bisukan'); disc.setAttribute('aria-label', 'Putar atau jeda musik');
    const repaint = (paused, muted) => {
      vol.innerHTML = svg(muted ? 'mute' : 'vol'); disc.innerHTML = svg('note'); disc.classList.toggle('on', !paused);
    };
    vol.onclick = () => ctl.mute(); disc.onclick = () => ctl.toggle();
    ctl.bind(repaint);
    const s = ctl.state(); repaint(s.paused, s.muted);
    box.append(vol, disc); playerEl = box; placePlayer();
  }

  /* ===== ADMIN ===== */
  function admin() {
    const nav = $('.main-header .navbar');
    const toggle = $('.main-header .sidebar-toggle');
    if (toggle) { toggle.innerHTML = svg('grid'); toggle.setAttribute('aria-label', 'Sidebar'); }
    if (nav) nav.append(topButtons(() => [
      ['akun', 'Account', () => { location.href = '/account'; }],
      ['home', 'Overview', () => { location.href = '/admin'; }],
      ['tema', 'Themes', () => { location.href = '/admin/kx-theme'; }],
      ['exit', 'Exit Admin Control', () => { location.href = '/'; }],
      ['logout', 'Logout', () => { const l = $('#logoutButton'); if (l) l.click(); }],
    ]));
    /* kotak cari penuh + tombol buat besar */
    d.querySelectorAll('.content .box-header .box-tools').forEach((tools) => {
      const box = tools.closest('.box');
      const make = [...tools.querySelectorAll('button,a')].find((x) => /create|new/i.test(x.textContent));
      if (make) {
        const node = make.closest('a') || make, btn = node.querySelector('button') || node;
        const names = { servers: 'Buat Server', users: 'Buat User', nodes: 'Buat Node' };
        const label = names[(node.getAttribute('href') || '').split('/').slice(-2)[0]] || btn.textContent.trim();
        node.classList.add('kx-create'); btn.classList.add('btn', 'kx-big'); btn.removeAttribute('style');
        btn.textContent = ''; btn.append(h('i', '', '+'), label); box.before(node);
      }
      const input = tools.querySelector('input[type=text],input[type=search],input:not([type])');
      if (input) {
        tools.classList.add('kx-search');
        if (nav) nav.querySelector('.kx-top').prepend(icon('', 'Cari', 'cari', () => { input.scrollIntoView({ block: 'center' }); input.focus(); }));
      }
    });
    const header = $('.content-header');
    if (header) header.before(banner());
    const content = $('.content');
    if (content && K.stats) {
      const grid = h('div', 'kx-stats');
      Object.entries(K.stats).forEach(([label, n]) => { const c = h('div', 'kx-card'); c.append(h('strong', '', n), h('span', '', label)); grid.append(c); });
      content.prepend(grid);
    }
    const side = $('.sidebar-menu');
    if (side && K.tg_dev) {
      const li = h('li'), a = h('a'); a.href = tgUrl(K.tg_dev); a.target = '_blank'; a.rel = 'noopener';
      a.append(h('i', 'fa fa-life-ring'), ' ', h('span', '', 'Support')); li.append(a);
      side.append(h('li', 'header', 'BANTUAN'), li);
    }
    const mf = $('.main-footer');
    if (mf) {
      mf.querySelectorAll('a[href*="pterodactyl.io"]').forEach((a) => a.remove());
      const tw = d.createTreeWalker(mf, NodeFilter.SHOW_TEXT), dead = [];
      while (tw.nextNode()) { const n = tw.currentNode; if (/copyright|©|2015/i.test(n.nodeValue) && !n.parentElement.closest('.pull-right')) dead.push(n); }
      dead.forEach((n) => n.remove());
    }
    const wrap = $('.main-footer') || $('.content-wrapper'); if (wrap) wrap.append(footer());
    const tables = () => d.querySelectorAll('.content .table').forEach((t) => {
      const rows = [...t.querySelectorAll('tr')];
      const head = rows[0];
      if (!head || !head.querySelector('th') || head.querySelector('td')) return;
      const names = [...head.children].map((c) => c.textContent.trim());
      head.classList.add('kx-head'); t.classList.add('kx-cards');
      rows.slice(1).forEach((r) => [...r.children].forEach((c, i) => { if (names[i]) c.dataset.label = names[i]; }));
    });
    tables();
    if (content) new MutationObserver(tables).observe(content, { childList: true, subtree: true });

    /* simpan tema: submit biasa, hanya cek ukuran file */
    const form = $('#kx-form');
    if (form) form.addEventListener('submit', (e) => {
      const size = [...form.querySelectorAll('input[type=file]')].reduce((n, i) => n + (i.files[0]?.size || 0), 0);
      if (size > 100 * 1024 * 1024) { e.preventDefault(); alert('Total file maksimal 100 MB sekali simpan. Unggah latar dan musik bergantian.'); }
    });

    /* tombol pilih file: Galeri atau File */
    d.querySelectorAll('[data-kx-pick]').forEach((btn) => btn.addEventListener('click', () => {
      const i = $('#' + btn.dataset.kxPick); if (!i) return;
      i.accept = btn.dataset.accept; i.click();
    }));
    ['bg_file', 'music_file'].forEach((n) => {
      const i = $('input[name=' + n + ']'), l = $('#kx-name-' + n);
      if (i && l) i.addEventListener('change', () => { l.textContent = i.files[0] ? i.files[0].name : 'Belum ada file'; });
    });
    /* pratinjau file yang baru dipilih */
    const prev = (name, id, mk) => {
      const i = $('input[name=' + name + ']'), p = $('#' + id); if (!i || !p) return;
      i.addEventListener('change', () => { const f = i.files[0]; if (!f) return; p.textContent = ''; p.append(mk(f, URL.createObjectURL(f))); p.style.display = 'block'; });
    };
    prev('bg_file', 'kx-bgprev', (f, u) => {
      const v = f.type.startsWith('video/'), e = h(v ? 'video' : 'img'); e.src = u;
      if (v) Object.assign(e, { muted: true, loop: true, autoplay: true, playsInline: true }); else e.alt = '';
      return e;
    });
    prev('music_file', 'kx-auprev', (f, u) => {
      const e = h(f.type.startsWith('video/') ? 'video' : 'audio'); e.src = u; e.controls = true; e.playsInline = true; return e;
    });
    const fs = $('#kx-fs'), fv = $('#kx-fsv'); if (fs && fv) fs.addEventListener('input', () => { fv.textContent = fs.value; });
    window.addEventListener('pageshow', (e) => { if (e.persisted) location.reload(); });
  }

  /* ===== CLIENT (React) ===== */
  const SKIP = '.xterm,.CodeMirror,.cm-editor,.ace_editor,.kx-banner,.kx-lhead,.kx-eye,.kx-menu,.kx-top,.kx-player,.kx-foot,.kx-lb,.kx-lock,.kx-stickers,#kx-splash,#kx-bg,svg';
  const rgb = (s) => (s.match(/[\d.]+/g) || []).map(Number);
  /* cat ulang setiap elemen gelap/putih supaya tidak ada yang terlewat */
  function paint(el) {
    if (el.nodeType !== 1 || el.dataset.kxlb || el.closest(SKIP)) return;
    el.classList.remove('kx-surface', 'kx-box', 'kx-text', 'kx-pri', 'kx-danger', 'kx-ok', 'kx-acc');
    const cs = getComputedStyle(el), [r, g, bl, a = 1] = rgb(cs.backgroundColor);
    const sat = Math.max(r, g, bl) - Math.min(r, g, bl), lum = .299 * r + .587 * g + .114 * bl;
    const isBtn = el.matches('button,a[class*="Button"]');
    if (a > .3) {
      if (isBtn && sat > 70) el.classList.add(r > g && r > bl ? 'kx-danger' : g > r && g > bl ? 'kx-ok' : 'kx-pri');
      else if (isBtn && lum < 140) el.classList.add('kx-acc');
      else if (!isBtn && sat < 60 && (lum < 140 || lum > 236) && !el.matches('input,textarea,select,[role=switch] *')) {
        if (el.offsetWidth > innerWidth * .97 && el.offsetHeight > innerHeight * .7) el.classList.add('kx-clear');
        else if (el.offsetWidth > 220 && el.offsetHeight < 110 && !el.textContent.trim() && el.querySelector('svg') && !el.querySelector('input,button,a,img,canvas,video,table')) {
          el.classList.add('kx-clear');
        } else {
          el.classList.add('kx-surface');
          if (el.offsetWidth > 220 && el.offsetHeight > 60 && parseFloat(cs.borderRadius) > 0) el.classList.add('kx-box');
        }
      }
    }
    const [tr, tg, tb] = rgb(cs.color);
    if (!(a > .3 && sat > 70) && Math.max(tr, tg, tb) - Math.min(tr, tg, tb) < 60 && !el.closest('.kx-pri,.kx-danger,.kx-ok,[class*="SubNavigation"] a.active,[id=logo]')) el.classList.add('kx-text');
  }
  const paintTree = (n) => { if (n.nodeType !== 1) return; paint(n); n.querySelectorAll('*').forEach(paint); };

  /* tombol login: Login -> Proses xx% -> Berhasil login */
  const setBtn = (btn, st, txt) => {
    if (st) { btn.dataset.kxs = st; btn.dataset.kxt = txt; } else { delete btn.dataset.kxs; delete btn.dataset.kxt; }
  };
  /* bar persen khusus upload file di Servers > Files */
  const ups = new Set(); let dL = 0, dT = 0, hideT;
  function upUI() {
    let u = $('#kx-up');
    if (!u) {
      u = h('div'); u.id = 'kx-up';
      const c = h('div', 'kx-card'), title = h('p', '', 'Mengunggah file...'), bar = h('div', 'kx-lb'), fi = h('i'), tx = h('b', '', '0%');
      bar.append(fi, tx); c.append(title, bar); u.append(c); b.append(u);
      u.__set = (p) => { fi.style.width = p + '%'; tx.textContent = Math.round(p) + '%'; };
      u.__title = title;
    }
    return u;
  }
  function upd() {
    let l = dL, t = dT; ups.forEach((x) => { l += x.__l || 0; t += x.__t || 0; });
    const u = upUI(); const sub0 = $('#app [class*="SubNavigation"]'); if (sub0 && u.previousElementSibling !== sub0) sub0.after(u); clearTimeout(hideT); u.style.display = 'flex';
    u.__set(t ? Math.min(100, l / t * 100) : 0);
    u.__title.textContent = ups.size ? 'Mengunggah file...' : 'Selesai!';
    if (!ups.size) { u.__set(100); hideT = setTimeout(() => { u.style.display = 'none'; dL = dT = 0; }, 900); }
  }
  function patchXhr() {
    if (window.__kxXhr) return; window.__kxXhr = 1;
    const xo = XMLHttpRequest.prototype.open, xs = XMLHttpRequest.prototype.send;
    XMLHttpRequest.prototype.open = function (m, u) { this.__kxu = String(u); return xo.apply(this, arguments); };
    XMLHttpRequest.prototype.send = function () {
      const x = this;
      if (/\/upload\/file/.test(x.__kxu || '')) {
        ups.add(x);
        x.upload.addEventListener('progress', (e) => { x.__l = e.loaded; x.__t = e.total; upd(); });
        x.addEventListener('loadend', () => { ups.delete(x); dL += x.__t || 0; dT += x.__t || 0; upd(); });
        upd();
      }
      x.addEventListener('loadend', () => {
        const btn = $('.kx-lbtn');
        if (!btn || !/\/auth\/login(\/checkpoint)?(\?|$)/.test(x.__kxu || '')) return;
        let ok = false;
        if (x.status === 200) { try { ok = !!JSON.parse(x.responseText)?.data?.complete; } catch (e) { ok = false; } }
        ok ? setBtn(btn, 's', 'Berhasil login') : setBtn(btn);
      });
      return xs.apply(this, arguments);
    };
  }
  function initLogin(btn) {
    btn.classList.add('kx-lbtn'); patchXhr();
    const form = btn.closest('form');
    if (form) form.addEventListener('submit', () => {
      if ([...form.querySelectorAll('input[name=username],input[name=password]')].some((i) => !i.value)) return;
      setBtn(btn, 'p', 'Proses');
      setTimeout(() => { if (btn.dataset.kxs === 'p' && !btn.disabled) setBtn(btn); }, 1800);
    }, true);
    let was = false;
    new MutationObserver(() => { if (!btn.disabled && btn.dataset.kxs === 'p' && was) setBtn(btn); was = btn.disabled; })
      .observe(btn, { attributes: true, attributeFilter: ['disabled'] });
  }
  /* ikon mata: lihat/sembunyikan password */
  function eye(pw) {
    if (pw.dataset.kxeye) return; pw.dataset.kxeye = '1';
    const host = pw.parentElement; if (!host) return;
    host.style.position = 'relative';
    const btn = h('button', 'kx-plain kx-eye'); btn.type = 'button';
    btn.setAttribute('aria-label', 'Tampilkan password'); btn.innerHTML = svg('eye');
    const place = () => {
      btn.style.top = (pw.offsetTop + (pw.offsetHeight - 34) / 2) + 'px';
      btn.style.left = (pw.offsetLeft + pw.offsetWidth - 44) + 'px';
    };
    btn.onclick = () => {
      const show = pw.type === 'password';
      pw.type = show ? 'text' : 'password';
      btn.innerHTML = svg(show ? 'eyeoff' : 'eye');
      btn.setAttribute('aria-label', show ? 'Sembunyikan password' : 'Tampilkan password');
    };
    host.append(btn); place(); setTimeout(place, 300);
    window.addEventListener('resize', place);
  }

  function ico(inp, name) {
    const host = inp.parentElement; if (!host) return;
    let s = host.querySelector('.kx-ico[data-for="' + inp.name + '"]');
    if (!s) {
      host.style.position = 'relative';
      s = h('span', 'kx-ico'); s.dataset.for = inp.name; s.innerHTML = svg(name); host.append(s);
      s.__p = () => { s.style.top = (inp.offsetTop + (inp.offsetHeight - 30) / 2) + 'px'; s.style.left = (inp.offsetLeft + 12) + 'px'; };
      if (window.ResizeObserver) new ResizeObserver(s.__p).observe(inp);
      window.addEventListener('resize', s.__p);
    }
    s.__p();
  }

  /* bar upload bawaan Pterodactyl: dicari lewat ikon/spinner-nya (bukan lewat "tidak ada tombol"),
     lalu disembunyikan permanen dengan atribut data-kxnuke. Bar buatan sendiri (#kx-up) tidak disentuh. */
  function killNative() {
    const app = $('#app');
    if (!app || !/^\/server\/[^/]+\/files/.test(location.pathname)) return;

    const actionBtn = [...app.querySelectorAll('button')].find((x) =>
      /^(Create Directory|Upload|New File)$/i.test(x.textContent.trim())
    );
    if (!actionBtn) return;

    const actionRow = actionBtn.closest('div');
    const rowTop = (actionRow || actionBtn).getBoundingClientRect().top;
    const sub = $('[class*="SubNavigation"]', app);
    const up = $('#kx-up');
    const topBound = Math.max(
      sub ? sub.getBoundingClientRect().bottom : 0,
      up && up.offsetHeight ? up.getBoundingClientRect().bottom : 0
    );
    const SAFE = '#kx-up,.kx-banner,.kx-foot,.kx-menu,.kx-player,.kx-nav,[class*="SubNavigation"],[role="dialog"],.xterm';

    /* tahap 1: cari lewat ikon awan / spinner milik bar bawaan, lalu naik ke pembungkus bar-nya */
    app.querySelectorAll('svg[data-icon="cloud-upload-alt"],svg[data-icon="cloud-upload"],svg[data-icon="upload"],[class*="SpinnerComponent"],[class*="Spinner"]').forEach((icon) => {
      if (icon.closest(SAFE) || icon.closest('[data-kxnuke]') || actionRow?.contains(icon)) return;
      const r = icon.getBoundingClientRect();
      if (!r.width || r.top < topBound - 12 || r.bottom > rowTop + 8) return;
      let t = icon;
      while (t.parentElement && t.parentElement !== app) {
        const pe = t.parentElement;
        if (pe.contains(actionBtn) || pe.matches(SAFE) || pe.querySelector('#kx-up,.kx-banner,input[name="selectedFiles"],table')) break;
        const pr = pe.getBoundingClientRect();
        if (pr.height > 160 || pr.top < topBound - 12) break;
        t = pe;
      }
      t.setAttribute('data-kxnuke', '1');
    });

    /* tahap 2 (cadangan): elemen kosong tanpa tombol di antara tab/bar upload dan baris tombol aksi */
    app.querySelectorAll('div').forEach((el) => {
      if (el === app || el === actionRow || el.contains(actionBtn) || el.closest(SAFE + ',[data-kxnuke]')) return;
      if (el.querySelector('button,a,input,select,textarea,table,img,video')) return;
      const r = el.getBoundingClientRect();
      if (r.width >= 180 && r.height >= 16 && r.height <= 140 && r.top >= topBound - 12 && r.bottom <= rowTop + 8) {
        let target = el;
        while (
          target.parentElement && target.parentElement !== app &&
          target.parentElement.children.length === 1 &&
          target.parentElement.getBoundingClientRect().height <= 160
        ) target = target.parentElement;
        target.classList.add('kx-gone');
      }
    });
  }

  const STAT = ['Address', 'Uptime', 'CPU Load', 'Memory', 'Disk', 'Network (Inbound)', 'Network (Outbound)'];
  const STICKS = [
    ['6%', '-22px', 70, '#d6291e', '50%', '0deg'], ['80%', 'auto', 46, '#43a56c', '14px', '16deg', '-14px'], ['66%', '-12px', 34, '#3f7bdc', '50%', '0deg'],
  ];
  let lastPath = '';
  function decorate() {
    const path = location.pathname;
    b.classList.toggle('kx-auth', path.startsWith('/auth'));
    b.classList.toggle('kx-dash', path === '/');
    const right = $('#app [class*="RightNavigation"]') || $('#app a[href="/account"]')?.parentElement;
    right?.classList.add('kx-right');
    const nav = right && (right.closest('.shadow-md') || right.parentElement.parentElement);
    if (nav && !$('.kx-top', nav)) {
      nav.classList.add('kx-nav');
      const box = topButtons(() => {
        const out = [['akun', 'Account', () => $('a[href="/account"]', right)?.click()], ['home', 'Dashboard', () => $('a[href="/"]', right)?.click()]];
        if (K.isAdmin) out.push(['admin', 'Admin Control', () => { location.href = '/admin'; }]);
        out.push(['logout', 'Logout', () => [...right.querySelectorAll('button')].pop()?.click()]);
        return out;
      });
      const search = $('.navigation-link', right);
      if (search && !search.matches('a')) box.prepend(icon('', 'Cari server', 'cari', () => search.click()));
      right.parentElement.append(box);
    }
    if (nav) {
      let ban = $('#app .kx-banner');
      if (!ban || lastPath !== path || nav.nextElementSibling !== ban) { ban?.remove(); nav.after(banner()); }
      lastPath = path;
    }
    placePlayer();
    if (path === '/') {
      const row = $('#app a[href^="/server/"]');
      if (row) row.parentElement.classList.add('kx-servers');
    } else $('#app .kx-servers')?.classList.remove('kx-servers');

    /* console: kotak sedang */
    const kt = $('#app .xterm')?.parentElement;
    if (kt) {
      kt.classList.add('kx-term');
      if (kt.parentElement) kt.parentElement.classList.add('kx-termwrap');
      if (!kt.dataset.kxfit) { kt.dataset.kxfit = '1'; setTimeout(() => window.dispatchEvent(new Event('resize')), 80); }
    }
    $('#app input[placeholder="Type a command..."]')?.parentElement.classList.add('kx-cmd');
    const kc = $('#app .kx-cmd');
    if (kt && kc) { let n = kt; while (n && !n.contains(kc)) n = n.parentElement; if (n && n.id !== 'app' && n !== b) n.classList.add('kx-conroot'); }

    /* kartu statistik server */
    if (/^\/server\/[^/]+\/?$/.test(path)) {
      d.querySelectorAll('#app p').forEach((p) => {
        if (!STAT.includes(p.textContent.trim())) return;
        const card = p.parentElement?.parentElement; if (!card || card.id === 'app') return;
        card.classList.add('kx-stat');
        if (card.children.length > 1 && !card.firstElementChild.textContent.trim()) card.firstElementChild.classList.add('kx-hide');
        card.parentElement?.classList.add('kx-statgrid');
      });
    }

    /* Files: sembunyikan bar upload bawaan karena sudah ada bar persen sendiri */
    if (/^\/server\/[^/]+\/files/.test(path)) {
      d.querySelectorAll('.kx-gone').forEach((g) => {
        if ((g.innerText || '').trim() || g.querySelector('button,a,input,table,select,textarea,img,video')) g.classList.remove('kx-gone');
      });
      killNative();
    }

    d.querySelectorAll('#app input[type=checkbox] + label:empty').forEach((l) => {
      l.parentElement.classList.add('kx-toggle');
      if (path === '/') l.closest('.justify-end')?.classList.add('kx-togglerow');
    });
    d.querySelectorAll('#app input[name="selectedFiles"]').forEach((c) => {
      const row = c.closest('label')?.parentElement; if (!row) return;
      const type = row.querySelector('svg[data-icon]:not([data-icon="ellipsis-h"])')?.dataset.icon || '';
      const cls = /folder/.test(type) ? 'kx-dir' : /archive|zipper/.test(type) ? 'kx-zip' : 'kx-doc';
      row.classList.remove('kx-dir', 'kx-zip', 'kx-doc'); row.classList.add('kx-file', cls);
    });
    d.querySelectorAll('a[href*="pterodactyl.io"]').forEach((a) => {
      const q = a.parentElement; if (q && !a.closest('.kx-foot') && q.textContent.length < 140) q.classList.add('kx-hide');
    });

    /* login: kartu dengan header berwarna + form pil */
    if (path.startsWith('/auth')) {
      const t = [...d.querySelectorAll('#app h2')].find((x) => !x.closest('.kx-lhead'));
      if (t) t.classList.add('kx-hide');
      d.querySelectorAll('#app img').forEach((i) => {
        i.classList.add('kx-hide');
        const p = i.parentElement; if (p && !p.querySelector('input,button')) p.classList.add('kx-hide');
      });
      const form = $('#app form');
      const lb = $('#app form button[type=submit]');
      if (form) {
        form.parentElement?.classList.add('kx-lcont');
        const card = lb?.closest('form > div') || form.firstElementChild;
        const body = lb?.closest('form > div > div');
        if (card && card.tagName === 'DIV') {
          card.classList.add('kx-logincard');
          if (!$('.kx-lhead', card)) {
            const head = h('div', 'kx-lhead'), lk = h('div', 'kx-lock'); lk.innerHTML = svg('lock');
            head.append(h('i', 'kx-ld kx-ld1'), h('i', 'kx-ld kx-ld2'), lk,
              h('b', '', ((t?.textContent || '').trim() || 'Login').toUpperCase()),
              h('strong', '', (K.brand || 'PTERODACTYL').toUpperCase()), h('span', 'kx-pill', 'Dev by KruzzyX'));
            card.prepend(head);
          }
        }
        if (body && body !== card) {
          body.classList.add('kx-loginbody');
          if (/^\/auth\/login\/?$/.test(path)) {
            if (!$('.kx-wel', body)) {
              const w = h('div', 'kx-wel'); w.append(h('b', '', 'Selamat datang kembali'), h('span', '', 'Masuk untuk mengelola server kamu.')); body.prepend(w);
            }
            const link = $('a[href="/auth/password"]', body);
            if (link && lb && !body.classList.contains('kx-flexbody')) {
              let a = lb, c = link;
              while (a && a.parentElement !== body) a = a.parentElement;
              while (c && c.parentElement !== body) c = c.parentElement;
              if (a && c && a !== c) { a.classList.add('kx-lbwrap'); c.classList.add('kx-lkwrap'); body.classList.add('kx-flexbody'); }
            }
            const pw = $('input[name=password]', body); if (pw) eye(pw);
            const un = $('input[name=username]', body); if (un) ico(un, 'akun'); if (pw) ico(pw, 'lock');
          }
        }
      }
      if (lb && !lb.classList.contains('kx-lbtn')) initLogin(lb);
      if (!$('.kx-stickers')) {
        const w = h('div', 'kx-stickers');
        STICKS.forEach(([top, left, size, color, radius, rot, right2], i) => {
          const s = h('i', 'kx-stick');
          Object.assign(s.style, { top, width: size + 'px', height: size + 'px', background: color, borderRadius: radius, animationDelay: (i * .6) + 's' });
          if (right2) s.style.right = right2; else s.style.left = left;
          s.style.setProperty('--r', rot); w.append(s);
        });
        b.append(w);
      }
    } else $('.kx-stickers')?.remove();
  }

  function client() {
    const app = $('#app'); if (!app) return;
    patchXhr();
    let queue = new Set(), waiting = false;
    const flush = () => { waiting = false; const q = queue; queue = new Set(); decorate(); q.forEach((n) => n.isConnected && paintTree(n)); };
    const push = (n) => { queue.add(n); if (!waiting) { waiting = true; requestAnimationFrame(flush); } };
    new MutationObserver((list) => list.forEach((m) => {
      if (m.type === 'childList') m.addedNodes.forEach((n) => n.nodeType === 1 && push(n));
      else {
        const old = (m.oldValue || '').split(' ').filter((c) => c && !c.startsWith('kx-')).join(' ');
        const now = [...m.target.classList].filter((c) => !c.startsWith('kx-')).join(' ');
        const wiped = /(^| )kx-/.test(m.oldValue || '') && ![...m.target.classList].some((c) => c.startsWith('kx-'));
        if (old !== now || wiped) push(m.target);
      }
    })).observe(b, { childList: true, subtree: true, attributes: true, attributeFilter: ['class'], attributeOldValue: true });
    push(app);
    b.classList.add('kx-client');
    setInterval(() => { if (/^\/server\/[^/]+\/files/.test(location.pathname)) killNative(); }, 350);
    app.after(footer(true));
  }

  /* ===== musik ===== */
  function music() {
    let top = null;
    try { if (window !== window.top && typeof window.top.kxInit === 'function') top = window.top; } catch (e) { top = null; }
    if (top) {
      try { top.kxInit(K); } catch (e) {}
      ['pointerdown', 'touchend', 'keydown', 'click'].forEach((n) => d.addEventListener(n, () => { try { top.kxGesture(); } catch (e) {} }, true));
      if (K.music) mountPlayer({
        toggle: () => { try { top.kxToggle(); } catch (e) {} },
        mute: () => { try { top.kxMute(); } catch (e) {} },
        state: () => { try { return top.kxState(); } catch (e) { return { paused: true, muted: false }; } },
        bind: (f) => { try { top.kxCb = f; } catch (e) {} },
      });
      return;
    }
    if (!K.music) return;
    const audio = new Audio('/kx/uploads/' + K.music);
    audio.loop = true; audio.volume = K.volume / 100; audio.muted = store('kx-muted') === '1';
    const saved = store('kx-song') === K.music ? Number(store('kx-time') || 0) : 0;
    audio.addEventListener('loadedmetadata', () => { if (saved < audio.duration) audio.currentTime = saved; }, { once: true });
    audio.addEventListener('timeupdate', () => { store('kx-song', K.music); store('kx-time', audio.currentTime); });
    let repaintCb = null;
    const fire = () => { if (repaintCb) repaintCb(audio.paused, audio.muted); };
    audio.addEventListener('play', fire); audio.addEventListener('pause', fire);
    mountPlayer({
      toggle: () => { if (audio.paused) { store('kx-paused', '0'); audio.play().catch(() => {}); } else { store('kx-paused', '1'); audio.pause(); } },
      mute: () => { audio.muted = !audio.muted; store('kx-muted', audio.muted ? '1' : '0'); fire(); },
      state: () => ({ paused: audio.paused, muted: audio.muted }),
      bind: (f) => { repaintCb = f; },
    });
    if ('mediaSession' in navigator) navigator.mediaSession.metadata = new MediaMetadata({ title: K.brand || 'Panel', artist: 'KruzzyX', artwork: [{ src: kxArt(K.brand, K.pal), sizes: '512x512', type: 'image/png' }] });
    if (K.autoplay && store('kx-paused') !== '1') {
      const go = (e) => {
        if (e && e.target.closest?.('.kx-player')) return;
        audio.play().then(() => ['pointerdown', 'keydown', 'touchend'].forEach((n) => d.removeEventListener(n, go))).catch(() => {});
      };
      ['pointerdown', 'keydown', 'touchend'].forEach((n) => d.addEventListener(n, go));
      go();
    }
  }

  /* ===== splash + animasi ===== */
  function splash() {
    let seen; try { seen = sessionStorage.getItem('kx-splash'); sessionStorage.setItem('kx-splash', '1'); } catch (e) { seen = 1; }
    if (!K.user || seen) return;
    const s = h('div'); s.id = 'kx-splash';
    [['8%', '-60px', 150, '#d6291e', '50%'], ['10%', '82%', 74, '#3f7bdc', '22px'], ['78%', '12%', 70, '#43a56c', '50% 50% 8px 50%'], ['72%', '85%', 120, '#efc048', '50%']]
      .forEach(([top, left, size, color, radius]) => { const x = h('i', 'kx-shape'); Object.assign(x.style, { top, left, width: size + 'px', height: size + 'px', background: color, borderRadius: radius }); s.append(x); });
    const card = h('div', 'kx-card');
    card.append(h('span', 'kx-pill', 'Dev by KruzzyX'), h('h2', '', 'Halo, ' + K.user + '!'), h('p', '', 'Selamat datang di ' + K.app), h('p', 'small', 'Ketuk untuk lewati'));
    s.append(card); b.append(s);
    const t = setTimeout(done, 1300);
    function done() { clearTimeout(t); s.remove(); }
    s.onclick = done;
    if (window.gsap && !calm) {
      gsap.from(card, { y: 40, scale: .9, duration: .6, ease: 'back.out(1.6)' });
      gsap.to(s.querySelectorAll('.kx-shape'), { y: 18, rotation: 25, duration: 1.2, yoyo: true, repeat: -1, ease: 'sine.inOut', stagger: .15 });
    }
  }

  function motion() {
    if (calm) return;
    if (window.Lenis) {
      const lenis = new Lenis({ lerp: .11, prevent: (n) => !!n.closest?.('.xterm,.CodeMirror,.cm-editor,.ace_editor,.modal,.main-sidebar,.table-responsive,.select2-container,[class*="Modal"]') });
      const raf = (t) => { lenis.raf(t); requestAnimationFrame(raf); }; requestAnimationFrame(raf);
      new ResizeObserver(() => lenis.resize()).observe(b);
    }
    if (window.gsap && isAdmin) gsap.from('.kx-banner,.content-header,.content .box,.kx-stats>div', { y: 18, opacity: 0, duration: .45, stagger: .05, ease: 'power2.out', clearProps: 'all' });
    if (window.Motion) d.addEventListener('pointerdown', (e) => {
      const t = e.target.closest?.('.btn,button,.sidebar-menu a');
      if (t) Motion.animate(t, { scale: [1, .95, 1] }, { duration: .22 });
    });
  }

  isAdmin ? admin() : client();
  splash(); music(); motion();
})();
JS

# ---------- shell: bingkai supaya musik tidak terpotong saat pindah halaman ----------
cat > "$P/public/kx/shell.html" <<'HTML'
<!DOCTYPE html>
<html lang="id">
<head>
<meta charset="UTF-8">
<title>Pterodactyl</title>
<meta name="robots" content="noindex">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<style>
html,body{margin:0;height:100%;overflow:hidden;background:#f1e6d0}
#f{position:fixed;inset:0;width:100%;height:100%;border:0;background:transparent}
</style>
</head>
<body>
<iframe id="f" title="Panel" allow="clipboard-read; clipboard-write; fullscreen"></iframe>
<audio id="a" loop preload="auto"></audio>
<script>
(function(){
  var $=function(i){return document.getElementById(i)},f=$('f'),a=$('a');
  var K=null,last='';
  function store(k,v){try{if(v===undefined)return localStorage.getItem(k);localStorage.setItem(k,v)}catch(e){return null}}
  var pref=store('kx-pref');
  var bgc=store('kx-bgc');if(bgc)document.documentElement.style.background=bgc;
  function cb(){try{if(window.kxCb)window.kxCb(a.paused,a.muted)}catch(e){}}
  function want(){return pref?pref==='on':!!(K&&K.autoplay)}
  function play(){if(K&&K.music&&want()&&a.paused&&a.getAttribute('src'))a.play().then(cb).catch(function(){})}
  window.kxGesture=play;
  window.kxState=function(){return{paused:a.paused,muted:a.muted}};
  window.kxToggle=function(){
    if(a.paused){pref='on';store('kx-pref','on');a.play().catch(function(){})}
    else{pref='off';store('kx-pref','off');a.pause()}
  };
  window.kxMute=function(){a.muted=!a.muted;store('kx-muted',a.muted?'1':'0');cb()};
  a.onplay=a.onpause=cb;
  a.addEventListener('timeupdate',function(){store('kx-time',a.currentTime)});
  ['pointerdown','touchend','keydown'].forEach(function(n){document.addEventListener(n,play,true)});
  function art(n,p){try{var w=String(n||'P').trim().split(/\s+/).filter(Boolean),t=(w.length>1?w[0][0]+w[1][0]:(w[0]||'P')[0]).toUpperCase(),c=document.createElement('canvas'),x;c.width=c.height=512;x=c.getContext('2d');p=p||{};x.fillStyle=p.pri||'#d6291e';x.fillRect(0,0,512,512);x.lineWidth=24;x.strokeStyle=p.ink||'#1a1613';x.strokeRect(12,12,488,488);x.fillStyle=p.acc||'#efc048';x.font='bold '+(t.length>1?230:300)+'px Arial,sans-serif';x.textAlign='center';x.textBaseline='middle';x.fillText(t,256,276);return c.toDataURL('image/png')}catch(e){return ''}}
  window.kxInit=function(k){
    K=k;var p=k.pal||{};
    if(p.bg)store('kx-bgc',p.bg);
    if(!k.music){a.pause();a.removeAttribute('src');cb();return}
    a.volume=Math.max(0,Math.min(1,(+k.volume||0)/100));a.muted=store('kx-muted')==='1';
    var u='/kx/uploads/'+k.music;
    if(a.getAttribute('src')!==u){
      var t=store('kx-song')===k.music?(+store('kx-time')||0):0;
      store('kx-song',k.music);a.src=u;
      if(t)a.addEventListener('loadedmetadata',function(){if(t<a.duration)a.currentTime=t},{once:true});
    }
    cb();play();
    if('mediaSession' in navigator){try{navigator.mediaSession.metadata=new MediaMetadata({title:k.brand||'Panel',artist:'KruzzyX',artwork:[{src:art(k.brand,k.pal),sizes:'512x512',type:'image/png'}]})}catch(e){}}
  };
  function sync(){
    try{
      var l=f.contentWindow.location;if(l.href==='about:blank')return;
      var p=l.pathname+l.search+l.hash;
      if(p!==last){last=p;history.replaceState(null,'',p)}
      var t=f.contentDocument.title;if(t)document.title=t;
    }catch(e){}
  }
  function wanted(){var p='/';try{p=decodeURIComponent(location.hash.slice(1))||'/'}catch(e){}return /^\/(?![\/\\])/.test(p)&&p.indexOf('/kx/')!==0?p:'/'}
  var first=wanted();
  try{history.replaceState(null,'',first)}catch(e){}
  function start(){f.src=first;f.onload=sync;setInterval(sync,500)}
  fetch('/auth/login',{method:'HEAD',credentials:'same-origin'}).then(function(r){
    var x=r.headers.get('x-frame-options')||'',c=r.headers.get('content-security-policy')||'';
    if(/deny/i.test(x)||/frame-ancestors\s+'none'/i.test(c)){try{sessionStorage.setItem('kx_noframe',Date.now())}catch(e){}location.replace(first);return}
    try{sessionStorage.removeItem('kx_noframe')}catch(e){}
    start();
  }).catch(start);
})();
</script>
</body>
</html>
HTML

[[ -f "$P/storage/app/kx-theme.json" ]] || echo '{}' > "$P/storage/app/kx-theme.json"

php -l "$P/app/Http/Controllers/Admin/KxThemeController.php" >/dev/null || die "Controller error."
php "$PATCHER" "$P" install

# batas upload PHP
for d in /etc/php/*/fpm/conf.d; do
  [[ -d "$d" ]] && printf 'upload_max_filesize=100M\npost_max_size=160M\n' > "$d/99-kx-theme.ini"
done

chown -R "$WEBUSER:$WEBGROUP" "$P/public/kx" "$P/resources/views/kx" "$P/resources/views/admin/kx" \
  "$P/app/Http/Controllers/Admin/KxThemeController.php" "$P/storage/app/kx-theme.json"
atur_frame DENY SAMEORIGIN
frame_panel DENY SAMEORIGIN
clear_cache
sleep 1
cek_frame
say "Selesai! Buka Admin > Themes untuk atur Telegram, warna, latar, dan musik."
say "Kalau upload besar gagal (413), naikkan client_max_body_size di konfigurasi nginx."
