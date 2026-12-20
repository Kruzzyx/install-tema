#!/usr/bin/env bash
# =====================================================================
#  CLAYMORPHISM THEME untuk Pterodactyl  —  SEMUA ada di 1 file ini
#
#  Install / perbaiki (jalankan lagi setelah update panel):
#      sudo bash thema.sh
#  Hapus tema:
#      sudo bash thema.sh uninstall
#  Panel bukan di /var/www/pterodactyl:
#      sudo PTERO_DIR=/path/panel bash thema.sh
# =====================================================================
set -euo pipefail

PANEL="${PTERO_DIR:-/var/www/pterodactyl}"
ACTION="${1:-install}"
c_g=$'\e[32m'; c_y=$'\e[33m'; c_r=$'\e[31m'; c_0=$'\e[0m'
ok(){ echo "${c_g}[ok]${c_0} $*"; }
warn(){ echo "${c_y}[!]${c_0} $*"; }
die(){ echo "${c_r}[x]${c_0} $*"; exit 1; }

[ "$(id -u)" -eq 0 ] || die "Jalankan sebagai root (sudo bash thema.sh)."
[ -f "$PANEL/artisan" ] || die "Panel tidak ketemu di $PANEL (pakai PTERO_DIR=...)."

WEB="$(stat -c %U "$PANEL/storage" 2>/dev/null || echo www-data)"
WRAPPER="$PANEL/resources/views/templates/wrapper.blade.php"
ADMINLAYOUT="$PANEL/resources/views/layouts/admin.blade.php"
ROUTES="$PANEL/routes/admin.php"
HEAD_INC="@include('theme.inject')"

artisan(){ ( cd "$PANEL" && { runuser -u "$WEB" -- php artisan "$@" >/dev/null 2>&1 || php artisan "$@" >/dev/null 2>&1 || true; } ); }

patch_head(){
  local f="$1"
  [ -f "$f" ] || { warn "lewati (tidak ada): ${f#$PANEL/}"; return 0; }
  if grep -q 'tc-theme' "$f"; then ok "sudah terpasang: ${f#$PANEL/}"; return 0; fi
  [ -f "$f.tcbak" ] || cp "$f" "$f.tcbak"
  INC="$HEAD_INC" perl -0pi -e 's#</head>#{{-- tc-theme --}}$ENV{INC}\n</head>#' "$f"
  grep -q 'tc-theme' "$f" && ok "dipasang: ${f#$PANEL/}" || warn "gagal patch ${f#$PANEL/}"
}
unpatch_head(){
  local f="$1"; [ -f "$f" ] || return 0
  perl -0pi -e 's#\{\{-- tc-theme --\}\}\@include\(\x27theme\.inject\x27\)\n##' "$f"
}

# ---------------------------------------------------------------- UNINSTALL
if [ "$ACTION" = "uninstall" ]; then
  unpatch_head "$WRAPPER"; unpatch_head "$ADMINLAYOUT"
  [ -f "$ROUTES" ] && perl -0pi -e 's#\n/\* tc-theme \*/.*\z##s' "$ROUTES"
  rm -rf "$PANEL/resources/views/theme" "$PANEL/public/theme-assets" \
         "$PANEL/app/Http/Controllers/ThemeController.php"
  artisan view:clear; artisan route:clear
  ok "Tema dihapus. (Config & media upload dibiarkan: storage/app/theme, public/theme-media)"
  exit 0
fi
[ "$ACTION" = "install" ] || die "Perintah tidak dikenal: $ACTION (install | uninstall)"

# ---------------------------------------------------------------- DEPENDENSI
echo "== Claymorphism Theme installer =="
if ! command -v ffmpeg >/dev/null 2>&1; then
  warn "ffmpeg belum ada, mencoba install..."
  if command -v apt-get >/dev/null 2>&1; then
    DEBIAN_FRONTEND=noninteractive apt-get update -y >/dev/null 2>&1 || true
    DEBIAN_FRONTEND=noninteractive apt-get install -y ffmpeg >/dev/null 2>&1 || warn "install ffmpeg gagal, install manual."
  else warn "Install ffmpeg manual (dnf/yum install ffmpeg)."; fi
fi
command -v ffmpeg >/dev/null 2>&1 && ok "ffmpeg siap" || warn "ffmpeg TIDAK ada: upload musik/video background akan ditolak."

mkdir -p "$PANEL/resources/views/theme" "$PANEL/public/theme-assets/vendor" \
         "$PANEL/public/theme-media" "$PANEL/storage/app/theme"

# ---------------------------------------------------------------- CONTROLLER
cat > "$PANEL/app/Http/Controllers/ThemeController.php" <<'TC_PHP'
<?php
namespace Pterodactyl\Http\Controllers;

use Illuminate\Http\Request;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Exceptions\HttpResponseException;
use Symfony\Component\Process\Process;

class ThemeController extends Controller
{
    const PALETTES = ['violet', 'rose', 'ocean', 'mint', 'sunset', 'graphite'];

    private function cfgPath(): string { return storage_path('app/theme/config.json'); }
    private function mediaDir(): string { return public_path('theme-media'); }

    private function read(): array
    {
        $d = ['lock' => true, 'palette' => 'violet', 'dim' => 35, 'volume' => 40,
              'music_on' => true, 'bg' => null, 'music' => null, 'v' => 1];
        $f = $this->cfgPath();
        if (is_file($f)) {
            $j = json_decode((string) @file_get_contents($f), true);
            if (is_array($j)) $d = array_merge($d, $j);
        }
        return $d;
    }

    private function write(array $c): array
    {
        $dir = dirname($this->cfgPath());
        if (!is_dir($dir)) mkdir($dir, 0775, true);
        $c['v'] = time();
        file_put_contents($this->cfgPath(), json_encode($c, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE), LOCK_EX);
        return $c;
    }

    private function canEdit(Request $r, array $c): bool
    {
        $u = $r->user();
        if (!$u) return false;
        return (int) $u->id === 1 || (empty($c['lock']) && $u->root_admin);
    }

    private function guard(Request $r): array
    {
        $c = $this->read();
        if (!$this->canEdit($r, $c)) {
            throw new HttpResponseException(response()->json(['error' => 'Hanya Admin #1 yang boleh mengedit tema.'], 403));
        }
        return $c;
    }

    private function ok(array $c): JsonResponse { return response()->json(['ok' => true, 'config' => $c]); }
    private function err(string $m, int $s = 422): JsonResponse { return response()->json(['error' => $m], $s); }

    private function ffmpeg(): ?string
    {
        foreach (['/usr/bin/ffmpeg', '/usr/local/bin/ffmpeg', '/snap/bin/ffmpeg', '/bin/ffmpeg'] as $p) {
            if (is_file($p) && is_executable($p)) return $p;
        }
        return null;
    }

    private function run(array $cmd): bool
    {
        try { $p = new Process($cmd); $p->setTimeout(1800); $p->run(); return $p->isSuccessful(); }
        catch (\Throwable $e) { return false; }
    }

    private function del(?string $file): void
    {
        if ($file && preg_match('/^[\w.-]+$/', $file)) @unlink($this->mediaDir() . '/' . $file);
    }

    public function index(Request $r)
    {
        $c = $this->read();
        return view('theme.admin', [
            'cfg' => $c,
            'canEdit' => $this->canEdit($r, $c),
            'isOwner' => (int) $r->user()->id === 1,
            'ffmpeg' => (bool) $this->ffmpeg(),
        ]);
    }

    public function save(Request $r): JsonResponse
    {
        $c = $this->guard($r);
        if ($r->has('palette') && in_array($r->input('palette'), self::PALETTES, true)) $c['palette'] = $r->input('palette');
        if ($r->has('dim')) $c['dim'] = max(0, min(90, (int) $r->input('dim')));
        if ($r->has('volume')) $c['volume'] = max(0, min(100, (int) $r->input('volume')));
        if ($r->has('music_on')) $c['music_on'] = filter_var($r->input('music_on'), FILTER_VALIDATE_BOOLEAN);
        return $this->ok($this->write($c));
    }

    public function lock(Request $r): JsonResponse
    {
        if ((int) $r->user()->id !== 1) return $this->err('Hanya Admin #1 yang bisa mengubah switch ini.', 403);
        $c = $this->read();
        $c['lock'] = filter_var($r->input('lock'), FILTER_VALIDATE_BOOLEAN);
        return $this->ok($this->write($c));
    }

    public function upload(Request $r, string $kind): JsonResponse
    {
        $c = $this->guard($r);
        if (!in_array($kind, ['bg', 'music'], true)) return $this->err('Jenis tidak valid.', 404);
        @set_time_limit(0); @ignore_user_abort(true);

        $f = $r->file('file');
        if (!$f || !$f->isValid()) return $this->err('Upload gagal / melebihi batas ukuran server.');
        $ff = $this->ffmpeg();
        if (!$ff) return $this->err('ffmpeg belum terpasang di server.', 500);

        $dir = $this->mediaDir();
        if (!is_dir($dir)) mkdir($dir, 0775, true);
        $in = $f->getRealPath();
        $ext = strtolower($f->getClientOriginalExtension());
        $name = mb_substr($f->getClientOriginalName(), 0, 120);
        $id = bin2hex(random_bytes(5));

        if ($kind === 'music') {
            // audio / video apa pun -> ambil SUARA saja -> mp3
            $out = "music-$id.mp3";
            if (!$this->run([$ff, '-y', '-i', $in, '-vn', '-map', '0:a:0', '-c:a', 'libmp3lame', '-b:a', '160k', '-ar', '44100', "$dir/$out"])) {
                @unlink("$dir/$out");
                return $this->err('Tidak ada audio di file ini / format tidak didukung.');
            }
            $this->del($c['music']['file'] ?? null);
            $c['music'] = ['file' => $out, 'name' => $name];
            $c['music_on'] = true;
        } else {
            $img = ['jpg', 'jpeg', 'png', 'gif', 'webp', 'avif'];
            $conv = ['bmp', 'tif', 'tiff', 'heic', 'heif', 'ico', 'jfif', 'tga'];
            if (in_array($ext, $img, true)) {
                $out = "bg-$id.$ext"; $type = 'image';
                $f->move($dir, $out); $good = true;
            } elseif (in_array($ext, $conv, true)) {
                $out = "bg-$id.png"; $type = 'image';
                $good = $this->run([$ff, '-y', '-i', $in, '-frames:v', '1', "$dir/$out"]);
            } else {
                // video format apa pun -> mp4 TANPA suara (audio dibuang)
                $out = "bg-$id.mp4"; $type = 'video';
                $good = $this->run([$ff, '-y', '-i', $in, '-map', '0:v:0', '-an', '-c:v', 'libx264', '-preset', 'veryfast',
                    '-crf', '27', '-pix_fmt', 'yuv420p', '-vf', "scale='trunc(min(1920,iw)/2)*2':-2",
                    '-movflags', '+faststart', "$dir/$out"]);
            }
            if (empty($good)) { @unlink("$dir/$out"); return $this->err('Format tidak didukung / gagal diproses.'); }
            $this->del($c['bg']['file'] ?? null);
            $c['bg'] = ['type' => $type, 'file' => $out, 'name' => $name];
        }
        return $this->ok($this->write($c));
    }

    public function remove(Request $r, string $kind): JsonResponse
    {
        $c = $this->guard($r);
        if (!in_array($kind, ['bg', 'music'], true)) return $this->err('Jenis tidak valid.', 404);
        $this->del($c[$kind]['file'] ?? null);
        $c[$kind] = null;
        return $this->ok($this->write($c));
    }
}
TC_PHP
ok "controller ditulis"

# ---------------------------------------------------------------- BLADE: inject
cat > "$PANEL/resources/views/theme/inject.blade.php" <<'TC_INJECT'
@php
    $__tc = ['palette' => 'violet', 'dim' => 35, 'volume' => 40, 'music_on' => true, 'bg' => null, 'music' => null, 'v' => 1];
    try {
        $__f = storage_path('app/theme/config.json');
        if (is_file($__f)) { $__j = json_decode(file_get_contents($__f), true); if (is_array($__j)) $__tc = array_merge($__tc, $__j); }
    } catch (\Throwable $e) {}
    unset($__tc['lock']);
    $__tc['appName'] = (string) config('app.name', 'Pterodactyl');
    $__ver = @filemtime(public_path('theme-assets/theme.js')) ?: 1;
@endphp
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Nunito:wght@400;600;700;800&display=swap">
<link rel="stylesheet" href="/theme-assets/theme.css?v={{ $__ver }}">
<script>
(function(){var c={!! json_encode($__tc, JSON_HEX_TAG | JSON_HEX_AMP | JSON_UNESCAPED_UNICODE) !!};window.__TC=c;var d=document.documentElement;d.setAttribute('data-tc-palette',c.palette||'violet');d.style.setProperty('--tc-dim',(c.dim||0)/100);if(location.pathname.indexOf('/auth')===0)d.classList.add('tc-auth');})();
</script>
<script src="/theme-assets/theme.js?v={{ $__ver }}"></script>
TC_INJECT

# ---------------------------------------------------------------- BLADE: halaman admin Theme
cat > "$PANEL/resources/views/theme/admin.blade.php" <<'TC_ADMIN'
@extends('layouts.admin')

@section('title')
    Theme
@endsection

@section('content-header')
    <h1>Theme<small>Claymorphism studio</small></h1>
    <ol class="breadcrumb">
        <li><a href="{{ route('admin.index') }}">Admin</a></li>
        <li class="active">Theme</li>
    </ol>
@endsection

@php
    $pal = [
        ['violet', 'Violet', '#a78bfa', '#f0abfc'],
        ['rose', 'Rose', '#fb7185', '#fdba74'],
        ['ocean', 'Ocean', '#38bdf8', '#67e8f9'],
        ['mint', 'Mint', '#34d399', '#bef264'],
        ['sunset', 'Sunset', '#fb923c', '#fde047'],
        ['graphite', 'Graphite', '#818cf8', '#22d3ee'],
    ];
@endphp

@section('content')
<div class="tcp" id="tcp">

    {{-- 1. AKSES --}}
    <div class="tcp-card tcp-lock">
        <h3><i class="fa fa-lock"></i> Akses Edit</h3>
        <p>ON = hanya Admin #1 yang boleh mengedit tema. OFF = semua root admin boleh mengedit.</p>
        <div class="tcp-row" style="margin-top:auto">
            <label class="tcp-switch">
                <input type="checkbox" id="tcLock" {{ !empty($cfg['lock']) ? 'checked' : '' }} {{ $isOwner ? '' : 'disabled' }}>
                <i></i>
            </label>
            <b id="tcLockTxt">{{ !empty($cfg['lock']) ? 'Hanya Admin #1' : 'Semua root admin' }}</b>
        </div>
        <p>{{ $isOwner ? 'Kamu Admin #1: switch ini hanya bisa kamu ubah.' : ($canEdit ? 'Kamu diizinkan mengedit.' : 'Mode lihat saja: hanya Admin #1 yang bisa mengedit.') }}</p>
    </div>

    {{-- 2. WARNA (3 x 2, tanpa kolom kosong) --}}
    <div class="tcp-card tcp-pal">
        <h3><i class="fa fa-tint"></i> Warna</h3>
        <fieldset {{ $canEdit ? '' : 'disabled' }}>
            <div class="tcp-sws">
                @foreach($pal as $p)
                    <button type="button" class="tcp-sw {{ ($cfg['palette'] ?? 'violet') === $p[0] ? 'on' : '' }}" data-p="{{ $p[0] }}"
                            style="background:linear-gradient(145deg,{{ $p[3] }},{{ $p[2] }})">
                        {{ $p[1] }}<small>{{ $p[2] }}</small>
                    </button>
                @endforeach
            </div>
        </fieldset>
    </div>

    {{-- 3. BACKGROUND --}}
    <div class="tcp-card tcp-bg">
        <h3><i class="fa fa-picture-o"></i> Background</h3>
        <fieldset {{ $canEdit ? '' : 'disabled' }}>
            <div class="tcp-thumb" id="bgThumb">
                @if(!empty($cfg['bg']['file']))
                    @if(($cfg['bg']['type'] ?? '') === 'video')
                        <video src="/theme-media/{{ $cfg['bg']['file'] }}" muted loop autoplay playsinline></video>
                    @else
                        <img src="/theme-media/{{ $cfg['bg']['file'] }}" alt="">
                    @endif
                @else
                    <span>Belum ada background</span>
                @endif
            </div>
            <p id="bgName">{{ $cfg['bg']['name'] ?? 'Gambar atau video apa saja. Suara video otomatis dibuang.' }}</p>
            <div class="tcp-prog"><div id="bgProg"></div></div>
            <div class="tcp-row">
                <label class="btn btn-primary">Pilih file<input type="file" hidden id="bgFile" accept="image/*,video/*,.mkv,.avi,.mov,.heic,.webm"></label>
                <button type="button" class="btn btn-default" id="bgDel">Hapus</button>
            </div>
            <label class="tcp-lbl">Gelapkan background <span id="dimVal">{{ (int) ($cfg['dim'] ?? 35) }}%</span></label>
            <input type="range" id="dim" min="0" max="90" value="{{ (int) ($cfg['dim'] ?? 35) }}">
        </fieldset>
    </div>

    {{-- 4. MUSIK --}}
    <div class="tcp-card tcp-mus">
        <h3><i class="fa fa-music"></i> Musik latar</h3>
        <fieldset {{ $canEdit ? '' : 'disabled' }}>
            <p id="musName">{{ $cfg['music']['name'] ?? 'Audio atau video apa saja. Yang diambil hanya suaranya (via ffmpeg).' }}</p>
            <div class="tcp-prog"><div id="musProg"></div></div>
            <div class="tcp-row">
                <label class="btn btn-primary">Pilih audio/video<input type="file" hidden id="musFile" accept="audio/*,video/*,.mkv,.avi,.mov,.flac,.m4a,.opus"></label>
                <button type="button" class="btn btn-default" id="musDel">Hapus</button>
                </div>
            <div class="tcp-row">
                <label class="tcp-switch"><input type="checkbox" id="musOn" {{ ($cfg['music_on'] ?? true) ? 'checked' : '' }}><i></i></label>
                <b>Putar musik latar</b>
            </div>
            <label class="tcp-lbl">Volume <span id="volVal">{{ (int) ($cfg['volume'] ?? 40) }}%</span></label>
            <input type="range" id="vol" min="0" max="100" value="{{ (int) ($cfg['volume'] ?? 40) }}">
            @if(!$ffmpeg)<p style="color:#fda4af">ffmpeg belum terpasang: install dulu (apt install ffmpeg).</p>@endif
        </fieldset>
    </div>
</div>
<div id="tcp-toast"></div>
@endsection

@section('footer-scripts')
    @parent
    <script>
    (function () {
        var CAN = @json($canEdit), OWN = @json($isOwner), CSRF = @json(csrf_token());
        var U = { save: @json(route('admin.theme.save')), lock: @json(route('admin.theme.lock')),
                  up: @json(url('/admin/theme/upload')) + '/', rm: @json(url('/admin/theme/remove')) + '/' };
        var $ = function (s) { return document.querySelector(s); };
        var tt;
        function toast(m, bad) {
            var t = $('#tcp-toast'); t.textContent = m; t.className = 'on' + (bad ? ' bad' : '');
            clearTimeout(tt); tt = setTimeout(function () { t.className = ''; }, 2600);
        }
        function fd(o) { var f = new FormData(); for (var k in o) f.append(k, o[k]); return f; }
        function req(url, body, onp) {
            return new Promise(function (res, rej) {
                var x = new XMLHttpRequest(); x.open('POST', url);
                x.setRequestHeader('X-CSRF-TOKEN', CSRF); x.setRequestHeader('Accept', 'application/json');
                x.setRequestHeader('X-Requested-With', 'XMLHttpRequest');
                if (x.upload && onp) x.upload.onprogress = onp;
                x.onload = function () {
                    var j = {}; try { j = JSON.parse(x.responseText); } catch (e) {}
                    (x.status >= 200 && x.status < 300) ? res(j) : rej(new Error(j.error || j.message || ('Gagal (' + x.status + ')')));
                };
                x.onerror = function () { rej(new Error('Koneksi gagal')); };
                x.send(body);
            });
        }
        function sync(c) {
            if (window.TCTheme) window.TCTheme.apply(c);
            document.querySelectorAll('.tcp-sw').forEach(function (b) { b.classList.toggle('on', b.dataset.p === c.palette); });
            var t = $('#bgThumb'), bg = c.bg;
            if (bg && bg.file) {
                var u = '/theme-media/' + bg.file;
                t.innerHTML = bg.type === 'video' ? '<video src="' + u + '" muted loop autoplay playsinline></video>' : '<img src="' + u + '" alt="">';
                $('#bgName').textContent = bg.name || bg.file;
            } else { t.innerHTML = '<span>Belum ada background</span>'; $('#bgName').textContent = 'Gambar atau video apa saja. Suara video otomatis dibuang.'; }
            $('#musName').textContent = (c.music && c.music.file) ? (c.music.name || c.music.file) : 'Audio atau video apa saja. Yang diambil hanya suaranya (via ffmpeg).';
            $('#musOn').checked = c.music_on !== false;
        }
        function save(o) { return req(U.save, fd(o)).then(function (j) { sync(j.config); toast('Tersimpan'); }).catch(function (e) { toast(e.message, 1); }); }

        document.querySelectorAll('.tcp-sw').forEach(function (b) {
            b.addEventListener('click', function () { if (CAN) { document.documentElement.setAttribute('data-tc-palette', b.dataset.p); save({ palette: b.dataset.p }); } });
        });
        var dim = $('#dim'), vol = $('#vol');
        dim.addEventListener('input', function () { $('#dimVal').textContent = dim.value + '%'; document.documentElement.style.setProperty('--tc-dim', dim.value / 100); });
        dim.addEventListener('change', function () { save({ dim: dim.value }); });
        vol.addEventListener('input', function () { $('#volVal').textContent = vol.value + '%'; if (window.TCTheme) window.TCTheme.apply({ volume: +vol.value }); });
        vol.addEventListener('change', function () { save({ volume: vol.value }); });
        $('#musOn').addEventListener('change', function (e) { save({ music_on: e.target.checked ? 1 : 0 }); });

        function up(kind, input, prog) {
            var f = input.files[0]; if (!f) return;
            var bar = $(prog); bar.parentNode.classList.add('on'); bar.style.width = '0%';
            req(U.up + kind, fd({ file: f }), function (e) {
                if (e.lengthComputable) bar.style.width = Math.round(e.loaded / e.total * 100) + '%';
                if (e.loaded >= e.total) toast('Memproses dengan ffmpeg…');
            }).then(function (j) { sync(j.config); toast('Berhasil diunggah'); })
              .catch(function (e) { toast(e.message, 1); })
              .then(function () { bar.parentNode.classList.remove('on'); input.value = ''; });
        }
        $('#bgFile').addEventListener('change', function () { up('bg', this, '#bgProg'); });
        $('#musFile').addEventListener('change', function () { up('music', this, '#musProg'); });
        function rm(kind) { req(U.rm + kind, fd({})).then(function (j) { sync(j.config); toast('Dihapus'); }).catch(function (e) { toast(e.message, 1); }); }
        $('#bgDel').addEventListener('click', function () { rm('bg'); });
        $('#musDel').addEventListener('click', function () { rm('music'); });

        $('#tcLock').addEventListener('change', function (e) {
            var on = e.target.checked;
            req(U.lock, fd({ lock: on ? 1 : 0 })).then(function () {
                $('#tcLockTxt').textContent = on ? 'Hanya Admin #1' : 'Semua root admin'; toast('Tersimpan');
            }).catch(function (er) { e.target.checked = !on; toast(er.message, 1); });
        });
    })();
    </script>
@endsection
TC_ADMIN
ok "view admin Theme ditulis"

# ---------------------------------------------------------------- CSS
cat > "$PANEL/public/theme-assets/theme.css" <<'TC_CSS'
/* =============== Claymorphism Theme (thema.sh) =============== */
:root{
  --tc-font:'Nunito','Segoe UI',ui-rounded,system-ui,sans-serif;
  --tc-r:24px;--tc-r2:16px;
  --tc-tx:#f4f1ff;--tc-mut:#b9b3d6;--tc-on-a:#150f2b;--tc-dim:.35;
  --tc-bg:#1b1730;--tc-s0:#231e3d;--tc-s1:#2c2650;--tc-s2:#38306a;--tc-a:#a78bfa;--tc-a2:#f0abfc;
  --tc-clay:8px 8px 22px rgba(0,0,0,.38),-5px -5px 16px rgba(255,255,255,.035),inset 3px 3px 8px rgba(255,255,255,.12),inset -5px -5px 12px rgba(0,0,0,.30);
  --tc-clay-sm:5px 5px 14px rgba(0,0,0,.34),-3px -3px 10px rgba(255,255,255,.03),inset 2px 2px 6px rgba(255,255,255,.12),inset -3px -3px 8px rgba(0,0,0,.28);
  --tc-inset:inset 5px 5px 11px rgba(0,0,0,.40),inset -4px -4px 9px rgba(255,255,255,.05);
}
:root[data-tc-palette=rose]{--tc-bg:#2a1622;--tc-s0:#351b2b;--tc-s1:#43233a;--tc-s2:#562d49;--tc-a:#fb7185;--tc-a2:#fdba74}
:root[data-tc-palette=ocean]{--tc-bg:#0f2230;--tc-s0:#153047;--tc-s1:#1b3d58;--tc-s2:#25506f;--tc-a:#38bdf8;--tc-a2:#67e8f9}
:root[data-tc-palette=mint]{--tc-bg:#10261f;--tc-s0:#163429;--tc-s1:#1d4435;--tc-s2:#285a46;--tc-a:#34d399;--tc-a2:#bef264}
:root[data-tc-palette=sunset]{--tc-bg:#2b1b12;--tc-s0:#38251a;--tc-s1:#48301f;--tc-s2:#5d3f28;--tc-a:#fb923c;--tc-a2:#fde047}
:root[data-tc-palette=graphite]{--tc-bg:#181b24;--tc-s0:#20242f;--tc-s1:#2a2f3d;--tc-s2:#363c4f;--tc-a:#818cf8;--tc-a2:#22d3ee}

html{background:var(--tc-bg)!important;color-scheme:dark}
body{background:transparent!important;color:var(--tc-tx);font-family:var(--tc-font)}
#app{background:transparent!important}
*{scrollbar-width:thin;scrollbar-color:var(--tc-s2) transparent}
::-webkit-scrollbar{width:10px;height:10px}::-webkit-scrollbar-thumb{background:var(--tc-s2);border-radius:99px;box-shadow:var(--tc-clay-sm)}::-webkit-scrollbar-track{background:transparent}
::selection{background:var(--tc-a);color:var(--tc-on-a)}

/* lenis */
html.lenis,html.lenis body{height:auto}.lenis.lenis-smooth{scroll-behavior:auto!important}
.lenis.lenis-stopped{overflow:hidden}

/* ---------- background layer + grain ---------- */
#tc-bg{position:fixed;inset:0;z-index:-1;overflow:hidden;pointer-events:none;background:var(--tc-bg)}
#tc-bg .tc-media{position:absolute;inset:0;width:100%;height:100%;object-fit:cover}
#tc-bg .tc-dim{position:absolute;inset:0;background:var(--tc-bg);opacity:var(--tc-dim)}
html:not(.tc-has-media) #tc-bg .tc-dim{opacity:0}
#tc-bg .tc-orbs{position:absolute;inset:-20%;background:
  radial-gradient(38% 38% at 18% 22%,color-mix(in srgb,var(--tc-a) 30%,transparent),transparent 70%),
  radial-gradient(34% 34% at 82% 28%,color-mix(in srgb,var(--tc-a2) 24%,transparent),transparent 70%),
  radial-gradient(40% 40% at 60% 85%,color-mix(in srgb,var(--tc-a) 22%,transparent),transparent 70%);
  animation:tc-drift 26s ease-in-out infinite alternate}
html.tc-has-media #tc-bg .tc-orbs{opacity:.35}
@keyframes tc-drift{to{transform:translate3d(4%,3%,0) rotate(6deg) scale(1.08)}}
#tc-grain{position:fixed;inset:-50%;z-index:9998;pointer-events:none;opacity:.075;mix-blend-mode:overlay;will-change:transform;
  background-image:url("data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='220' height='220'><filter id='n'><feTurbulence type='fractalNoise' baseFrequency='.85' numOctaves='2' stitchTiles='stitch'/><feColorMatrix values='0 0 0 0 1 0 0 0 0 1 0 0 0 0 1 0 0 0 .9 0'/></filter><rect width='100%' height='100%' filter='url(%23n)'/></svg>");
  animation:tc-grain 1s steps(6) infinite}
@keyframes tc-grain{0%{transform:translate(0,0)}20%{transform:translate(-4%,3%)}40%{transform:translate(3%,-5%)}60%{transform:translate(-5%,-2%)}80%{transform:translate(4%,4%)}100%{transform:translate(0,0)}}

/* ---------- micro animation ---------- */
a,button,.btn,.tc-s1,.tc-s2,.tc-accent,.tc-pop,input,select,textarea{transition:transform .28s cubic-bezier(.2,.8,.2,1),box-shadow .28s,filter .28s,background .28s,opacity .28s}
button:active,.btn:active,a.tc-s1:active,a.tc-s2:active{transform:scale(.97)}
a.tc-s1:hover,a.tc-s2:hover,button.tc-s1:hover,button.tc-s2:hover{transform:translateY(-3px);filter:brightness(1.08)}
.tc-accent:hover,.tc-pop:hover{filter:brightness(1.1)}
.tc-in{animation:tc-rise .55s cubic-bezier(.2,.8,.2,1) both}
@keyframes tc-rise{from{opacity:0;transform:translateY(16px)}to{opacity:1;transform:none}}

/* ---------- form controls (client + admin) ---------- */
input:not([type=checkbox]):not([type=radio]):not([type=range]):not([type=file]):not([type=hidden]):not([type=color]):not(.xterm-helper-textarea),
select,textarea:not(.xterm-helper-textarea),.form-control{
  background:var(--tc-s0)!important;color:var(--tc-tx)!important;border:0!important;border-radius:16px!important;
  box-shadow:var(--tc-inset)!important;outline:none!important}
input:not([type=checkbox]):not([type=radio]):not([type=range]):not(.xterm-helper-textarea):focus,select:focus,textarea:not(.xterm-helper-textarea):focus,.form-control:focus{
  box-shadow:var(--tc-inset),0 0 0 2px var(--tc-a)!important}
::placeholder{color:var(--tc-mut)!important;opacity:.75}
input:-webkit-autofill{-webkit-text-fill-color:var(--tc-tx);box-shadow:0 0 0 100px var(--tc-s0) inset!important}
input[type=checkbox],input[type=radio],input[type=range]{accent-color:var(--tc-a)}
.xterm-helper-textarea{background:transparent!important;box-shadow:none!important}
option{background:var(--tc-s1);color:var(--tc-tx)}

/* ---------- classes dari classifier (panel client) ---------- */
.tc-ground{background:transparent!important;box-shadow:none!important}
.tc-s0{background:color-mix(in srgb,var(--tc-s0) 94%,transparent)!important}
.tc-s1{background:color-mix(in srgb,var(--tc-s1) 92%,transparent)!important;box-shadow:var(--tc-clay)!important;border-radius:var(--tc-r)!important;border-color:transparent!important}
.tc-s2{background:color-mix(in srgb,var(--tc-s2) 94%,transparent)!important;box-shadow:var(--tc-clay-sm)!important;border-radius:var(--tc-r2)!important;border-color:transparent!important}
.tc-accent{background:linear-gradient(145deg,var(--tc-a2),var(--tc-a))!important;color:var(--tc-on-a)!important;box-shadow:var(--tc-clay-sm)!important;border-color:transparent!important}
.tc-accent *{color:var(--tc-on-a)!important}
.tc-pop{box-shadow:var(--tc-clay-sm)!important;border-color:transparent!important}
.tc-rs{border-radius:999px!important}.tc-rl{border-radius:22px!important}

/* ---------- bento grid (dashboard server) — urutan TIDAK diacak ---------- */
.tc-bento{display:grid!important;grid-template-columns:repeat(4,minmax(0,1fr));gap:18px;align-items:stretch}
.tc-bento>*{margin:0!important;min-width:0}
.tc-bento>*:not(a[href^="/server/"]){grid-column:1/-1}
.tc-bento>a[href^="/server/"]{height:100%}
.tc-bento>a[href^="/server/"]:nth-of-type(3n+1){grid-column:span 2}
@media(max-width:1100px){.tc-bento{grid-template-columns:repeat(2,minmax(0,1fr))}.tc-bento>a[href^="/server/"]:nth-of-type(3n+1){grid-column:auto}}
@media(max-width:640px){.tc-bento{grid-template-columns:1fr}}

/* ---------- console: tidak full layar ---------- */
.tc-console{height:clamp(280px,52vh,480px)!important;max-height:480px!important;overflow:hidden;border-radius:var(--tc-r)!important;box-shadow:var(--tc-clay)!important}
.tc-console .xterm-viewport{border-radius:var(--tc-r)}
.xterm{padding:10px}

/* ---------- halaman login ---------- */
html.tc-auth form{color:var(--tc-tx)}
html.tc-auth form :where(label,h1,h2,h3,p,span,div,a){color:inherit}
html.tc-auth form a{color:var(--tc-a2)}
html.tc-auth button[type=submit]{position:relative;min-height:48px;font-weight:800;letter-spacing:.08em;text-transform:uppercase}
button[data-tc-state]{color:transparent!important;pointer-events:none}
button[data-tc-state] *{opacity:0!important}
button[data-tc-state]::after{content:attr(data-tc-label);position:absolute;inset:0;display:grid;place-items:center;color:var(--tc-on-a);font-weight:800;letter-spacing:.1em}
button[data-tc-state=process]::after{padding-left:26px}
button[data-tc-state=process]::before{content:'';position:absolute;left:calc(50% - 64px);top:calc(50% - 9px);width:18px;height:18px;border-radius:50%;border:3px solid rgba(21,15,43,.25);border-top-color:var(--tc-on-a);animation:tc-spin .7s linear infinite}
button[data-tc-state=success]{background:linear-gradient(145deg,#bbf7d0,#34d399)!important}
@keyframes tc-spin{to{transform:rotate(360deg)}}
.grecaptcha-badge{visibility:hidden!important;opacity:0!important;pointer-events:none!important}
.tc-eye-host{position:relative}
.tc-eye{position:absolute;z-index:3;width:36px;height:36px;padding:0;border:0;border-radius:12px;background:var(--tc-s2);color:var(--tc-tx);display:grid;place-items:center;cursor:pointer;box-shadow:var(--tc-clay-sm)}
.tc-eye:hover{filter:brightness(1.15)}

/* ---------- tombol musik ---------- */
#tc-music{position:fixed;right:18px;bottom:18px;z-index:9999;width:54px;height:54px;border:0;border-radius:20px;cursor:pointer;padding:0;
  background:linear-gradient(145deg,var(--tc-a2),var(--tc-a));color:var(--tc-on-a);box-shadow:var(--tc-clay);font:800 18px var(--tc-font);display:grid;place-items:center}
#tc-music:hover{filter:brightness(1.1)}
#tc-music b{font-weight:800;letter-spacing:-.02em;transition:opacity .2s}
#tc-music .eq{position:absolute;inset:0;display:flex;align-items:flex-end;justify-content:center;gap:3px;padding-bottom:9px;opacity:0;transition:opacity .25s}
#tc-music .eq u{width:4px;height:5px;border-radius:3px;background:var(--tc-on-a);animation:tc-eq .9s ease-in-out infinite alternate}
#tc-music .eq u:nth-child(2){animation-delay:.2s}#tc-music .eq u:nth-child(3){animation-delay:.4s}
#tc-music.on .eq{opacity:.9}#tc-music.on b{opacity:.18}
#tc-music i{position:absolute;inset:-4px;border-radius:24px;border:2px solid var(--tc-a);opacity:0;pointer-events:none}
@keyframes tc-eq{from{height:4px}to{height:22px}}

/* =================== ADMIN (AdminLTE) — semua menu =================== */
.wrapper,.content-wrapper,.right-side,.main-footer{background:transparent!important;border:0!important;color:var(--tc-tx)!important}
.main-footer{color:var(--tc-mut)!important}
.main-header .logo,.main-header .navbar{background:var(--tc-s0)!important;border:0!important;color:var(--tc-tx)!important;box-shadow:0 8px 24px rgba(0,0,0,.25)}
.main-header .navbar .nav>li>a,.main-header .navbar .sidebar-toggle,.main-header .logo{color:var(--tc-tx)!important}
.main-header .navbar .nav>li>a:hover,.main-header .navbar .sidebar-toggle:hover{background:var(--tc-s1)!important}
.main-sidebar,.left-side{background:var(--tc-s0)!important;box-shadow:8px 0 30px rgba(0,0,0,.28)}
.sidebar-menu>li>a{border-left:0!important;border-radius:16px;margin:3px 10px;padding:11px 14px;color:var(--tc-mut)!important;background:transparent!important}
.sidebar-menu>li:hover>a{background:var(--tc-s1)!important;color:var(--tc-tx)!important}
.sidebar-menu>li.active>a{background:linear-gradient(145deg,var(--tc-a2),var(--tc-a))!important;color:var(--tc-on-a)!important;box-shadow:var(--tc-clay-sm);font-weight:800}
.sidebar-menu>li.header{background:transparent!important;color:var(--tc-mut)!important;letter-spacing:.12em;font-size:11px}
.sidebar-menu>li>.treeview-menu{background:transparent!important}
.user-panel>.info,.user-panel>.info>a{color:var(--tc-tx)!important}
.content-header>h1,.content-header>h1>small,h1,h2,h3,h4,h5,h6,.box-title,label,.control-label{color:var(--tc-tx)!important}
.content-header>.breadcrumb{background:transparent!important}.breadcrumb>li,.breadcrumb>li>a{color:var(--tc-mut)!important}
.content a:not(.btn):not(.small-box-footer):not(.label){color:var(--tc-a)}
.text-muted,small,.help-block{color:var(--tc-mut)!important}
hr{border-color:rgba(255,255,255,.08)}

.box,.info-box,.nav-tabs-custom,.callout,.alert,.well,.panel,.popover,.dropdown-menu,.list-group-item,.timeline-item,.modal-content{
  background:color-mix(in srgb,var(--tc-s1) 92%,transparent)!important;color:var(--tc-tx)!important;border:0!important;
  border-radius:var(--tc-r)!important;box-shadow:var(--tc-clay)!important}
.box{border-top:0!important}
.box.box-primary,.box.box-info{box-shadow:var(--tc-clay),inset 0 3px 0 var(--tc-a)!important}
.box.box-success{box-shadow:var(--tc-clay),inset 0 3px 0 #34d399!important}
.box.box-danger{box-shadow:var(--tc-clay),inset 0 3px 0 #fb7185!important}
.box.box-warning{box-shadow:var(--tc-clay),inset 0 3px 0 #fbbf24!important}
.box-header,.box-body,.box-footer,.box-header.with-border{background:transparent!important;color:var(--tc-tx)!important}
.box-header.with-border,.box-footer{border-color:rgba(255,255,255,.07)!important}
.box-body{border-radius:var(--tc-r)}
.well{background:var(--tc-s0)!important;box-shadow:var(--tc-inset)!important;border-radius:18px!important}
.callout,.alert{border-left:6px solid var(--tc-a)!important;border-radius:18px!important;box-shadow:var(--tc-clay-sm)!important}
.callout-danger,.alert-danger{border-left-color:#fb7185!important}.callout-warning,.alert-warning{border-left-color:#fbbf24!important}
.callout-success,.alert-success{border-left-color:#34d399!important}
.bg-gray,.bg-white,.bg-gray-light{background:var(--tc-s2)!important;color:var(--tc-tx)!important}
.small-box{border-radius:var(--tc-r)!important;box-shadow:var(--tc-clay)!important;overflow:hidden}
.small-box.bg-aqua,.small-box.bg-light-blue,.small-box.bg-blue{background:linear-gradient(145deg,var(--tc-a2),var(--tc-a))!important;color:var(--tc-on-a)!important}
.small-box.bg-aqua *,.small-box.bg-light-blue *,.small-box.bg-blue *{color:var(--tc-on-a)!important}
.small-box>.small-box-footer{background:rgba(0,0,0,.14)!important}
.info-box-icon{border-radius:var(--tc-r) 0 0 var(--tc-r)!important}
.info-box-text,.info-box-number{color:var(--tc-tx)!important}

.table>thead>tr>th,.table>tbody>tr>td,.table>tbody>tr>th,.table>tfoot>tr>td,.table>tfoot>tr>th{border-color:rgba(255,255,255,.06)!important;color:var(--tc-tx);background:transparent}
.table>thead>tr>th{color:var(--tc-mut);text-transform:uppercase;font-size:11px;letter-spacing:.08em}
.table-striped>tbody>tr:nth-of-type(odd){background:rgba(255,255,255,.03)!important}
.table-hover>tbody>tr:hover{background:rgba(255,255,255,.07)!important}
.table-bordered{border:0!important}
.table-responsive{border:0!important}

.btn{border:0!important;border-radius:999px!important;font-weight:700;padding:7px 18px;box-shadow:var(--tc-clay-sm)!important}
.btn-xs,.btn-sm{padding:4px 12px}
.btn:hover{transform:translateY(-2px);filter:brightness(1.08)}
.btn-default{background:var(--tc-s2)!important;color:var(--tc-tx)!important}
.btn-primary,.btn-info{background:linear-gradient(145deg,var(--tc-a2),var(--tc-a))!important;color:var(--tc-on-a)!important}
.btn-success{background:linear-gradient(145deg,#bbf7d0,#22c55e)!important;color:#06240f!important}
.btn-danger{background:linear-gradient(145deg,#fda4af,#ef4444)!important;color:#2a0509!important}
.btn-warning{background:linear-gradient(145deg,#fde68a,#f59e0b)!important;color:#2e1c00!important}
.btn.disabled,.btn[disabled]{opacity:.5}
.input-group .form-control,.input-group-addon,.input-group-btn>.btn{border-radius:16px!important}
.input-group-addon{background:var(--tc-s2)!important;color:var(--tc-tx)!important;border:0!important;box-shadow:var(--tc-clay-sm)!important}
/* toolbar header: judul + search + tombol cari + Create New (semua menu admin) */
.box-header{display:flex;flex-wrap:wrap;align-items:center;gap:10px 14px}
.box-header::before,.box-header::after{display:none!important}
.box-header .box-title{margin:0;flex:1 1 auto}
.box-header .box-tools{position:static!important;float:none!important;margin:0!important;display:flex;align-items:center;flex:0 1 auto;max-width:100%}
.box-header .box-tools form{margin:0;width:100%}
.box-header .box-tools .input-group{display:flex!important;align-items:center;gap:8px;width:100%!important;float:none!important}
.box-header .box-tools .input-group .form-control{flex:1 1 140px;min-width:0;width:auto!important;float:none!important;height:36px;margin:0!important}
.box-header .box-tools .input-group-btn{display:flex!important;width:auto!important;gap:8px;align-items:center;white-space:nowrap}
.box-header .box-tools .input-group-btn>.btn,.box-header .box-tools .input-group-btn a .btn,.box-header .box-tools>.btn{margin:0!important;float:none}
@media(max-width:767px){.box-header .box-tools{width:100%}}
.form-control[disabled],.form-control[readonly]{opacity:.7}
.has-error .form-control{box-shadow:var(--tc-inset),0 0 0 2px #fb7185!important}

.nav-tabs-custom>.nav-tabs{border-bottom:0!important;padding:12px 12px 0;margin:0}
.nav-tabs-custom>.nav-tabs>li{border-top:0!important;margin-bottom:0}
.nav-tabs-custom>.nav-tabs>li>a{border:0!important;border-radius:999px!important;margin:0 4px 6px 0;background:transparent!important;color:var(--tc-mut)!important}
.nav-tabs-custom>.nav-tabs>li.active>a,.nav-tabs-custom>.nav-tabs>li>a:hover{background:var(--tc-s2)!important;color:var(--tc-tx)!important;box-shadow:var(--tc-clay-sm)}
.nav-tabs-custom>.tab-content{background:transparent!important}
.nav-pills>li>a{border-radius:999px!important;color:var(--tc-mut)}.nav-pills>li.active>a{background:var(--tc-a)!important;color:var(--tc-on-a)!important}

.pagination>li>a,.pagination>li>span{background:var(--tc-s2)!important;border:0!important;color:var(--tc-tx)!important;border-radius:12px!important;margin:0 3px;box-shadow:var(--tc-clay-sm)}
.pagination>.active>a,.pagination>.active>span{background:linear-gradient(145deg,var(--tc-a2),var(--tc-a))!important;color:var(--tc-on-a)!important}
.label,.badge{border-radius:999px!important;padding:.38em .85em;font-weight:800;box-shadow:var(--tc-clay-sm)}
.label-default{background:var(--tc-s2)!important;color:var(--tc-tx)!important}
.label-primary,.label-info{background:linear-gradient(145deg,var(--tc-a2),var(--tc-a))!important;color:var(--tc-on-a)!important}
.progress{background:var(--tc-s0)!important;box-shadow:var(--tc-inset);border-radius:999px!important;overflow:hidden}
.progress-bar{background:linear-gradient(90deg,var(--tc-a),var(--tc-a2))!important}
pre,code,kbd{background:var(--tc-s0)!important;color:var(--tc-a2)!important;border:0!important;border-radius:12px;box-shadow:none}

.modal-header,.modal-footer{border-color:rgba(255,255,255,.07)!important;background:transparent!important}
.modal-content{box-shadow:var(--tc-clay),0 30px 80px rgba(0,0,0,.5)!important}
.modal-backdrop.in{opacity:.6}.close{color:var(--tc-tx)!important;text-shadow:none!important;opacity:.8}
.dropdown-menu>li>a{color:var(--tc-tx)!important;border-radius:12px;margin:2px 6px}
.dropdown-menu>li>a:hover{background:var(--tc-s2)!important}
.dropdown-menu .divider{background:rgba(255,255,255,.08)}

.select2-container--default .select2-selection--single,.select2-container--default .select2-selection--multiple{background:var(--tc-s0)!important;border:0!important;border-radius:16px!important;box-shadow:var(--tc-inset)!important;min-height:36px}
.select2-container--default .select2-selection--single .select2-selection__rendered,.select2-container--default .select2-selection--multiple .select2-selection__rendered{color:var(--tc-tx)!important}
.select2-container--default .select2-selection__placeholder{color:var(--tc-mut)!important}
.select2-container--default .select2-selection--single .select2-selection__arrow b{border-color:var(--tc-mut) transparent transparent!important}
.select2-container--default.select2-container--focus .select2-selection--multiple,.select2-container--default.select2-container--open .select2-selection--single{box-shadow:var(--tc-inset),0 0 0 2px var(--tc-a)!important}
.select2-container--default .select2-selection--multiple .select2-selection__choice{background:var(--tc-s2)!important;border:0!important;color:var(--tc-tx)!important;border-radius:999px!important;padding:0 10px;box-shadow:var(--tc-clay-sm)}
.select2-container--default .select2-selection--multiple .select2-selection__choice__remove{color:var(--tc-mut)!important}
.select2-dropdown{background:var(--tc-s1)!important;border:0!important;border-radius:18px!important;box-shadow:var(--tc-clay),0 20px 50px rgba(0,0,0,.45)!important;overflow:hidden;color:var(--tc-tx)}
.select2-search--dropdown{background:transparent!important;padding:8px}
.select2-search--dropdown .select2-search__field,.select2-search--inline .select2-search__field{background:var(--tc-s0)!important;color:var(--tc-tx)!important;border:0!important;border-radius:12px!important;box-shadow:var(--tc-inset)!important}
.select2-container--default .select2-results__option{color:var(--tc-tx)!important;padding:8px 14px;background:transparent}
.select2-container--default .select2-results__option--highlighted[aria-selected]{background:var(--tc-a)!important;color:var(--tc-on-a)!important}
.select2-container--default .select2-results__option[aria-selected=true]{background:var(--tc-s2)!important}
.bootstrap-tagsinput{background:var(--tc-s0)!important;border:0!important;box-shadow:var(--tc-inset)!important;border-radius:16px!important;color:var(--tc-tx)!important}
.dataTables_wrapper,.dataTables_filter label,.dataTables_info{color:var(--tc-tx)!important}

/* ---------- halaman admin Theme: bento grid TETAP ---------- */
.tcp{display:grid;gap:22px;grid-template-columns:repeat(12,minmax(0,1fr));align-items:stretch;
  grid-template-areas:"lock lock lock lock pal pal pal pal pal pal pal pal" "bg bg bg bg bg bg mus mus mus mus mus mus"}
.tcp-lock{grid-area:lock}.tcp-pal{grid-area:pal}.tcp-bg{grid-area:bg}.tcp-mus{grid-area:mus}
.tcp-card{background:color-mix(in srgb,var(--tc-s1) 92%,transparent);border-radius:30px;box-shadow:var(--tc-clay);padding:24px;min-width:0;display:flex;flex-direction:column;gap:14px}
.tcp-card h3{margin:0;font-size:18px;font-weight:800}.tcp-card p{margin:0;color:var(--tc-mut);font-size:13px;line-height:1.5}
.tcp fieldset{border:0;padding:0;margin:0;min-width:0;display:flex;flex-direction:column;gap:14px;flex:1}
.tcp fieldset:disabled{opacity:.55;pointer-events:none}
.tcp-row{display:flex;gap:10px;flex-wrap:wrap;align-items:center}
.tcp-lbl{display:flex;justify-content:space-between;margin:0;font-size:13px;color:var(--tc-mut)!important}
.tcp input[type=range]{width:100%}
.tcp-sws{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:14px}
.tcp-sw{height:92px;border:0;border-radius:24px;cursor:pointer;color:#150f2b;font:800 15px var(--tc-font);text-align:left;padding:14px;box-shadow:var(--tc-clay-sm);display:flex;flex-direction:column;justify-content:flex-end}
.tcp-sw small{color:#150f2b!important;opacity:.8;font-weight:800;font-size:11px}
.tcp input[type=file]{display:none!important}
.tcp .btn{display:inline-flex;align-items:center;justify-content:center;cursor:pointer;margin:0}
.tcp-row b{font-size:14px}
.tcp-sw:hover{transform:translateY(-3px)}.tcp-sw.on{outline:3px solid var(--tc-tx);outline-offset:3px}
.tcp-thumb{height:150px;border-radius:22px;overflow:hidden;background:var(--tc-s0);box-shadow:var(--tc-inset);display:grid;place-items:center;color:var(--tc-mut);font-size:13px}
.tcp-thumb img,.tcp-thumb video{width:100%;height:100%;object-fit:cover}
.tcp-prog{height:8px;border-radius:99px;background:var(--tc-s0);box-shadow:var(--tc-inset);overflow:hidden;opacity:0;transition:opacity .25s}
.tcp-prog.on{opacity:1}.tcp-prog div{height:100%;width:0;border-radius:99px;background:linear-gradient(90deg,var(--tc-a),var(--tc-a2));transition:width .2s}
.tcp-switch{position:relative;width:64px;height:34px;flex:none;margin:0}
.tcp-switch input{position:absolute;inset:0;width:100%;height:100%;opacity:0;z-index:2;cursor:pointer;margin:0}
.tcp-switch i{position:absolute;inset:0;border-radius:99px;background:var(--tc-s0);box-shadow:var(--tc-inset);transition:.3s}
.tcp-switch i::after{content:'';position:absolute;top:4px;left:4px;width:26px;height:26px;border-radius:50%;background:linear-gradient(145deg,#fff,#cfc7f5);box-shadow:var(--tc-clay-sm);transition:left .3s cubic-bezier(.2,.9,.3,1.3)}
.tcp-switch input:checked+i{background:linear-gradient(145deg,var(--tc-a2),var(--tc-a))}
.tcp-switch input:checked+i::after{left:34px}
.tcp-switch input:disabled{cursor:not-allowed}.tcp-switch input:disabled+i{opacity:.5}
#tcp-toast{position:fixed;left:50%;bottom:26px;transform:translate(-50%,20px);z-index:10000;padding:12px 22px;border-radius:999px;background:var(--tc-s2);color:var(--tc-tx);box-shadow:var(--tc-clay);font-weight:700;opacity:0;pointer-events:none;transition:.3s}
#tcp-toast.on{opacity:1;transform:translate(-50%,0)}#tcp-toast.bad{background:#7f1d2d}
@media(max-width:991px){.tcp{grid-template-columns:1fr;grid-template-areas:"lock" "pal" "bg" "mus"}}
@media(max-width:560px){.tcp-sws{grid-template-columns:repeat(2,minmax(0,1fr))}}

@media(prefers-reduced-motion:reduce){#tc-grain,#tc-bg .tc-orbs,.tc-in{animation:none!important}*{transition-duration:.01ms!important}}
TC_CSS
ok "CSS ditulis"

# ---------------------------------------------------------------- JS
cat > "$PANEL/public/theme-assets/theme.js" <<'TC_JS'
/* =============== Claymorphism Theme runtime (thema.sh) =============== */
(function () {
  'use strict';
  var TC = window.__TC || {}, D = document, W = window, R = D.documentElement;
  var $ = function (s, c) { return (c || D).querySelector(s); };
  var $$ = function (s, c) { return Array.prototype.slice.call((c || D).querySelectorAll(s)); };
  var isAdmin = function () { return location.pathname.indexOf('/admin') === 0; };
  var isAuth = function () { return location.pathname.indexOf('/auth') === 0; };
  var reduce = W.matchMedia && W.matchMedia('(prefers-reduced-motion: reduce)').matches;
  function ready(fn) { D.readyState === 'loading' ? D.addEventListener('DOMContentLoaded', fn) : fn(); }

  /* ---------- loader library (lokal dulu, CDN sebagai cadangan) ---------- */
  function load(urls) {
    return new Promise(function (res) {
      var i = 0;
      (function next() {
        if (i >= urls.length) return res(false);
        var s = D.createElement('script'); s.src = urls[i++]; s.async = true;
        s.onload = function () { res(true); };
        s.onerror = function () { s.remove(); next(); };
        D.head.appendChild(s);
      })();
    });
  }
  var V = '/theme-assets/vendor/';
  var libs = Promise.all([
    load([V + 'gsap.min.js', 'https://cdnjs.cloudflare.com/ajax/libs/gsap/3.12.5/gsap.min.js']),
    load([V + 'lenis.min.js', 'https://cdn.jsdelivr.net/npm/lenis@1/dist/lenis.min.js']),
    load([V + 'motion.js', 'https://cdn.jsdelivr.net/npm/motion@11/dist/motion.js'])
  ]);

  /* ---------- route change hook (SPA) ---------- */
  ['pushState', 'replaceState'].forEach(function (m) {
    var o = history[m];
    history[m] = function () { var r = o.apply(this, arguments); W.dispatchEvent(new Event('tc:route')); return r; };
  });
  W.addEventListener('popstate', function () { W.dispatchEvent(new Event('tc:route')); });
  W.addEventListener('tc:route', function () { R.classList.toggle('tc-auth', isAuth()); setTimeout(misc, 80); });

  /* ---------- LOGIN → PROSES → BERHASIL MASUK ---------- */
  var loginTimer;
  function setState(btn, st) {
    if (!btn) return;
    if (!st) { btn.removeAttribute('data-tc-state'); btn.removeAttribute('data-tc-label'); return; }
    btn.setAttribute('data-tc-state', st);
    btn.setAttribute('data-tc-label', st === 'process' ? 'PROSES' : 'BERHASIL MASUK');
  }
  function loginBtn() { return $('form button[type=submit]'); }
  D.addEventListener('submit', function (e) {
    if (!isAuth()) return;
    setState($('button[type=submit]', e.target), 'process');   // = cek reCAPTCHA + kirim login
    clearTimeout(loginTimer);
    loginTimer = setTimeout(function () { setState(loginBtn(), null); }, 30000);
  }, true);
  (function hookXHR() {
    var o = XMLHttpRequest.prototype.open, s = XMLHttpRequest.prototype.send;
    XMLHttpRequest.prototype.open = function (m, u) { this.__tcu = String(u || ''); return o.apply(this, arguments); };
    XMLHttpRequest.prototype.send = function () {
      if (/\/auth\/login/.test(this.__tcu || '')) {
        var x = this;
        x.addEventListener('loadend', function () {
          var okk = false;
          try { var j = JSON.parse(x.responseText); okk = x.status < 300 && j.data && j.data.complete === true; } catch (e) {}
          clearTimeout(loginTimer);
          setState(loginBtn(), okk ? 'success' : null);
        });
      }
      return s.apply(this, arguments);
    };
  })();

  function hideRecaptchaText() {
    if (!isAuth() || !D.body) return;
    var w = D.createTreeWalker(D.body, NodeFilter.SHOW_TEXT, null), n, hit = [];
    while ((n = w.nextNode())) {
      var p = n.parentElement;
      if (p && !/^(SCRIPT|STYLE|NOSCRIPT)$/.test(p.tagName) && /recaptcha/i.test(n.nodeValue)) hit.push(p);
    }
    hit.forEach(function (el) {
      var t = el;
      while (t.parentElement && t.parentElement.textContent.length < 140 && !t.parentElement.querySelector('input,button,form,img')) t = t.parentElement;
      if (t.querySelector('input,button,form')) return;
      t.style.setProperty('display', 'none', 'important');
    });
  }

  /* ---------- tombol lihat password ---------- */
  var EYE = '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M1 12s4-8 11-8 11 8 11 8-4 8-11 8S1 12 1 12z"/><circle cx="12" cy="12" r="3"/></svg>';
  var EYE_OFF = '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M17.9 17.9A10.9 10.9 0 0 1 12 20C5 20 1 12 1 12a18.5 18.5 0 0 1 5.1-5.9M9.9 4.2A9.1 9.1 0 0 1 12 4c7 0 11 8 11 8a18.5 18.5 0 0 1-2.2 3.2M14.1 14.1a3 3 0 1 1-4.2-4.2"/><path d="M1 1l22 22"/></svg>';
  function place(i, b) {
    b.style.top = (i.offsetTop + (i.offsetHeight - 36) / 2) + 'px';
    b.style.left = (i.offsetLeft + i.offsetWidth - 44) + 'px';
  }
  function eyes() {
    $$('input[type=password],input[data-tc-pw]').forEach(function (i) {
      if (i.closest('.tc-skip') || !i.parentElement) return;
      if (i.__tcEye && i.__tcEye.isConnected) { place(i, i.__tcEye); return; }
      i.setAttribute('data-tc-pw', '1');
      i.parentElement.classList.add('tc-eye-host');
      i.style.paddingRight = '52px';
      var b = D.createElement('button');
      b.type = 'button'; b.className = 'tc-eye tc-skip'; b.setAttribute('aria-label', 'Lihat password'); b.innerHTML = EYE;
      b.addEventListener('click', function () {
        var show = i.type === 'password';
        i.type = show ? 'text' : 'password'; b.innerHTML = show ? EYE_OFF : EYE;
      });
      i.parentElement.appendChild(b); i.__tcEye = b; place(i, b);
      if (W.ResizeObserver) new ResizeObserver(function () { place(i, b); }).observe(i);
    });
  }

  /* ---------- classifier: panel client (class hashed → deteksi dari warna) ---------- */
  var decided = new WeakMap(), work = [], pending = false;
  var SKIP = { HTML: 1, HEAD: 1, BODY: 1, SCRIPT: 1, STYLE: 1, LINK: 1, META: 1, SVG: 1, PATH: 1, G: 1, CIRCLE: 1, RECT: 1, CANVAS: 1, VIDEO: 1, IMG: 1, INPUT: 1, TEXTAREA: 1, SELECT: 1, OPTION: 1, AUDIO: 1, BR: 1, HR: 1 };
  function hue(r, g, b) {
    var mx = Math.max(r, g, b), mn = Math.min(r, g, b), d = mx - mn, h = 0;
    if (!d) return 0;
    if (mx === r) h = ((g - b) / d) % 6; else if (mx === g) h = (b - r) / d + 2; else h = (r - g) / d + 4;
    h = Math.round(h * 60); return h < 0 ? h + 360 : h;
  }
  function apply1(el, d) { el.classList.add(d[0]); if (d[1]) el.classList.add(d[1]); }
  function classify(el) {
    if (SKIP[el.tagName.toUpperCase()] || el.closest('.tc-skip,#tc-bg,#tc-music,.xterm')) return;
    var d = decided.get(el);
    if (d) { if (!el.classList.contains(d[0])) apply1(el, d); return; }
    var cs = getComputedStyle(el), m = cs.backgroundColor.match(/rgba?\(([^)]+)\)/);
    if (!m) return;
    var p = m[1].split(/[\s,\/]+/).map(parseFloat), a = p.length > 3 ? p[3] : 1;
    if (a < .95) return;
    var r = p[0], g = p[1], b = p[2], mx = Math.max(r, g, b), mn = Math.min(r, g, b), L = (.2126 * r + .7152 * g + .0722 * b) / 255, sat = mx - mn;
    var rc = el.getBoundingClientRect(); if (rc.width < 2 || rc.height < 2) return;
    var c1, c2 = '';
    if (rc.width >= W.innerWidth * .9 && rc.height >= W.innerHeight * .75) c1 = 'tc-ground';
    else if (sat > 70 && mx > 90) { var h = hue(r, g, b); c1 = (h >= 170 && h <= 270) ? 'tc-accent' : 'tc-pop'; c2 = rc.height <= 64 ? 'tc-rs' : 'tc-rl'; }
    else if (L < .5) c1 = L < .12 ? 'tc-s0' : (L < .25 ? 'tc-s1' : 'tc-s2');
    else if (isAuth() && L > .8 && sat < 30 && rc.width > 200) c1 = 'tc-s1';
    else return;
    d = [c1, c2]; decided.set(el, d); apply1(el, d);
  }
  function enqueue(n) {
    if (isAdmin() || n.nodeType !== 1) return;
    work.push(n); var k = n.getElementsByTagName('*'); for (var i = 0; i < k.length; i++) work.push(k[i]);
    if (!pending) { pending = true; requestAnimationFrame(flush); }
  }
  function flush() {
    var budget = 450;
    while (work.length && budget-- > 0) { var n = work.shift(); if (n.isConnected) { try { classify(n); } catch (e) {} } }
    if (work.length) requestAnimationFrame(flush); else pending = false;
  }

  /* ---------- bento + console ---------- */
  function bento() {
    var dash = location.pathname === '/' || location.pathname === '/dashboard';
    $$('.tc-bento').forEach(function (e) { if (!dash) e.classList.remove('tc-bento'); });
    if (!dash) return;
    var rows = $$('a[href]').filter(function (a) { return /^\/server\/[^\/]+\/?$/.test(a.getAttribute('href')); });
    rows.forEach(function (a) { if (a.parentElement) a.parentElement.classList.add('tc-bento'); });
  }
  function consoleFit() {
    var x = $('.xterm'); if (!x) return;
    var host = x.parentElement && x.parentElement.parentElement;
    var outer = x.parentElement && x.parentElement.closest('[class*="erminal"]');
    var t = outer && outer !== x ? outer : host;
    if (!t || t.classList.contains('tc-console')) return;
    t.classList.add('tc-console'); t.setAttribute('data-lenis-prevent', '');
    setTimeout(function () { W.dispatchEvent(new Event('resize')); }, 200);
  }

  /* ---------- admin: menu Theme + allocation otomatis ---------- */
  function adminTweaks() {
    if (!$('#tc-nav')) {
      var a = $('.sidebar-menu a[href$="/admin/api"]') || $('.sidebar-menu a[href$="/admin/settings"]');
      var li = D.createElement('li'); li.id = 'tc-nav';
      var on = location.pathname.indexOf('/admin/theme') === 0;
      if (on) { $$('.sidebar-menu li.active').forEach(function (e) { e.classList.remove('active'); }); li.className = 'active'; }
      li.innerHTML = '<a href="/admin/theme"><i class="fa fa-paint-brush"></i> <span>Theme</span></a>';
      if (a && a.closest('li')) a.closest('li').insertAdjacentElement('afterend', li);
      else { var m = $('.sidebar-menu'); if (m) m.appendChild(li); }
    }
    var J = W.jQuery;
    // Create Server: default allocation otomatis terisi
    var al = $('#pAllocation');
    if (al && !al.__tc) {
      al.__tc = 1;
      var fill = function () {
        if (al.value) return;
        var o = $$('option', al).filter(function (x) { return x.value; });
        if (!o.length) return;
        if (J) J(al).val(o[0].value).trigger('change'); else al.value = o[0].value;
      };
      new MutationObserver(fill).observe(al, { childList: true });
      var f = al.closest('form'); if (f) f.addEventListener('submit', fill, true);
    }
    // Node → Allocation: IP & port otomatis jika kosong
    var ip = $('select[name="allocation_ip"]'), pt = $('[name^="allocation_ports"]');
    if (ip && pt && !ip.__tc) {
      ip.__tc = 1;
      var f2 = ip.closest('form');
      if (f2) f2.addEventListener('submit', function () {
        if (!J) return;
        if (!J(ip).val() || !J(ip).val().length) {
          var o = $$('option', ip).filter(function (x) { return x.value; });
          if (o.length) J(ip).val(o[0].value).trigger('change');
        }
        var pv = J(pt).val();
        if (!pv || !pv.length) J(pt).append(new Option('25565-25575', '25565-25575', true, true)).trigger('change');
      }, true);
    }
  }

  /* ---------- animasi masuk (Motion + fallback CSS) ---------- */
  function enter() {
    if (isAdmin()) return;
    var els = $$('.tc-s1:not([data-tc-in])').slice(0, 28);
    if (!els.length) return;
    els.forEach(function (e) { e.setAttribute('data-tc-in', '1'); });
    if (reduce) return;
    if (W.Motion && W.Motion.animate) {
      try { W.Motion.animate(els, { opacity: [0, 1], translate: ['0 16px', '0 0'] }, { duration: .55, delay: W.Motion.stagger ? W.Motion.stagger(.045) : 0, ease: [.22, .9, .28, 1] }); return; } catch (e) {}
    }
    els.forEach(function (e) { e.classList.add('tc-in'); });
  }

  var mt;
  function misc() {
    if (isAdmin()) adminTweaks(); else { bento(); consoleFit(); }
    eyes(); hideRecaptchaText(); enter();
  }
  function scheduleMisc() { clearTimeout(mt); mt = setTimeout(misc, 90); }

  /* ---------- background layer ---------- */
  function buildBg() {
    if ($('#tc-bg')) return;
    var bg = D.createElement('div'); bg.id = 'tc-bg'; bg.className = 'tc-skip';
    bg.innerHTML = '<div class="tc-orbs"></div><div class="tc-dim"></div>';
    D.body.insertBefore(bg, D.body.firstChild);
    var g = D.createElement('div'); g.id = 'tc-grain'; g.className = 'tc-skip'; D.body.appendChild(g);
  }
  function applyBg() {
    var host = $('#tc-bg'); if (!host) return;
    var b = TC.bg, cur = $('.tc-media', host);
    if (!b || !b.file) { if (cur) cur.remove(); R.classList.remove('tc-has-media'); return; }
    if (cur && cur.dataset.f === b.file) return;
    if (cur) cur.remove();
    var m;
    if (b.type === 'video') {
      m = D.createElement('video');
      m.muted = true; m.defaultMuted = true; m.volume = 0; m.loop = true; m.autoplay = true; m.playsInline = true;
      m.setAttribute('muted', ''); m.setAttribute('playsinline', ''); m.disablePictureInPicture = true;
    } else m = D.createElement('img');
    m.className = 'tc-media'; m.dataset.f = b.file; m.src = '/theme-media/' + b.file;
    host.insertBefore(m, host.firstChild);
    if (b.type === 'video') { var p = m.play(); if (p && p.catch) p.catch(function () {}); }
    R.classList.add('tc-has-media');
  }

  /* ---------- musik latar (suara sudah diekstrak ffmpeg di server) ---------- */
  var au, mbtn, tabId = (function () { try { return sessionStorage.tcTab || (sessionStorage.tcTab = Math.random().toString(36).slice(2)); } catch (e) { return 'x'; } })();
  var armed = false, hbTimer, lastSave = 0;
  function ls(k, v) { try { if (v === undefined) return localStorage.getItem(k); localStorage.setItem(k, v); } catch (e) {} }
  function initials() {
    var w = String(TC.appName || 'Pterodactyl').replace(/[^\p{L}\p{N}\s]/gu, ' ').trim().split(/\s+/).filter(Boolean);
    if (!w.length) return 'P';
    var f = function (s) { return Array.from(s)[0]; };
    return (w.length === 1 ? f(w[0]) : f(w[0]) + f(w[1])).toUpperCase();
  }
  function art() {
    var ini = initials(), c = D.createElement('canvas'); c.width = c.height = 512;
    var x = c.getContext('2d'), s = getComputedStyle(R), g = x.createLinearGradient(0, 0, 512, 512);
    g.addColorStop(0, s.getPropertyValue('--tc-a2').trim() || '#f0abfc'); g.addColorStop(1, s.getPropertyValue('--tc-a').trim() || '#a78bfa');
    x.fillStyle = g; x.beginPath();
    var r = 120; x.moveTo(r, 0); x.arcTo(512, 0, 512, 512, r); x.arcTo(512, 512, 0, 512, r); x.arcTo(0, 512, 0, 0, r); x.arcTo(0, 0, 512, 0, r); x.closePath(); x.fill();
    x.fillStyle = '#150f2b'; x.font = '800 ' + (ini.length > 1 ? 210 : 270) + 'px Nunito,Segoe UI,sans-serif'; x.textAlign = 'center'; x.textBaseline = 'middle';
    x.fillText(ini, 256, 276); return c.toDataURL('image/png');
  }
  function mediaMeta() {
    if (!('mediaSession' in navigator) || !W.MediaMetadata) return;
    try {
      navigator.mediaSession.metadata = new MediaMetadata({ title: TC.appName || 'Panel', artist: 'Background music', album: TC.appName || 'Panel', artwork: [{ src: art(), sizes: '512x512', type: 'image/png' }] });
      navigator.mediaSession.setActionHandler('play', function () { userPlay(); });
      navigator.mediaSession.setActionHandler('pause', function () { userPause(); });
    } catch (e) {}
  }
  function canPlay() { var v = (ls('tcHB') || '').split('|'); return !v[0] || v[0] === tabId || Date.now() - (+v[1] || 0) > 2500; }
  function userPaused() { return ls('tcP') === '1'; }
  function setOn(on) {
    if (mbtn) mbtn.classList.toggle('on', on);
    clearInterval(hbTimer);
    if (on) { var hb = function () { ls('tcHB', tabId + '|' + Date.now()); }; hb(); hbTimer = setInterval(hb, 1000); }
  }
  function start() {
    if (!au || !au.src || userPaused() || !canPlay()) return;
    var p = au.play();
    if (p && p.then) p.then(function () { setOn(true); }).catch(arm);
  }
  function arm() {
    if (armed) return; armed = true;
    var ev = ['pointerdown', 'keydown', 'touchend', 'click'];
    var h = function () { ev.forEach(function (e) { W.removeEventListener(e, h, true); }); armed = false; start(); };
    ev.forEach(function (e) { W.addEventListener(e, h, true); });
  }
  function userPlay() { ls('tcP', '0'); if (au) { var p = au.play(); if (p && p.catch) p.catch(function () {}); } }
  function userPause() { ls('tcP', '1'); if (au) au.pause(); }
  function applyMusic() {
    var m = TC.music;
    if (!m || !m.file || TC.music_on === false) {
      if (au) { au.pause(); au.removeAttribute('src'); au.dataset.f = ''; au.load(); }
      if (mbtn) mbtn.style.display = 'none'; setOn(false); return;
    }
    if (!mbtn) {
      mbtn = D.createElement('button'); mbtn.id = 'tc-music'; mbtn.className = 'tc-skip'; mbtn.type = 'button';
      mbtn.setAttribute('aria-label', 'Musik latar'); mbtn.title = (TC.appName || 'Panel') + ' — musik';
      mbtn.innerHTML = '<i></i><b></b><span class="eq"><u></u><u></u><u></u></span>';
      mbtn.addEventListener('click', function () { au && au.paused ? userPlay() : userPause(); });
      D.body.appendChild(mbtn);
      if (W.gsap && !reduce) W.gsap.from(mbtn, { scale: 0, rotation: -25, duration: .8, ease: 'back.out(2)' });
    }
    $('b', mbtn).textContent = initials(); mbtn.style.display = '';
    if (!au) {
      au = new Audio(); au.loop = true; au.preload = 'auto';
      au.addEventListener('play', function () { setOn(true); });
      au.addEventListener('pause', function () { setOn(false); });
      au.addEventListener('timeupdate', function () { if (Date.now() - lastSave > 1000) { lastSave = Date.now(); ls('tcT', String(au.currentTime)); ls('tcF', au.dataset.f); } });
      W.addEventListener('pagehide', function () { if (au) { ls('tcT', String(au.currentTime)); ls('tcF', au.dataset.f); } });
      setInterval(function () { if (au && au.paused && au.src && !userPaused() && canPlay()) start(); }, 3000);
    }
    au.volume = Math.min(1, Math.max(0, (TC.volume == null ? 40 : TC.volume) / 100));
    if (au.dataset.f !== m.file) {
      au.dataset.f = m.file; au.src = '/theme-media/' + m.file;
      var t = parseFloat(ls('tcT') || 0);
      if (ls('tcF') === m.file && t > 0) au.addEventListener('loadedmetadata', function h() { au.removeEventListener('loadedmetadata', h); try { au.currentTime = t % (au.duration || 1e9); } catch (e) {} });
      mediaMeta();
    }
    start();
  }

  /* ---------- API publik (dipanggil halaman admin Theme) ---------- */
  function applyAll(cfg) {
    if (cfg) for (var k in cfg) TC[k] = cfg[k];
    R.setAttribute('data-tc-palette', TC.palette || 'violet');
    R.style.setProperty('--tc-dim', (TC.dim || 0) / 100);
    applyBg(); applyMusic();
    if (cfg && cfg.palette) mediaMeta();
  }
  W.TCTheme = { apply: applyAll };

  /* ---------- start ---------- */
  ready(function () {
    buildBg();
    applyAll();
    R.classList.toggle('tc-auth', isAuth());
    new MutationObserver(function (ms) {
      for (var i = 0; i < ms.length; i++) {
        var m = ms[i];
        if (m.type === 'childList') { for (var j = 0; j < m.addedNodes.length; j++) enqueue(m.addedNodes[j]); }
        else { var d = decided.get(m.target); if (d && !m.target.classList.contains(d[0])) apply1(m.target, d); }
      }
      scheduleMisc();
    }).observe(D.documentElement, { childList: true, subtree: true, attributes: true, attributeFilter: ['class'] });
    if (D.body) enqueue(D.body);
    misc();
    W.addEventListener('resize', eyes);

    libs.then(function () {
      if (W.Lenis && !reduce) {
        try {
          var lenis = new W.Lenis({ lerp: .09, smoothWheel: true,
            prevent: function (n) { return !!(n.closest && n.closest('.xterm,.select2-dropdown,.select2-results,.modal,textarea,[data-lenis-prevent],.tc-console')); } });
          (function raf(t) { lenis.raf(t); requestAnimationFrame(raf); })(performance.now());
        } catch (e) {}
      }
      if (W.gsap && !reduce) {
        if (isAdmin()) W.gsap.from('.content-header,.box,.small-box,.info-box,.tcp-card,.nav-tabs-custom', { y: 22, opacity: 0, duration: .7, ease: 'power3.out', stagger: .06, clearProps: 'all' });
        if (isAuth()) W.gsap.from('html.tc-auth form > *', { y: 26, opacity: 0, duration: .8, ease: 'power3.out', stagger: .08, clearProps: 'all' });
      }
      scheduleMisc();
    });
  });
})();
TC_JS
ok "JS ditulis"

# ---------------------------------------------------------------- vendor lokal
dl(){ if curl -fsSL --max-time 40 "$1" -o "$2" 2>/dev/null && [ -s "$2" ]; then ok "vendor: $(basename "$2")"; else rm -f "$2"; warn "unduh $(basename "$2") gagal (pakai CDN saat runtime)"; fi; }
V="$PANEL/public/theme-assets/vendor"
dl "https://cdnjs.cloudflare.com/ajax/libs/gsap/3.12.5/gsap.min.js" "$V/gsap.min.js"
dl "https://cdn.jsdelivr.net/npm/lenis@1/dist/lenis.min.js" "$V/lenis.min.js"
dl "https://cdn.jsdelivr.net/npm/motion@11/dist/motion.js" "$V/motion.js"

# ---------------------------------------------------------------- patch panel
patch_head "$WRAPPER"
patch_head "$ADMINLAYOUT"

if [ -f "$ROUTES" ]; then
  if grep -q 'tc-theme' "$ROUTES"; then ok "routes sudah ada"; else
    [ -f "$ROUTES.tcbak" ] || cp "$ROUTES" "$ROUTES.tcbak"
    cat >> "$ROUTES" <<'TC_ROUTES'

/* tc-theme */
Route::group(['prefix' => 'theme'], function () {
    Route::get('/', '\Pterodactyl\Http\Controllers\ThemeController@index')->name('admin.theme');
    Route::post('/save', '\Pterodactyl\Http\Controllers\ThemeController@save')->name('admin.theme.save');
    Route::post('/lock', '\Pterodactyl\Http\Controllers\ThemeController@lock')->name('admin.theme.lock');
    Route::post('/upload/{kind}', '\Pterodactyl\Http\Controllers\ThemeController@upload')->name('admin.theme.upload');
    Route::post('/remove/{kind}', '\Pterodactyl\Http\Controllers\ThemeController@remove')->name('admin.theme.remove');
});
TC_ROUTES
    ok "routes admin ditambahkan"
  fi
else warn "routes/admin.php tidak ditemukan"; fi

# ---------------------------------------------------------------- upload limit
for d in /etc/php/*/fpm/conf.d; do
  [ -d "$d" ] && printf 'upload_max_filesize=1024M\npost_max_size=1024M\nmax_execution_time=1800\nmax_input_time=1800\n' > "$d/99-theme-upload.ini"
done
for f in $(grep -rl 'pterodactyl' /etc/nginx/sites-enabled /etc/nginx/conf.d 2>/dev/null || true); do
  if grep -q client_max_body_size "$f"; then sed -i -E 's/client_max_body_size[^;]*;/client_max_body_size 1024m;/' "$f"
  else sed -i '0,/server_name[^;]*;/s//&\n    client_max_body_size 1024m;/' "$f"; fi
done
for s in $(systemctl list-unit-files --no-legend 'php*-fpm.service' 2>/dev/null | awk '{print $1}'); do systemctl restart "$s" 2>/dev/null || true; done
if command -v nginx >/dev/null 2>&1 && nginx -t >/dev/null 2>&1; then systemctl reload nginx 2>/dev/null || true; ok "nginx & php-fpm di-reload (limit upload 1GB)"; fi

# ---------------------------------------------------------------- izin & cache
chown -R "$WEB:$WEB" "$PANEL/storage/app/theme" "$PANEL/public/theme-media" "$PANEL/public/theme-assets" "$PANEL/resources/views/theme" "$PANEL/app/Http/Controllers/ThemeController.php" 2>/dev/null || true
chmod -R u+rwX,go+rX "$PANEL/public/theme-media" "$PANEL/public/theme-assets"
artisan view:clear; artisan route:clear; artisan config:clear
ok "cache dibersihkan"

echo
echo "${c_g}SELESAI.${c_0} Buka panel lalu tekan Ctrl+Shift+R."
echo "Menu: Admin → Theme (di bawah 'Application API')."
echo "Setelah update panel, jalankan lagi:  sudo bash thema.sh"
