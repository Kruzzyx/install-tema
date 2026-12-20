#!/bin/bash
# =====================================================================
#  KRONOS THEME untuk Pterodactyl  -  1 file installer (thema.sh)
#  Pakai :  bash thema.sh            -> install / update
#           bash thema.sh uninstall  -> kembalikan ke semula
#  Path   :  PTERODACTYL_PATH=/var/www/pterodactyl bash thema.sh
# =====================================================================
set -e
PTERO="${PTERODACTYL_PATH:-/var/www/pterodactyl}"
C1='\033[1;36m'; C2='\033[1;32m'; C3='\033[1;33m'; C4='\033[1;31m'; N='\033[0m'
say(){ echo -e "${C1}[KRONOS]${N} $*"; }
ok(){ echo -e "${C2}[ OK ]${N} $*"; }
warn(){ echo -e "${C3}[WARN]${N} $*"; }
die(){ echo -e "${C4}[FAIL]${N} $*"; exit 1; }

[ "$(id -u)" -eq 0 ] || die "Jalankan sebagai root (sudo bash thema.sh)"
[ -f "$PTERO/artisan" ] || die "Pterodactyl tidak ditemukan di $PTERO (set PTERODACTYL_PATH)"
cd "$PTERO"

WRAP="resources/views/templates/wrapper.blade.php"
ADMIN="resources/views/layouts/admin.blade.php"
ROUTES="routes/admin.php"
OWNER="$(stat -c '%U:%G' artisan)"

clear_cache(){
  php artisan view:clear >/dev/null 2>&1 || true
  php artisan route:clear >/dev/null 2>&1 || true
  php artisan config:clear >/dev/null 2>&1 || true
  php artisan cache:clear >/dev/null 2>&1 || true
}

# ------------------------------ UNINSTALL ------------------------------
if [ "$1" = "uninstall" ]; then
  say "Uninstall Kronos..."
  for f in "$WRAP" "$ADMIN" "$ROUTES"; do
    [ -f "$f.kronos.bak" ] && cp -f "$f.kronos.bak" "$f" && ok "restore $f"
  done
  rm -rf public/themes/kronos resources/views/kronos resources/views/admin/kronos.blade.php \
         app/Http/Controllers/Admin/KronosController.php
  clear_cache
  ok "Kronos dihapus. (storage/app/kronos.json dibiarkan)"
  exit 0
fi

# ------------------------------ FFMPEG --------------------------------
if ! command -v ffmpeg >/dev/null 2>&1; then
  say "Memasang ffmpeg..."
  if command -v apt-get >/dev/null 2>&1; then apt-get update -y >/dev/null 2>&1 || true; apt-get install -y ffmpeg curl
  elif command -v dnf >/dev/null 2>&1; then dnf install -y ffmpeg curl || warn "ffmpeg gagal (aktifkan repo RPMFusion)"
  elif command -v yum >/dev/null 2>&1; then yum install -y ffmpeg curl || warn "ffmpeg gagal (aktifkan repo EPEL/RPMFusion)"
  else warn "Pasang ffmpeg manual"; fi
fi
command -v ffmpeg >/dev/null 2>&1 && ok "ffmpeg siap" || warn "ffmpeg belum ada: ekstrak audio dari video tidak jalan"

# ------------------------------ BACKUP --------------------------------
for f in "$WRAP" "$ADMIN" "$ROUTES"; do
  [ -f "$f" ] || die "File tidak ada: $f"
  [ -f "$f.kronos.bak" ] || cp "$f" "$f.kronos.bak"
done
ok "Backup dibuat (*.kronos.bak)"

mkdir -p public/themes/kronos/uploads public/themes/kronos/vendor resources/views/kronos resources/views/admin

# ------------------------------ VENDOR (GSAP, Lenis) ------------------
say "Mengunduh GSAP & Lenis (fallback CDN jika gagal)..."
curl -fsSL -m 40 "https://cdnjs.cloudflare.com/ajax/libs/gsap/3.12.5/gsap.min.js" -o public/themes/kronos/vendor/gsap.min.js 2>/dev/null || rm -f public/themes/kronos/vendor/gsap.min.js
curl -fsSL -m 40 "https://cdn.jsdelivr.net/npm/lenis@1.1.9/dist/lenis.min.js" -o public/themes/kronos/vendor/lenis.min.js 2>/dev/null || rm -f public/themes/kronos/vendor/lenis.min.js

# ------------------------------ CONTROLLER ----------------------------
cat > app/Http/Controllers/Admin/KronosController.php <<'KRONOS_PHP'
<?php

namespace Pterodactyl\Http\Controllers\Admin;

use Illuminate\Http\Request;
use Pterodactyl\Http\Controllers\Controller;
use Symfony\Component\Process\ExecutableFinder;
use Symfony\Component\Process\Process;

class KronosController extends Controller
{
    public const PALETTES = [
        'cyan'    => ['#22d3ee', '#3b82f6', 'Cyan Nova'],
        'violet'  => ['#a78bfa', '#6366f1', 'Violet Pulse'],
        'emerald' => ['#34d399', '#14b8a6', 'Emerald Drift'],
        'amber'   => ['#fbbf24', '#f97316', 'Amber Flare'],
        'rose'    => ['#fb7185', '#ec4899', 'Rose Quasar'],
        'azure'   => ['#60a5fa', '#38bdf8', 'Azure Deep'],
    ];

    public static function load(): array
    {
        $d = ['color' => 'cyan', 'bg_type' => 'none', 'bg_file' => '', 'music_file' => '',
              'music_volume' => 0.4, 'music_on' => true, 'only_admin1' => true, 'v' => 1];
        $p = storage_path('app/kronos.json');
        if (is_file($p)) {
            $j = json_decode((string) file_get_contents($p), true);
            if (is_array($j)) {
                $d = array_merge($d, $j);
            }
        }
        return $d;
    }

    private function canEdit(array $s, $user): bool
    {
        return !$s['only_admin1'] || (int) $user->id === 1;
    }

    public function index(Request $r)
    {
        $s = self::load();
        return view('admin.kronos', ['s' => $s, 'canEdit' => $this->canEdit($s, $r->user()), 'pal' => self::PALETTES]);
    }

    private function ff(array $args, int $timeout = 900): bool
    {
        $bin = (new ExecutableFinder())->find('ffmpeg');
        if (!$bin) {
            return false;
        }
        $p = new Process(array_merge([$bin, '-hide_banner', '-loglevel', 'error'], $args));
        $p->setTimeout($timeout);
        try {
            $p->run();
        } catch (\Throwable $e) {
            return false;
        }
        return $p->isSuccessful();
    }

    public function update(Request $r)
    {
        @set_time_limit(0);
        $s = self::load();
        if (!$this->canEdit($s, $r->user())) {
            return redirect()->route('admin.kronos')->with('kz_err', 'Hanya admin utama (ID 1) yang boleh mengubah tema.');
        }
        $dir = public_path('themes/kronos/uploads');
        if (!is_dir($dir)) {
            @mkdir($dir, 0755, true);
        }
        $err = [];

        $c = (string) $r->input('color', $s['color']);
        if (isset(self::PALETTES[$c])) {
            $s['color'] = $c;
        }
        $s['music_on'] = (bool) $r->input('music_on', 0);
        $s['music_volume'] = max(0, min(1, (float) $r->input('music_volume', $s['music_volume'])));

        $img = ['jpg', 'jpeg', 'png', 'gif', 'webp', 'avif', 'bmp'];
        $vid = ['mp4', 'm4v', 'mov', 'mkv', 'avi', 'webm', 'flv', 'wmv', '3gp', 'ogv', 'ts', 'mpg', 'mpeg'];
        $aud = ['mp3', 'wav', 'ogg', 'm4a', 'aac', 'flac', 'opus', 'wma', 'amr'];

        if ($r->input('remove_bg')) {
            if ($s['bg_file']) { @unlink($dir . '/' . basename($s['bg_file'])); }
            $s['bg_file'] = ''; $s['bg_type'] = 'none';
        }
        if ($r->input('remove_music')) {
            if ($s['music_file']) { @unlink($dir . '/' . basename($s['music_file'])); }
            $s['music_file'] = '';
        }

        // ---- background (gambar / video apa pun, suara video SELALU dibuang)
        if ($r->hasFile('background') && $r->file('background')->isValid()) {
            $f = $r->file('background');
            $ext = strtolower($f->getClientOriginalExtension());
            $new = null; $type = null;
            if (in_array($ext, $img, true)) {
                $new = 'bg-' . time() . '.' . $ext; $f->move($dir, $new); $type = 'image';
            } elseif (in_array($ext, $vid, true)) {
                $tmp = 'tmp-' . uniqid() . '.' . $ext; $f->move($dir, $tmp); $in = $dir . '/' . $tmp;
                $ok = false; $new = 'bg-' . time() . '.mp4';
                if (in_array($ext, ['mp4', 'm4v', 'mov'], true)) {
                    $ok = $this->ff(['-y', '-i', $in, '-an', '-c:v', 'copy', '-movflags', '+faststart', $dir . '/' . $new]);
                } elseif ($ext === 'webm') {
                    $new = 'bg-' . time() . '.webm';
                    $ok = $this->ff(['-y', '-i', $in, '-an', '-c:v', 'copy', $dir . '/' . $new]);
                }
                if (!$ok) {
                    $new = 'bg-' . time() . '.mp4';
                    $ok = $this->ff(['-y', '-i', $in, '-an', '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '26',
                        '-pix_fmt', 'yuv420p', '-vf', 'scale=trunc(iw/2)*2:trunc(ih/2)*2', '-movflags', '+faststart', $dir . '/' . $new]);
                }
                @unlink($in);
                if ($ok) { $type = 'video'; } else { $new = null; $err[] = 'Video background gagal diproses (ffmpeg belum terpasang / format rusak).'; }
            } else {
                $err[] = 'Format background tidak didukung.';
            }
            if ($new && $type) {
                if ($s['bg_file']) { @unlink($dir . '/' . basename($s['bg_file'])); }
                $s['bg_file'] = $new; $s['bg_type'] = $type;
            }
        }

        // ---- musik (audio / video -> hanya suara, jadi mp3)
        if ($r->hasFile('music') && $r->file('music')->isValid()) {
            $f = $r->file('music');
            $ext = strtolower($f->getClientOriginalExtension());
            if (in_array($ext, array_merge($aud, $vid), true)) {
                $tmp = 'tmp-' . uniqid() . '.' . $ext; $f->move($dir, $tmp); $in = $dir . '/' . $tmp;
                $new = 'music-' . time() . '.mp3';
                $ok = $this->ff(['-y', '-i', $in, '-vn', '-map', '0:a:0', '-c:a', 'libmp3lame', '-q:a', '3', $dir . '/' . $new]);
                if (!$ok && $ext === 'mp3') { @rename($in, $dir . '/' . $new); $ok = true; }
                @unlink($in);
                if ($ok) {
                    if ($s['music_file']) { @unlink($dir . '/' . basename($s['music_file'])); }
                    $s['music_file'] = $new;
                } else {
                    $err[] = 'Audio gagal diekstrak (ffmpeg belum terpasang atau file tanpa suara).';
                }
            } else {
                $err[] = 'Format audio/video tidak didukung.';
            }
        }

        $s['only_admin1'] = (bool) $r->input('only_admin1', 0);
        $s['v'] = time();
        file_put_contents(storage_path('app/kronos.json'), json_encode($s), LOCK_EX);
        @chmod(storage_path('app/kronos.json'), 0664);

        $red = redirect()->route('admin.kronos');
        if ($err) { $red = $red->with('kz_err', implode(' ', $err)); }
        return $red->with('kz_ok', 'Tema Kronos disimpan.');
    }
}
KRONOS_PHP

# ------------------------------ VIEW ADMIN ----------------------------
cat > resources/views/admin/kronos.blade.php <<'KRONOS_VIEW'
@extends('layouts.admin')
@section('title') Tema Kronos @endsection
@section('content-header')
    <h1>Tema Kronos<small>Warna, background &amp; musik</small></h1>
    <ol class="breadcrumb">
        <li><a href="{{ route('admin.index') }}">Admin</a></li>
        <li class="active">Tema Kronos</li>
    </ol>
@endsection
@section('content')
@if(session('kz_ok'))<div class="alert alert-success">{{ session('kz_ok') }}</div>@endif
@if(session('kz_err'))<div class="alert alert-danger">{{ session('kz_err') }}</div>@endif
@if(!$canEdit)<div class="alert alert-warning">Mode kunci aktif: hanya admin ID 1 yang boleh mengubah tema.</div>@endif
<form method="POST" action="{{ route('admin.kronos.update') }}" enctype="multipart/form-data">
{!! csrf_field() !!}
<fieldset @if(!$canEdit) disabled @endif style="border:0;padding:0;margin:0;min-width:0">
<div class="kz-bento">

  <div class="kz-card kz-span6">
    <h3 class="kz-t">Warna Tema</h3>
    <div class="kz-swatches">
      @foreach($pal as $key => $p)
      <label class="kz-sw">
        <input type="radio" name="color" value="{{ $key }}" @if($s['color']===$key) checked @endif>
        <span style="--a:{{ $p[0] }};--b:{{ $p[1] }}"><i></i><b>{{ $p[2] }}</b></span>
      </label>
      @endforeach
    </div>
  </div>

  <div class="kz-card kz-span3">
    <h3 class="kz-t">Background</h3>
    <p class="kz-d">Gambar atau video apa saja. Suara video otomatis dibuang.</p>
    <label class="kz-file">
      <input type="file" name="background" accept="image/*,video/*">
      <span class="kz-ico">&#8682;</span><span class="kz-fname">Pilih file gambar / video</span>
    </label>
    <div class="kz-now">
      @if($s['bg_file'])
        Aktif ({{ $s['bg_type'] }}): <code>{{ $s['bg_file'] }}</code>
        <label class="kz-chk"><input type="checkbox" name="remove_bg" value="1"> hapus</label>
      @else Belum ada background. @endif
    </div>
  </div>

  <div class="kz-card kz-span3">
    <h3 class="kz-t">Musik Latar</h3>
    <p class="kz-d">Audio atau video, yang diambil hanya suaranya.</p>
    <label class="kz-file">
      <input type="file" name="music" accept="audio/*,video/*">
      <span class="kz-ico">&#9835;</span><span class="kz-fname">Pilih file audio / video</span>
    </label>
    <div class="kz-now">
      @if($s['music_file'])
        Aktif: <code>{{ $s['music_file'] }}</code>
        <label class="kz-chk"><input type="checkbox" name="remove_music" value="1"> hapus</label>
      @else Belum ada musik. @endif
    </div>
    <div class="kz-row">
      <span>Volume</span>
      <input type="range" name="music_volume" min="0" max="1" step="0.05" value="{{ $s['music_volume'] }}">
    </div>
    <div class="kz-row">
      <span>Putar musik</span>
      <label class="kz-sw2"><input type="hidden" name="music_on" value="0"><input type="checkbox" name="music_on" value="1" @if($s['music_on']) checked @endif><i></i></label>
    </div>
  </div>

  <div class="kz-card kz-span4">
    <h3 class="kz-t">Kunci Edit Tema</h3>
    <p class="kz-d">Jika aktif, hanya admin ID 1 yang boleh mengubah pengaturan ini.</p>
    <div class="kz-row">
      <span>Hanya admin 1</span>
      <label class="kz-sw2"><input type="hidden" name="only_admin1" value="0"><input type="checkbox" name="only_admin1" value="1" @if($s['only_admin1']) checked @endif><i></i></label>
    </div>
  </div>

  <div class="kz-card kz-span2 kz-savecard">
    <button type="submit" class="kz-save">Simpan Tema</button>
  </div>

</div>
</fieldset>
</form>
@endsection
KRONOS_VIEW

# ------------------------------ HEAD PARTIAL --------------------------
cat > resources/views/kronos/head.blade.php <<'KRONOS_HEAD'
@php
    $kz = \Pterodactyl\Http\Controllers\Admin\KronosController::load();
    $kzPals = \Pterodactyl\Http\Controllers\Admin\KronosController::PALETTES;
    $kzPal = $kzPals[$kz['color']] ?? $kzPals['cyan'];
    $kzName = trim((string) config('app.name', 'Pterodactyl'));
    $kzWords = preg_split('/\s+/u', $kzName, -1, PREG_SPLIT_NO_EMPTY) ?: ['P'];
    $kzIni = mb_strtoupper(mb_substr($kzWords[0], 0, 1)) . (isset($kzWords[1]) ? mb_strtoupper(mb_substr($kzWords[1], 0, 1)) : '');
    $kzUser = auth()->user();
    $kzCfg = [
        'bg' => ['type' => $kz['bg_type'], 'src' => $kz['bg_file'] ? '/themes/kronos/uploads/' . $kz['bg_file'] : ''],
        'music' => ['on' => (bool) $kz['music_on'], 'src' => $kz['music_file'] ? '/themes/kronos/uploads/' . $kz['music_file'] : '', 'vol' => (float) $kz['music_volume']],
        'ini' => $kzIni,
        'name' => $kzName,
        'user' => $kzUser ? ['admin' => (bool) $kzUser->root_admin, 'name' => $kzUser->username] : null,
        'csrf' => csrf_token(),
    ];
@endphp
<meta name="theme-color" content="#040a16">
<link rel="stylesheet" href="/themes/kronos/kronos.css?v={{ @filemtime(public_path('themes/kronos/kronos.css')) }}">
<style>:root{--k-a:{{ $kzPal[0] }};--k-a2:{{ $kzPal[1] }}}</style>
<script>window.KRONOS=@json($kzCfg);</script>
<script src="/themes/kronos/kronos.js?v={{ @filemtime(public_path('themes/kronos/kronos.js')) }}" defer></script>
KRONOS_HEAD

# ------------------------------ CSS -----------------------------------
cat > public/themes/kronos/kronos.css <<'KRONOS_CSS'
/* ===== KRONOS THEME ===== */
:root{--k-a:#22d3ee;--k-a2:#3b82f6;--k-bg:#040a16;--k-panel:rgba(9,20,40,.62);--k-panel2:rgba(14,30,58,.78);--k-line:rgba(110,200,255,.16);--k-text:#e6f4ff;--k-muted:#8fb0cc;--k-r:16px}
html{background:var(--k-bg)!important;color-scheme:dark}
body{background:transparent!important;color:var(--k-text)!important;font-family:'Inter','Segoe UI',system-ui,-apple-system,sans-serif!important;-webkit-font-smoothing:antialiased}
::selection{background:var(--k-a);color:#03101f}
*{scrollbar-width:thin;scrollbar-color:var(--k-a2) transparent}
::-webkit-scrollbar{width:8px;height:8px}::-webkit-scrollbar-thumb{background:linear-gradient(var(--k-a),var(--k-a2));border-radius:8px}::-webkit-scrollbar-track{background:transparent}
a{color:var(--k-a)}a:hover{color:#fff}
html.lenis,html.lenis body{height:auto}.lenis.lenis-smooth{scroll-behavior:auto!important}.lenis.lenis-stopped{overflow:hidden}

/* background layer */
#k-bg{position:fixed;inset:0;z-index:-1;overflow:hidden;pointer-events:none}
#k-bg img,#k-bg video{position:absolute;inset:0;width:100%;height:100%;object-fit:cover}
#k-bg::before{content:"";position:absolute;inset:0;z-index:1;background-image:linear-gradient(var(--k-line) 1px,transparent 1px),linear-gradient(90deg,var(--k-line) 1px,transparent 1px);background-size:56px 56px;opacity:.35;-webkit-mask-image:radial-gradient(ellipse at 50% 30%,#000 10%,transparent 75%);mask-image:radial-gradient(ellipse at 50% 30%,#000 10%,transparent 75%)}
#k-bg::after{content:"";position:absolute;inset:0;z-index:2;background:radial-gradient(1100px 600px at 85% -10%,color-mix(in srgb,var(--k-a) 24%,transparent),transparent 60%),radial-gradient(900px 520px at -10% 110%,color-mix(in srgb,var(--k-a2) 26%,transparent),transparent 60%),linear-gradient(180deg,rgba(4,10,22,.5),rgba(4,10,22,.8))}
/* grain */
body::after{content:"";position:fixed;inset:-50%;z-index:9990;pointer-events:none;opacity:.075;background-image:url("data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='160' height='160'><filter id='n'><feTurbulence type='fractalNoise' baseFrequency='.9' numOctaves='2' stitchTiles='stitch'/></filter><rect width='100%' height='100%' filter='url(%23n)'/></svg>");animation:kgrain 1.2s steps(6) infinite}
@keyframes kgrain{0%{transform:translate(0,0)}20%{transform:translate(-3%,2%)}40%{transform:translate(2%,-3%)}60%{transform:translate(-2%,-2%)}80%{transform:translate(3%,3%)}100%{transform:translate(0,0)}}
@media (prefers-reduced-motion:reduce){body::after{animation:none}*{transition-duration:.01ms!important;animation-duration:.01ms!important}}

/* ===== inputs (client + admin) ===== */
input:not([type=checkbox]):not([type=radio]):not([type=range]):not([type=file]):not([type=hidden]),select,textarea:not(.xterm-helper-textarea){background:rgba(5,14,30,.72)!important;border:1px solid var(--k-line)!important;color:var(--k-text)!important;border-radius:12px!important;box-shadow:none!important;transition:border-color .25s,box-shadow .25s,transform .25s}
input:focus,select:focus,textarea:focus{border-color:var(--k-a)!important;box-shadow:0 0 0 3px color-mix(in srgb,var(--k-a) 22%,transparent)!important;outline:none!important}
::placeholder{color:#5f7f9b!important}
select option,select optgroup{background:#0a1630!important;color:#e6f4ff!important}
.btn,[class*="Button___"]{border-radius:12px!important;transition:transform .2s,box-shadow .25s,filter .25s}
.btn:hover,[class*="Button___"]:hover{transform:translateY(-1px);filter:brightness(1.08)}
.btn:active,[class*="Button___"]:active{transform:scale(.97)}
.btn-primary,.btn-success,.btn-info{background:linear-gradient(135deg,var(--k-a),var(--k-a2))!important;color:#03101f!important;border:0!important;font-weight:700;box-shadow:0 8px 24px -10px var(--k-a)}
.btn-default{background:rgba(255,255,255,.06)!important;color:var(--k-text)!important;border:1px solid var(--k-line)!important}
.btn-danger{background:linear-gradient(135deg,#f43f5e,#be123c)!important;border:0!important;color:#fff!important}
.btn-warning{background:linear-gradient(135deg,#fbbf24,#f97316)!important;border:0!important;color:#1a1000!important}

/* ===== CLIENT PANEL ===== */
[class*="bg-neutral-"],[class*="bg-gray-"]{background-color:var(--k-panel)!important}
[class*="NavigationBar"]{background:var(--k-panel)!important;backdrop-filter:blur(18px) saturate(150%);-webkit-backdrop-filter:blur(18px) saturate(150%);border-bottom:1px solid var(--k-line);box-shadow:none!important;padding-right:68px}
[class*="NavigationBar"] a,[class*="NavigationBar"] button{color:var(--k-muted)!important;transition:color .2s,background .2s}
[class*="NavigationBar"] a:hover,[class*="NavigationBar"] a.active{color:var(--k-a)!important;background:rgba(255,255,255,.04)!important;box-shadow:none!important}
[class*="SubNavigation"]{background:var(--k-panel)!important;backdrop-filter:blur(18px);-webkit-backdrop-filter:blur(18px);border-bottom:1px solid var(--k-line)!important;box-shadow:none!important}
[class*="SubNavigation"] a{color:var(--k-muted)!important;transition:color .2s}
[class*="SubNavigation"] a:hover{color:var(--k-text)!important}
[class*="SubNavigation"] a.active,[class*="SubNavigation"] a[aria-current]{color:var(--k-a)!important;border-color:var(--k-a)!important;box-shadow:inset 0 -2px 0 var(--k-a)!important}
[class*="GreyRowBox"],[class*="TitledGreyBox"],[class*="ContentBox"],[class*="ServerContentBlock"] [class*="Box"]{background:var(--k-panel)!important;border:1px solid var(--k-line)!important;border-radius:var(--k-r)!important;backdrop-filter:blur(14px);-webkit-backdrop-filter:blur(14px);box-shadow:0 14px 40px -22px #000!important;transition:transform .3s cubic-bezier(.2,.8,.2,1),border-color .3s,box-shadow .3s}
[class*="GreyRowBox"]:hover{transform:translateY(-3px);border-color:color-mix(in srgb,var(--k-a) 55%,transparent)!important;box-shadow:0 20px 50px -20px var(--k-a)!important}
[class*="TitledGreyBox"] > div:first-child{background:rgba(255,255,255,.03)!important;border-bottom:1px solid var(--k-line)}
/* bento server list (urutan tetap, tanpa dense/masonry) */
div:has(> [class*="GreyRowBox"]){display:grid!important;grid-template-columns:repeat(auto-fill,minmax(min(100%,340px),1fr));gap:14px;grid-auto-flow:row}
div:has(> [class*="GreyRowBox"]) > [class*="GreyRowBox"]{margin:0!important}
[class*="ModalContainer"],[class*="Modal___"]{background:var(--k-panel2)!important;border:1px solid var(--k-line);border-radius:20px!important;backdrop-filter:blur(22px)}
[class*="ModalMask"]{background:rgba(2,6,14,.7)!important;backdrop-filter:blur(6px)}
/* console: bukan layar penuh */
#terminal{height:min(52vh,520px)!important;min-height:260px;border-radius:var(--k-r);overflow:hidden;border:1px solid var(--k-line);background:rgba(2,8,18,.82)!important;box-shadow:0 14px 40px -22px #000}
.xterm,.xterm-viewport,.xterm-screen{background:transparent!important}
[class*="Terminal"],[class*="Console"]{max-height:70vh}
/* login */
[class*="LoginFormContainer"]{background:var(--k-panel2)!important;border:1px solid var(--k-line)!important;border-radius:24px!important;backdrop-filter:blur(22px);-webkit-backdrop-filter:blur(22px);box-shadow:0 30px 80px -30px #000,0 0 0 1px rgba(255,255,255,.03) inset!important}
[class*="LoginFormContainer"] h2{background:linear-gradient(90deg,var(--k-a),var(--k-a2));-webkit-background-clip:text;background-clip:text;color:transparent!important;font-weight:800;letter-spacing:.04em}
/* sembunyikan reCAPTCHA */
.grecaptcha-badge,iframe[src*="recaptcha"],[class*="recaptcha" i],[class*="Recaptcha"]{visibility:hidden!important;opacity:0!important;pointer-events:none!important;position:fixed!important;width:0!important;height:0!important}
.k-hide{display:none!important}
/* tombol lihat password */
.k-eye{position:absolute;right:10px;top:50%;transform:translateY(-50%);width:34px;height:34px;border:0;border-radius:10px;background:rgba(255,255,255,.06);color:var(--k-muted);cursor:pointer;display:grid;place-items:center;transition:background .2s,color .2s;z-index:3}
.k-eye:hover{background:var(--k-a);color:#03101f}
.k-eye svg{width:18px;height:18px;stroke:currentColor;fill:none;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}

/* ===== ADMIN (AdminLTE) ===== */
.wrapper,.content-wrapper,.right-side,.main-footer,.content{background:transparent!important;color:var(--k-text)}
.skin-blue .main-header .navbar,.skin-blue .main-header .logo,.main-header .navbar,.main-header .logo{background:var(--k-panel)!important;backdrop-filter:blur(18px);border-bottom:1px solid var(--k-line);box-shadow:none!important;color:var(--k-text)!important}
.skin-blue .main-header .navbar .nav>li>a,.skin-blue .main-header .navbar .sidebar-toggle{color:var(--k-muted)!important}
.skin-blue .main-header .navbar .nav>li>a:hover,.skin-blue .main-header .navbar .sidebar-toggle:hover{background:rgba(255,255,255,.06)!important;color:var(--k-a)!important}
.main-sidebar,.left-side,.skin-blue .wrapper,.skin-blue .main-sidebar,.skin-blue .left-side{background:var(--k-panel)!important;backdrop-filter:blur(20px);border-right:1px solid var(--k-line)}
.skin-blue .sidebar-menu>li.header{background:transparent!important;color:var(--k-muted)!important;letter-spacing:.14em;font-size:11px}
.skin-blue .sidebar-menu>li>a{color:var(--k-muted)!important;border-left:3px solid transparent;border-radius:0 12px 12px 0;margin:2px 8px 2px 0;transition:all .25s}
.skin-blue .sidebar-menu>li:hover>a,.skin-blue .sidebar-menu>li.active>a{background:linear-gradient(90deg,color-mix(in srgb,var(--k-a) 22%,transparent),transparent)!important;color:#fff!important;border-left-color:var(--k-a)!important;padding-left:18px}
.skin-blue .sidebar-menu>li>.treeview-menu{background:rgba(0,0,0,.25)!important}
.skin-blue .sidebar a{color:var(--k-muted)}
.skin-blue .user-panel>.info,.skin-blue .user-panel>.info>a{color:var(--k-text)!important}
.content-header>h1{color:var(--k-text)!important;font-weight:800}.content-header>h1>small{color:var(--k-muted)!important}
.content-header>.breadcrumb{background:rgba(255,255,255,.04)!important;border-radius:999px;border:1px solid var(--k-line)}
.content-header>.breadcrumb>li>a,.content-header>.breadcrumb>li+li:before{color:var(--k-muted)!important}
.box,.small-box,.info-box,.nav-tabs-custom,.well,.callout,.panel,.modal-content,.dropdown-menu,.popover,.sweet-alert,.swal-modal,.swal2-popup{background:var(--k-panel)!important;color:var(--k-text)!important;border:1px solid var(--k-line)!important;border-radius:var(--k-r)!important;box-shadow:0 14px 40px -22px #000!important;backdrop-filter:blur(14px)}
.box{border-top:1px solid var(--k-line)!important;transition:transform .3s cubic-bezier(.2,.8,.2,1),border-color .3s}
.box:hover{border-color:color-mix(in srgb,var(--k-a) 45%,transparent)!important}
.box-header,.box-footer,.modal-header,.modal-footer,.panel-heading,.nav-tabs-custom>.nav-tabs{background:rgba(255,255,255,.03)!important;border-color:var(--k-line)!important;color:var(--k-text)!important}
.box-header .box-title,.modal-title,.box-title{color:var(--k-text)!important;font-weight:700}
.box-body,.panel-body{color:var(--k-text)}
.input-group-addon{background:rgba(255,255,255,.06)!important;border:1px solid var(--k-line)!important;color:var(--k-muted)!important}
.table,.table>thead>tr>th,.table>tbody>tr>td,.table>tbody>tr>th{color:var(--k-text)!important;border-color:var(--k-line)!important;background:transparent!important}
.table>thead>tr>th{color:var(--k-muted)!important;text-transform:uppercase;font-size:11px;letter-spacing:.1em}
.table-hover>tbody>tr:hover>td,.table-hover>tbody>tr:hover>th,.table-striped>tbody>tr:nth-of-type(odd)>td{background:rgba(255,255,255,.035)!important}
.table-hover>tbody>tr{transition:background .2s}
.dataTables_wrapper,.dataTables_info,.dataTables_length,.dataTables_filter{color:var(--k-muted)!important}
.pagination>li>a,.pagination>li>span{background:rgba(255,255,255,.05)!important;border:1px solid var(--k-line)!important;color:var(--k-text)!important;border-radius:10px!important;margin:0 2px}
.pagination>.active>a,.pagination>.active>span,.pagination>li>a:hover{background:linear-gradient(135deg,var(--k-a),var(--k-a2))!important;color:#03101f!important}
.nav-tabs-custom>.nav-tabs>li>a{color:var(--k-muted)!important}
.nav-tabs-custom>.nav-tabs>li.active>a,.nav-tabs-custom>.nav-tabs>li.active{background:rgba(255,255,255,.05)!important;color:var(--k-a)!important;border-top-color:var(--k-a)!important}
.nav-tabs-custom>.tab-content{background:transparent!important}
.dropdown-menu>li>a{color:var(--k-text)!important}
.dropdown-menu>li>a:hover,.dropdown-menu>.active>a{background:rgba(255,255,255,.07)!important;color:var(--k-a)!important}
.dropdown-menu .divider{background:var(--k-line)!important}
.modal-backdrop.in{opacity:.7;background:#02060e}
.close{color:var(--k-text)!important;text-shadow:none;opacity:.7}
.form-control[disabled],.form-control[readonly],fieldset[disabled] .form-control{background:rgba(255,255,255,.04)!important;opacity:.75}
.help-block,.text-muted,small,.control-label,label{color:var(--k-muted)}
label{font-weight:600}
code,pre{background:rgba(0,0,0,.35)!important;color:var(--k-a)!important;border:1px solid var(--k-line);border-radius:8px}
hr{border-color:var(--k-line)}
.callout{border-left:4px solid var(--k-a)!important}
.alert{border-radius:14px!important;border:1px solid var(--k-line)!important;background:var(--k-panel2)!important;color:var(--k-text)!important}
.alert-success{border-left:4px solid #34d399!important}.alert-danger{border-left:4px solid #fb7185!important}.alert-warning{border-left:4px solid #fbbf24!important}.alert-info{border-left:4px solid var(--k-a)!important}
.progress{background:rgba(255,255,255,.08)!important;border-radius:99px;box-shadow:none}
.progress-bar{background:linear-gradient(90deg,var(--k-a),var(--k-a2))!important;border-radius:99px}
.label{border-radius:999px;padding:.3em .8em}
.main-footer{border-top:1px solid var(--k-line)!important;color:var(--k-muted)!important}
/* select2 / tagsinput / rich menus */
.select2-container--default .select2-selection--single,.select2-container--default .select2-selection--multiple,.bootstrap-tagsinput{background:rgba(5,14,30,.72)!important;border:1px solid var(--k-line)!important;border-radius:12px!important;min-height:36px}
.select2-container--default .select2-selection--single .select2-selection__rendered,.select2-container--default .select2-selection--multiple .select2-selection__rendered{color:var(--k-text)!important}
.select2-container--default .select2-selection--multiple .select2-selection__choice,.bootstrap-tagsinput .tag{background:linear-gradient(135deg,var(--k-a),var(--k-a2))!important;color:#03101f!important;border:0!important;border-radius:999px!important}
.select2-dropdown{background:#0a1630!important;border:1px solid var(--k-line)!important;border-radius:14px!important;overflow:hidden;color:var(--k-text)}
.select2-search--dropdown .select2-search__field{background:rgba(255,255,255,.06)!important;color:var(--k-text)!important}
.select2-container--default .select2-results__option{color:var(--k-text)!important;background:transparent!important}
.select2-container--default .select2-results__option--highlighted[aria-selected],.select2-container--default .select2-results__option[aria-selected=true]{background:color-mix(in srgb,var(--k-a) 28%,transparent)!important;color:#fff!important}
.tooltip-inner{background:#0a1630;border:1px solid var(--k-line);border-radius:10px}

/* ===== FLOATING UI ===== */
#k-burger{position:fixed;top:12px;right:12px;z-index:9995;width:44px;height:44px;border-radius:14px;border:1px solid var(--k-line);background:var(--k-panel2);backdrop-filter:blur(16px);display:grid;place-items:center;cursor:pointer;transition:transform .25s,border-color .25s}
#k-burger:hover{border-color:var(--k-a);transform:scale(1.06)}
#k-burger span,#k-burger span:before,#k-burger span:after{display:block;width:18px;height:2px;background:var(--k-text);border-radius:2px;transition:transform .3s,opacity .3s;content:"";position:relative}
#k-burger span:before{position:absolute;top:-6px}#k-burger span:after{position:absolute;top:6px}
#k-burger.open span{background:transparent}#k-burger.open span:before{transform:translateY(6px) rotate(45deg)}#k-burger.open span:after{transform:translateY(-6px) rotate(-45deg)}
#k-menu{position:fixed;top:64px;right:12px;z-index:9994;min-width:210px;padding:8px;border-radius:18px;border:1px solid var(--k-line);background:var(--k-panel2);backdrop-filter:blur(22px);box-shadow:0 24px 60px -20px #000;display:none;flex-direction:column;gap:4px}
#k-menu.open{display:flex}
#k-menu a,#k-menu button{display:flex;align-items:center;gap:10px;padding:11px 14px;border-radius:12px;border:0;background:transparent;color:var(--k-text)!important;font:600 14px inherit;text-decoration:none;cursor:pointer;text-align:left;transition:background .2s,color .2s,transform .2s}
#k-menu a:hover,#k-menu button:hover{background:linear-gradient(90deg,color-mix(in srgb,var(--k-a) 24%,transparent),transparent);color:#fff!important;transform:translateX(3px)}
#k-menu .k-sep{height:1px;background:var(--k-line);margin:4px 6px}
#k-menu .k-out{color:#fb7185!important}
#k-music{position:fixed;left:14px;bottom:14px;z-index:9995;width:48px;height:48px;border-radius:50%;border:0;cursor:pointer;background:linear-gradient(135deg,var(--k-a),var(--k-a2));color:#03101f;font:800 15px/1 'Inter',system-ui,sans-serif;letter-spacing:.02em;display:grid;place-items:center;box-shadow:0 10px 30px -8px var(--k-a);transition:transform .25s}
#k-music:hover{transform:scale(1.1)}
#k-music::before{content:"";position:absolute;inset:-5px;border-radius:50%;border:2px dashed var(--k-a);opacity:0;transition:opacity .3s}
#k-music.playing::before{opacity:.8;animation:kspin 6s linear infinite}
#k-music.muted{filter:grayscale(.9) brightness(.7)}
@keyframes kspin{to{transform:rotate(360deg)}}
#k-gate{position:fixed;inset:0;z-index:99999;display:none;place-items:center;background:rgba(2,6,14,.82);backdrop-filter:blur(14px)}
#k-gate.show{display:grid}
#k-gate .k-box{text-align:center;padding:34px 42px;border-radius:26px;border:1px solid var(--k-line);background:var(--k-panel2)}
#k-gate .k-ring{width:54px;height:54px;margin:0 auto 18px;border-radius:50%;border:3px solid var(--k-line);border-top-color:var(--k-a);animation:kspin .9s linear infinite}
#k-gate.done .k-ring{animation:none;border-color:#34d399;position:relative}
#k-gate.done .k-ring::after{content:"\2713";position:absolute;inset:0;display:grid;place-items:center;color:#34d399;font-size:26px;font-weight:800}
#k-gate .k-s{font:800 12px 'Inter',sans-serif;letter-spacing:.3em;color:var(--k-a)}
#k-gate .k-m{margin-top:8px;color:var(--k-muted);font-size:14px}

/* ===== ADMIN: halaman Tema Kronos (bento, posisi tetap) ===== */
.kz-bento{display:grid;grid-template-columns:repeat(6,1fr);gap:16px;grid-auto-flow:row}
.kz-span6{grid-column:span 6}.kz-span4{grid-column:span 4}.kz-span3{grid-column:span 3}.kz-span2{grid-column:span 2}
.kz-card{background:var(--k-panel);border:1px solid var(--k-line);border-radius:20px;padding:20px;backdrop-filter:blur(14px);display:flex;flex-direction:column;gap:12px;transition:border-color .3s,transform .3s}
.kz-card:hover{border-color:color-mix(in srgb,var(--k-a) 45%,transparent)}
.kz-t{margin:0;font-size:16px;font-weight:800;color:var(--k-text)}
.kz-d{margin:0;color:var(--k-muted);font-size:13px}
.kz-swatches{display:grid;grid-template-columns:repeat(6,1fr);gap:12px}
.kz-sw{margin:0;cursor:pointer;display:block}
.kz-sw input{position:absolute;opacity:0;pointer-events:none}
.kz-sw span{display:flex;flex-direction:column;align-items:center;gap:10px;padding:14px 8px;border-radius:16px;border:2px solid var(--k-line);background:rgba(255,255,255,.03);transition:all .25s}
.kz-sw i{width:100%;height:46px;border-radius:12px;background:linear-gradient(135deg,var(--a),var(--b))}
.kz-sw b{font-size:12px;color:var(--k-text);text-align:center}
.kz-sw:hover span{transform:translateY(-3px)}
.kz-sw input:checked+span{border-color:var(--a);box-shadow:0 0 0 3px color-mix(in srgb,var(--a) 25%,transparent),0 12px 30px -14px var(--a)}
.kz-file{margin:0;display:flex;align-items:center;gap:12px;padding:16px;border-radius:16px;border:2px dashed var(--k-line);background:rgba(255,255,255,.03);cursor:pointer;transition:all .25s}
.kz-file:hover{border-color:var(--k-a);background:color-mix(in srgb,var(--k-a) 8%,transparent)}
.kz-file input{display:none}
.kz-ico{width:42px;height:42px;border-radius:12px;display:grid;place-items:center;background:linear-gradient(135deg,var(--k-a),var(--k-a2));color:#03101f;font-size:20px;font-weight:800;flex:none}
.kz-fname{color:var(--k-text);font-size:13px;word-break:break-all}
.kz-now{font-size:12px;color:var(--k-muted);display:flex;flex-wrap:wrap;gap:8px;align-items:center}
.kz-chk{margin:0;display:inline-flex;gap:6px;align-items:center;color:#fb7185;cursor:pointer}
.kz-row{display:flex;align-items:center;justify-content:space-between;gap:14px;color:var(--k-text);font-weight:600;font-size:13px}
.kz-row input[type=range]{flex:1;accent-color:var(--k-a);max-width:60%}
.kz-sw2{margin:0;position:relative;width:52px;height:28px;flex:none;cursor:pointer}
.kz-sw2 input[type=checkbox]{position:absolute;opacity:0;inset:0;width:100%;height:100%;cursor:pointer;z-index:2}
.kz-sw2 i{position:absolute;inset:0;border-radius:99px;background:rgba(255,255,255,.12);border:1px solid var(--k-line);transition:background .25s}
.kz-sw2 i::after{content:"";position:absolute;top:3px;left:3px;width:20px;height:20px;border-radius:50%;background:#fff;transition:transform .3s cubic-bezier(.2,.8,.2,1)}
.kz-sw2 input:checked~i{background:linear-gradient(135deg,var(--k-a),var(--k-a2))}
.kz-sw2 input:checked~i::after{transform:translateX(24px)}
.kz-savecard{justify-content:center}
.kz-save{width:100%;height:100%;min-height:52px;border:0;border-radius:16px;background:linear-gradient(135deg,var(--k-a),var(--k-a2));color:#03101f;font-weight:800;font-size:15px;cursor:pointer;box-shadow:0 14px 34px -12px var(--k-a);transition:transform .2s,filter .2s}
.kz-save:hover{transform:translateY(-2px);filter:brightness(1.1)}
@media (max-width:900px){.kz-bento{grid-template-columns:1fr}.kz-span6,.kz-span4,.kz-span3,.kz-span2{grid-column:span 1}.kz-swatches{grid-template-columns:repeat(3,1fr)}}
/* ===== v2: toolbar admin (Search + Create New) rapi ===== */
.box-header,.box-header.with-border{display:flex!important;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:12px;padding:14px 18px!important}
.box-header::before,.box-header::after{display:none!important}
.box-header>.box-title{float:none!important;margin:0!important;display:block;flex:1 1 auto}
.box-header>.box-tools,.box-header .box-tools{position:static!important;float:none!important;right:auto!important;top:auto!important;margin:0!important;display:flex!important;align-items:center;gap:10px;flex:0 1 auto;flex-wrap:wrap}
.box-header .box-tools form{margin:0!important;display:flex!important}
.box-header .box-tools .input-group,.box-header .box-tools .input-group.input-group-sm{display:flex!important;align-items:center;gap:8px;width:auto!important;max-width:none!important;float:none!important;table-layout:auto}
.box-header .box-tools .input-group .form-control,.box-header .box-tools .form-control.pull-right{float:none!important;display:block!important;width:230px!important;height:38px!important;padding:0 18px!important;border-radius:999px!important;z-index:1}
.box-header .box-tools .input-group-btn{display:flex!important;align-items:center;gap:8px;width:auto!important;font-size:13px!important;white-space:nowrap}
.box-header .box-tools .input-group-btn a{display:inline-flex;text-decoration:none}
.box-header .box-tools .btn{height:38px!important;padding:0 20px!important;margin:0!important;border-radius:999px!important;display:inline-flex!important;align-items:center;justify-content:center;gap:6px;font-weight:700;font-size:13px;float:none!important}
.box-header .box-tools .btn.btn-default{width:38px;padding:0!important;background:rgba(255,255,255,.07)!important;border:1px solid var(--k-line)!important;color:var(--k-a)!important}
.box-header .box-tools .btn.btn-default:hover{background:var(--k-a)!important;color:#03101f!important}
.box-header .box-tools .btn-primary,.box-header .box-tools .btn-success{background:linear-gradient(135deg,var(--k-a),var(--k-a2))!important;color:#03101f!important;border:0!important;box-shadow:0 10px 26px -12px var(--k-a)}
@media (max-width:640px){.box-header .box-tools,.box-header .box-tools form,.box-header .box-tools .input-group{width:100%!important}.box-header .box-tools .input-group .form-control{flex:1;width:auto!important;min-width:0}}

/* ===== v2: tampilan mengikuti desain Kronos ===== */
.skin-blue .sidebar-menu>li>a{border:1px solid var(--k-line)!important;border-radius:12px!important;margin:6px 14px!important;padding:11px 14px!important;background:rgba(255,255,255,.02)!important}
.skin-blue .sidebar-menu>li:hover>a,.skin-blue .sidebar-menu>li.active>a{border-color:var(--k-a)!important;background:color-mix(in srgb,var(--k-a) 14%,transparent)!important;box-shadow:0 0 22px -6px var(--k-a);color:#fff!important;padding-left:14px!important}
.sidebar-menu>li>a>.fa,.sidebar-menu>li>a>.fas{color:var(--k-a);width:22px}
.main-header .logo .logo-lg,.main-header .logo .logo-mini{font-weight:900;letter-spacing:.22em;text-transform:uppercase;background:linear-gradient(90deg,var(--k-a),var(--k-a2));-webkit-background-clip:text;background-clip:text;color:transparent}
.content-header>h1{text-transform:uppercase;letter-spacing:.06em;font-size:20px!important}
.small-box,.small-box[class*="bg-"]{background:var(--k-panel)!important;color:var(--k-text)!important}
.small-box h3{color:var(--k-a)!important;font-weight:800}
.small-box p{color:var(--k-muted)!important}
.small-box .icon{color:color-mix(in srgb,var(--k-a) 16%,transparent)!important}
.small-box>.small-box-footer{background:rgba(255,255,255,.05)!important;color:var(--k-text)!important;border-radius:0 0 16px 16px}
.info-box-icon{background:linear-gradient(135deg,var(--k-a),var(--k-a2))!important;border-radius:14px 0 0 14px!important}
.info-box-content{color:var(--k-text)}
@media (min-width:1024px){
  [class*="SubNavigation"]{position:fixed!important;left:0;top:56px;bottom:0;width:240px;z-index:50;overflow-y:auto;padding:14px 12px!important;border-right:1px solid var(--k-line)!important;border-bottom:0!important;height:auto!important}
  [class*="SubNavigation"]>div{display:flex!important;flex-direction:column!important;align-items:stretch!important;max-width:none!important;height:auto!important;gap:8px;margin:0!important;padding:0!important}
  [class*="SubNavigation"] a{display:flex!important;align-items:center;height:auto!important;padding:11px 14px!important;border:1px solid var(--k-line)!important;border-radius:12px!important;background:rgba(255,255,255,.02)}
  [class*="SubNavigation"] a:hover,[class*="SubNavigation"] a.active,[class*="SubNavigation"] a[aria-current]{border-color:var(--k-a)!important;background:color-mix(in srgb,var(--k-a) 14%,transparent)!important;box-shadow:0 0 22px -6px var(--k-a)!important;color:#fff!important}
  [class*="SubNavigation"] ~ div{margin-left:240px}
}

KRONOS_CSS

# ------------------------------ JS ------------------------------------
cat > public/themes/kronos/kronos.js <<'KRONOS_JS'
/* KRONOS THEME - GSAP + Lenis + musik + login + menu */
(function () {
  'use strict';
  var K = window.KRONOS || {};
  var LS = window.localStorage, SS = window.sessionStorage;
  var $ = function (s, r) { return (r || document).querySelector(s); };
  var path = function () { return location.pathname; };
  var isAuth = function () { return /^\/auth\//.test(path()); };
  function lsGet(k) { try { return JSON.parse(LS.getItem(k) || 'null'); } catch (e) { return null; } }
  function lsSet(k, v) { try { LS.setItem(k, JSON.stringify(v)); } catch (e) {} }

  function loadScript(local, cdn) {
    return new Promise(function (res) {
      var s = document.createElement('script');
      s.src = local;
      s.onload = function () { res(true); };
      s.onerror = function () {
        var c = document.createElement('script');
        c.src = cdn; c.onload = function () { res(true); }; c.onerror = function () { res(false); };
        document.head.appendChild(c);
      };
      document.head.appendChild(s);
    });
  }

  /* ---------- background ---------- */
  function buildBg() {
    if ($('#k-bg')) return;
    var d = document.createElement('div'); d.id = 'k-bg';
    if (K.bg && K.bg.src && K.bg.type === 'image') {
      var i = document.createElement('img'); i.src = K.bg.src; i.alt = ''; d.appendChild(i);
    } else if (K.bg && K.bg.src && K.bg.type === 'video') {
      var v = document.createElement('video');
      v.src = K.bg.src; v.muted = true; v.defaultMuted = true; v.loop = true; v.autoplay = true;
      v.playsInline = true; v.setAttribute('muted', ''); v.setAttribute('playsinline', ''); v.volume = 0;
      d.appendChild(v);
      var p = function () { v.play().catch(function () {}); };
      p(); document.addEventListener('visibilitychange', p);
      ['pointerdown', 'touchstart'].forEach(function (e) { addEventListener(e, p, { once: true, passive: true }); });
    }
    document.body.insertBefore(d, document.body.firstChild);
  }

  /* ---------- musik (lanjut dari posisi terakhir saat refresh) ---------- */
  function buildMusic() {
    if (!K.music || !K.music.on || !K.music.src || $('#k-music')) return;
    var a = new Audio(); a.src = K.music.src; a.loop = true; a.preload = 'auto'; a.volume = Math.max(0, Math.min(1, K.music.vol || .4));
    var btn = document.createElement('button');
    btn.id = 'k-music'; btn.type = 'button'; btn.title = 'Musik'; btn.textContent = K.ini || 'P';
    document.body.appendChild(btn);
    var userPaused = !!lsGet('k_paused');
    var pos = lsGet('k_pos');
    var start = 0;
    if (pos && pos.src === K.music.src && Date.now() - pos.ts < 60000) { start = pos.t + (pos.paused ? 0 : (Date.now() - pos.ts) / 1000); }
    var seeked = false;
    a.addEventListener('loadedmetadata', function () {
      if (!seeked && start > 0 && isFinite(a.duration)) { a.currentTime = start % a.duration; seeked = true; }
    });
    function ui() { btn.classList.toggle('playing', !a.paused); btn.classList.toggle('muted', a.paused); }
    function save() { if (a.currentTime > 0) lsSet('k_pos', { src: K.music.src, t: a.currentTime, ts: Date.now(), paused: a.paused }); }
    setInterval(save, 200);
    addEventListener('pagehide', save); addEventListener('beforeunload', save);
    a.addEventListener('play', ui); a.addEventListener('pause', ui);
    btn.addEventListener('click', function () {
      if (a.paused) { userPaused = false; lsSet('k_paused', 0); a.play().catch(function () {}); }
      else { userPaused = true; lsSet('k_paused', 1); a.pause(); }
      if (window.gsap) gsap.fromTo(btn, { scale: .85 }, { scale: 1, duration: .5, ease: 'elastic.out(1,.5)' });
    });
    function tryPlay() {
      if (userPaused) { ui(); return; }
      a.play().then(ui).catch(function () {
        var go = function () {
          if (userPaused) return;
          a.play().then(function () {
            ['pointerdown', 'keydown', 'touchstart'].forEach(function (e) { removeEventListener(e, go, true); });
          }).catch(function () {});
        };
        ['pointerdown', 'keydown', 'touchstart'].forEach(function (e) { addEventListener(e, go, true); });
      });
    }
    tryPlay(); ui();
  }

  /* ---------- hamburger menu ---------- */
  function buildMenu() {
    if ($('#k-burger') || !K.user) return;
    var b = document.createElement('button'); b.id = 'k-burger'; b.type = 'button'; b.setAttribute('aria-label', 'Menu'); b.innerHTML = '<span></span>';
    var m = document.createElement('div'); m.id = 'k-menu';
    var items = [['Server', '/'], ['Akun', '/account']];
    if (K.user.admin) { items.push(['Admin', '/admin']); items.push(['Tema Kronos', '/admin/kronos']); }
    items.forEach(function (x) { var a = document.createElement('a'); a.href = x[1]; a.textContent = x[0]; m.appendChild(a); });
    var sep = document.createElement('div'); sep.className = 'k-sep'; m.appendChild(sep);
    var o = document.createElement('button'); o.type = 'button'; o.className = 'k-out'; o.textContent = 'Logout';
    o.onclick = function () {
      var f = document.createElement('form'); f.method = 'POST'; f.action = '/auth/logout';
      var t = document.createElement('input'); t.type = 'hidden'; t.name = '_token'; t.value = K.csrf; f.appendChild(t);
      document.body.appendChild(f); f.submit();
    };
    m.appendChild(o);
    document.body.appendChild(b); document.body.appendChild(m);
    function toggle(force) {
      var open = typeof force === 'boolean' ? force : !m.classList.contains('open');
      b.classList.toggle('open', open); m.classList.toggle('open', open);
      if (open && window.gsap) {
        gsap.fromTo(m, { y: -10, opacity: 0, scale: .96 }, { y: 0, opacity: 1, scale: 1, duration: .35, ease: 'power3.out' });
        gsap.fromTo(m.children, { x: 14, opacity: 0 }, { x: 0, opacity: 1, duration: .35, stagger: .05, delay: .05, ease: 'power2.out' });
      }
    }
    b.onclick = function (e) { e.stopPropagation(); toggle(); };
    document.addEventListener('click', function (e) { if (!m.contains(e.target)) toggle(false); });
    document.addEventListener('keydown', function (e) { if (e.key === 'Escape') toggle(false); });
  }

  /* ---------- login: PROSES -> BERHASIL, hide reCAPTCHA, lihat password ---------- */
  var gate;
  function showGate(state) {
    if (!gate) {
      gate = document.createElement('div'); gate.id = 'k-gate';
      gate.innerHTML = '<div class="k-box"><div class="k-ring"></div><div class="k-s"></div><div class="k-m"></div></div>';
      document.body.appendChild(gate);
    }
    gate.classList.toggle('done', state === 'ok');
    $('.k-s', gate).textContent = state === 'ok' ? 'BERHASIL MASUK' : 'PROSES';
    $('.k-m', gate).textContent = state === 'ok' ? 'Mengalihkan ke dashboard...' : 'Memeriksa keamanan akun...';
    gate.classList.add('show');
    if (window.gsap) gsap.fromTo($('.k-box', gate), { scale: .9, opacity: 0 }, { scale: 1, opacity: 1, duration: .4, ease: 'back.out(1.6)' });
  }
  function hideGate() { if (gate) gate.classList.remove('show'); }

  function loginFlow() {
    if (SS.getItem('k_login') && !isAuth()) {
      SS.removeItem('k_login'); showGate('ok'); setTimeout(hideGate, 1100);
    } else if (SS.getItem('k_login') && isAuth()) { SS.removeItem('k_login'); }
    document.addEventListener('submit', function (e) {
      if (!isAuth() || !/login/.test(path())) return;
      SS.setItem('k_login', '1'); showGate('proc');
      var t0 = Date.now();
      var iv = setInterval(function () {
        if (!isAuth()) { clearInterval(iv); SS.removeItem('k_login'); showGate('ok'); setTimeout(hideGate, 1100); return; }
        var err = document.querySelector('[class*="MessageBox"],[class*="FlashMessage"],[role="alert"]');
        if ((err && Date.now() - t0 > 700) || Date.now() - t0 > 25000) { clearInterval(iv); SS.removeItem('k_login'); hideGate(); }
      }, 250);
    }, true);
  }

  var EYE = '<svg viewBox="0 0 24 24"><path d="M1 12s4-8 11-8 11 8 11 8-4 8-11 8S1 12 1 12z"/><circle cx="12" cy="12" r="3"/></svg>';
  var EYEOFF = '<svg viewBox="0 0 24 24"><path d="M17.9 17.9A10.9 10.9 0 0 1 12 20C5 20 1 12 1 12a18.5 18.5 0 0 1 5.1-5.9M9.9 4.2A10.9 10.9 0 0 1 12 4c7 0 11 8 11 8a18.5 18.5 0 0 1-2.2 3.2M14.1 14.1a3 3 0 1 1-4.2-4.2M1 1l22 22"/></svg>';
  function decorate() {
    document.querySelectorAll('input[type=password]:not([data-k-eye])').forEach(function (inp) {
      inp.setAttribute('data-k-eye', '1');
      var p = inp.parentElement; if (!p) return;
      if (getComputedStyle(p).position === 'static') p.style.position = 'relative';
      inp.style.paddingRight = '52px';
      var b = document.createElement('button'); b.type = 'button'; b.className = 'k-eye'; b.setAttribute('aria-label', 'Lihat password'); b.innerHTML = EYE;
      b.onclick = function () { var s = inp.type === 'password'; inp.type = s ? 'text' : 'password'; b.innerHTML = s ? EYEOFF : EYE; };
      p.appendChild(b);
    });
    if (isAuth()) {
      document.querySelectorAll('body *:not(script):not(style):not(.k-hide)').forEach(function (el) {
        if (el.children.length === 0 && el.textContent && el.textContent.length < 200 && /recaptcha/i.test(el.textContent)) { el.classList.add('k-hide'); }
      });
    }
  }

  /* ---------- allocation otomatis (admin) ---------- */
  function allocation() {
    var $j = window.jQuery; if (!$j) return;
    var ports = $j('#pAllocationPorts, select[name="allocation_ports[]"]').first();
    if (ports.length) {
      ports.closest('form').on('submit', function () {
        var ip = $j('#pAllocationIP, [name="allocation_ip"]').first();
        if (ip.is('select') && !ip.val() && ip.find('option').length) { ip.val(ip.find('option').first().val()).trigger('change'); }
        if (!ports.val() || !ports.val().length) {
          var r = '25565-25600'; ports.append(new Option(r, r, true, true)).trigger('change');
        }
      });
    }
    var sa = $j('#pAllocation');
    if (sa.length) {
      sa.closest('form').on('submit', function () {
        if (!sa.val() && sa.find('option[value!=""]').length) { sa.val(sa.find('option[value!=""]').first().val()); }
      });
    }
  }

  /* ---------- animasi GSAP + Lenis ---------- */
  var TARGETS = '.box,.small-box,.info-box,.kz-card,[class*="GreyRowBox"],[class*="TitledGreyBox"],[class*="ContentBox"],[class*="LoginFormContainer"]';
  function anim() {
    if (!window.gsap) return;
    var els = Array.prototype.filter.call(document.querySelectorAll(TARGETS), function (e) { return !e.dataset.ka; });
    if (!els.length) return;
    els.forEach(function (e) { e.dataset.ka = '1'; });
    gsap.fromTo(els, { y: 18, opacity: 0, scale: .985 }, { y: 0, opacity: 1, scale: 1, duration: .6, ease: 'power3.out', stagger: .05, clearProps: 'transform,opacity' });
  }
  var tmr;
  function watch() {
    new MutationObserver(function () { clearTimeout(tmr); tmr = setTimeout(function () { decorate(); anim(); }, 80); })
      .observe(document.body, { childList: true, subtree: true });
  }
  function lenis() {
    if (!window.Lenis || window.__kl) return; window.__kl = 1;
    var l = new Lenis({
      lerp: .1, smoothWheel: true,
      prevent: function (n) { return !!(n.closest && n.closest('.xterm,.modal,.select2-dropdown,textarea,[data-lenis-prevent],[class*="Modal"]')); }
    });
    (function raf(t) { l.raf(t); requestAnimationFrame(raf); })(0);
  }

  function init() {
    buildBg(); buildMenu(); buildMusic(); loginFlow(); decorate(); allocation();
    document.addEventListener('change', function (e) {
      if (e.target.matches && e.target.matches('.kz-file input')) {
        var n = e.target.closest('.kz-file').querySelector('.kz-fname');
        n.textContent = e.target.files[0] ? e.target.files[0].name : 'Belum ada file';
      }
    });
    watch();
    var need = [];
    if (!window.gsap) need.push(loadScript('/themes/kronos/vendor/gsap.min.js', 'https://cdnjs.cloudflare.com/ajax/libs/gsap/3.12.5/gsap.min.js'));
    if (!window.Lenis) need.push(loadScript('/themes/kronos/vendor/lenis.min.js', 'https://cdn.jsdelivr.net/npm/lenis@1.1.9/dist/lenis.min.js'));
    Promise.all(need).then(function () { anim(); lenis(); });
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init); else init();
})();
KRONOS_JS

# ------------------------------ PATCH BLADE & ROUTES ------------------
say "Memasang ke template & route..."
for f in "$WRAP" "$ADMIN"; do
  if ! grep -q "kronos.head" "$f"; then
    perl -0777 -i -pe 's#</head>#    \@include(\x27kronos.head\x27)\n</head>#i' "$f"
  fi
  grep -q "kronos.head" "$f" || die "Gagal inject head ke $f"
done
ok "Template ter-patch"

if ! grep -q "admin.kronos" "$ROUTES"; then
cat >> "$ROUTES" <<'KRONOS_ROUTE'

/* --- Kronos Theme --- */
Route::get('/kronos', [\Pterodactyl\Http\Controllers\Admin\KronosController::class, 'index'])->name('admin.kronos');
Route::post('/kronos', [\Pterodactyl\Http\Controllers\Admin\KronosController::class, 'update'])->name('admin.kronos.update');
KRONOS_ROUTE
fi
ok "Route /admin/kronos"

if ! grep -q "admin.kronos" "$ADMIN"; then
  SNIP_FILE="$(mktemp)"
  cat > "$SNIP_FILE" <<'KRONOS_SIDE'
                        <li class="{{ ! starts_with(Route::currentRouteName(), 'admin.kronos') ?: 'active' }}">
                            <a href="{{ route('admin.kronos') }}">
                                <i class="fa fa-paint-brush"></i> <span>Tema Kronos</span>
                            </a>
                        </li>
KRONOS_SIDE
  SNIP="$SNIP_FILE" perl -0777 -i -pe 'BEGIN{local $/; open F,"<",$ENV{SNIP}; $s=<F>; close F} s/(<li[^>]*>\s*<a href="\{\{ route\(\x27admin\.api\.index\x27\)\s*\}\}">.*?<\/li>)/$1\n$s/s' "$ADMIN"
  rm -f "$SNIP_FILE"
  grep -q "admin.kronos" "$ADMIN" && ok "Menu 'Tema Kronos' ada setelah Application API" || warn "Menu sidebar tidak otomatis masuk; buka manual /admin/kronos"
fi

# ------------------------------ PERMISSION & CACHE --------------------
chown -R "$OWNER" public/themes/kronos resources/views/kronos resources/views/admin/kronos.blade.php app/Http/Controllers/Admin/KronosController.php 2>/dev/null || true
chmod -R 775 public/themes/kronos/uploads
clear_cache
php artisan route:list >/dev/null 2>&1 && ok "Route valid" || warn "Cek 'php artisan route:list' untuk error"

echo
ok "KRONOS terpasang. Buka /admin/kronos (menu: Tema Kronos)."
echo "Tips upload besar: naikkan upload_max_filesize & post_max_size di php.ini, lalu restart php-fpm & nginx (client_max_body_size)."
echo "Hapus tema: bash thema.sh uninstall"
