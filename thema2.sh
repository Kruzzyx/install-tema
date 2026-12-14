#!/usr/bin/env bash
# =====================================================================
#  THEMA - Neobrutalism Liquid Glass untuk Pterodactyl Panel 1.x
#  Pakai:  bash thema.sh            (install / update)
#          bash thema.sh uninstall
#          bash thema.sh status
#          bash thema.sh cek        (diagnosa musik terputus)
#  Folder panel lain:  PANEL_DIR=/path/panel bash thema.sh
# =====================================================================
set -Eeuo pipefail

PANEL_DIR="${PANEL_DIR:-/var/www/pterodactyl}"
ACTION="${1:-install}"
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP="$PANEL_DIR/storage/thema-backup/$STAMP"
PATCHED=(resources/views/layouts/admin.blade.php resources/views/templates/wrapper.blade.php routes/admin.php app/Http/Middleware/SetSecurityHeaders.php)

say()  { printf '\033[1;36m[thema]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[thema]\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31m[thema]\033[0m %s\n' "$*" >&2; exit 1; }

preflight() {
  [ -f "$PANEL_DIR/artisan" ] || die "Panel tidak ketemu di $PANEL_DIR. Pakai: PANEL_DIR=/lokasi/panel bash thema.sh"
  command -v php >/dev/null || die "PHP tidak ditemukan."
  [ -f "$PANEL_DIR/resources/views/layouts/admin.blade.php" ] || die "Ini bukan Pterodactyl 1.x (panel 2.x belum didukung)."
  if grep -Eq "'version' => '2\." "$PANEL_DIR/config/app.php"; then die "Panel 2.x belum didukung. Thema ini untuk 1.x."; fi
  [ -w "$PANEL_DIR/routes/admin.php" ] || die "Tidak ada izin tulis. Jalankan dengan sudo."
}

# ---------- patch / unpatch file inti (pakai penanda TG:START..TG:END) ----------
patcher() {
  local tmp; tmp="$(mktemp)"
  cat > "$tmp" <<'PHP'
<?php
[$self, $mode, $root] = $argv;
function load($f) { $s = file_get_contents($f); if ($s === false) { fwrite(STDERR, "gagal baca $f\n"); exit(1); } return $s; }
function strip($s) {
    $s = preg_replace('~\{\{-- TG:START --\}\}.*?\{\{-- TG:END --\}\}\r?\n?~s', '', $s);
    return preg_replace('~\r?\n// TG:START.*?// TG:END\r?\n?~s', '', $s);
}
function block($body) { return "{{-- TG:START --}}\n$body\n{{-- TG:END --}}\n"; }
function before($s, $needle, $add, $file) {
    $p = strripos($s, $needle);
    if ($p === false) { fwrite(STDERR, "penanda $needle tidak ada di $file\n"); exit(1); }
    return substr($s, 0, $p) . $add . substr($s, $p);
}
$admin = "$root/resources/views/layouts/admin.blade.php";
$wrap  = "$root/resources/views/templates/wrapper.blade.php";
$route = "$root/routes/admin.php";
$sec   = "$root/app/Http/Middleware/SetSecurityHeaders.php";

function unframe($s) {
    $s = preg_replace("~\r?\n[^\n]*// TG:csp~", '', $s);
    return preg_replace("~'X-Frame-Options' => 'SAMEORIGIN', // TG:was=(\w+)~", "'X-Frame-Options' => '$1',", $s);
}

if ($mode === 'unpatch') {
    foreach ([$admin, $wrap, $route] as $f) file_put_contents($f, strip(load($f)));
    file_put_contents($sec, unframe(load($sec)));
    exit(0);
}

/* SAMEORIGIN + frame-ancestors 'self': hanya domain panel sendiri yang boleh membingkai.
   frame-ancestors membuat browser mengabaikan X-Frame-Options DENY dari nginx juga. */
$s = preg_replace(
    "~^([ \t]*)'X-Frame-Options' => '(DENY|SAMEORIGIN)',~m",
    "$1'X-Frame-Options' => 'SAMEORIGIN', // TG:was=$2\n$1'Content-Security-Policy' => \"frame-ancestors 'self'\", // TG:csp",
    unframe(load($sec)), 1, $count
);
if ($count !== 1) { fwrite(STDERR, "header X-Frame-Options tidak ketemu di SetSecurityHeaders.php\n"); exit(1); }
file_put_contents($sec, $s);

function shell($s) {
    $open = block("@if(\\Pterodactyl\\Http\\Controllers\\Admin\\ThemaController::useShell())\n@include('partials.thema-shell')\n@else");
    return $open . rtrim($s, "\n") . "\n" . block("@endif");
}

$head = block("@include('partials.thema-head')");
$body = block("@include('partials.thema-body')");

$s = strip(load($wrap));
$s = before($s, '</head>', $head, $wrap);
$s = before($s, '</body>', $body, $wrap);
file_put_contents($wrap, shell($s));

$s = strip(load($admin));
$s = before($s, '</head>', $head, $admin);
$s = before($s, '</body>', $body, $admin);
$menu = block(<<<'BLADE'
                        <li class="{{ ! \Illuminate\Support\Str::startsWith((string) Route::currentRouteName(), 'admin.thema') ?: 'active' }}">
                            <a href="{{ route('admin.thema') }}">
                                <i class="fa fa-paint-brush"></i> <span>Thema</span>
                            </a>
                        </li>
BLADE);
$p = strpos($s, "route('admin.api.index')");
$q = $p === false ? false : strpos($s, '</li>', $p);
if ($q === false) { fwrite(STDERR, "menu Application API tidak ketemu\n"); exit(1); }
$q = strpos($s, "\n", $q) + 1;
$s = substr($s, 0, $q) . $menu . substr($s, $q);
file_put_contents($admin, shell($s));

$s = rtrim(strip(load($route))) . "\n";
$s .= <<<'ROUTE'

// TG:START
Route::get('/thema', [Admin\ThemaController::class, 'index'])->name('admin.thema');
Route::post('/thema', [Admin\ThemaController::class, 'update'])->name('admin.thema.update');
// TG:END

ROUTE;
file_put_contents($route, $s);
PHP
  php "$tmp" "$1" "$PANEL_DIR"; local rc=$?; rm -f "$tmp"; return $rc
}

clear_cache() {
  ( cd "$PANEL_DIR" && php artisan view:clear >/dev/null && php artisan route:clear >/dev/null && php artisan config:clear >/dev/null )
}

web_owner() { stat -c '%U:%G' "$PANEL_DIR/storage"; }

# ---------- ffmpeg & library animasi ----------
ensure_ffmpeg() {
  command -v ffmpeg >/dev/null && return 0
  say "Memasang ffmpeg..."
  if command -v apt-get >/dev/null; then apt-get update -qq && apt-get install -y -qq ffmpeg
  elif command -v dnf >/dev/null; then dnf install -y ffmpeg || dnf install -y ffmpeg-free
  elif command -v yum >/dev/null; then yum install -y ffmpeg
  fi || true
  command -v ffmpeg >/dev/null || warn "ffmpeg gagal dipasang. Upload video/audio akan ditolak sampai ffmpeg ada."
}

fetch_lib() { # nama url
  local out="$PANEL_DIR/public/thema/vendor/$1"
  if curl -fsSL --max-time 30 "$2" -o "$out.tmp" 2>/dev/null && [ -s "$out.tmp" ]; then
    mv "$out.tmp" "$out"
  else
    rm -f "$out.tmp"; warn "Gagal unduh $1, nanti dimuat langsung dari CDN."
  fi
}

# =====================================================================
#  FILE-FILE THEMA
# =====================================================================
write_controller() {
cat > "$PANEL_DIR/app/Http/Controllers/Admin/ThemaController.php" <<'PHP'
<?php

namespace Pterodactyl\Http\Controllers\Admin;

use Illuminate\Http\Request;
use Illuminate\Http\UploadedFile;
use Symfony\Component\Process\Process;
use Prologue\Alerts\AlertsMessageBag;
use Pterodactyl\Http\Controllers\Controller;

class ThemaController extends Controller
{
    public const COLORS = [
        'aurora'  => ['Aurora',  '#22d3ee', '#a78bfa', '#0b1026', '#1b1147'],
        'sunset'  => ['Sunset',  '#fb7185', '#fbbf24', '#1f0b16', '#3a1420'],
        'emerald' => ['Emerald', '#34d399', '#a3e635', '#04140f', '#0a2e22'],
        'sakura'  => ['Sakura',  '#f472b6', '#c4b5fd', '#1c0b1a', '#34123a'],
        'ocean'   => ['Ocean',   '#38bdf8', '#2dd4bf', '#031526', '#072f4a'],
        'royal'   => ['Royal',   '#fbbf24', '#818cf8', '#0d0b1f', '#1e1a45'],
    ];

    public const DEFAULTS = [
        'color' => 'aurora', 'bg' => null, 'bg_type' => null, 'audio' => null,
        'login_title' => '', 'show_title' => true, 'login_media' => null, 'login_media_type' => null,
        'media_x' => 0, 'media_y' => 0, 'media_zoom' => 100,
        'music' => true, 'volume' => 50, 'dim' => 45, 'blur' => 16, 'only_first' => true,
    ];

    private const IMAGES = ['image/jpeg' => 'jpg', 'image/png' => 'png', 'image/webp' => 'webp', 'image/gif' => 'gif'];
    private const VIDEOS = ['video/mp4' => 'mp4', 'video/webm' => 'webm', 'video/quicktime' => 'mp4'];
    private const AUDIO_EXT = ['mp3', 'ogg', 'wav', 'm4a', 'aac', 'flac', 'opus', 'mp4', 'webm', 'mov', 'mkv', 'm4v', '3gp'];

    public static function settings(): array
    {
        $file = storage_path('app/thema.json');
        $data = is_file($file) ? json_decode((string) file_get_contents($file), true) : [];
        $s = array_merge(self::DEFAULTS, is_array($data) ? $data : []);
        if (!isset(self::COLORS[$s['color']])) {
            $s['color'] = 'aurora';
        }

        return $s;
    }

    /**
     * Bingkai musik: halaman terluar hanya berisi pemutar + iframe, supaya lagu tidak
     * ikut dimuat ulang saat pindah halaman. Browser mengirim Sec-Fetch-Dest (HTTPS).
     */
    public static function useShell(): bool
    {
        $s = self::settings();

        return $s['music'] && $s['audio'] && empty($_COOKIE['tg_noshell2'])
            && request()->isMethod('GET')
            && request()->header('Sec-Fetch-Dest') === 'document';
    }

    private static function canEdit(Request $request): bool
    {
        $user = $request->user();

        return $user && $user->root_admin && ($user->id === 1 || !self::settings()['only_first']);
    }

    public function index(Request $request)
    {
        return view('admin.thema.index', [
            's' => self::settings(),
            'colors' => self::COLORS,
            'canEdit' => self::canEdit($request),
            'isFirst' => $request->user()->id === 1,
            'ffmpeg' => $this->hasFfmpeg(),
            'maxUpload' => min($this->bytes(ini_get('upload_max_filesize')), $this->bytes(ini_get('post_max_size'))),
        ]);
    }

    public function update(Request $request, AlertsMessageBag $alert)
    {
        abort_unless(self::canEdit($request), 403, 'Hanya Admin #1 yang boleh mengubah thema.');

        $request->validate([
            'color' => 'required|in:' . implode(',', array_keys(self::COLORS)),
            'volume' => 'required|integer|between:0,100',
            'dim' => 'required|integer|between:0,85',
            'blur' => 'required|integer|between:0,30',
            'background' => 'nullable|file|max:102400',
            'login_media' => 'nullable|file|max:102400',
            'login_title' => 'nullable|string|max:60',
            'media_x' => 'nullable|integer|between:-100,100',
            'media_y' => 'nullable|integer|between:-100,100',
            'media_zoom' => 'nullable|integer|between:50,300',
            'music_file' => 'nullable|file|max:102400',
        ]);

        @set_time_limit(600);
        $s = self::settings();
        $s['color'] = $request->input('color');
        $s['volume'] = (int) $request->input('volume');
        $s['dim'] = (int) $request->input('dim');
        $s['blur'] = (int) $request->input('blur');
        $s['music'] = $request->boolean('music');
        $s['login_title'] = trim((string) $request->input('login_title'));
        $s['show_title'] = $request->boolean('show_title');
        foreach (['media_x', 'media_y', 'media_zoom'] as $key) {
            $s[$key] = (int) $request->input($key, $s[$key]);
        }

        // Switch kunci hanya bisa diubah oleh Admin #1.
        if ($request->user()->id === 1) {
            $s['only_first'] = $request->boolean('only_first');
        }

        $old = [];
        if ($request->boolean('remove_bg')) {
            $old[] = $s['bg'];
            $s['bg'] = $s['bg_type'] = null;
        }
        if ($request->boolean('remove_audio')) {
            $old[] = $s['audio'];
            $s['audio'] = null;
        }

        if ($request->boolean('remove_login_media')) {
            $old[] = $s['login_media'];
            $s['login_media'] = $s['login_media_type'] = null;
        }

        try {
            if ($file = $request->file('login_media')) {
                $old[] = $s['login_media'];
                [$s['login_media'], $s['login_media_type']] = $this->storeBackground($file, 'login');
            }
            if ($file = $request->file('background')) {
                $old[] = $s['bg'];
                [$s['bg'], $s['bg_type']] = $this->storeBackground($file);
            }
            if ($file = $request->file('music_file')) {
                $old[] = $s['audio'];
                $s['audio'] = $this->storeAudio($file);
            }
        } catch (\RuntimeException $e) {
            return redirect()->route('admin.thema')->withErrors($e->getMessage());
        }

        file_put_contents(storage_path('app/thema.json'), json_encode($s, JSON_PRETTY_PRINT), LOCK_EX);

        foreach (array_filter($old) as $name) {
            if (!in_array($name, [$s['bg'], $s['audio'], $s['login_media']], true)) {
                @unlink(public_path('thema/uploads/' . basename($name)));
            }
        }

        $alert->success('Thema berhasil disimpan.')->flash();

        return redirect()->route('admin.thema');
    }

    private function storeBackground(UploadedFile $file, string $prefix = 'bg'): array
    {
        $mime = (string) $file->getMimeType();

        if (isset(self::IMAGES[$mime])) {
            $name = $this->name($prefix, self::IMAGES[$mime]);
            $file->move(public_path('thema/uploads'), $name);

            return [$name, 'image'];
        }

        if (isset(self::VIDEOS[$mime])) {
            // -an membuang semua suara; video tidak di-encode ulang jadi cepat.
            $name = $this->name($prefix, self::VIDEOS[$mime]);
            $extra = str_ends_with($name, '.mp4') ? ['-movflags', '+faststart'] : [];
            $this->ffmpeg($file->getRealPath(), array_merge(['-map', '0:v:0', '-an', '-c:v', 'copy'], $extra), $name);

            return [$name, 'video'];
        }

        throw new \RuntimeException('File harus JPG, PNG, WEBP, GIF, MP4, atau WEBM.');
    }

    private function storeAudio(UploadedFile $file): string
    {
        if (!in_array(strtolower($file->getClientOriginalExtension()), self::AUDIO_EXT, true)) {
            throw new \RuntimeException('File musik harus audio (MP3, M4A, WAV, dll) atau video (MP4, WEBM, MOV, MKV).');
        }
        $name = $this->name('audio', 'mp3');
        $this->ffmpeg($file->getRealPath(), ['-map', '0:a:0', '-vn', '-c:a', 'libmp3lame', '-b:a', '128k'], $name);

        return $name;
    }

    private function ffmpeg(string $input, array $args, string $name): void
    {
        if (!$this->hasFfmpeg()) {
            throw new \RuntimeException('ffmpeg belum terpasang atau fungsi proc_open dimatikan di PHP.');
        }
        $out = public_path('thema/uploads/' . $name);
        $process = new Process(array_merge(
            ['ffmpeg', '-nostdin', '-y', '-protocol_whitelist', 'file', '-i', $input, '-map_metadata', '-1'],
            $args,
            [$out]
        ));
        $process->setTimeout(540);
        $process->run();

        if (!$process->isSuccessful() || !is_file($out)) {
            @unlink($out);
            throw new \RuntimeException('ffmpeg gagal memproses file. Cek formatnya, dan pastikan video untuk musik memang punya suara.');
        }
    }

    private function hasFfmpeg(): bool
    {
        if (!function_exists('proc_open')) {
            return false;
        }
        try {
            $p = new Process(['ffmpeg', '-version']);
            $p->run();

            return $p->isSuccessful();
        } catch (\Throwable) {
            return false;
        }
    }

    private function name(string $prefix, string $ext): string
    {
        return $prefix . '-' . bin2hex(random_bytes(8)) . '.' . $ext;
    }

    private function bytes(string $v): int
    {
        $n = (int) $v;

        return match (strtolower(substr(trim($v), -1))) {
            'g' => $n * 1073741824, 'm' => $n * 1048576, 'k' => $n * 1024, default => $n,
        };
    }
}
PHP
}

write_partials() {
mkdir -p "$PANEL_DIR/resources/views/partials" "$PANEL_DIR/resources/views/admin/thema"

cat > "$PANEL_DIR/resources/views/partials/thema-shell.blade.php" <<'BLADE'
@php
    $tg = \Pterodactyl\Http\Controllers\Admin\ThemaController::settings();
    $tgc = \Pterodactyl\Http\Controllers\Admin\ThemaController::COLORS[$tg['color']];
@endphp
<!DOCTYPE html>
<html>
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>{{ config('app.name', 'Pterodactyl') }}</title>
    <link rel="icon" href="/favicons/favicon.ico">
    <link rel="stylesheet" href="/thema/thema.css?v={{ @filemtime(public_path('thema/thema.css')) }}">
    <style>
        :root{--tg-a:{{ $tgc[1] }};--tg-b:{{ $tgc[2] }};--tg-bg1:{{ $tgc[3] }};--tg-bg2:{{ $tgc[4] }}}
        html,body{margin:0;padding:0;height:100%;overflow:hidden}
        #tg-frame{position:fixed;top:0;left:0;width:100%;height:100%;height:100dvh;border:0}
    </style>
</head>
<body>
    <iframe id="tg-frame" title="{{ config('app.name', 'Pterodactyl') }}" allow="autoplay; fullscreen; clipboard-read; clipboard-write"></iframe>
    <script>
        window.TG = {!! json_encode([
            'shell' => true,
            'audio' => '/thema/uploads/' . rawurlencode((string) $tg['audio']),
            'volume' => (int) $tg['volume'] / 100,
        ], JSON_HEX_TAG | JSON_HEX_AMP) !!};
    </script>
    <script src="/thema/thema.js?v={{ @filemtime(public_path('thema/thema.js')) }}"></script>
</body>
</html>
BLADE

cat > "$PANEL_DIR/resources/views/partials/thema-head.blade.php" <<'BLADE'
@php
    $tg = \Pterodactyl\Http\Controllers\Admin\ThemaController::settings();
    $tgc = \Pterodactyl\Http\Controllers\Admin\ThemaController::COLORS[$tg['color']];
@endphp
<link rel="stylesheet" href="/thema/thema.css?v={{ @filemtime(public_path('thema/thema.css')) }}">
<style>
    :root{--tg-a:{{ $tgc[1] }};--tg-b:{{ $tgc[2] }};--tg-bg1:{{ $tgc[3] }};--tg-bg2:{{ $tgc[4] }};--tg-dim:{{ (int) $tg['dim'] / 100 }};--tg-blur:{{ (int) $tg['blur'] }}px}
</style>
BLADE

cat > "$PANEL_DIR/resources/views/partials/thema-body.blade.php" <<'BLADE'
@php
    $tg = \Pterodactyl\Http\Controllers\Admin\ThemaController::settings();
    $tgUrl = fn ($n) => $n ? '/thema/uploads/' . rawurlencode($n) : null;
    $tgLibs = [
        'gsap.min.js' => 'https://cdn.jsdelivr.net/npm/gsap@3.12.5/dist/gsap.min.js',
        'lenis.min.js' => 'https://cdn.jsdelivr.net/npm/lenis@1.3.4/dist/lenis.min.js',
        'motion.js' => 'https://cdn.jsdelivr.net/npm/motion@11.15.0/dist/motion.js',
    ];
@endphp
<div id="tg-wall" aria-hidden="true">
    @if($tg['bg'] && $tg['bg_type'] === 'video')
        <video src="{{ $tgUrl($tg['bg']) }}" autoplay muted loop playsinline></video>
    @elseif($tg['bg'])
        <img src="{{ $tgUrl($tg['bg']) }}" alt="">
    @else
        <i class="tg-blob"></i><i class="tg-blob"></i><i class="tg-blob"></i>
    @endif
    <span class="tg-dim"></span>
</div>
<div id="tg-grain" aria-hidden="true"></div>
<script>
    window.TG = {!! json_encode([
        'audio' => $tg['music'] ? $tgUrl($tg['audio']) : null,
        'volume' => (int) $tg['volume'] / 100,
        'loginTitle' => $tg['login_title'],
        'showTitle' => (bool) $tg['show_title'],
        'loginMedia' => $tgUrl($tg['login_media']),
        'loginMediaType' => $tg['login_media_type'],
        'mediaX' => (int) $tg['media_x'],
        'mediaY' => (int) $tg['media_y'],
        'mediaZoom' => (int) $tg['media_zoom'],
    ], JSON_HEX_TAG | JSON_HEX_AMP) !!};
</script>
@if(request()->routeIs('admin.index'))
    <template id="tg-bento">
        <div class="tg-bento">
            <a class="tg-tile tg-wide" href="/admin/servers"><i class="fa fa-server"></i><b data-count>{{ \Pterodactyl\Models\Server::query()->count() }}</b><span>Servers</span></a>
            <a class="tg-tile" href="/admin/nodes"><i class="fa fa-sitemap"></i><b data-count>{{ \Pterodactyl\Models\Node::query()->count() }}</b><span>Nodes</span></a>
            <a class="tg-tile" href="/admin/users"><i class="fa fa-users"></i><b data-count>{{ \Pterodactyl\Models\User::query()->count() }}</b><span>Users</span></a>
            <a class="tg-tile" href="/admin/locations"><i class="fa fa-globe"></i><b data-count>{{ \Pterodactyl\Models\Location::query()->count() }}</b><span>Locations</span></a>
            <a class="tg-tile" href="/admin/databases"><i class="fa fa-database"></i><b data-count>{{ \Pterodactyl\Models\DatabaseHost::query()->count() }}</b><span>DB Hosts</span></a>
            <a class="tg-tile tg-wide" href="/admin/thema"><i class="fa fa-paint-brush"></i><b>Thema</b><span>Warna, background, musik</span></a>
        </div>
    </template>
@endif
@foreach($tgLibs as $file => $cdn)
    <script src="{{ is_file(public_path('thema/vendor/' . $file)) ? '/thema/vendor/' . $file : $cdn }}" defer></script>
@endforeach
<script src="/thema/thema.js?v={{ @filemtime(public_path('thema/thema.js')) }}" defer></script>
BLADE

cat > "$PANEL_DIR/resources/views/admin/thema/index.blade.php" <<'BLADE'
@extends('layouts.admin')

@section('title')
    Thema
@endsection

@section('content-header')
    <h1>Thema<small>Warna, background, dan musik panel.</small></h1>
    <ol class="breadcrumb">
        <li><a href="{{ route('admin.index') }}">Admin</a></li>
        <li class="active">Thema</li>
    </ol>
@endsection

@section('content')
@unless($canEdit)
    <div class="alert alert-warning">Thema dikunci. Hanya Admin #1 yang boleh mengedit.</div>
@endunless
@unless($ffmpeg)
    <div class="alert alert-danger">ffmpeg tidak tersedia, upload video dan audio tidak bisa diproses.</div>
@endunless
<form action="{{ route('admin.thema.update') }}" method="POST" enctype="multipart/form-data" id="tg-form" data-max="{{ $maxUpload }}">
    {!! csrf_field() !!}
    <fieldset {{ $canEdit ? '' : 'disabled' }}>
    <div class="tg-grid">
        <div class="box tg-span2">
            <div class="box-header with-border"><h3 class="box-title">Warna</h3></div>
            <div class="box-body tg-swatches">
                @foreach($colors as $key => $c)
                    <label class="tg-swatch" style="--s1:{{ $c[1] }};--s2:{{ $c[2] }};--s3:{{ $c[3] }};--s4:{{ $c[4] }}">
                        <input type="radio" name="color" value="{{ $key }}" {{ $s['color'] === $key ? 'checked' : '' }}>
                        <span></span><b>{{ $c[0] }}</b>
                    </label>
                @endforeach
            </div>
        </div>
        <div class="box">
            <div class="box-header with-border"><h3 class="box-title">Akses</h3></div>
            <div class="box-body">
                <label class="tg-switch">
                    <input type="checkbox" name="only_first" value="1" {{ $s['only_first'] ? 'checked' : '' }} {{ $isFirst ? '' : 'disabled' }}>
                    <span></span> Hanya Admin #1 boleh edit
                </label>
                <p class="text-muted small">Matikan supaya semua root admin bisa mengedit. Switch ini cuma bisa diubah Admin #1.</p>
            </div>
        </div>
        <div class="box tg-span2">
            <div class="box-header with-border"><h3 class="box-title">Background (gambar / video)</h3></div>
            <div class="box-body">
                <div class="tg-preview">
                    @if($s['bg'] && $s['bg_type'] === 'video')
                        <video src="/thema/uploads/{{ $s['bg'] }}" autoplay muted loop playsinline></video>
                    @elseif($s['bg'])
                        <img src="/thema/uploads/{{ $s['bg'] }}" alt="">
                    @else
                        <span>Belum ada, memakai gradasi liquid bawaan</span>
                    @endif
                </div>
                <label class="tg-file">
                    <input type="file" name="background" accept="image/jpeg,image/png,image/webp,image/gif,video/mp4,video/webm">
                    <i class="fa fa-picture-o"></i><b>Pilih gambar atau video</b><span data-name>Ketuk di sini. Belum ada file dipilih.</span>
                </label>
                <p class="text-muted small">JPG, PNG, WEBP, GIF, MP4 (H.264), WEBM. Suara video otomatis dibuang. Batas upload server: {{ round($maxUpload / 1048576) }} MB.</p>
                @if($s['bg'])
                    <label class="tg-switch"><input type="checkbox" name="remove_bg" value="1"><span></span> Hapus background</label>
                @endif
            </div>
        </div>
        <div class="box">
            <div class="box-header with-border"><h3 class="box-title">Tampilan</h3></div>
            <div class="box-body">
                <label>Gelap background: <output>{{ $s['dim'] }}</output>%</label>
                <input type="range" name="dim" min="0" max="85" value="{{ $s['dim'] }}">
                <label>Blur kaca (khusus PC): <output>{{ $s['blur'] }}</output>px</label>
                <input type="range" name="blur" min="0" max="30" value="{{ $s['blur'] }}">
            </div>
        </div>
        <div class="box tg-span3">
            <div class="box-header with-border"><h3 class="box-title"><i class="fa fa-video-camera"></i> Halaman Login</h3></div>
            <div class="box-body">
                <label>Judul login</label>
                <input type="text" class="form-control" name="login_title" maxlength="60" value="{{ $s['login_title'] }}" placeholder="Login to Continue">
                <p class="text-muted small">Kosongkan untuk memakai judul bawaan.</p>
                <label class="tg-switch"><input type="checkbox" name="show_title" value="1" {{ $s['show_title'] ? 'checked' : '' }}><span></span> Tampilkan judul</label>
                <div id="tg-crop" class="tg-login-media" style="{{ $s['login_media'] ? '' : 'display:none' }}">
                    @if($s['login_media'])
                        @if($s['login_media_type'] === 'video')
                            <video src="/thema/uploads/{{ $s['login_media'] }}" autoplay muted loop playsinline></video>
                        @else
                            <img src="/thema/uploads/{{ $s['login_media'] }}" alt="">
                        @endif
                    @endif
                </div>
                <div class="tg-pad">
                    <button type="button" class="btn btn-default" data-key="media_zoom" data-step="-10">&minus; Kecil</button>
                    <button type="button" class="btn btn-default" data-key="media_y" data-step="-5" aria-label="Geser ke atas">&uarr;</button>
                    <button type="button" class="btn btn-default" data-key="media_zoom" data-step="10">&plus; Besar</button>
                    <button type="button" class="btn btn-default" data-key="media_x" data-step="-5" aria-label="Geser ke kiri">&larr;</button>
                    <button type="button" class="btn btn-default" data-reset>Reset</button>
                    <button type="button" class="btn btn-default" data-key="media_x" data-step="5" aria-label="Geser ke kanan">&rarr;</button>
                    <span></span>
                    <button type="button" class="btn btn-default" data-key="media_y" data-step="5" aria-label="Geser ke bawah">&darr;</button>
                </div>
                <label>Ukuran: <output>{{ $s['media_zoom'] }}</output>%</label>
                <input type="range" name="media_zoom" min="50" max="300" value="{{ $s['media_zoom'] }}">
                <label>Kiri / kanan: <output>{{ $s['media_x'] }}</output></label>
                <input type="range" name="media_x" min="-100" max="100" value="{{ $s['media_x'] }}">
                <label>Atas / bawah: <output>{{ $s['media_y'] }}</output></label>
                <input type="range" name="media_y" min="-100" max="100" value="{{ $s['media_y'] }}">
                @if($s['login_media'])
                    <label class="tg-switch"><input type="checkbox" name="remove_login_media" value="1"><span></span> Hapus video icon</label>
                @endif
                <label class="tg-file">
                    <input type="file" name="login_media" accept="video/mp4,video/webm,image/gif,image/png,image/jpeg,image/webp">
                    <i class="fa fa-video-camera"></i><b>Pilih video icon login</b><span data-name>Ketuk di sini. Belum ada file dipilih.</span>
                </label>
                <p class="text-muted small">Banner video melebar (16:9) MP4 H.264/WEBM atau GIF, diputar berulang tanpa suara di atas form login.</p>
            </div>
        </div>
        <div class="box tg-span3">
            <div class="box-header with-border"><h3 class="box-title">Musik latar</h3></div>
            <div class="box-body">
                <label class="tg-switch"><input type="checkbox" name="music" value="1" {{ $s['music'] ? 'checked' : '' }}><span></span> Autoplay musik</label>
                @if($s['audio'])
                    <audio preload="metadata" src="/thema/uploads/{{ $s['audio'] }}"></audio>
                    <label class="tg-switch"><input type="checkbox" name="remove_audio" value="1"><span></span> Hapus audio</label>
                @endif
                <label class="tg-file">
                    <input type="file" name="music_file" accept="audio/*,video/*,.mp3,.ogg,.wav,.m4a,.aac,.flac,.opus,.mkv">
                    <i class="fa fa-music"></i><b>Pilih audio atau video</b><span data-name>Ketuk di sini. Belum ada file dipilih.</span>
                </label>
                <p class="text-muted small">Kalau pilih video, hanya suaranya yang diambil jadi musik latar.</p>
                <label>Volume: <output>{{ $s['volume'] }}</output>%</label>
                <input type="range" name="volume" min="0" max="100" value="{{ $s['volume'] }}">
            </div>
        </div>
    </div>
    <button type="submit" class="btn btn-primary tg-save"><i class="fa fa-save"></i> Simpan Thema</button>
    </fieldset>
</form>
@endsection

@section('footer-scripts')
    @parent
    <script>
        $('#tg-form input[type=range]').on('input', function () {
            this.style.setProperty('--p', (this.value - this.min) / (this.max - this.min) * 100 + '%');
            $(this).prev('label').find('output').text(this.value);
        }).trigger('input');
        function tgCrop() {
            var media = document.querySelector('#tg-crop>img,#tg-crop>video');
            var val = function (n) { return +$('#tg-form input[name=' + n + ']').val(); };
            if (media && window.tgPlace) window.tgPlace(media, val('media_x'), val('media_y'), val('media_zoom'));
        }
        $('#tg-form input[name^=media_]').on('input', tgCrop);
        $('#tg-form .tg-pad button').on('click', function () {
            var keys = this.hasAttribute('data-reset') ? ['media_x', 'media_y', 'media_zoom'] : [this.getAttribute('data-key')];
            var step = +this.getAttribute('data-step');
            keys.forEach(function (key) {
                var input = $('#tg-form input[name=' + key + ']');
                input.val(step ? +input.val() + step : (key === 'media_zoom' ? 100 : 0)).trigger('input');
            });
        });
        $(tgCrop);
        function tgClock(t) {
            if (!isFinite(t)) return '--:--';
            var m = Math.floor(t / 60), d = Math.floor(t % 60);
            return (m < 10 ? '0' : '') + m + ':' + (d < 10 ? '0' : '') + d;
        }
        function tgSignal(playing) { window.dispatchEvent(new CustomEvent('tg-preview', { detail: playing })); }
        function tgPlayer(audio) {
            var ui = $('<div class="tg-audio"><button type="button" aria-label="Putar"><i class="fa fa-play"></i></button>' +
                '<div class="tg-audio-main"><div class="tg-eq">' + new Array(19).join('<i></i>') + '</div>' +
                '<input type="range" min="0" max="1000" value="0" aria-label="Posisi lagu">' +
                '<div class="tg-time"><span>00:00</span><span>--:--</span></div></div></div>');
            var seek = ui.find('input')[0], time = ui.find('.tg-time span'), btn = ui.find('button');
            function draw() {
                var part = audio.duration && isFinite(audio.duration) ? audio.currentTime / audio.duration : 0;
                seek.value = part * 1000;
                seek.style.setProperty('--p', part * 100 + '%');
                time.eq(0).text(tgClock(audio.currentTime));
                time.eq(1).text(tgClock(audio.duration));
            }
            function state() {
                var on = !audio.paused;
                ui.toggleClass('is-playing', on);
                btn.attr('aria-label', on ? 'Jeda' : 'Putar').find('i').attr('class', 'fa fa-' + (on ? 'pause' : 'play'));
                tgSignal(on);
            }
            audio.controls = false;
            $(audio).before(ui);
            ui.append(audio);
            $(audio).on('loadedmetadata durationchange timeupdate', draw).on('play pause ended', state);
            btn.on('click', function () { if (audio.paused) audio.play(); else audio.pause(); });
            $(seek).on('input', function () {
                if (isFinite(audio.duration)) audio.currentTime = seek.value / 1000 * audio.duration;
                draw();
            });
            draw();
        }
        $('#tg-form audio').each(function () { tgPlayer(this); });
        function tgStop(box) { box.find('audio').each(function () { this.pause(); tgSignal(false); }); }
        $('#tg-form input[type=file]').on('change', function () {
            var f = this.files[0], tile = $(this).closest('.tg-file');
            tile.toggleClass('has-file', !!f);
            tile.find('[data-name]').text(f ? f.name + ' (' + (f.size / 1048576).toFixed(1) + ' MB)' : 'Ketuk di sini. Belum ada file dipilih.');
            var box = $(this).closest('.box-body');
            if (this.name === 'background') box = box.find('.tg-preview').first();
            else if (this.name === 'login_media') { if (!f) return; box = $('#tg-crop').show(); }
            else {
                tgStop(box.find('.tg-new'));
                box.find('.tg-new').remove();
                if (!f) return;
                box = $('<div class="tg-new"></div>').addClass(this.name === 'music_file' ? 'tg-new-audio' : 'tg-preview').insertBefore(tile);
            }
            if (!f) return;
            var audio = this.name === 'music_file';
            var isVideo = f.type.indexOf('video') === 0 || /\.(mp4|webm|mov|mkv|m4v|3gp)$/i.test(f.name);
            var el = document.createElement(audio ? 'audio' : (isVideo ? 'video' : 'img'));
            if (audio) {
                el.controls = true;
            } else if (isVideo) {
                el.muted = el.autoplay = el.loop = el.playsInline = true;
                el.setAttribute('muted', '');
                el.setAttribute('playsinline', '');
            }
            el.src = URL.createObjectURL(f);
            box.empty().append(el);
            if (this.name === 'login_media') tgCrop();
            if (audio) {
                tgPlayer(el);
                box.append('<p class="small">Pratinjau suara. Tekan Simpan Thema untuk memakainya.</p>');
            }
            else if (isVideo) { var p = el.play(); if (p) p.catch(function () {}); }
        });
        $('#tg-form').on('submit', function (e) {
            var max = Number(this.dataset.max), total = 0;
            $(this).find('input[type=file]').each(function () { if (this.files[0]) total += this.files[0].size; });
            if (max && total > max) {
                e.preventDefault();
                swal('File terlalu besar', 'Batas upload server ' + Math.round(max / 1048576) + ' MB.', 'error');
                return;
            }
            $(this).find('.tg-save').prop('disabled', true).html('<i class="fa fa-spinner fa-spin"></i> Memproses...');
        });
    </script>
@endsection
BLADE
}

write_css() {
cat > "$PANEL_DIR/public/thema/thema.css" <<'CSS'
/* ===== dasar ===== */
:root{
  --tg-a:#22d3ee;--tg-b:#a78bfa;--tg-bg1:#0b1026;--tg-bg2:#1b1147;--tg-dim:.45;--tg-blur:16px;
  --tg-text:#f5f7ff;--tg-muted:#fff;
  --tg-line:rgba(255,255,255,.78);--tg-soft:rgba(255,255,255,.2);
  --tg-glass:rgba(14,18,36,.52);--tg-solid:rgba(17,21,40,.96);--tg-field:rgba(6,9,22,.6);
  --tg-shadow:6px 6px 0 rgba(0,0,0,.55);--tg-shadow-sm:3px 3px 0 rgba(0,0,0,.5);
  --tg-grad:linear-gradient(135deg,color-mix(in srgb,var(--tg-a) 62%,#000),color-mix(in srgb,var(--tg-b) 62%,#000));
  --tg-sheen:linear-gradient(135deg,rgba(255,255,255,.14),rgba(255,255,255,.02) 45%,rgba(255,255,255,.07));
  color-scheme:dark;
}
html{background:var(--tg-bg1)!important}
body{background:transparent!important;color:var(--tg-text)!important}
::selection{background:var(--tg-a);color:#fff}
*{scrollbar-width:thin;scrollbar-color:var(--tg-a) transparent}
::-webkit-scrollbar{width:9px;height:9px}
::-webkit-scrollbar-thumb{background:var(--tg-grad);border-radius:9px}
::-webkit-scrollbar-track{background:transparent}
html.lenis,html.lenis body{height:auto}
.lenis.lenis-smooth{scroll-behavior:auto!important}

/* ===== wallpaper + grain ===== */
#tg-wall{position:fixed;inset:0;z-index:-2;overflow:hidden;pointer-events:none;background:linear-gradient(140deg,var(--tg-bg1),var(--tg-bg2))}
#tg-wall img,#tg-wall video{position:absolute;inset:0;width:100%;height:100%;object-fit:cover}
#tg-wall .tg-dim{position:absolute;inset:0;background:rgba(3,5,14,var(--tg-dim))}
.tg-blob{position:absolute;width:55vmax;height:55vmax;border-radius:42% 58% 63% 37%/45% 40% 60% 55%;background:var(--tg-a);filter:blur(90px);opacity:.45;animation:tg-liquid 22s ease-in-out infinite alternate;top:-18vmax;left:-12vmax}
.tg-blob:nth-child(2){background:var(--tg-b);top:auto;left:auto;right:-16vmax;bottom:-20vmax;animation-duration:28s}
.tg-blob:nth-child(3){width:32vmax;height:32vmax;top:35%;left:45%;opacity:.25;animation-duration:34s}
@keyframes tg-liquid{50%{border-radius:60% 40% 35% 65%/55% 62% 38% 45%}to{transform:translate(9vmax,7vmax) rotate(80deg) scale(1.12)}}
#tg-grain{position:fixed;inset:0;z-index:2147483000;pointer-events:none;opacity:.11;mix-blend-mode:overlay;
  background-image:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='180' height='180'%3E%3Cfilter id='n'%3E%3CfeTurbulence type='fractalNoise' baseFrequency='.85' numOctaves='3' stitchTiles='stitch'/%3E%3C/filter%3E%3Crect width='100%25' height='100%25' filter='url(%23n)'/%3E%3C/svg%3E")}

/* ===== form control (panel + admin) ===== */
body input:not([type=checkbox]):not([type=radio]):not([type=range]):not([type=submit]):not([type=button]),
body textarea,body select,body .form-control,body .input-group-addon{
  background:var(--tg-field)!important;color:var(--tg-text)!important;border:2px solid var(--tg-soft)!important;border-radius:12px!important;box-shadow:none;transition:border-color .2s,box-shadow .2s}
body input:not([type=checkbox]):not([type=radio]):not([type=range]):focus,body textarea:focus,body select:focus,body .form-control:focus{border-color:var(--tg-a)!important;box-shadow:3px 3px 0 var(--tg-b)!important;outline:none}
body input::placeholder,body textarea::placeholder{color:#d5dbee!important}
body .form-control[disabled],body .form-control[readonly]{opacity:.7}
body option,body optgroup{background:#141a31!important;color:var(--tg-text)!important}
body input:-webkit-autofill{-webkit-text-fill-color:var(--tg-text)!important;-webkit-box-shadow:0 0 0 40px #141a31 inset!important}
body input[type=checkbox],body input[type=radio],body input[type=range]{accent-color:var(--tg-a)}
body label{color:var(--tg-text)}
body a{color:#fff}
body a:hover,body a:focus{color:#fff;text-decoration:underline}
body .btn:hover,body .sidebar-menu a:hover,body .main-header a:hover,body .main-header a:focus,body .nav-tabs a:hover,body a.tg-tile:hover{text-decoration:none}
body :is(.text-green,.text-yellow,.text-red,.text-danger,label.control-label>span){text-shadow:0 1px 2px #000}
body .main-header .logo,body .main-footer,body .sidebar-menu>li>a,body .nav-tabs-custom>.nav-tabs>li>a{color:#fff!important}

/* ===== elemen yang ditandai pemindai (panel React) ===== */
[data-tg=card]{position:relative!important;background:transparent!important;border:2px solid var(--tg-line)!important;border-radius:18px!important;box-shadow:var(--tg-shadow)!important}
[data-tg=card]::before{content:"";position:absolute;inset:0;z-index:-1;border-radius:inherit;pointer-events:none;background:var(--tg-sheen),var(--tg-glass);-webkit-backdrop-filter:blur(var(--tg-blur)) saturate(170%);backdrop-filter:blur(var(--tg-blur)) saturate(170%)}
[data-tg=row]{background:var(--tg-sheen),var(--tg-glass)!important;border:2px solid var(--tg-soft)!important;border-radius:14px!important;box-shadow:var(--tg-shadow-sm)!important;transition:border-color .18s,translate .18s}
[data-tg=row]:hover{border-color:var(--tg-a)!important}
[data-tg=inner]{background:rgba(255,255,255,.07)!important;border-color:var(--tg-soft)!important;border-radius:12px!important}
[data-tg=solid]{background:var(--tg-sheen),var(--tg-solid)!important;border:2px solid var(--tg-line)!important;border-radius:16px!important;box-shadow:var(--tg-shadow)!important}
[data-tg=bar]{background:var(--tg-glass)!important;-webkit-backdrop-filter:blur(var(--tg-blur)) saturate(170%);backdrop-filter:blur(var(--tg-blur)) saturate(170%);border-bottom:2px solid var(--tg-soft)!important}
[data-tg=light]{background:var(--tg-sheen),var(--tg-solid)!important;border:2px solid var(--tg-line)!important;border-radius:14px!important;color:var(--tg-text)!important;box-shadow:var(--tg-shadow)!important}
[data-tg=light] :is(p,span,label,h1,h2,h3,h4,h5,li,td,th,div,button,a,small,strong){color:var(--tg-text)!important}
[data-tg=light] :is(button,a):hover{background:var(--tg-grad)!important;color:#fff!important}
[data-tg=light] :is(button,a):hover *{color:#fff!important}
[data-tg=btn],[data-tg=btn-accent]{border:2px solid var(--tg-line)!important;border-radius:12px!important;box-shadow:var(--tg-shadow-sm)!important;font-weight:700}
[data-tg=btn]:active,[data-tg=btn-accent]:active{translate:3px 3px;box-shadow:0 0 0 transparent!important}
[data-tg=btn-accent]{background:var(--tg-grad)!important;color:#fff!important}
[data-tg=btn-accent] *{color:#fff!important}
[data-tg-text=muted]{color:var(--tg-muted)!important}
[role=dialog] [data-tg=card]::before{-webkit-backdrop-filter:none;backdrop-filter:none;background:var(--tg-solid)}

/* ===== panel: navigasi, judul, switch ===== */
#app{position:relative;min-height:100vh}
#app:empty{margin:24px auto;max-width:1200px;min-height:70vh;border-radius:18px;background:
  linear-gradient(100deg,transparent 30%,rgba(255,255,255,.14) 50%,transparent 70%) 0 0/200% 100%,
  linear-gradient(var(--tg-glass),var(--tg-glass)) 0 0/100% 64px no-repeat,
  linear-gradient(var(--tg-glass),var(--tg-glass)) 0 80px/65% 220px no-repeat,
  linear-gradient(var(--tg-glass),var(--tg-glass)) 100% 80px/33% 220px no-repeat,
  linear-gradient(var(--tg-glass),var(--tg-glass)) 0 316px/100% 160px no-repeat;animation:tg-shimmer 1.4s linear infinite}
@keyframes tg-shimmer{to{background-position:-200% 0,0 0,0 80px,100% 80px,0 316px}}
#logo a{color:#fff!important;font-weight:800;letter-spacing:.02em}
#app a.active{box-shadow:none!important;color:#fff!important}
#app a[data-tg-on]{box-shadow:inset 0 -3px var(--tg-a)!important;color:#fff!important}
#app h1,#app h2,#app h3{color:var(--tg-text)}
#app input:checked+label[for]{background-color:var(--tg-a)!important;border-color:var(--tg-a)!important}
[role=tooltip]{background:var(--tg-solid)!important;border:2px solid var(--tg-soft)!important}

/* menu titik tiga file manager & dropdown lain */
[class*="DropdownButtonRow"]:hover{background:var(--tg-grad)!important;color:#fff!important}
[class*="DropdownButtonRow"]:hover *{color:#fff!important}

/* console, editor, grafik */
.xterm{padding:6px}
.xterm,.xterm-viewport{border-radius:12px}
#terminal{border-radius:12px}
body .CodeMirror,body .CodeMirror-gutters{background:rgba(8,11,24,.78)!important}
body .CodeMirror{border:2px solid var(--tg-line);border-radius:14px;box-shadow:var(--tg-shadow)}
body .CodeMirror-gutters{border-right:1px solid var(--tg-soft)!important}
body .CodeMirror-hints{background:var(--tg-solid)!important;border:2px solid var(--tg-line)}
body .ace_editor,body .ace_gutter{background:#0d1122!important;color:var(--tg-text)!important}
body .ace_editor{border:2px solid var(--tg-soft);border-radius:12px}
body .ace_active-line,body .ace_gutter-active-line{background:rgba(255,255,255,.06)!important}
body .ace_cursor{color:var(--tg-a)!important}
/* teks ace dibuat terang karena tema bawaannya "chrome" (terang) */
body .ace_editor .ace_text-layer span{color:#e6e9f7}
body .ace_editor .ace_comment{color:#8490b5!important}
body .ace_editor .ace_string{color:var(--tg-a)!important}
body .ace_editor :is(.ace_keyword,.ace_constant){color:var(--tg-b)!important}

/* dashboard server: bento */
[data-tg-bento]{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,420px),1fr));gap:20px}
[data-tg-bento]>a[data-tg-server]{margin:0!important;display:grid!important;border-color:var(--tg-line)!important;border-radius:20px!important;box-shadow:var(--tg-shadow)!important;-webkit-backdrop-filter:blur(var(--tg-blur));backdrop-filter:blur(var(--tg-blur));grid-template-columns:repeat(12,minmax(0,1fr));align-content:start;row-gap:14px;padding:20px!important;min-height:180px}
[data-tg-bento]>a[data-tg-wide]{grid-column:1/-1}
a[data-tg-server]>div:nth-child(-n+3){grid-column:1/-1!important;margin-left:0!important}
a[data-tg-server]>div:nth-child(2){display:none!important}
a[data-tg-server] :is(p,svg,div){color:#fff}
a[data-tg-server] p{opacity:1}
a[data-tg-server]>div:nth-child(3){display:flex!important}
a[data-tg-server]>div:nth-child(3)>div{display:block!important}
[data-tg-bento]>:not(a){grid-column:1/-1}

/* kartu server versi ringkas */
[data-tg-bento]{gap:14px}
[data-tg-bento]>a[data-tg-server]{min-height:0!important;padding:12px 14px!important;row-gap:8px;border-radius:16px!important}
a[data-tg-server] .icon{width:36px!important;height:36px!important;padding:0!important;margin-right:10px!important;font-size:14px}
a[data-tg-server]>div:first-child p{font-size:15px;line-height:1.3}
a[data-tg-server]>div:first-child p+p{font-size:11px}
a[data-tg-server]>div:nth-child(3) p{font-size:12px}
a[data-tg-server]>div:nth-child(3) svg+p{margin:0 0 0 8px!important}
a[data-tg-server]>div:nth-child(3) p+p,a[data-tg-server]>div:nth-child(3)>div>p{margin:4px 0 0}
a[data-tg-server]>div:nth-child(3) p+p{font-size:10px}

/* login */
html[data-tg-route=auth] #app{display:flex;flex-direction:column;justify-content:center}
html[data-tg-route=auth] #app form>div{position:relative;background:var(--tg-sheen),var(--tg-glass)!important;-webkit-backdrop-filter:blur(var(--tg-blur)) saturate(180%);backdrop-filter:blur(var(--tg-blur)) saturate(180%);border:2px solid var(--tg-line)!important;border-radius:28px!important;box-shadow:10px 10px 0 rgba(0,0,0,.55)!important;padding:2rem!important;margin:0 12px}
html[data-tg-route=auth] #app h2{font-weight:800;text-transform:uppercase;letter-spacing:.06em;text-shadow:3px 3px 0 rgba(0,0,0,.55)}
html[data-tg-route=auth] #app label{color:var(--tg-muted)!important;font-weight:700}
html[data-tg-route=auth] #app button[type=submit]{width:100%;padding:14px;background:var(--tg-grad)!important;color:#fff!important;border:2px solid #fff!important;border-radius:14px!important;box-shadow:var(--tg-shadow-sm);font-weight:800;text-transform:uppercase;letter-spacing:.1em}
html[data-tg-route=auth] #app button[type=submit] *{color:#fff!important}

/* spinner besar -> skeleton screen */
[data-tg-spin]{opacity:0!important}
*:has(>[data-tg-spin]){display:block!important;margin:16px 0!important}
*:has(>[data-tg-spin])::after{content:"";display:block;width:100%;min-width:260px;height:220px;margin-top:-48px;border-radius:18px;
  background:linear-gradient(100deg,transparent 30%,rgba(255,255,255,.16) 50%,transparent 70%) 0 0/200% 100%,
  linear-gradient(var(--tg-glass),var(--tg-glass)) 0 0/100% 56px no-repeat,
  linear-gradient(var(--tg-glass),var(--tg-glass)) 0 72px/62% 148px no-repeat,
  linear-gradient(var(--tg-glass),var(--tg-glass)) 100% 72px/36% 148px no-repeat;animation:tg-skel 1.3s linear infinite}
@keyframes tg-skel{to{background-position:-200% 0,0 0,0 72px,100% 72px}}

/* =====================================================================
   ADMIN (AdminLTE)
   ===================================================================== */
body.skin-blue,body.skin-blue .wrapper,body.skin-blue .content-wrapper,body.skin-blue .right-side{background:transparent!important}
body.skin-blue .main-header .logo,body.skin-blue .main-header .navbar,body.skin-blue .main-sidebar,body.skin-blue .left-side,body.skin-blue .main-footer{
  background:var(--tg-glass)!important;-webkit-backdrop-filter:blur(var(--tg-blur)) saturate(170%);backdrop-filter:blur(var(--tg-blur)) saturate(170%);color:var(--tg-muted)!important;box-shadow:none!important}
body.skin-blue .main-header .logo{font-weight:800;border-bottom:2px solid var(--tg-soft)}
body.skin-blue .main-header .navbar{border-bottom:2px solid var(--tg-soft)}
body.skin-blue .main-sidebar{border-right:2px solid var(--tg-soft)}
body.skin-blue .main-footer{border-top:2px solid var(--tg-soft)!important}
body.skin-blue .main-header .navbar .nav>li>a:hover,body.skin-blue .main-header .navbar .nav>li>a:focus,body.skin-blue .main-header .sidebar-toggle:hover,body.skin-blue .main-header .logo:hover,body.skin-blue .nav>li>a:active{background:rgba(255,255,255,.1)!important;color:#fff!important}
body.skin-blue .sidebar-menu>li.header{background:transparent!important;color:var(--tg-muted)!important;letter-spacing:.14em;font-weight:700}
body.skin-blue .sidebar-menu>li>a{margin:4px 8px;border:2px solid transparent!important;border-radius:12px;color:var(--tg-muted);transition:.18s}
body.skin-blue .sidebar-menu>li:hover>a{background:rgba(255,255,255,.1)!important;color:#fff!important}
body.skin-blue .sidebar-menu>li.active>a{background:var(--tg-grad)!important;color:#fff!important;border-color:#fff!important;box-shadow:var(--tg-shadow-sm);font-weight:800}
/* sidebar mengecil: menu melayang yang biasanya putih */
@media(min-width:768px){
  body.skin-blue.sidebar-mini.sidebar-collapse .sidebar-menu>li:hover>a>span:not(.pull-right-container),
  body.skin-blue.sidebar-mini.sidebar-collapse .sidebar-menu>li:hover>.treeview-menu{background:var(--tg-solid)!important;color:#fff!important;border:2px solid var(--tg-soft);border-radius:0 12px 12px 0}
}
body .content-header>h1,body .content-header>h1>small{color:var(--tg-text)!important}
body .content-header>h1{font-weight:800;text-shadow:2px 2px 0 rgba(0,0,0,.5)}
body .breadcrumb{background:var(--tg-glass)!important;border:2px solid var(--tg-soft);border-radius:999px}
body .breadcrumb>li+li:before{color:var(--tg-muted)}

/* kartu */
body :is(.box,.panel,.well,.nav-tabs-custom,.info-box,.small-box){position:relative;background:transparent!important;border:2px solid var(--tg-line)!important;border-radius:18px!important;box-shadow:var(--tg-shadow)!important;color:var(--tg-text)}
body :is(.box,.panel,.well,.nav-tabs-custom)::after{content:none}
body :is(.box,.panel,.well,.nav-tabs-custom)::before{content:""!important;display:block!important;position:absolute;inset:0;z-index:-1;border-radius:inherit;pointer-events:none;background:var(--tg-sheen),var(--tg-glass);-webkit-backdrop-filter:blur(var(--tg-blur)) saturate(170%);backdrop-filter:blur(var(--tg-blur)) saturate(170%)}
body .box{border-top:4px solid var(--tg-a)!important}
body .box.box-success{border-top-color:#34d399!important}
body .box.box-danger{border-top-color:#fb7185!important}
body .box.box-warning{border-top-color:#fbbf24!important}
body :is(.box-header,.box-body,.box-footer,.panel-heading,.panel-body,.panel-footer,.tab-content,.tab-pane){background:transparent!important;color:var(--tg-text)!important;border-color:var(--tg-soft)!important}
body :is(.box-title,.modal-title,h3,h4,h5){color:var(--tg-text)}
body .box-title{font-weight:800}
body :is(.text-muted,.text-gray,.help-block,.small,small){color:var(--tg-muted)!important}
body .overlay,body .box>.overlay{background:rgba(10,14,30,.7)!important;border-radius:18px}
body .callout{background:var(--tg-glass)!important;color:var(--tg-text)!important;border:2px solid var(--tg-soft)!important;border-left:6px solid var(--tg-a)!important;border-radius:14px}
body .callout :is(p,h4,a){color:var(--tg-text)!important}

/* tab (nodes, servers, eggs, settings) */
body .nav-tabs-custom>.nav-tabs{border:0!important;padding:8px;display:flex;flex-wrap:wrap;gap:8px}
body .nav-tabs-custom>.nav-tabs::before,body .nav-tabs-custom>.nav-tabs::after{display:none}
body .nav-tabs-custom>.nav-tabs>li{border:0!important;margin:0!important;float:none}
body .nav-tabs-custom>.nav-tabs>li>a,body .nav-tabs>li>a{background:transparent!important;border:2px solid transparent!important;border-radius:12px!important;color:var(--tg-muted)!important;margin:0}
body .nav-tabs-custom>.nav-tabs>li>a:hover{border-color:var(--tg-soft)!important;color:#fff!important}
body .nav-tabs-custom>.nav-tabs>li.active>a{background:var(--tg-grad)!important;color:#fff!important;border-color:#fff!important;font-weight:800}
body .nav-tabs-custom>.nav-tabs>li.tab-danger>a{color:#fda4af!important}
body .nav-tabs-custom>.nav-tabs>li.tab-danger.active>a{color:#fff!important}

/* tabel */
body .table,body .table>*>tr,body .table>*>tr>*{background:transparent!important;border-color:var(--tg-soft)!important;color:var(--tg-text)}
body .table>*>tr>th{text-transform:uppercase;font-size:11px;letter-spacing:.1em;color:var(--tg-muted)}
body .table-hover>tbody>tr:hover>*,body tr:hover+tr.server-description{background:rgba(255,255,255,.08)!important}
body .table>tbody>tr.success>td{background:rgba(52,211,153,.18)!important}
body .table>tbody>tr.warning>td{background:rgba(251,191,36,.18)!important}
body .table>tbody>tr.danger>td{background:rgba(251,113,133,.18)!important}
body .table-responsive{border:0}
body code,body pre,body kbd{background:var(--tg-field)!important;color:#fff!important;border:1px solid var(--tg-soft)!important;border-radius:8px}

/* tombol */
body .btn{border:2px solid var(--tg-line)!important;border-radius:12px!important;box-shadow:var(--tg-shadow-sm);font-weight:700;transition:translate .12s,box-shadow .12s,filter .2s;text-shadow:none}
body .btn:hover{filter:brightness(1.12)}
body .btn:active,body .btn.active{translate:2px 2px;box-shadow:1px 1px 0 rgba(0,0,0,.5)}
body .btn-default{background:rgba(255,255,255,.12)!important;color:var(--tg-text)!important}
body .btn-primary{background:var(--tg-grad)!important;color:#fff!important}
body .btn-success{background:#0f8a5f!important;color:#fff!important}
body .btn-danger{background:#d63054!important;color:#fff!important}
body .btn-warning{background:#a8650c!important;color:#fff!important}
body .btn-info{background:#0b76ad!important;color:#fff!important}
body .btn :is(small,.small){color:inherit!important}
body .btn[disabled]{opacity:.45}
body .input-group-btn .btn{box-shadow:none}

/* checkbox & radio bootstrap (bawaannya putih) */
body .checkbox label::before,body .radio label::before{background:var(--tg-field)!important;border:2px solid var(--tg-line)!important}
body .checkbox input:checked+label::before{background:var(--tg-a)!important}
body .checkbox input:checked+label::after{color:#fff!important}
body .radio label::after{background:var(--tg-a)!important}

/* dropdown, menu, popover, pagination */
body :is(.dropdown-menu,.popover,.autocomplete-suggestions,.list-group){background:var(--tg-solid)!important;border:2px solid var(--tg-line)!important;border-radius:14px!important;box-shadow:var(--tg-shadow)!important;color:var(--tg-text)!important}
body .dropdown-menu>li>a,body .dropdown-menu>li>label,body .autocomplete-suggestion{color:var(--tg-text)!important;background:transparent}
body .dropdown-menu>li>a:hover,body .dropdown-menu>li>a:focus,body .dropdown-menu>.active>a,body .autocomplete-selected{background:var(--tg-grad)!important;color:#fff!important}
body .box .box-tools .dropdown-menu>li>a,body .box .box-header .dropdown-menu>li>a{color:var(--tg-text)!important}
body .box .box-tools .dropdown-menu>li>a:hover,body .box .box-header .dropdown-menu>li>a:hover{color:#fff!important}
body .dropdown-menu .divider{background:var(--tg-soft)}
body .popover-title{background:transparent!important;border-color:var(--tg-soft)}
body .popover>.arrow{display:none}
body .list-group-item{background:transparent!important;border-color:var(--tg-soft);color:var(--tg-text)}
body .pagination>li>a,body .pagination>li>span{background:var(--tg-field)!important;border-color:var(--tg-soft)!important;color:var(--tg-text)!important}
body .pagination>.active>a,body .pagination>.active>span{background:var(--tg-grad)!important;color:#fff!important;font-weight:800}
body .tooltip-inner{background:var(--tg-solid)!important;border:2px solid var(--tg-soft);color:#fff}

/* select2 (menu pilihan di Nodes, Servers, Eggs, Mounts) */
body .select2-container--default .select2-selection,body .select2-selection{background:var(--tg-field)!important;border:2px solid var(--tg-soft)!important;border-radius:12px!important;min-height:36px;color:var(--tg-text)!important}
body .select2-container--open .select2-selection,body .select2-container--focus .select2-selection{border-color:var(--tg-a)!important}
body .select2-selection__rendered,body .select2-selection__placeholder{color:var(--tg-text)!important}
body .select2-dropdown{background:var(--tg-solid)!important;border:2px solid var(--tg-line)!important;border-radius:14px!important;overflow:hidden;box-shadow:var(--tg-shadow)}
body .select2-results__option{background:transparent!important;color:var(--tg-text)!important}
body .select2-results__option[aria-selected=true]{background:rgba(255,255,255,.14)!important}
body .select2-results__option--highlighted,body .select2-results__option--highlighted[aria-selected]{background:var(--tg-grad)!important;color:#fff!important}
body .select2-results__option--highlighted *{color:#fff!important}
body .select2-results__option .user-block :is(a,span){color:inherit}
body .select2-selection__choice{background:var(--tg-grad)!important;border:1px solid #fff!important;color:#fff!important;border-radius:8px!important;font-weight:700}
body .select2-selection__choice *{color:#fff!important}
body .select2-search__field{background:var(--tg-field)!important;color:var(--tg-text)!important}
body .select2-search--inline .select2-search__field{border:0!important;box-shadow:none!important;background:transparent!important}

/* modal & popup konfirmasi */
body .modal-content{background:var(--tg-sheen),var(--tg-solid)!important;border:2px solid var(--tg-line);border-radius:20px;box-shadow:10px 10px 0 rgba(0,0,0,.55);color:var(--tg-text)}
body :is(.modal-header,.modal-body,.modal-footer){background:transparent!important;border-color:var(--tg-soft)!important}
body .close{color:#fff;opacity:.8;text-shadow:none}
body .modal-backdrop.in{opacity:.65}
body .sweet-alert{background:var(--tg-solid)!important;border:2px solid var(--tg-line);border-radius:20px!important;box-shadow:10px 10px 0 rgba(0,0,0,.55)}
body .sweet-alert h2,body .sweet-alert p{color:var(--tg-text)!important}
body .sweet-alert :is(.sa-icon.sa-success::before,.sa-icon.sa-success::after,.sa-icon .sa-fix){background:transparent!important}
body .sweet-alert .sa-icon.sa-success .sa-placeholder{border-color:rgba(52,211,153,.35)}
body .sweet-alert button{border:2px solid #fff!important;border-radius:12px!important;box-shadow:var(--tg-shadow-sm)!important}
body .sweet-alert .sa-input-error,body .sweet-alert .sa-error-container{background:transparent!important}

/* alert, label, badge, info box, progress */
body .alert{border:2px solid var(--tg-line)!important;border-radius:14px!important;box-shadow:var(--tg-shadow-sm);font-weight:600}
body .alert-success{background:rgba(16,150,105,.85)!important}
body .alert-danger{background:rgba(200,45,85,.88)!important}
body .alert-warning{background:rgba(190,120,10,.88)!important}
body .alert-info{background:rgba(20,120,190,.85)!important}
body [data-notify=container]{z-index:2147482000!important}
body .label,body .badge{border:1px solid rgba(255,255,255,.6);border-radius:999px}
body .label-default{background:rgba(255,255,255,.18)!important;color:#fff!important}
body .info-box,body .small-box{background:var(--tg-sheen),var(--tg-glass)!important;overflow:hidden}
body .info-box-icon{background:var(--tg-grad)!important;color:#fff!important}
body .info-box.bg-red .info-box-icon{background:#fb7185!important}
body .info-box.bg-yellow .info-box-icon,body .info-box.bg-orange .info-box-icon{background:#fbbf24!important}
body .info-box.bg-green .info-box-icon{background:#34d399!important}
body .progress{background:var(--tg-field)!important;border-radius:9px}
body .progress-bar{background:var(--tg-grad)!important}
body .user-block :is(.username a,.description){color:var(--tg-text)}
body .has-success .form-control{border-color:#34d399!important}
body .has-error .form-control{border-color:#fb7185!important}
body td .fa-spin.fa-refresh,body code .fa-spin.fa-refresh{width:90px;height:12px;border-radius:8px;animation:tg-line 1.1s linear infinite;background:linear-gradient(100deg,var(--tg-soft) 30%,rgba(255,255,255,.5) 50%,var(--tg-soft) 70%) 0 0/200% 100%}
body td .fa-spin.fa-refresh::before,body code .fa-spin.fa-refresh::before{content:""}
@keyframes tg-line{to{background-position:-200% 0}}

/* skeleton saat pindah halaman admin */
body.tg-loading .content>*{display:none}
body.tg-loading .content::after{content:"";display:block;height:70vh;border-radius:18px;
  background:linear-gradient(100deg,transparent 30%,rgba(255,255,255,.14) 50%,transparent 70%) 0 0/200% 100%,
  linear-gradient(var(--tg-glass),var(--tg-glass)) 0 0/100% 90px no-repeat,
  linear-gradient(var(--tg-glass),var(--tg-glass)) 0 106px/65% 300px no-repeat,
  linear-gradient(var(--tg-glass),var(--tg-glass)) 100% 106px/33% 300px no-repeat;animation:tg-adm 1.3s linear infinite}
@keyframes tg-adm{to{background-position:-200% 0,0 0,0 106px,100% 106px}}

/* bento overview + halaman Thema */
.tg-bento{clear:both;padding-top:20px}
.tg-bento,.tg-grid{display:grid;gap:20px;grid-template-columns:repeat(4,minmax(0,1fr));margin-bottom:24px}
.tg-grid{grid-template-columns:repeat(3,minmax(0,1fr));align-items:stretch}
.tg-grid>.box{margin:0}
.tg-span2{grid-column:span 2}.tg-span3{grid-column:1/-1}.tg-wide{grid-column:span 2}
body a.tg-tile{display:flex;flex-direction:column;gap:6px;padding:22px;min-height:132px;border:2px solid var(--tg-line);border-radius:20px;background:var(--tg-sheen),var(--tg-glass);-webkit-backdrop-filter:blur(var(--tg-blur));backdrop-filter:blur(var(--tg-blur));box-shadow:var(--tg-shadow);color:var(--tg-text)}
.tg-tile i{font-size:22px;color:var(--tg-a)}.tg-tile b{font-size:34px;line-height:1}.tg-tile span{color:var(--tg-muted)}
body a.tg-tile.tg-wide:first-child{background:var(--tg-grad);color:#fff}
a.tg-tile.tg-wide:first-child :is(i,span){color:#fff}
@media(max-width:991px){.tg-bento{grid-template-columns:repeat(2,minmax(0,1fr))}.tg-grid{grid-template-columns:minmax(0,1fr)}.tg-grid>*{grid-column:1/-1!important}}
#tg-form fieldset{border:0;margin:0;padding:0;min-width:0}
.tg-swatches{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:14px}
.tg-swatches::before,.tg-swatches::after{display:none!important}
.tg-swatch{cursor:pointer;text-align:center;margin:0}
.tg-swatch input{position:absolute;opacity:0}
.tg-swatch span{display:block;height:74px;border-radius:16px;border:2px solid var(--tg-soft);background:radial-gradient(circle at 25% 30%,var(--s1),transparent 55%),radial-gradient(circle at 80% 75%,var(--s2),transparent 55%),linear-gradient(135deg,var(--s3),var(--s4));transition:.2s}
.tg-swatch input:checked+span{border-color:#fff;box-shadow:5px 5px 0 var(--s1);translate:-2px -2px}
.tg-swatch input:focus-visible+span{outline:3px solid #fff}
.tg-switch{display:flex;align-items:center;gap:10px;cursor:pointer;margin:6px 0 12px}
.tg-switch input{position:absolute;opacity:0}
.tg-switch span{flex:none;width:50px;height:28px;border-radius:99px;border:2px solid var(--tg-line);background:var(--tg-field);position:relative;transition:.25s}
.tg-switch span::after{content:"";position:absolute;width:18px;height:18px;top:3px;left:3px;border-radius:50%;background:#fff;transition:.25s cubic-bezier(.3,1.6,.6,1)}
.tg-switch input:checked+span{background:var(--tg-grad)}
.tg-switch input:checked+span::after{left:25px}
.tg-switch input:disabled+span{opacity:.45}
.tg-preview{aspect-ratio:16/9;border-radius:14px;border:2px dashed var(--tg-soft);overflow:hidden;display:flex;align-items:center;justify-content:center;margin-bottom:12px;color:var(--tg-muted)}
.tg-preview :is(img,video){width:100%;height:100%;object-fit:cover}
.tg-new-audio{margin-bottom:10px}
.tg-audio{display:flex;align-items:center;gap:14px;margin:0 0 12px;padding:14px;border:2px solid var(--tg-line);border-radius:18px;background:var(--tg-sheen),var(--tg-field);box-shadow:var(--tg-shadow-sm)}
.tg-audio audio{display:none}
.tg-audio button{flex:none;width:52px;height:52px;border-radius:16px;border:2px solid #fff;background:var(--tg-grad);color:#fff;font-size:18px;box-shadow:var(--tg-shadow-sm)}
.tg-audio button:active{translate:2px 2px;box-shadow:1px 1px 0 rgba(0,0,0,.5)}
.tg-audio-main{flex:1;min-width:0}
.tg-audio-main input[type=range]{height:30px!important;margin:0!important}
.tg-eq{display:flex;align-items:flex-end;gap:3px;height:22px;overflow:hidden}
.tg-eq i{flex:1;height:30%;border-radius:3px;background:linear-gradient(0deg,var(--tg-a),var(--tg-b))}
.tg-eq i:nth-child(3n){height:60%}.tg-eq i:nth-child(4n){height:85%}.tg-eq i:nth-child(5n){height:45%}
.tg-audio.is-playing .tg-eq i{animation:tg-eq .5s ease-in-out infinite alternate}
.tg-audio.is-playing .tg-eq i:nth-child(2n){animation-delay:-.25s}.tg-audio.is-playing .tg-eq i:nth-child(3n){animation-duration:.7s}
@keyframes tg-eq{to{height:100%}}
.tg-time{display:flex;justify-content:space-between;font-size:11px;font-variant-numeric:tabular-nums}
.tg-save{padding:12px 28px;margin-bottom:56px}

/* tombol musik */
#tg-player{position:fixed;left:14px;bottom:14px;z-index:2147482500;width:40px;height:40px;border-radius:50%;border:2px solid #fff;background:var(--tg-grad);color:#fff;box-shadow:var(--tg-shadow-sm);font-size:20px;cursor:pointer}
#tg-player.is-waiting{animation:tg-pulse 1.2s ease-in-out infinite alternate}
@keyframes tg-pulse{to{scale:1.14}}

/* ===== kotak pencarian & tombol Create New ===== */
body .box-header .box-tools form .input-group{display:flex;align-items:stretch;gap:8px;width:100%}
body .box-header .box-tools form .input-group>.form-control{flex:1 1 auto;width:auto;min-width:0;height:40px;float:none}
body .box-header .box-tools form .input-group-btn{display:flex;gap:8px;width:auto}
body .box-header .box-tools .btn{height:40px;min-width:44px;margin:0!important;border-radius:12px!important;color:#fff!important}
body .box-header .box-tools .input-group-btn a{display:flex}
@media(min-width:768px){
  body .box-header{min-height:52px}
  body .box-header>.box-tools{top:8px}
  body .box-header .box-tools .btn,body .box-header .box-tools form .input-group>.form-control{height:34px}
}
@media(max-width:767px){
  body .box-header>.box-tools,body .box-header>.box-tools.search01{position:static!important;width:100%!important;float:none;padding:12px 0 4px!important}
  body .box-header>.box-title{display:block}
  body .box-header>.box-tools{display:flex;flex-direction:column;align-items:stretch;gap:12px}
  body .box-header>.box-tools>.btn,body .box-header>.box-tools>a>.btn{width:100%;margin:0!important}

  /* tabel daftar jadi kartu supaya tidak perlu geser ke samping */
  body .content table.tg-cards,body .content table.tg-cards>tbody,body .content table.tg-cards>thead{display:block;width:100%}
  body .content table.tg-cards tr{display:block}
  body .content table.tg-cards tr.tg-head{display:none}
  body .content table.tg-cards tr:not(.tg-head){margin:10px;padding:6px 14px;border:2px solid var(--tg-soft)!important;border-radius:16px;background:var(--tg-field)!important;box-shadow:var(--tg-shadow-sm)}
  body .content table.tg-cards tr>td{display:flex;justify-content:space-between;align-items:center;gap:12px;width:auto!important;padding:8px 0!important;border:0!important;text-align:right;word-break:break-word}
  body .content table.tg-cards tr>td+td{border-top:1px solid var(--tg-soft)!important}
  body .content table.tg-cards tr>td[data-label]::before{content:attr(data-label);font-size:10px;font-weight:700;letter-spacing:.1em;text-transform:uppercase;text-align:left;flex:none;max-width:40%}
  body .content table.tg-cards code{word-break:break-all;white-space:normal}

  /* teks panjang turun ke baris baru, kartu tidak boleh melebar keluar layar */
  body .content .box-body.table-responsive>table.tg-cards{margin:0;min-width:0;max-width:100%}
  body .content .table-responsive>table.tg-cards tr>td{float:none!important;white-space:normal!important;min-width:0;max-width:100%;overflow-wrap:anywhere}
  body .content table.tg-cards tr>td>*{min-width:0;max-width:100%}
  body .content table.tg-cards tr>td.tg-long{flex-direction:column;align-items:flex-start;gap:4px;text-align:left}
  body .content table.tg-cards tr>td.tg-long::before{max-width:100%}
}

/* header HP dibuat pekat supaya isi halaman tidak tembus saat digeser */
@media(max-width:991px){
  body.skin-blue .main-header,body.skin-blue .main-header .logo,body.skin-blue .main-header .logo:hover,body.skin-blue .main-header .navbar{background:#0c0f20!important}
}
@media(min-width:768px){
  body .box-header>.box-tools{display:flex;align-items:center;gap:8px}
}

/* ===== pilih file ===== */
.tg-file{position:relative;display:flex;flex-direction:column;align-items:center;gap:6px;padding:22px 16px;margin:0 0 10px;text-align:center;cursor:pointer;border:2px dashed var(--tg-line);border-radius:18px;background:var(--tg-field);box-shadow:var(--tg-shadow-sm);transition:border-color .2s,translate .12s}
.tg-file:hover,.tg-file:focus-within{border-color:var(--tg-a)}
.tg-file:active{translate:2px 2px}
body .tg-file input[type=file]{position:absolute;inset:0;width:100%;height:100%;opacity:0;cursor:pointer}
.tg-file i{display:grid;place-items:center;width:52px;height:52px;border-radius:16px;border:2px solid #fff;background:var(--tg-grad);font-size:22px;box-shadow:var(--tg-shadow-sm)}
.tg-file b{font-size:15px}
.tg-file span{font-size:12px;font-weight:400;word-break:break-all}
.tg-file.has-file{border-style:solid;border-color:var(--tg-a)}

/* ===== slider ===== */
body output{display:inline-block;padding:0 8px;margin-left:4px;color:#fff;font-weight:800;line-height:22px;border:1px solid var(--tg-soft);border-radius:8px;background:var(--tg-field)}
body input[type=range]{-webkit-appearance:none;appearance:none;width:100%;height:36px;margin:0 0 12px;padding:0;background:transparent;touch-action:pan-y;cursor:pointer}
body input[type=range]::-webkit-slider-runnable-track{height:12px;border-radius:99px;border:2px solid var(--tg-line);background:linear-gradient(90deg,var(--tg-a),var(--tg-b)) 0 0/var(--p,50%) 100% no-repeat,#0b0f22}
body input[type=range]::-webkit-slider-thumb{-webkit-appearance:none;width:28px;height:28px;margin-top:-10px;border-radius:50%;background:#fff;border:4px solid var(--tg-a);box-shadow:2px 2px 0 rgba(0,0,0,.6)}
body input[type=range]::-moz-range-track{height:8px;border-radius:99px;background:#0b0f22;border:2px solid var(--tg-line)}
body input[type=range]::-moz-range-progress{height:8px;border-radius:99px;background:var(--tg-a)}
body input[type=range]::-moz-range-thumb{width:22px;height:22px;border-radius:50%;background:#fff;border:4px solid var(--tg-a)}

/* ===== login bento ===== */
html[data-tg-route=auth] #app form>div{display:grid!important;grid-template-columns:minmax(0,1fr);gap:14px;padding:0!important;background:transparent!important;border:0!important;box-shadow:none!important;-webkit-backdrop-filter:none;backdrop-filter:none}
html[data-tg-route=auth] #app form>div>div,.tg-login-bento>div{margin:0!important;border:2px solid var(--tg-line);border-radius:24px;background:var(--tg-sheen),var(--tg-glass);box-shadow:var(--tg-shadow)}
html[data-tg-route=auth] #app form>div>div{position:relative;padding:22px!important;background:transparent!important}
/* blur dipasang di lapisan belakang: kalau di kotaknya langsung, badge reCAPTCHA melebarkan halaman */
html[data-tg-route=auth] #app form>div>div::before{content:"";position:absolute;inset:0;z-index:-1;border-radius:inherit;pointer-events:none;background:var(--tg-sheen),var(--tg-glass);-webkit-backdrop-filter:blur(var(--tg-blur)) saturate(170%);backdrop-filter:blur(var(--tg-blur)) saturate(170%)}
html[data-tg-route=auth] #app form>div>div:first-child{display:flex;align-items:center;justify-content:center;align-self:stretch!important}
.tg-login-bento{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:14px;margin:14px 4px 0;padding:0 8px}
.tg-login-bento>div{padding:16px;text-align:left;color:#fff;min-width:0}
.tg-login-bento>div:last-child{grid-column:1/-1;display:flex;align-items:center;justify-content:space-between;gap:10px}
.tg-login-bento small{display:block;font-size:10px;letter-spacing:.14em;text-transform:uppercase}
.tg-login-bento b{display:block;font-size:22px;line-height:1.3}
.tg-dot{flex:none;width:12px;height:12px;border-radius:50%;background:var(--tg-a);box-shadow:0 0 14px var(--tg-a);animation:tg-pulse 1.2s ease-in-out infinite alternate}
html[data-tg-route=auth],html[data-tg-route=auth] body{overflow-x:hidden;max-width:100%}
html[data-tg-route=auth] #app{padding:16px 0}
@media(max-width:767px){
  html[data-tg-route=auth] #app{width:100%;min-height:100vh;min-height:100dvh;justify-content:flex-start;padding:10px}
  html[data-tg-route=auth] #app :is(div,section):has(form){display:flex!important;flex-direction:column;justify-content:center;flex:1 0 auto;width:100%!important;max-width:none!important;margin:0!important;padding:0!important}
  html[data-tg-route=auth] #app form{display:flex;flex-direction:column;flex:0 0 auto;width:100%;margin:0}
  html[data-tg-route=auth] #app form>div{grid-template-rows:auto;gap:10px;margin:0!important;width:100%}

  html[data-tg-route=auth] #app form>div>div{padding:12px!important;width:100%;min-width:0}
  html[data-tg-route=auth] #app form>div>div:first-child{padding:6px!important}
  html[data-tg-route=auth] #app .tg-login-media{width:100%;height:auto;aspect-ratio:16/9;max-height:none;min-height:0}
  html[data-tg-route=auth] #app form>div>div:last-child>div{margin-top:8px!important}
  html[data-tg-route=auth] #app form>div>div:last-child>div:first-of-type{margin-top:0!important}
  html[data-tg-route=auth] #app form input{height:42px}
  html[data-tg-route=auth] #app button[type=submit]{min-height:44px;padding:9px}
  html[data-tg-route=auth] #app h2{font-size:clamp(15px,4.5vw,24px);letter-spacing:.03em;line-height:1.25;margin:0 0 8px;padding:0}
  .tg-login-bento{gap:10px;margin:10px 0 0;padding:0}
  .tg-login-bento>div{padding:6px 14px;border-radius:16px}
  .tg-login-bento b{font-size:16px}
  .tg-recaptcha-note{margin-top:8px;padding:0 48px;font-size:10px}
  html[data-tg-route=auth] #app p:last-child{margin:6px 0 0;font-size:11px}
}
.tg-login-bento [data-jam]{font-variant-numeric:tabular-nums}
/* maskot bawaan dibuang; kotaknya hanya muncul kalau ada video icon */
html[data-tg-route=auth] #app form>div>div:first-child>img{display:none!important}
html[data-tg-route=auth] #app form>div:not([data-tg-media])>div:first-child{display:none!important}
html[data-tg-route=auth] #app form>div>div:first-child{padding:8px!important}
.tg-login-media{display:block;position:relative;overflow:hidden;width:100%;aspect-ratio:16/9;border-radius:18px;background:#080a16;isolation:isolate}
.tg-login-media>img,.tg-login-media>video{position:absolute;left:50%;top:50%;width:100%;height:100%;max-width:none!important;max-height:none!important;transform:translate(-50%,-50%);object-fit:cover}
.tg-pad{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:8px;max-width:320px;margin:12px auto}
.tg-pad .btn{min-height:42px}

/* tombol: LOGIN -> PROSES -> BERHASIL LOGIN */
html[data-tg-route=auth] #app button[type=submit]{position:relative;min-height:54px}
@media(max-width:767px){html[data-tg-route=auth] #app button[type=submit]{min-height:46px}}
html[data-tg-route=auth] #app button[type=submit]:disabled{opacity:1}
html[data-tg-route=auth] #app button[type=submit][data-tg-state] span{color:transparent!important}
html[data-tg-route=auth] #app button[type=submit][data-tg-state]::after{position:absolute;inset:0;display:flex;align-items:center;justify-content:center}
html[data-tg-route=auth] #app button[type=submit][data-tg-state=loading]::after{content:"PROSES..."}
html[data-tg-route=auth] #app button[type=submit][data-tg-state=success]{background:#0f8a5f!important;animation:tg-pop .45s cubic-bezier(.3,1.7,.5,1)}
html[data-tg-route=auth] #app button[type=submit][data-tg-state=success]::after{content:"\2713  BERHASIL LOGIN"}
html[data-tg-route=auth] #app button[type=submit][data-tg-state]>div{justify-content:flex-start;padding-left:22px}
html[data-tg-route=auth] #app button[type=submit][data-tg-state=success]>div{display:none}
@keyframes tg-pop{50%{scale:1.05}}

html[data-tg-route=auth] #app button.tg-eye{position:absolute;right:6px;z-index:2;display:grid;place-items:center;width:36px;height:34px;padding:0;margin:0;color:#fff!important;cursor:pointer;background:rgba(255,255,255,.12)!important;border:1px solid var(--tg-soft)!important;border-radius:10px!important;box-shadow:none!important}
html[data-tg-route=auth] #app button.tg-eye[aria-pressed=true]{background:var(--tg-grad)!important}

/* badge reCAPTCHA diganti teks keterangan (syarat dari Google) */
html.tg-captcha-note .grecaptcha-badge{visibility:hidden!important}
.tg-recaptcha-note{max-width:460px;margin:12px auto 0;padding:0 16px;font-size:11px;line-height:1.6;text-align:center;color:#fff}
.tg-recaptcha-note a{text-decoration:underline}

@media(min-width:768px){
  html[data-tg-route=auth] #app form>div{width:100%;max-width:520px;margin:0 auto!important}
  .tg-login-bento{max-width:520px}
  .tg-login-bento{grid-template-columns:repeat(4,minmax(0,1fr));margin-left:auto;margin-right:auto;padding:0}
  .tg-login-bento>div:last-child{grid-column:span 2}
}

/* ===== HP / layar sentuh: efek berat dimatikan supaya geser tidak lag ===== */
@media(pointer:coarse){
  :root{--tg-glass:rgba(14,18,36,.7)}
  *,*::before,*::after{-webkit-backdrop-filter:none!important;backdrop-filter:none!important}
  #tg-grain{mix-blend-mode:normal;opacity:.045}
  body.skin-blue .main-header .logo,body.skin-blue .main-header .navbar,body.skin-blue .main-sidebar{background:rgba(12,15,32,.97)!important}
  .tg-blob{animation:none}
}

/* ===== jarak antar button di admin ===== */
body.skin-blue .content .btn:not(.btn-block),body.skin-blue .modal-footer .btn{margin:3px}
body.skin-blue .content .btn-group,body.skin-blue .content .btn-group-vertical{display:inline-flex;flex-wrap:wrap;gap:10px}
body.skin-blue .content .btn-group-vertical{flex-direction:column}
body.skin-blue .content :is(.btn-group,.btn-group-vertical)>.btn{float:none;margin:0!important;border-radius:12px!important}
body.skin-blue .content [data-toggle=buttons]>.btn.active{translate:none}
body.skin-blue .content [data-toggle=buttons]>.btn:not(.active){background:rgba(255,255,255,.12)!important}
body.skin-blue .content .input-group-btn .btn{margin:0}

@media(prefers-reduced-motion:reduce){*,*::before,*::after{animation:none!important;transition:none!important}}
CSS
}

write_js() {
cat > "$PANEL_DIR/public/thema/thema.js" <<'JS'
(function () {
  'use strict';
  var cfg = window.TG || {};
  var doc = document.documentElement;
  var isAdmin = document.body.classList.contains('skin-blue');
  var calm = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  var store = {
    get: function (k) { try { return localStorage.getItem(k); } catch (e) { return null; } },
    set: function (k, v) { try { localStorage.setItem(k, v); } catch (e) {} }
  };

  /* ---------- pemindai warna: semua permukaan jadi glass, tidak ada yang putih ---------- */
  var SKIP = '.tg-eye,.tg-login-bento,.tg-recaptcha-note,.tg-login-media,.xterm,.CodeMirror,.ace_editor,svg,#tg-wall,#tg-grain,#tg-player,.sweet-alert,.tg-grid,.tg-bento';
  var seen = new WeakMap();

  function rgb(v) {
    var m = v && v.match(/[\d.]+/g);
    return m ? { r: +m[0], g: +m[1], b: +m[2], a: m.length > 3 ? +m[3] : 1 } : null;
  }

  function paint(el) {
    var tag = el.tagName;
    if (!tag || /^(INPUT|SELECT|TEXTAREA|OPTION|IMG|VIDEO|CANVAS|SCRIPT|STYLE|BR|I|PATH|TEMPLATE)$/i.test(tag)) return;
    if (el.closest(SKIP)) return;
    var cls = el.getAttribute('class') || '';
    if (seen.get(el) === cls) return;

    if (el.hasAttribute('data-tg') || el.hasAttribute('data-tg-text')) {
      var t = el.style.transition;
      el.style.transition = 'none';
      el.removeAttribute('data-tg');
      el.removeAttribute('data-tg-text');
      void el.offsetWidth;
      el.style.transition = t;
    }
    seen.set(el, cls);

    var cs = getComputedStyle(el), w = el.offsetWidth, h = el.offsetHeight;

    if (w >= 56 && w <= 72 && h === w && cs.borderTopWidth === '6px' && cs.borderTopLeftRadius === '50%') {
      el.setAttribute('data-tg-spin', '');
      return;
    }

    var bg = rgb(cs.backgroundColor);
    if (bg && bg.a >= 0.5) {
      var max = Math.max(bg.r, bg.g, bg.b), min = Math.min(bg.r, bg.g, bg.b);
      var light = min >= 225;
      var neutral = max <= 130 && bg.b >= bg.r && bg.b - bg.r <= 45;
      var fixed = cs.position === 'fixed' || cs.position === 'absolute';
      var overlay = cs.position === 'fixed' && w >= innerWidth * 0.95 && h >= innerHeight * 0.9;
      var kind = null;

      if (overlay) {
        kind = null;
      } else if (!isAdmin && (tag === 'BUTTON' || tag === 'A') && h >= 24 && h <= 70 && !el.closest('[data-tg=light]')) {
        if (bg.b >= 170 && bg.r <= 110 && bg.g <= 180) kind = 'btn-accent';
        else if (!light) kind = 'btn';
        else kind = 'light';
      } else if (light && w >= 40 && h >= 20) {
        kind = 'light';
      } else if (neutral && !isAdmin && w >= 40 && h >= 26) {
        if (w >= innerWidth - 2 && h < 160) kind = 'bar';
        else if (fixed || /(auto|scroll)/.test(cs.overflowY)) kind = 'solid';
        else if (el.parentElement && el.parentElement.closest('[data-tg=card],[data-tg=solid],[data-tg=row]')) kind = 'inner';
        else kind = h < 110 ? 'row' : 'card';
      }
      if (kind) el.setAttribute('data-tg', kind);
      if (kind === 'btn-accent' || kind === 'light') return;
    }

    if (!isAdmin) {
      var fg = rgb(cs.color);
      var grayish = fg && Math.max(fg.r, fg.g, fg.b) < 236 && fg.b - fg.r <= 60 && Math.max(fg.r, fg.g, fg.b) - Math.min(fg.r, fg.g, fg.b) <= 60;
      if (grayish && !el.closest('[data-tg=btn-accent],button[type=submit]')) {
        for (var n = el.firstChild; n; n = n.nextSibling) {
          if (n.nodeType === 3 && n.textContent.trim()) { el.setAttribute('data-tg-text', 'muted'); break; }
        }
      }
    }
  }

  /* ---------- animasi (GSAP + Motion) ---------- */
  var entered = new WeakSet();
  function enter(list) {
    var items = list.filter(function (el) { return !entered.has(el) && !el.closest('.modal,[role=dialog]'); }).slice(0, 24);
    items.forEach(function (el) { entered.add(el); });
    if (!items.length || calm || !window.gsap || document.hidden) return;
    window.gsap.from(items, { y: 22, opacity: 0, duration: 0.55, ease: 'power3.out', stagger: 0.045, clearProps: 'transform,translate,rotate,scale,opacity' });
  }

  function interactions() {
    var M = window.Motion;
    if (calm || !M || !M.hover || !M.press) return;
    var bound = new WeakSet();
    return function () {
      document.querySelectorAll('a[data-tg-server],.tg-tile,.info-box,.tg-swatch,#tg-player').forEach(function (el) {
        if (bound.has(el)) return;
        bound.add(el);
        M.hover(el, function () {
          M.animate(el, { y: -4 }, { type: 'spring', stiffness: 380, damping: 22 });
          return function () { M.animate(el, { y: 0 }, { type: 'spring', stiffness: 380, damping: 26 }); };
        });
        M.press(el, function () {
          M.animate(el, { scale: 0.97 }, { duration: 0.1 });
          return function () { M.animate(el, { scale: 1 }, { type: 'spring', stiffness: 500, damping: 18 }); };
        });
      });
    };
  }

  /* ---------- pemindaian bertahap ---------- */
  var queue = new Set(), pending = false, bindHover;
  function loginBento() {
    if (location.pathname.indexOf('/auth') !== 0) return;
    var form = document.querySelector('#app form');
    if (!form || form.parentElement.querySelector('.tg-login-bento')) return;
    var box = document.createElement('div');
    box.className = 'tg-login-bento';
    box.innerHTML = '<div><small>Jam</small><b data-jam></b></div><div><small>Hari ini</small><b data-tgl></b></div>' +
      '<div><span><small>Selamat datang</small><b data-sapa></b></span><i class="tg-dot"></i></div>';
    form.parentElement.insertBefore(box, form.nextSibling);
    var tick = function () {
      if (!box.isConnected) return clearInterval(timer);
      var d = new Date(), h = d.getHours();
      var two = function (n) { return (n < 10 ? '0' : '') + n; };
      box.querySelector('[data-jam]').textContent = [d.getHours(), d.getMinutes(), d.getSeconds()].map(two).join(':');
      box.querySelector('[data-tgl]').textContent = [two(d.getDate()), two(d.getMonth() + 1), d.getFullYear()].join('-');
      box.querySelector('[data-sapa]').textContent = 'Selamat ' + (h < 11 ? 'pagi' : h < 15 ? 'siang' : h < 18 ? 'sore' : 'malam');
    };
    var timer = setInterval(tick, 1000);
    tick();
    enter(Array.from(form.querySelectorAll(':scope>div>div')).concat(Array.from(box.children)));
  }
  function bento() {
    if (location.pathname !== '/') return;
    document.querySelectorAll('#app a[href^="/server/"]').forEach(function (a) {
      if (!a.querySelector('.status-bar')) return;
      a.setAttribute('data-tg-server', '');
      a.parentElement.setAttribute('data-tg-bento', '');
    });
    var cards = document.querySelectorAll('#app a[data-tg-server]');
    cards.forEach(function (a, i) { a.toggleAttribute('data-tg-wide', i === 0 && cards.length % 2 === 1); });
  }
  /* posisi & ukuran media di bingkai 16:9; semua dalam persen jadi sama di HP maupun PC */
  function place(media, x, y, zoom) {
    function apply() {
      var w = media.videoWidth || media.naturalWidth, h = media.videoHeight || media.naturalHeight;
      if (!w || !h) return;
      var r = (w / h) / (16 / 9), z = zoom / 100;
      media.style.width = (r >= 1 ? r : 1) * z * 100 + '%';
      media.style.height = (r >= 1 ? 1 : 1 / r) * z * 100 + '%';
      media.style.left = 50 + x / 2 + '%';
      media.style.top = 50 + y / 2 + '%';
    }
    media.onload = media.onloadedmetadata = apply;
    apply();
  }
  window.tgPlace = place;

  function loginExtras() {
    var onAuth = location.pathname.indexOf('/auth') === 0;
    var recaptcha = window.SiteConfiguration && window.SiteConfiguration.recaptcha;
    var form = onAuth && document.querySelector('#app form');
    doc.classList.toggle('tg-captcha-note', !!(form && recaptcha && recaptcha.enabled && form.parentElement.querySelector('.tg-recaptcha-note')));
    if (!form) return;

    var wrap = form.parentElement;
    if (recaptcha && recaptcha.enabled && !wrap.querySelector('.tg-recaptcha-note')) {
      var note = document.createElement('p');
      note.className = 'tg-recaptcha-note';
      note.innerHTML = 'Dilindungi reCAPTCHA. Berlaku <a href="https://policies.google.com/privacy" target="_blank" rel="noopener">Kebijakan Privasi</a>' +
        ' dan <a href="https://policies.google.com/terms" target="_blank" rel="noopener">Persyaratan Layanan</a> Google.';
      var after = wrap.querySelector('.tg-login-bento') || form;
      wrap.insertBefore(note, after.nextSibling);
      doc.classList.add('tg-captcha-note');
    }

    if (location.pathname.replace(/\/+$/, '') === '/auth/login') {
      var title = wrap.querySelector('h2');
      if (title) {
        if (cfg.loginTitle && title.textContent !== cfg.loginTitle) title.textContent = cfg.loginTitle;
        title.style.display = cfg.showTitle === false ? 'none' : '';
      }
    }

    var card = form.firstElementChild;
    if (cfg.loginMedia && card && card.firstElementChild && !card.querySelector('.tg-login-media')) {
      var media = document.createElement(cfg.loginMediaType === 'video' ? 'video' : 'img');
      if (cfg.loginMediaType === 'video') {
        media.muted = media.autoplay = media.loop = media.playsInline = true;
        media.setAttribute('muted', '');
        media.setAttribute('playsinline', '');
      } else {
        media.alt = '';
      }
      media.src = cfg.loginMedia;
      var frame = document.createElement('div');
      frame.className = 'tg-login-media';
      frame.appendChild(media);
      place(media, cfg.mediaX || 0, cfg.mediaY || 0, cfg.mediaZoom || 100);
      card.firstElementChild.appendChild(frame);
      card.setAttribute('data-tg-media', '');
      if (media.play) { var p = media.play(); if (p) p.catch(function () {}); }
    }

    var button = form.querySelector('button[type=submit]');
    if (button && button.getAttribute('data-tg-state') !== 'success') {
      if (button.disabled) button.setAttribute('data-tg-state', 'loading');
      else button.removeAttribute('data-tg-state');
    }
  }

  var EYE = '<svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' +
    '<path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/>';
  function passwordEyes() {
    if (location.pathname.indexOf('/auth') !== 0) return;
    document.querySelectorAll('#app form input[type=password]:not([data-tg-eye])').forEach(function (input) {
      input.setAttribute('data-tg-eye', '');
      var eye = document.createElement('button');
      eye.type = 'button';
      eye.className = 'tg-eye';
      var draw = function () {
        var shown = input.type === 'text';
        eye.innerHTML = EYE + (shown ? '<path d="M4 4l16 16"/>' : '') + '</svg>';
        eye.setAttribute('aria-label', shown ? 'Sembunyikan password' : 'Lihat password');
        eye.setAttribute('aria-pressed', shown);
      };
      eye.addEventListener('mousedown', function (e) { e.preventDefault(); });
      eye.addEventListener('click', function () { input.type = input.type === 'password' ? 'text' : 'password'; draw(); });
      draw();
      /* ditaruh tepat setelah input, posisinya mengikuti input */
      input.parentElement.style.position = 'relative';
      input.parentElement.insertBefore(eye, input.nextSibling);
      var place = function () { eye.style.top = (input.offsetTop + (input.offsetHeight - eye.offsetHeight) / 2) + 'px'; };
      input.style.paddingRight = '52px';
      place();
      if (window.ResizeObserver) new ResizeObserver(place).observe(input.parentElement);
    });
  }

  /* menunggu jawaban server: tampilkan "BERHASIL LOGIN" sebentar sebelum pindah halaman */
  function watchLogin() {
    var open = XMLHttpRequest.prototype.open, send = XMLHttpRequest.prototype.send;
    XMLHttpRequest.prototype.open = function (method, url) {
      this.tgLogin = String(method).toUpperCase() === 'POST' && /\/auth\/login(\/checkpoint)?$/.test(String(url));
      return open.apply(this, arguments);
    };
    XMLHttpRequest.prototype.send = function () {
      if (this.tgLogin) {
        var xhr = this, shown = false;
        ['onloadend', 'onreadystatechange'].forEach(function (name) {
          var original = xhr[name];
          if (!original) return;
          xhr[name] = function (event) {
            var self = this, ok = false;
            if (xhr.readyState === 4 && xhr.status === 200) {
              try {
                var body = xhr.responseType === 'json' ? xhr.response : JSON.parse(xhr.responseText);
                ok = body.data.complete === true;
              } catch (e) {}
            }
            var button = ok && !shown && document.querySelector('#app form button[type=submit]');
            if (!button) return original.call(self, event);
            shown = true;
            button.setAttribute('data-tg-state', 'success');
            setTimeout(function () { original.call(self, event); }, 1100);
          };
        });
      }
      return send.apply(this, arguments);
    };
  }

  /* garis biru hanya di SATU tab: yang alamatnya paling cocok dengan halaman sekarang */
  function activeTab() {
    var path = location.pathname.replace(/\/+$/, '');
    var groups = new Map();
    document.querySelectorAll('#app a[href^="/server/"],#app a[href^="/account"]').forEach(function (a) {
      if (!groups.has(a.parentElement)) groups.set(a.parentElement, []);
      groups.get(a.parentElement).push(a);
    });
    groups.forEach(function (links, parent) {
      if (links.length < 3 || parent.hasAttribute('data-tg-bento')) return;
      var best = null, length = -1;
      links.forEach(function (a) {
        var href = a.pathname.replace(/\/+$/, '');
        if ((path === href || path.indexOf(href + '/') === 0) && href.length > length) { best = a; length = href.length; }
      });
      links.forEach(function (a) { a.toggleAttribute('data-tg-on', a === best); });
    });
  }

  function flush() {
    pending = false;
    doc.setAttribute('data-tg-route', location.pathname.indexOf('/auth') === 0 ? 'auth' : 'app');
    var roots = Array.from(queue);
    queue.clear();
    roots.forEach(function (root) {
      if (!root.isConnected) return;
      paint(root);
      root.querySelectorAll('*').forEach(paint);
    });
    if (!isAdmin) {
      bento();
      activeTab();
      loginBento();
      loginExtras();
      passwordEyes();
      enter(Array.from(document.querySelectorAll('[data-tg=card],[data-tg=row]')));
    }
    if (bindHover) bindHover();
  }
  function schedule(node) {
    queue.add(node);
    if (!pending) { pending = true; requestAnimationFrame(flush); }
  }

  /* ---------- smooth scroll (Lenis) ---------- */
  function smooth() {
    if (calm || !window.Lenis || window.matchMedia('(pointer: coarse)').matches) return;
    var lenis = new window.Lenis({
      lerp: 0.11,
      allowNestedScroll: true,
      prevent: function (n) {
        if (!n.matches) return false;
        if (n.matches('.xterm,.CodeMirror,.ace_editor,.select2-dropdown,.modal,.sweet-alert,.dropdown-menu,[role=dialog],textarea,.main-sidebar,.table-responsive')) return true;
        if (n === document.body || n === doc || n.scrollHeight <= n.clientHeight) return false;
        return /(auto|scroll)/.test(getComputedStyle(n).overflowY);
      }
    });
    (function raf(t) { lenis.raf(t); requestAnimationFrame(raf); })(0);
  }

  /* ---------- admin: bento overview + skeleton ---------- */
  function cardTables() {
    document.querySelectorAll('.content .box-body.table-responsive table').forEach(function (table) {
      var head = table.querySelector('tr');
      if (!head || !head.querySelector('th') || head.querySelector('td,input,button,select')) return;
      var labels = Array.from(head.children).map(function (th) { return th.textContent.trim(); });
      head.classList.add('tg-head');
      table.classList.add('tg-cards');
      table.querySelectorAll('tr').forEach(function (tr) {
        if (tr === head) return;
        Array.from(tr.children).forEach(function (td, i) { if (labels[i] && td.colSpan === 1) td.setAttribute('data-label', labels[i]);
          if (td.textContent.trim().length > 22 && !td.querySelector('input,select,textarea,.btn')) td.classList.add('tg-long'); });
      });
    });
  }

  function admin() {
    cardTables();
    var tpl = document.getElementById('tg-bento');
    var content = document.querySelector('section.content');
    if (tpl && content) {
      content.appendChild(tpl.content.cloneNode(true));
      if (window.gsap && !calm) {
        content.querySelectorAll('[data-count]').forEach(function (el) {
          var o = { v: 0 }, end = +el.textContent || 0;
          window.gsap.to(o, { v: end, duration: 1, ease: 'power2.out', onUpdate: function () { el.textContent = Math.round(o.v); } });
        });
      }
    }
    document.addEventListener('click', function (e) {
      var a = e.target.closest && e.target.closest('.sidebar-menu a,.nav-tabs a,.breadcrumb a');
      if (!a || e.defaultPrevented || e.button || e.ctrlKey || e.metaKey || e.shiftKey) return;
      var href = a.getAttribute('href');
      if (!href || href.charAt(0) === '#' || a.target || a.dataset.toggle) return;
      document.body.classList.add('tg-loading');
    });
    window.addEventListener('pageshow', function () { document.body.classList.remove('tg-loading'); });
    enter(Array.from(document.querySelectorAll('.content .box,.content .info-box,.tg-tile,.content .nav-tabs-custom')));
  }

  /* ---------- musik latar ---------- */
  function music() {
    if (!cfg.audio) return;
    var audio = new Audio(cfg.audio);
    audio.loop = true;
    audio.preload = 'auto';
    audio.volume = cfg.volume;
    var muted = store.get('tg-muted') === '1';
    var leader = !navigator.locks;

    var btn = document.createElement('button');
    btn.id = 'tg-player';
    btn.type = 'button';
    document.body.appendChild(btn);

    function icon() {
      var on = !muted && (!audio.paused || !leader);
      btn.textContent = on ? '♫' : '▶';
      btn.title = on ? 'Matikan musik' : 'Putar musik';
      btn.setAttribute('aria-label', btn.title);
      btn.classList.toggle('is-waiting', !muted && leader && audio.paused);
    }
    var hold = false;
    window.addEventListener('tg-preview', function (e) {
      hold = !!e.detail;
      if (hold) audio.pause(); else play();
      icon();
    });
    var ready = false, fader = null;
    function fadeIn() {
      var step = 0;
      clearInterval(fader);
      fader = setInterval(function () {
        audio.volume = cfg.volume * Math.min(1, ++step / 16);
        if (step >= 16) clearInterval(fader);
      }, 40);
    }
    function play() {
      if (hold || muted || !leader || !ready || !audio.paused) return icon();
      clearInterval(fader);
      audio.volume = 0;
      var p = audio.play();
      if (p) p.then(function () { fadeIn(); icon(); }, icon);
      else fadeIn();
    }
    /* lompat ke posisi terakhir SEBELUM diputar, supaya tidak terdengar awal lagu lalu loncat */
    function resume() {
      var saved = (store.get('tg-pos') || '').split('|');
      var pos = saved[0] === cfg.audio ? +saved[1] : 0;
      var go = function () { ready = true; play(); icon(); };
      var seek = function () {
        if (pos > 0 && pos < audio.duration - 0.5) {
          audio.addEventListener('seeked', go, { once: true });
          audio.currentTime = pos;
        } else go();
      };
      if (audio.readyState) seek(); else audio.addEventListener('loadedmetadata', seek, { once: true });
    }
    function save() { if (leader && ready && !audio.paused) store.set('tg-pos', cfg.audio + '|' + audio.currentTime); }

    btn.addEventListener('click', function (e) {
      e.stopPropagation();
      muted = leader ? !audio.paused : !muted;
      store.set('tg-muted', muted ? '1' : '0');
      if (muted) { audio.pause(); icon(); } else play();
    });
    window.addEventListener('storage', function (e) {
      if (e.key !== 'tg-muted') return;
      muted = e.newValue === '1';
      if (muted) audio.pause(); else play();
      icon();
    });
    var controls = {
      play: function () { if (audio.paused) play(); },
      preview: function (on) { hold = on; if (on) audio.pause(); else play(); icon(); },
      /* dipanggil setelah admin mengganti lagu atau volume, tanpa perlu refresh */
      sound: function (src, volume) {
        cfg.volume = volume;
        if (src === cfg.audio) { if (!audio.paused) audio.volume = volume; return; }
        cfg.audio = src;
        ready = false;
        audio.pause();
        btn.style.display = src ? '' : 'none';
        if (src) { audio.src = src; resume(); } else audio.removeAttribute('src');
      }
    };
    /* browser menolak autoplay bersuara sebelum ada interaksi: mulai di klik/tombol pertama */
    ['pointerdown', 'keydown', 'touchend'].forEach(function (ev) {
      document.addEventListener(ev, function (e) {
        if (e.target !== btn && audio.paused) play();
      }, { capture: true, passive: true });
    });
    document.addEventListener('visibilitychange', function () { if (!document.hidden && audio.paused) play(); });
    window.addEventListener('pagehide', save);
    window.addEventListener('beforeunload', save);
    setInterval(save, 250);

    /* hanya satu tab yang bunyi; tab itu ditutup, tab lain mengambil alih */
    if (navigator.locks) {
      navigator.locks.request('tg-audio', function () {
        leader = true;
        resume();
        return new Promise(function () {});
      });
    } else {
      resume();
    }
    icon();
    return controls;
  }

  /* ---------- bingkai musik: halaman berganti di dalam iframe, lagu tetap jalan ---------- */
  function shell() {
    var frame = document.getElementById('tg-frame');
    var player = music();
    var loaded = false;
    var address = function (l) { return l.pathname + l.search + l.hash; };
    window.tgShell = {
      play: player.play,
      sound: player.sound,
      preview: player.preview,
      sync: function (win) {
        try {
          if (address(win.location) !== address(location)) history.replaceState(history.state, '', address(win.location));
          if (win.document.title) document.title = win.document.title;
        } catch (e) {}
      }
    };
    frame.addEventListener('load', function () {
      var inside = null;
      try { inside = frame.contentWindow.location.href !== 'about:blank' && frame.contentDocument.body; } catch (e) {}
      player.preview(false);
      if (inside) {
        loaded = true;
        window.tgShell.sync(frame.contentWindow);
      } else if (!loaded) {
        /* server menolak iframe: kembali ke mode biasa */
        document.cookie = 'tg_noshell2=1; path=/; max-age=600; SameSite=Lax';
        location.reload();
      }
    });
    frame.src = location.href;
  }

  function host() {
    try { return window.parent !== window && window.parent.tgShell || null; } catch (e) { return null; }
  }

  function joinShell(parent) {
    parent.sound(cfg.audio || null, cfg.volume || 0);
    var sync = function () { parent.sync(window); };
    ['pushState', 'replaceState'].forEach(function (name) {
      var original = history[name];
      history[name] = function () {
        var result = original.apply(this, arguments);
        setTimeout(sync, 60);
        return result;
      };
    });
    window.addEventListener('popstate', sync);
    window.addEventListener('hashchange', sync);
    window.addEventListener('load', sync);
    ['pointerdown', 'keydown', 'touchend'].forEach(function (ev) {
      document.addEventListener(ev, function () { parent.play(); }, { capture: true, passive: true });
    });
    window.addEventListener('tg-preview', function (e) { parent.preview(!!e.detail); });
    /* link ke situs lain dibuka di tab baru, karena tidak bisa tampil di dalam bingkai */
    document.addEventListener('click', function (e) {
      var a = e.target.closest && e.target.closest('a[href]');
      if (a && !a.target && /^https?:$/.test(a.protocol) && a.origin !== location.origin) {
        a.target = '_blank';
        a.rel = 'noopener';
      }
    }, true);
    sync();
  }

  function start() {
    if (cfg.shell) { shell(); return; }
    var parent = host();
    try { if (parent) joinShell(parent); else music(); } catch (e) { console.error('[thema] musik', e); }
    try { smooth(); } catch (e) { console.error('[thema] lenis', e); }
    try { bindHover = interactions(); } catch (e) { console.error('[thema] motion', e); }
    if (isAdmin) admin();
    else watchLogin();
    new MutationObserver(function (list) {
      list.forEach(function (m) {
        if (m.type === 'attributes') schedule(m.target);
        else m.addedNodes.forEach(function (n) { if (n.nodeType === 1) schedule(n); });
      });
    }).observe(document.body, { childList: true, subtree: true, attributes: true, attributeFilter: ['class', 'disabled'] });
    schedule(document.body);
  }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start);
  else start();
})();
JS
}

# =====================================================================
#  AKSI
# =====================================================================
do_install() {
  preflight
  say "Panel: $PANEL_DIR"
  mkdir -p "$BACKUP"
  for f in "${PATCHED[@]}"; do mkdir -p "$BACKUP/$(dirname "$f")"; cp -p "$PANEL_DIR/$f" "$BACKUP/$f"; done
  say "Backup: $BACKUP"

  rollback() {
    warn "Ada error, mengembalikan file asli..."
    for f in "${PATCHED[@]}"; do cp -p "$BACKUP/$f" "$PANEL_DIR/$f"; done
    clear_cache || true
    die "Install dibatalkan."
  }
  trap rollback ERR

  if grep -Eq '/themes/[^/]+/(frame|redirect)\.js' "$PANEL_DIR/resources/views/templates/wrapper.blade.php"; then
    warn "Thema lain (kruzzy) masih terpasang dan akan bentrok. Copot dulu: bash kruzzy.sh copot"
  fi

  ensure_ffmpeg
  mkdir -p "$PANEL_DIR/public/thema/uploads" "$PANEL_DIR/public/thema/vendor" "$PANEL_DIR/storage/app"
  say "Mengunduh GSAP, Motion, Lenis..."
  fetch_lib gsap.min.js  https://cdn.jsdelivr.net/npm/gsap@3.12.5/dist/gsap.min.js
  fetch_lib lenis.min.js https://cdn.jsdelivr.net/npm/lenis@1.3.4/dist/lenis.min.js
  fetch_lib motion.js    https://cdn.jsdelivr.net/npm/motion@11.15.0/dist/motion.js

  say "Menulis file thema..."
  write_controller
  write_partials
  write_css
  write_js
  printf 'Options -ExecCGI -Indexes\n' > "$PANEL_DIR/public/thema/uploads/.htaccess"
  php -l "$PANEL_DIR/app/Http/Controllers/Admin/ThemaController.php" >/dev/null

  say "Memasang menu, route, dan layout..."
  patcher patch

  chown -R "$(web_owner)" "$PANEL_DIR/public/thema" "$PANEL_DIR/storage/app" \
    "$PANEL_DIR/app/Http/Controllers/Admin/ThemaController.php" \
    "$PANEL_DIR/resources/views/partials" "$PANEL_DIR/resources/views/admin/thema" 2>/dev/null || warn "chown dilewati."

  clear_cache
  local routes; routes="$(cd "$PANEL_DIR" && php artisan route:list 2>/dev/null)"
  grep -q 'admin/thema' <<<"$routes"
  trap - ERR

  say "SELESAI. Buka Admin > Thema, lalu refresh browser pakai Ctrl+F5."
  say "Setelah update panel, jalankan 'bash thema.sh' lagi."
}

do_uninstall() {
  preflight
  patcher unpatch
  if [ -d "$PANEL_DIR/public/thema/uploads" ]; then
    mkdir -p "$BACKUP"; cp -a "$PANEL_DIR/public/thema/uploads" "$BACKUP/uploads"
    say "Upload kamu disalin ke $BACKUP/uploads"
  fi
  rm -rf "$PANEL_DIR/public/thema" "$PANEL_DIR/resources/views/admin/thema"
  rm -f "$PANEL_DIR/resources/views/partials/thema-shell.blade.php" \
        "$PANEL_DIR/resources/views/partials/thema-head.blade.php" \
        "$PANEL_DIR/resources/views/partials/thema-body.blade.php" \
        "$PANEL_DIR/app/Http/Controllers/Admin/ThemaController.php"
  clear_cache
  say "Thema sudah dilepas."
}

do_status() {
  preflight
  if grep -q 'TG:START' "$PANEL_DIR/routes/admin.php"; then say "Thema TERPASANG."; else say "Thema belum terpasang."; fi
  command -v ffmpeg >/dev/null && say "ffmpeg: ada" || warn "ffmpeg: tidak ada"
  say "Batas upload PHP CLI bisa beda dengan PHP-FPM; cek angka di halaman Admin > Thema."
}

# diagnosa: kenapa musik masih terputus saat pindah halaman
do_cek() {
  preflight
  local url json h b bad=0
  json="$PANEL_DIR/storage/app/thema.json"
  url="$(grep -E '^APP_URL=' "$PANEL_DIR/.env" 2>/dev/null | head -1 | cut -d= -f2- | tr -d '"'\''\r' || true)"
  url="${url%/}"
  say "Alamat panel (APP_URL): ${url:-kosong}"

  if grep -q 'tgShell' "$PANEL_DIR/public/thema/thema.js" 2>/dev/null && grep -q 'useShell' "$PANEL_DIR/resources/views/templates/wrapper.blade.php"; then
    say "1. Versi terpasang: sudah yang ada bingkai musik."
  else
    warn "1. Versi terpasang masih LAMA. Upload thema.sh terbaru, lalu jalankan: bash thema.sh"; return 0
  fi

  if grep -Eq '"audio": *"' "$json" 2>/dev/null && ! grep -Eq '"music": *false' "$json"; then
    say "2. Musik: aktif dan file audio ada."
  else
    warn "2. Musik belum aktif / belum ada audio. Atur di Admin > Thema."; return 0
  fi

  case "$url" in
    https://*) say "3. HTTPS: ya." ;;
    *) warn "3. APP_URL bukan https. Bingkai musik hanya jalan kalau panel dibuka lewat HTTPS."; bad=1 ;;
  esac

  h="$(mktemp)"; b="$(mktemp)"
  if ! curl -ksS --max-time 20 -H 'Sec-Fetch-Dest: document' -D "$h" -o "$b" "$url/auth/login"; then
    warn "4. Server tidak bisa membuka $url dari dirinya sendiri. Kirim pesan error di atas."; rm -f "$h" "$b"; return 0
  fi
  if grep -q 'id="tg-frame"' "$b"; then
    say "4. Server mengirim bingkai musik: ya."
  else
    warn "4. Server TIDAK mengirim bingkai musik (status: $(head -1 "$h" | tr -d '\r'))."; bad=1
  fi

  grep -i -E '^(x-frame-options|content-security-policy):' "$h" | tr -d '\r' || true
  if grep -qi '^x-frame-options:' "$h" && ! grep -Eqi "^content-security-policy:.*frame-ancestors[^;]*'self'" "$h"; then
    if grep -q 'TG:csp' "$PANEL_DIR/app/Http/Middleware/SetSecurityHeaders.php"; then
      warn "5. Bingkai masih diblokir padahal panel sudah dipatch. Restart PHP: systemctl restart 'php*-fpm'"
    else
      warn "5. Panel masih menolak bingkai (SetSecurityHeaders belum dipatch). Jalankan: bash thema.sh"
    fi
    bad=1
  elif grep -Eqi "^content-security-policy:.*frame-ancestors *'none'" "$h"; then
    warn "5. Header frame-ancestors 'none' memblokir bingkai. Ganti jadi 'self'."; bad=1
  else
    say "5. Header keamanan: tidak memblokir bingkai."
  fi
  rm -f "$h" "$b"

  if [ "$bad" = 0 ]; then
    say "Sisi server OK. Di HP: hapus cookie situs panel, tutup semua tab panel, buka lagi."
  fi
  say "Kalau masih terputus, screenshot semua tulisan di atas dan kirim."
}

case "$ACTION" in
  install|update) do_install ;;
  uninstall)      do_uninstall ;;
  status)         do_status ;;
  cek)            do_cek ;;
  *)              die "Pakai: bash thema.sh [install|uninstall|status|cek]" ;;
esac
