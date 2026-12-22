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

# ===== KRONOS_V5_DEFS =====
P="$PTERO"; CATATAN="$PTERO/storage/kronos-frame"; POLA="X-Frame-Options[ \"']+"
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
  # --- Kronos v5: kembalikan header bingkai ---
  frame_panel SAMEORIGIN DENY
  if [ -f "$CATATAN" ]; then atur_frame SAMEORIGIN DENY; rm -f "$CATATAN"; fi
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
@php $cur = $pal[$s['color']] ?? $pal['cyan']; @endphp
<div class="kz">
@if(session('kz_ok'))<div class="kz-toast ok">{{ session('kz_ok') }}</div>@endif
@if(session('kz_err'))<div class="kz-toast err">{{ session('kz_err') }}</div>@endif
@if(!$canEdit)<div class="kz-toast warn">Mode kunci aktif: hanya admin ID 1 yang boleh mengubah tema.</div>@endif
<form method="POST" action="{{ route('admin.kronos.update') }}" enctype="multipart/form-data">
{!! csrf_field() !!}
<fieldset class="kz-fs" @if(!$canEdit) disabled @endif>
<div class="kz-grid">

  <section class="kz-card kz-hero kz-s12">
    <div class="kz-hero-tx">
      <span class="kz-tag">KRONOS THEME</span>
      <h2>Atur tampilan panel kamu</h2>
      <p>Pilih warna, background, dan musik latar. Pratinjau di samping berubah langsung saat kamu memilih warna.</p>
    </div>
    <div class="kz-pv" style="--a:{{ $cur[0] }};--b:{{ $cur[1] }};@if($s['bg_type']==='image' && $s['bg_file']) background-image:url('/themes/kronos/uploads/{{ $s['bg_file'] }}');@endif">
      <div class="kz-pv-in">
        <div class="kz-pv-side"><i class="on"></i><i></i><i></i><i></i><i></i></div>
        <div class="kz-pv-main">
          <div class="kz-pv-top"></div>
          <div class="kz-pv-stats"><i></i><i></i><i></i></div>
          <div class="kz-pv-bento"><i></i><i></i></div>
        </div>
      </div>
    </div>
  </section>

  <section class="kz-card kz-s12">
    <div class="kz-head">
      <span class="kz-hico"><svg viewBox="0 0 24 24"><circle cx="13.5" cy="6.5" r="1"/><circle cx="17.5" cy="10.5" r="1"/><circle cx="8.5" cy="7.5" r="1"/><circle cx="6.5" cy="12.5" r="1"/><path d="M12 2a10 10 0 1 0 0 20c1.1 0 2-.9 2-2 0-.5-.2-1-.5-1.3-.3-.4-.5-.8-.5-1.3 0-1.1.9-2 2-2h2.4a4 4 0 0 0 4-4C21 6 17 2 12 2z"/></svg></span>
      <div><h3>Warna tema</h3><p>6 pilihan warna aksen</p></div>
    </div>
    <div class="kz-sws">
      @foreach($pal as $key => $p)
      <label class="kz-sw">
        <input type="radio" name="color" value="{{ $key }}" data-a="{{ $p[0] }}" data-b="{{ $p[1] }}" @if($s['color']===$key) checked @endif>
        <span style="--a:{{ $p[0] }};--b:{{ $p[1] }}"><i></i><b>{{ $p[2] }}</b><em></em></span>
      </label>
      @endforeach
    </div>
  </section>

  <section class="kz-card kz-s6">
    <div class="kz-head">
      <span class="kz-hico"><svg viewBox="0 0 24 24"><rect x="3" y="3" width="18" height="18" rx="2"/><circle cx="8.5" cy="8.5" r="1.5"/><path d="m21 15-5-5L5 21"/></svg></span>
      <div><h3>Background</h3><p>Gambar atau video apa saja. Suara video otomatis dibuang.</p></div>
    </div>
    <div class="kz-media">
      @if($s['bg_file'] && $s['bg_type']==='image')<img src="/themes/kronos/uploads/{{ $s['bg_file'] }}" alt="">
      @elseif($s['bg_file'] && $s['bg_type']==='video')<video src="/themes/kronos/uploads/{{ $s['bg_file'] }}" muted loop autoplay playsinline></video>
      @else<span>Belum ada background</span>@endif
    </div>
    <label class="kz-drop">
      <input type="file" name="background" accept="image/*,video/*">
      <span class="kz-drop-ic"><svg viewBox="0 0 24 24"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><path d="m17 8-5-5-5 5"/><path d="M12 3v12"/></svg></span>
      <span class="kz-drop-tx"><b>Pilih file</b><span class="kz-fname" data-def="JPG, PNG, WEBP, GIF, MP4, WEBM, MOV, MKV">JPG, PNG, WEBP, GIF, MP4, WEBM, MOV, MKV</span></span>
    </label>
    <div class="kz-chip">
      @if($s['bg_file'])
        <i class="kz-dot"></i><span>Aktif ({{ $s['bg_type'] }})</span><code>{{ $s['bg_file'] }}</code>
        <label class="kz-rm"><input type="checkbox" name="remove_bg" value="1"> Hapus</label>
      @else
        <i class="kz-dot off"></i><span>Belum ada file</span>
      @endif
    </div>
  </section>

  <section class="kz-card kz-s6">
    <div class="kz-head">
      <span class="kz-hico"><svg viewBox="0 0 24 24"><path d="M9 18V5l12-2v13"/><circle cx="6" cy="18" r="3"/><circle cx="18" cy="16" r="3"/></svg></span>
      <div><h3>Musik latar</h3><p>Audio atau video, yang diambil hanya suaranya.</p></div>
    </div>
    <label class="kz-drop">
      <input type="file" name="music" accept="audio/*,video/*">
      <span class="kz-drop-ic"><svg viewBox="0 0 24 24"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><path d="m17 8-5-5-5 5"/><path d="M12 3v12"/></svg></span>
      <span class="kz-drop-tx"><b>Pilih file</b><span class="kz-fname" data-def="MP3, WAV, OGG, M4A, FLAC, atau video">MP3, WAV, OGG, M4A, FLAC, atau video</span></span>
    </label>
    <div class="kz-chip">
      @if($s['music_file'])
        <i class="kz-dot"></i><span>Aktif</span><code>{{ $s['music_file'] }}</code>
        <label class="kz-rm"><input type="checkbox" name="remove_music" value="1"> Hapus</label>
      @else
        <i class="kz-dot off"></i><span>Belum ada file</span>
      @endif
    </div>
    <div class="kz-line">
      <div><b>Putar musik</b><small>Autoplay setelah interaksi pertama</small></div>
      <label class="kz-sw2"><input type="hidden" name="music_on" value="0"><input type="checkbox" name="music_on" value="1" @if($s['music_on']) checked @endif><i></i></label>
    </div>
    <div class="kz-line">
      <div><b>Volume</b><small>0 sampai 100 persen</small></div>
      <div class="kz-vol"><input type="range" name="music_volume" min="0" max="1" step="0.05" value="{{ $s['music_volume'] }}"><output>{{ (int)round($s['music_volume']*100) }}%</output></div>
    </div>
  </section>

  <section class="kz-card kz-s12">
    <div class="kz-head">
      <span class="kz-hico"><svg viewBox="0 0 24 24"><rect x="3" y="11" width="18" height="11" rx="2"/><path d="M7 11V7a5 5 0 0 1 10 0v4"/></svg></span>
      <div><h3>Akses edit</h3><p>Siapa yang boleh mengubah tema</p></div>
    </div>
    <div class="kz-line">
      <div><b>Hanya admin ID 1</b><small>Jika aktif, admin lain tidak bisa menyimpan perubahan tema</small></div>
      <label class="kz-sw2"><input type="hidden" name="only_admin1" value="0"><input type="checkbox" name="only_admin1" value="1" @if($s['only_admin1']) checked @endif><i></i></label>
    </div>
  </section>

  <div class="kz-bar kz-s12">
    <span>Perubahan baru berlaku setelah disimpan.</span>
    <button type="submit" class="kz-save">Simpan tema</button>
  </div>

</div>
</fieldset>
</form>
</div>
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
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700;800;900&display=swap">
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
[class*="SubNavigation"]{background:var(--k-panel)!important;backdrop-filter:blur(18px);-webkit-backdrop-filter:blur(18px);border-bottom:1px solid var(--k-line)!important;box-shadow:none!important}
[class*="SubNavigation"] a{color:var(--k-muted)!important;transition:color .2s}
[class*="SubNavigation"] a:hover{color:var(--k-text)!important}
[class*="SubNavigation"] a.active,[class*="SubNavigation"] a[aria-current]{color:var(--k-a)!important;border-color:var(--k-a)!important;box-shadow:inset 0 -2px 0 var(--k-a)!important}
[class*="GreyRowBox"],[class*="TitledGreyBox"],[class*="ContentBox"]{background:var(--k-panel)!important;border:1px solid var(--k-line)!important;border-radius:var(--k-r)!important;backdrop-filter:blur(14px);-webkit-backdrop-filter:blur(14px);box-shadow:0 14px 40px -22px #000!important;transition:transform .3s cubic-bezier(.2,.8,.2,1),border-color .3s,box-shadow .3s}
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
.wrapper,.skin-blue .wrapper,.content-wrapper,.right-side,.main-footer,.content{background:transparent!important;color:var(--k-text)}
.skin-blue .main-header .navbar,.skin-blue .main-header .logo,.main-header .navbar,.main-header .logo{background:var(--k-panel)!important;backdrop-filter:blur(18px);border-bottom:1px solid var(--k-line);box-shadow:none!important;color:var(--k-text)!important}
.skin-blue .main-header .navbar .nav>li>a,.skin-blue .main-header .navbar .sidebar-toggle{color:var(--k-muted)!important}
.skin-blue .main-header .navbar .nav>li>a:hover,.skin-blue .main-header .navbar .sidebar-toggle:hover{background:rgba(255,255,255,.06)!important;color:var(--k-a)!important}
.main-sidebar,.left-side,.skin-blue .main-sidebar,.skin-blue .left-side{background:var(--k-panel)!important;backdrop-filter:blur(20px);border-right:1px solid var(--k-line)}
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
#k-music{position:fixed;right:16px;bottom:16px;z-index:9995;width:48px;height:48px;border-radius:50%;border:0;cursor:pointer;background:linear-gradient(135deg,var(--k-a),var(--k-a2));color:#03101f;font:800 15px/1 'Inter',system-ui,sans-serif;letter-spacing:.02em;display:grid;place-items:center;box-shadow:0 10px 30px -8px var(--k-a);transition:transform .25s}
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

/* ===== ADMIN: halaman Tema Kronos ===== */
.kz,.kz *{box-sizing:border-box}
.kz label{margin:0;font-weight:inherit;max-width:none;display:block}
.kz h2,.kz h3,.kz p{margin:0}
.kz-fs{border:0;padding:0;margin:0;min-width:0}
.kz-grid{display:grid;grid-template-columns:repeat(12,minmax(0,1fr));gap:16px;grid-auto-flow:row}
.kz-s12{grid-column:span 12}.kz-s6{grid-column:span 6}
.kz-card{position:relative;background:var(--k-panel);border:1px solid var(--k-line);border-radius:22px;padding:22px;backdrop-filter:blur(14px);display:flex;flex-direction:column;gap:16px;overflow:hidden;min-width:0}
.kz-card::before{content:"";position:absolute;inset:0 0 auto 0;height:1px;background:linear-gradient(90deg,transparent,var(--k-a),transparent);opacity:.5}
.kz-head{display:flex;align-items:center;gap:12px}
.kz-hico{width:40px;height:40px;border-radius:12px;display:grid;place-items:center;background:color-mix(in srgb,var(--k-a) 16%,transparent);color:var(--k-a);flex:none}
.kz-hico svg,.kz-drop-ic svg{width:20px;height:20px;stroke:currentColor;fill:none;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.kz-head h3{font-size:15px;font-weight:800;color:var(--k-text)}
.kz-head p{font-size:12px;color:var(--k-muted);margin-top:2px}
/* hero */
.kz-hero{display:grid;grid-template-columns:1.1fr 1fr;gap:28px;align-items:center}
.kz-tag{display:inline-block;padding:5px 12px;border-radius:999px;border:1px solid var(--k-line);background:rgba(255,255,255,.04);color:var(--k-a);font-size:11px;font-weight:800;letter-spacing:.2em}
.kz-hero h2{font-size:28px;font-weight:900;line-height:1.15;color:var(--k-text);margin-top:14px}
.kz-hero p{color:var(--k-muted);margin-top:10px;max-width:46ch;line-height:1.6;font-size:14px}
.kz-pv{--a:#22d3ee;--b:#3b82f6;position:relative;width:100%;aspect-ratio:16/9;border-radius:18px;border:1px solid var(--k-line);overflow:hidden;background:radial-gradient(120% 90% at 100% 0,color-mix(in srgb,var(--a) 38%,transparent),transparent 60%),radial-gradient(100% 80% at 0 100%,color-mix(in srgb,var(--b) 38%,transparent),transparent 60%),#050c1b;background-size:cover;background-position:center}
.kz-pv-in{position:absolute;inset:0;display:grid;grid-template-columns:22% minmax(0,1fr);gap:8px;padding:10px;background:rgba(4,10,22,.55)}
.kz-pv-side{display:flex;flex-direction:column;gap:6px}
.kz-pv-side i{display:block;height:14%;border-radius:6px;border:1px solid rgba(255,255,255,.12);background:rgba(255,255,255,.03)}
.kz-pv-side i.on{border-color:var(--a);background:color-mix(in srgb,var(--a) 20%,transparent);box-shadow:0 0 12px -2px var(--a)}
.kz-pv-main{display:grid;grid-template-rows:12% 28% minmax(0,1fr);gap:8px;min-height:0}
.kz-pv-top,.kz-pv-stats i,.kz-pv-bento i{display:block;border-radius:8px;border:1px solid rgba(255,255,255,.1);background:rgba(255,255,255,.05)}
.kz-pv-stats{display:grid;grid-template-columns:repeat(3,1fr);gap:8px}
.kz-pv-stats i:first-child{border-color:var(--a);box-shadow:inset 0 -3px 0 var(--a)}
.kz-pv-bento{display:grid;grid-template-columns:2fr 1fr;gap:8px}
.kz-pv-bento i:first-child{background:linear-gradient(135deg,color-mix(in srgb,var(--a) 30%,transparent),color-mix(in srgb,var(--b) 20%,transparent))}
/* swatches */
.kz-sws{display:grid;grid-template-columns:repeat(6,minmax(0,1fr));gap:12px}
.kz-sw{position:relative;cursor:pointer}
.kz-sw input{position:absolute;opacity:0;width:0;height:0;pointer-events:none}
.kz-sw>span{display:flex;flex-direction:column;gap:10px;padding:10px;border-radius:16px;border:1.5px solid var(--k-line);background:rgba(255,255,255,.03);transition:transform .25s,border-color .25s,box-shadow .25s}
.kz-sw i{display:block;height:54px;border-radius:10px;background:linear-gradient(135deg,var(--a),var(--b))}
.kz-sw b{font-size:12px;font-weight:700;color:var(--k-text);text-align:center}
.kz-sw em{position:absolute;top:16px;right:16px;width:20px;height:20px;border-radius:50%;background:#fff;opacity:0;transform:scale(.5);transition:all .25s;display:grid;place-items:center;font-style:normal}
.kz-sw em::before{content:"\2713";color:#03101f;font-size:12px;font-weight:900}
.kz-sw:hover>span{transform:translateY(-3px)}
.kz-sw input:checked+span{border-color:var(--a);box-shadow:0 0 0 3px color-mix(in srgb,var(--a) 22%,transparent),0 14px 30px -16px var(--a)}
.kz-sw input:checked+span em{opacity:1;transform:scale(1)}
/* media + dropzone */
.kz-media{position:relative;aspect-ratio:16/7;border-radius:16px;border:1px solid var(--k-line);background:rgba(255,255,255,.03);display:grid;place-items:center;color:var(--k-muted);font-size:12px;overflow:hidden}
.kz-media img,.kz-media video{position:absolute;inset:0;width:100%;height:100%;object-fit:cover}
.kz-drop{display:flex!important;align-items:center;gap:14px;padding:14px 16px;border-radius:16px;border:1.5px dashed color-mix(in srgb,var(--k-a) 42%,transparent);background:color-mix(in srgb,var(--k-a) 5%,transparent);cursor:pointer;transition:background .25s,border-color .25s,transform .25s}
.kz-drop:hover{background:color-mix(in srgb,var(--k-a) 11%,transparent);border-color:var(--k-a);transform:translateY(-1px)}
.kz-drop input{display:none}
.kz-drop-ic{width:44px;height:44px;border-radius:14px;display:grid;place-items:center;flex:none;background:linear-gradient(135deg,var(--k-a),var(--k-a2));color:#03101f}
.kz-drop-tx{display:flex;flex-direction:column;gap:2px;min-width:0}
.kz-drop-tx b{font-size:14px;color:var(--k-text)}
.kz-fname{font-size:12px;color:var(--k-muted);word-break:break-all}
.kz-chip{display:flex;align-items:center;flex-wrap:wrap;gap:8px;font-size:12px;color:var(--k-muted)}
.kz-chip code{font-size:11px;padding:2px 8px;word-break:break-all}
.kz-dot{display:inline-block;width:8px;height:8px;border-radius:50%;background:#34d399;box-shadow:0 0 10px #34d399}
.kz-dot.off{background:#64748b;box-shadow:none}
.kz-rm{display:inline-flex!important;align-items:center;gap:6px;margin-left:auto!important;padding:4px 12px;border-radius:999px;border:1px solid rgba(251,113,133,.4);color:#fb7185!important;cursor:pointer;font-size:11px;font-weight:700}
.kz-rm input{margin:0;accent-color:#fb7185}
/* baris pengaturan + switch */
.kz-line{display:flex;align-items:center;justify-content:space-between;gap:16px;padding:14px 16px;border-radius:14px;background:rgba(255,255,255,.03);border:1px solid var(--k-line)}
.kz-line b{display:block;font-size:14px;color:var(--k-text)}
.kz-line small{display:block;margin-top:2px;font-size:12px;color:var(--k-muted)}
.kz-vol{display:flex;align-items:center;gap:10px;flex:1;max-width:240px}
.kz-vol input{flex:1;accent-color:var(--k-a);min-width:0}
.kz-vol output{width:42px;text-align:right;font-size:12px;font-weight:700;color:var(--k-a)}
.kz-sw2{position:relative;width:52px;height:28px;flex:none;cursor:pointer;display:block!important}
.kz-sw2 input[type=checkbox]{position:absolute;opacity:0;inset:0;width:100%;height:100%;margin:0;cursor:pointer;z-index:2}
.kz-sw2 i{position:absolute;inset:0;border-radius:99px;background:rgba(255,255,255,.12);border:1px solid var(--k-line);transition:background .25s}
.kz-sw2 i::after{content:"";position:absolute;top:3px;left:3px;width:20px;height:20px;border-radius:50%;background:#fff;transition:transform .3s cubic-bezier(.2,.8,.2,1)}
.kz-sw2 input:checked~i{background:linear-gradient(135deg,var(--k-a),var(--k-a2));border-color:transparent}
.kz-sw2 input:checked~i::after{transform:translateX(24px)}
/* bar simpan + notifikasi */
.kz-bar{display:flex;align-items:center;justify-content:space-between;gap:14px;padding:12px 14px 12px 22px;border-radius:20px;border:1px solid var(--k-line);background:var(--k-panel2);backdrop-filter:blur(18px)}
.kz-bar span{font-size:13px;color:var(--k-muted)}
.kz-save{height:46px;padding:0 30px;border:0;border-radius:14px;background:linear-gradient(135deg,var(--k-a),var(--k-a2));color:#03101f;font-weight:800;font-size:14px;cursor:pointer;box-shadow:0 14px 34px -14px var(--k-a);transition:transform .2s,filter .2s}
.kz-save:hover{transform:translateY(-2px);filter:brightness(1.1)}
.kz-toast{padding:12px 16px;border-radius:14px;border:1px solid var(--k-line);border-left:4px solid var(--k-a);background:var(--k-panel2);margin-bottom:14px;font-size:13px;color:var(--k-text)}
.kz-toast.ok{border-left-color:#34d399}.kz-toast.err{border-left-color:#fb7185}.kz-toast.warn{border-left-color:#fbbf24}
@media (max-width:980px){.kz-hero{grid-template-columns:1fr}.kz-s6{grid-column:span 12}.kz-sws{grid-template-columns:repeat(3,minmax(0,1fr))}}
@media (max-width:520px){.kz-card{padding:16px;border-radius:18px}.kz-hero h2{font-size:22px}.kz-bar{flex-direction:column;align-items:stretch;padding:14px}.kz-save{width:100%}.kz-line:has(.kz-vol){flex-wrap:wrap}.kz-vol{max-width:none;width:100%}}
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
@media (max-width:640px){.box-header .box-tools,.box-header .box-tools form,.box-header .box-tools .input-group,.box-header .box-tools .input-group.input-group-sm{width:100%!important}.box-header .box-tools .input-group .form-control,.box-header .box-tools .form-control.pull-right{flex:1 1 0;width:auto!important;min-width:0}.box-header .box-tools .input-group-btn{flex:none}}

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

/* ===== v3: anti-dobel (struktur asli NavigationBar.tsx: #logo + RightNavigation) ===== */
html.k-nb #logo + div>a,html.k-nb #logo + div>button{display:none!important}
html.k-nb .main-header .navbar-custom-menu{display:none!important}
.main-header .navbar{padding-right:68px}
div:has(> div > #logo){background:var(--k-panel)!important;backdrop-filter:blur(18px) saturate(150%);-webkit-backdrop-filter:blur(18px) saturate(150%);border-bottom:1px solid var(--k-line);box-shadow:none!important}
div:has(> #logo){padding-right:68px;background:transparent!important}
#logo + div .navigation-link{color:var(--k-muted)!important}
#logo + div .navigation-link:hover{background:rgba(255,255,255,.05)!important;color:var(--k-a)!important}
#logo>a{font-weight:900;letter-spacing:.2em;text-transform:uppercase;font-size:18px!important;background:linear-gradient(90deg,var(--k-a),var(--k-a2));-webkit-background-clip:text;background-clip:text;color:transparent!important}
[class*="GreyRowBox"] [class*="GreyRowBox"],[class*="TitledGreyBox"] [class*="TitledGreyBox"],[class*="ContentBox"] [class*="TitledGreyBox"]{background:rgba(255,255,255,.03)!important;backdrop-filter:none!important;-webkit-backdrop-filter:none!important;box-shadow:none!important}

/* ===== v4: layout sidebar modern (client) ===== */
html.k-side-on [class*="SubNavigation"]:not(a){display:none!important}
#k-side{position:fixed;top:0;left:0;bottom:0;width:264px;z-index:9996;display:flex;flex-direction:column;gap:2px;padding:18px 14px;background:linear-gradient(180deg,rgba(10,18,36,.86),rgba(5,11,24,.94));backdrop-filter:blur(22px);-webkit-backdrop-filter:blur(22px);border-right:1px solid var(--k-line);overflow:hidden}
.k-brand{display:flex;align-items:center;gap:12px;padding:4px 8px 16px;margin-bottom:6px;border-bottom:1px solid var(--k-line)}
.k-logo{width:42px;height:42px;border-radius:14px;flex:none;display:grid;place-items:center;background:linear-gradient(135deg,var(--k-a),var(--k-a2));color:#03101f;font-weight:900;font-size:16px;box-shadow:0 10px 26px -10px var(--k-a)}
.k-brand b{font-size:16px;font-weight:800;letter-spacing:.04em;color:var(--k-text);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.k-sec{font-size:10px;font-weight:800;letter-spacing:.22em;color:var(--k-muted);padding:16px 12px 6px;opacity:.8}
.k-nav{display:flex;flex-direction:column;gap:4px;flex:none}
.k-nav.k-srv{flex:1 1 auto;min-height:0;overflow-y:auto;padding-right:2px}
.k-user{flex:none}
.k-item{display:flex;align-items:center;gap:12px;padding:10px 12px;border-radius:14px;border:1px solid transparent;color:var(--k-muted)!important;font-size:14px;font-weight:600;text-decoration:none!important;cursor:pointer;transition:background .25s,color .25s,transform .25s,border-color .25s}
.k-item svg{width:18px;height:18px;flex:none;stroke:currentColor;fill:none;stroke-width:1.8;stroke-linecap:round;stroke-linejoin:round}
.k-item:hover{background:rgba(255,255,255,.05);color:var(--k-text)!important;transform:translateX(3px)}
.k-item.on{color:#fff!important;border-color:color-mix(in srgb,var(--k-a) 40%,transparent);background:linear-gradient(90deg,color-mix(in srgb,var(--k-a) 24%,transparent),color-mix(in srgb,var(--k-a) 5%,transparent));box-shadow:0 10px 26px -16px var(--k-a)}
.k-item.on svg{color:var(--k-a)}
.k-user{margin-top:8px;display:flex;align-items:center;gap:10px;padding:10px;border-radius:18px;border:1px solid var(--k-line);background:rgba(255,255,255,.04)}
.k-av{width:38px;height:38px;border-radius:13px;flex:none;display:grid;place-items:center;font-weight:800;color:#03101f;background:linear-gradient(135deg,var(--k-a),var(--k-a2))}
.k-user>div{min-width:0;flex:1}.k-user b{display:block;font-size:13px;color:var(--k-text);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.k-user small{font-size:11px;color:var(--k-muted)}
.k-out2{width:34px;height:34px;border-radius:11px;border:0;background:rgba(251,113,133,.12);color:#fb7185;cursor:pointer;display:grid;place-items:center;flex:none;transition:background .2s}
.k-out2:hover{background:rgba(251,113,133,.28)}.k-out2 svg{width:17px;height:17px;stroke:currentColor;fill:none;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
#k-scrim{position:fixed;inset:0;z-index:9993;background:rgba(2,6,14,.6);backdrop-filter:blur(4px);opacity:0;pointer-events:none;transition:opacity .3s}
#k-scrim.show{opacity:1;pointer-events:auto}
@media (min-width:1024px){
  html.k-side-on #app{margin-left:264px}
  html.k-side-on #k-burger{display:none}
  html.k-side-on #logo{display:none}
  html.k-side-on div:has(> #logo){justify-content:flex-end;padding-right:24px}
  html.k-side-on div:has(> div > #logo){background:transparent!important;backdrop-filter:none!important;border-bottom:0!important}
}
@media (max-width:1023px){
  #k-side{width:min(86vw,300px);transform:translateX(-105%);transition:transform .38s cubic-bezier(.2,.8,.2,1);box-shadow:0 0 60px -10px #000}
  #k-side.open{transform:none}
}
[class*="GreyRowBox"],[class*="TitledGreyBox"],[class*="ContentBox"]{border-radius:20px!important}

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

  /* ---------- SIDEBAR client (desktop) / drawer (HP) ---------- */
  var ICONS = {
    dashboard: '<path d="M3 3h7v9H3zM14 3h7v5h-7zM14 12h7v9h-7zM3 16h7v5H3z"/>',
    account: '<circle cx="12" cy="8" r="4"/><path d="M4 21a8 8 0 0 1 16 0"/>',
    admin: '<path d="M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z"/>',
    console: '<path d="m4 17 6-6-6-6M12 19h8"/>',
    files: '<path d="M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/>',
    databases: '<ellipse cx="12" cy="5" rx="8" ry="3"/><path d="M4 5v14c0 1.7 3.6 3 8 3s8-1.3 8-3V5M4 12c0 1.7 3.6 3 8 3s8-1.3 8-3"/>',
    schedules: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
    users: '<circle cx="9" cy="8" r="3.5"/><path d="M2 20a7 7 0 0 1 14 0M17 4.5a3.5 3.5 0 0 1 0 7M22 20a6 6 0 0 0-4-5.6"/>',
    backups: '<path d="M12 3v12m0 0-4-4m4 4 4-4M4 17v2a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-2"/>',
    network: '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c3 3 3 15 0 18M12 3c-3 3-3 15 0 18"/>',
    startup: '<path d="M13 2 4 14h7l-1 8 9-12h-7z"/>',
    settings: '<path d="M4 6h10M18 6h2M4 12h4M12 12h8M4 18h12M20 18h0"/><circle cx="16" cy="6" r="2"/><circle cx="10" cy="12" r="2"/><circle cx="18" cy="18" r="2"/>',
    activity: '<path d="M3 12h4l3-8 4 16 3-8h4"/>',
    out: '<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4M16 17l5-5-5-5M21 12H9"/>',
    dot: '<circle cx="12" cy="12" r="3"/>'
  };
  function svgi(k) { return '<svg viewBox="0 0 24 24">' + (ICONS[k] || ICONS.dot) + '</svg>'; }
  function keyOf(h) {
    var m = (h || '').split('#')[0].replace(/\/+$/, '').split('/'), last = m[m.length - 1];
    if (m[m.length - 2] === 'server') return 'console';
    return ICONS[last] ? last : 'dot';
  }
  function closeSide() { var s = $('#k-side'), c = $('#k-scrim'); if (s) s.classList.remove('open'); if (c) c.classList.remove('show'); var kb = $('#k-burger'); if (kb) kb.classList.remove('open'); }
  function mkItem(label, href, k, on, fn) {
    var a = document.createElement('a'); a.className = 'k-item' + (on ? ' on' : ''); a.href = href || '#';
    a.innerHTML = svgi(k); var t = document.createElement('span'); t.textContent = label; a.appendChild(t);
    a.addEventListener('click', function (e) { e.preventDefault(); closeSide(); if (fn) fn(); });
    return a;
  }
  function mkSec(t) { var d = document.createElement('div'); d.className = 'k-sec'; d.textContent = t; return d; }
  function nativeNav(sel) { return document.querySelector('#logo + div > ' + sel); }
  function goClient(href) { var n = nativeNav('a[href="' + href + '"]'); if (n) n.click(); else location.href = href; }
  function doLogout() {
    var b = nativeNav('button');
    if (b) { b.click(); return; }
    var f = document.createElement('form'); f.method = 'POST'; f.action = '/auth/logout';
    var t = document.createElement('input'); t.type = 'hidden'; t.name = '_token'; t.value = K.csrf; f.appendChild(t);
    document.body.appendChild(f); f.submit();
  }
  function syncSide() {
    var side = $('#k-side'); if (!side) return;
    var subs = [].slice.call(document.querySelectorAll('[class*="SubNavigation"] a'));
    var sig = location.pathname + '|' + subs.map(function (a) { return a.classList.contains('active') ? 1 : 0; }).join('');
    if (side.dataset.sig === sig) return; side.dataset.sig = sig;
    var sv = $('.k-srv', side); sv.innerHTML = '';
    if (subs.length) {
      sv.appendChild(mkSec('SERVER'));
      subs.forEach(function (a) {
        sv.appendChild(mkItem(a.textContent.trim(), a.getAttribute('href'), keyOf(a.getAttribute('href')), a.classList.contains('active'), function () { a.click(); }));
      });
    }
    var p = location.pathname, mi = side.querySelectorAll('.k-main .k-item');
    if (mi[0]) mi[0].classList.toggle('on', p === '/');
    if (mi[1]) mi[1].classList.toggle('on', /^\/account/.test(p));
    if (window.gsap) gsap.fromTo(sv.children, { x: -12, opacity: 0 }, { x: 0, opacity: 1, duration: .35, stagger: .03, ease: 'power2.out', clearProps: 'transform,opacity' });
  }
  function buildSide() {
    if (!K.user || $('#k-side')) return;
    var h = document.documentElement; h.classList.add('k-side-on', 'k-nb');
    var side = document.createElement('aside'); side.id = 'k-side';
    var brand = document.createElement('div'); brand.className = 'k-brand';
    brand.innerHTML = '<span class="k-logo"></span><b></b>';
    brand.firstChild.textContent = K.ini || 'P'; brand.lastChild.textContent = K.name || 'Panel';
    var main = document.createElement('div'); main.className = 'k-nav k-main';
    main.appendChild(mkSec('MENU'));
    main.appendChild(mkItem('Dashboard', '/', 'dashboard', false, function () { goClient('/'); }));
    main.appendChild(mkItem('Akun', '/account', 'account', false, function () { goClient('/account'); }));
    if (K.user.admin) main.appendChild(mkItem('Admin', '/admin', 'admin', false, function () { location.href = '/admin'; }));
    var srv = document.createElement('div'); srv.className = 'k-nav k-srv';
    var usr = document.createElement('div'); usr.className = 'k-user';
    usr.innerHTML = '<span class="k-av"></span><div><b></b><small></small></div><button type="button" class="k-out2" title="Logout">' + svgi('out') + '</button>';
    usr.querySelector('.k-av').textContent = (K.user.name || 'U').charAt(0).toUpperCase();
    usr.querySelector('b').textContent = K.user.name; usr.querySelector('small').textContent = K.user.admin ? 'Administrator' : 'Member';
    usr.querySelector('.k-out2').onclick = doLogout;
    side.appendChild(brand); side.appendChild(main); side.appendChild(srv); side.appendChild(usr);
    var scrim = document.createElement('div'); scrim.id = 'k-scrim'; scrim.onclick = closeSide;
    var b = document.createElement('button'); b.id = 'k-burger'; b.type = 'button'; b.setAttribute('aria-label', 'Menu'); b.innerHTML = '<span></span>';
    b.onclick = function () { var o = side.classList.toggle('open'); scrim.classList.toggle('show', o); b.classList.toggle('open', o); };
    document.body.appendChild(scrim); document.body.appendChild(side); document.body.appendChild(b);
    document.addEventListener('keydown', function (e) { if (e.key === 'Escape') { closeSide(); b.classList.remove('open'); } });
    syncSide(); setInterval(syncSide, 350);
  }

  /* ---------- hamburger menu ---------- */
  function buildMenu() {
    if ($('#app')) { buildSide(); return; }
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
    document.body.appendChild(b); document.body.appendChild(m); document.documentElement.classList.add('k-nb');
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
      var t = e.target; if (!t.matches) return;
      if (t.matches('.kz-drop input')) {
        var n = t.closest('.kz-drop').querySelector('.kz-fname');
        n.textContent = t.files[0] ? t.files[0].name : (n.getAttribute('data-def') || '');
      } else if (t.matches('input[name=color][data-a]')) {
        var r = document.documentElement.style;
        r.setProperty('--k-a', t.getAttribute('data-a')); r.setProperty('--k-a2', t.getAttribute('data-b'));
        var pv = document.querySelector('.kz-pv');
        if (pv) { pv.style.setProperty('--a', t.getAttribute('data-a')); pv.style.setProperty('--b', t.getAttribute('data-b')); }
      }
    });
    document.addEventListener('input', function (e) {
      var t = e.target;
      if (t.matches && t.matches('.kz-vol input')) { var o = t.parentNode.querySelector('output'); if (o) o.textContent = Math.round(t.value * 100) + '%'; }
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
  var cur = { on: false, src: '', vol: 0.4 }, last = '', seeked = false, start = 0, metaKey = '';
  function lsGet(k) { try { return JSON.parse(localStorage.getItem(k) || 'null'); } catch (e) { return null; } }
  function lsSet(k, v) { try { localStorage.setItem(k, JSON.stringify(v)); } catch (e) {} }
  var paused = !!lsGet('k_paused');
  function want() { return cur.on && !!cur.src && !paused; }
  function ui() {
    btn.classList.toggle('playing', !a.paused); btn.classList.toggle('muted', a.paused);
    try { navigator.mediaSession.playbackState = a.paused ? 'paused' : 'playing'; } catch (e) {}
  }
  function play() { if (want() && a.paused) a.play().then(ui).catch(function () {}); }
  window.kzGesture = play;
  a.addEventListener('play', ui); a.addEventListener('pause', ui);
  a.addEventListener('loadedmetadata', function () {
    if (!seeked && start > 0 && isFinite(a.duration)) { a.currentTime = start % a.duration; seeked = true; }
  });
  function toggle() {
    if (a.paused) { paused = false; lsSet('k_paused', 0); a.play().catch(function () {}); }
    else { paused = true; lsSet('k_paused', 1); a.pause(); }
  }
  btn.onclick = toggle;
  function save() { if (a.currentTime > 0 && cur.src) lsSet('k_pos', { src: cur.src, t: a.currentTime, ts: Date.now(), paused: a.paused }); }
  setInterval(save, 500); addEventListener('pagehide', save);

  /* ikon + judul di notifikasi musik */
  function rr(x, w, r) { x.beginPath(); x.moveTo(r, 0); x.arcTo(w, 0, w, w, r); x.arcTo(w, w, 0, w, r); x.arcTo(0, w, 0, 0, r); x.arcTo(0, 0, w, 0, r); x.closePath(); }
  function iconURL(ini, c1, c2) {
    var c = document.createElement('canvas'); c.width = c.height = 512; var x = c.getContext('2d');
    var g = x.createLinearGradient(0, 0, 512, 512); g.addColorStop(0, c1); g.addColorStop(1, c2);
    x.fillStyle = g; rr(x, 512, 112); x.fill();
    x.fillStyle = '#03101f'; x.textAlign = 'center'; x.textBaseline = 'middle';
    x.font = '800 ' + (String(ini).length > 1 ? 230 : 290) + 'px Inter,Arial,sans-serif'; x.fillText(ini, 256, 272);
    return c.toDataURL('image/png');
  }
  var col = { a: '#22d3ee', b: '#3b82f6' };
  function meta(k) {
    if (!('mediaSession' in navigator) || !window.MediaMetadata) return;
    var key = [k.name, k.ini, col.a, col.b].join('|'); if (key === metaKey) return; metaKey = key;
    var u = iconURL(k.ini || 'P', col.a, col.b);
    navigator.mediaSession.metadata = new MediaMetadata({ title: k.name || 'Pterodactyl', artist: location.hostname, artwork: [{ src: u, sizes: '512x512', type: 'image/png' }] });
    try {
      navigator.mediaSession.setActionHandler('play', function () { paused = false; lsSet('k_paused', 0); a.play().catch(function () {}); });
      navigator.mediaSession.setActionHandler('pause', function () { paused = true; lsSet('k_paused', 1); a.pause(); });
    } catch (e) {}
    [].forEach.call(document.querySelectorAll('link[rel*="icon"]'), function (l) { l.remove(); });
    ['icon', 'apple-touch-icon'].forEach(function (rel) { var l = document.createElement('link'); l.rel = rel; l.href = u; document.head.appendChild(l); });
  }

  /* baca pengaturan musik dari halaman di dalam bingkai */
  function apply(k) {
    var m = k && k.shellMusic; if (!m) return;
    cur = m;
    var ok = !!(m.on && m.src);
    btn.hidden = !ok; btn.textContent = k.ini || 'P';
    a.volume = Math.max(0, Math.min(1, +m.vol || 0));
    if (!ok) { if (a.getAttribute('src')) { a.pause(); a.removeAttribute('src'); } return; }
    meta(k);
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
      if (x) { r.setProperty('--a', x); col.a = x; } if (y) { r.setProperty('--b', y); col.b = y; }
    } catch (e) {}
  }
  /* samakan alamat di bar browser dengan halaman di dalam bingkai */
  function sync() {
    try {
      var w = f.contentWindow, l = w.location; if (l.href === 'about:blank') return;
      var p = l.pathname + l.search + l.hash;
      if (p !== last) { last = p; history.replaceState(null, '', p); }
      if (w.document.title) document.title = w.document.title;
      theme(w); apply(w.KRONOS);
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
/* ===== Kronos v5.1 ===== */
:root{--k5-r:16px}

/* ---------- toolbar admin: judul di atas, Search + tombol 1 baris, tinggi sama ---------- */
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
.table.k-cards>tbody>tr.k-hrow{display:none!important}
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

/* ---------- sidebar client: buang item kosong ---------- */
#k-side .k-item:has(>span:empty){display:none!important}

/* ---------- header client: semua ikon sejajar di tengah (tinggi 68px) ---------- */
div:has(> div > #logo){min-height:68px}
div:has(> #logo){display:flex!important;align-items:center!important;height:68px!important;min-height:68px!important}
html:not(.k-side-on) #logo{display:flex;align-items:center;height:68px}
html:not(.k-side-on) #logo>a{display:flex;align-items:center;height:68px}
#logo + div{display:flex!important;align-items:center;gap:8px;height:68px;margin-left:auto}
#logo + div>div{width:44px;height:44px;display:grid!important;place-items:center;padding:0!important;border-radius:14px;border:1px solid var(--k-line);background:var(--k-panel2);color:var(--k-muted);cursor:pointer;transition:border-color .25s,color .25s,transform .25s}
#logo + div>div:hover{border-color:var(--k-a);color:var(--k-a);transform:scale(1.06)}
#logo + div>div svg{width:18px;height:18px}

/* ---------- hamburger kiri & kanan seimbang (HP, halaman admin) ---------- */
@media (max-width:767px){
  .skin-blue .main-header .navbar,.main-header .navbar{backdrop-filter:none!important;-webkit-backdrop-filter:none!important;height:0!important;min-height:0!important;margin:0!important;padding:0!important;border:0!important;background:transparent!important}
  .main-header .logo{height:68px!important;line-height:68px!important;padding:0 68px!important;text-align:center}
  .main-header .sidebar-toggle{position:fixed!important;top:12px;left:12px;z-index:9995;float:none!important;width:44px;height:44px;padding:0!important;margin:0!important;display:grid!important;place-items:center;font-size:0;border-radius:14px;border:1px solid var(--k-line);background:var(--k-panel2)!important;backdrop-filter:blur(16px);-webkit-backdrop-filter:blur(16px);transition:transform .25s,border-color .25s}
  .main-header .sidebar-toggle:hover{border-color:var(--k-a);transform:scale(1.06)}
  .main-header .sidebar-toggle:before{content:"";display:block;width:18px;height:14px;font-family:inherit;background:linear-gradient(var(--k-text),var(--k-text)) 0 0/100% 2px no-repeat,linear-gradient(var(--k-text),var(--k-text)) 0 50%/100% 2px no-repeat,linear-gradient(var(--k-text),var(--k-text)) 0 100%/100% 2px no-repeat}
  .fixed .content-wrapper,.fixed .right-side,.fixed .main-sidebar{padding-top:68px!important}
}

/* ---------- panel client: kotak, input, tile ---------- */
#app .bg-gray-600,#app .bg-gray-700.shadow-lg,#app .bg-neutral-700{background-color:var(--k-panel)!important;border:1px solid var(--k-line)!important;border-radius:16px!important;backdrop-filter:blur(12px);-webkit-backdrop-filter:blur(12px)}
#app .bg-gray-900,#app .bg-neutral-900{background-color:rgba(5,14,30,.72)!important}
#app input.bg-gray-900,#app .bg-gray-900:has(input){border-radius:14px!important}
#app .text-neutral-200,#app .text-gray-200{color:var(--k-muted)!important}

/* ---------- tombol: semua jenis ---------- */
#app [data-kb]{border:0!important;border-radius:14px!important;min-height:44px;display:inline-flex!important;align-items:center;justify-content:center;gap:0;font-weight:700!important;letter-spacing:.3px;text-transform:none;transition:transform .2s,filter .2s,box-shadow .25s}
#app [data-kb] svg{flex:none;width:16px;height:16px;margin-right:8px;fill:none;stroke:currentColor;stroke-width:2.2;stroke-linecap:round;stroke-linejoin:round}
#app [data-kb]:hover:not(:disabled){transform:translateY(-1px);filter:brightness(1.1)}
#app [data-kb]:active:not(:disabled){transform:scale(.97)}
#app [data-kb]:disabled{opacity:.42;filter:saturate(.5);cursor:not-allowed}
#app [data-kb=primary]{background:linear-gradient(135deg,var(--k-a),var(--k-a2))!important;color:#03101f!important;box-shadow:0 10px 26px -12px var(--k-a)}
#app [data-kb=grey]{background:rgba(255,255,255,.07)!important;color:var(--k-text)!important;border:1px solid var(--k-line)!important}
#app [data-kb=grey]:hover:not(:disabled){border-color:var(--k-a)!important}
#app [data-kb=danger]{background:linear-gradient(135deg,#fb7185,#e11d48)!important;color:#fff!important;box-shadow:0 10px 26px -12px #e11d48}
#app [data-kb=success]{background:linear-gradient(135deg,#34d399,#10b981)!important;color:#04140d!important;box-shadow:0 10px 26px -12px #10b981}
#app [data-kb=warn]{background:linear-gradient(135deg,#fbbf24,#f97316)!important;color:#1a1000!important}
.k-pwr{display:grid!important;grid-template-columns:repeat(3,minmax(0,1fr));gap:10px}
.k-pwr>[data-kb]{width:100%;margin:0!important}

/* ---------- tile Ping ---------- */
.k-sig{display:inline-flex;align-items:flex-end;gap:2px;height:16px;margin-right:8px;vertical-align:-2px}
.k-sig i{display:block;width:3px;border-radius:2px;background:currentColor;opacity:.22}
.k-sig i:nth-child(1){height:5px}.k-sig i:nth-child(2){height:8px}.k-sig i:nth-child(3){height:11px}.k-sig i:nth-child(4){height:15px}
.k-sig[data-s="1"] i:nth-child(-n+1),.k-sig[data-s="2"] i:nth-child(-n+2),.k-sig[data-s="3"] i:nth-child(-n+3),.k-sig[data-s="4"] i{opacity:1}

/* ---------- LOGIN: di tengah, kaca rgba, ikon, tanpa gambar/tanggal ---------- */
html.k-auth [class*="LoginFormContainer"]{background:none!important;border:0!important;box-shadow:none!important;backdrop-filter:none!important;-webkit-backdrop-filter:none!important;border-radius:0!important}
html.k-auth .k-lg-wrap{display:flex!important;flex-direction:column;align-items:center;justify-content:center;width:100%!important;max-width:none!important;min-height:100vh;min-height:100dvh;margin:0!important;padding:24px 16px!important}
html.k-auth .k-lg-form{width:100%;max-width:420px;margin:0 auto!important}
html.k-auth .k-lg-card{display:block!important;width:100%;padding:28px 24px!important;margin:0!important;background:rgba(10,22,44,.58)!important;border:1px solid var(--k-line)!important;border-radius:26px!important;backdrop-filter:blur(22px)!important;-webkit-backdrop-filter:blur(22px)!important;box-shadow:0 30px 80px -30px #000,inset 0 1px 0 rgba(255,255,255,.06)!important}
html.k-auth .k-lg-head{display:flex;flex-direction:column;align-items:center;gap:10px;margin:0 0 22px;text-align:center}
html.k-auth .k-lg-logo{width:60px;height:60px;border-radius:20px;display:grid;place-items:center;background:linear-gradient(135deg,var(--k-a),var(--k-a2));color:#03101f;font-weight:900;font-size:22px;box-shadow:0 14px 34px -12px var(--k-a)}
html.k-auth .k-lg-head b{font-size:20px;font-weight:900;letter-spacing:.2em;text-transform:uppercase;background:linear-gradient(90deg,var(--k-a),var(--k-a2));-webkit-background-clip:text;background-clip:text;color:transparent}
html.k-auth .k-lg-head span{font-size:13px;color:var(--k-muted)}
html.k-auth .k-lg-card label{display:block;margin:0 0 8px;font-size:11px;font-weight:800;letter-spacing:.14em;text-transform:uppercase;color:var(--k-muted)}
html.k-auth .k-lg-card input:not(#k){height:52px;padding-left:48px!important;border-radius:16px!important;font-size:15px;background-repeat:no-repeat!important;background-position:16px center!important;background-size:20px!important}
html.k-auth .k-lg-card input[name="username"]:not(#k){background-image:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='%238fb0cc' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'%3E%3Ccircle cx='12' cy='8' r='4'/%3E%3Cpath d='M4 21a8 8 0 0 1 16 0'/%3E%3C/svg%3E")!important}
html.k-auth .k-lg-card input[name="password"]:not(#k){background-image:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='%238fb0cc' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'%3E%3Crect x='5' y='11' width='14' height='10' rx='2'/%3E%3Cpath d='M8 11V7a4 4 0 0 1 8 0v4'/%3E%3C/svg%3E")!important}
html.k-auth .k-lg-card button[type=submit]{width:100%;min-height:52px;border-radius:16px!important;font-size:14px;letter-spacing:.2em;text-transform:uppercase}
html.k-auth .k-lg-card a[href*="password"]{display:block;text-align:center;font-size:12px;font-weight:700;letter-spacing:.12em;text-transform:uppercase;color:var(--k-muted)!important}
html.k-auth .k-lg-card a[href*="password"]:hover{color:var(--k-a)!important}
html.k-auth .k-eye{border-radius:12px}

/* ---------- penyelarasan umum ---------- */
.btn,.form-control{border-radius:14px!important}
.box,.small-box,.info-box,.nav-tabs-custom{border-radius:20px!important}
.content-header>h1>small{display:block;margin-top:6px}

/* ===== v5.2: hamburger kiri + micro animation + poles ===== */
@media (max-width:1023px){
  html.k-side-on #k-burger{left:12px;right:auto;transition:left .38s cubic-bezier(.2,.8,.2,1),transform .25s,border-color .25s}
  html.k-side-on #k-burger.open{left:calc(min(86vw,300px) - 56px);z-index:9997}
  html.k-side-on div:has(> #logo){padding-left:68px!important;padding-right:12px!important}
}
/* admin: tombol kanan jadi ikon akun (hamburger hanya di kiri) */
body:has(#k-menu) #k-burger span{opacity:0}
body:has(#k-menu) #k-burger::before{content:"";width:20px;height:20px;background:var(--k-text);transition:background .25s;-webkit-mask:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='%23000' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'%3E%3Ccircle cx='12' cy='8' r='4'/%3E%3Cpath d='M4 21a8 8 0 0 1 16 0'/%3E%3C/svg%3E") center/contain no-repeat;mask:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='%23000' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'%3E%3Ccircle cx='12' cy='8' r='4'/%3E%3Cpath d='M4 21a8 8 0 0 1 16 0'/%3E%3C/svg%3E") center/contain no-repeat}
body:has(#k-menu) #k-burger.open::before,body:has(#k-menu) #k-burger:hover::before{background:var(--k-a)}

/* ---------- keyframes ---------- */
@keyframes kIn{from{opacity:0;transform:translateY(14px) scale(.985)}to{opacity:1;transform:none}}
@keyframes kPulse{0%,100%{box-shadow:0 10px 30px -8px var(--k-a),0 0 0 0 color-mix(in srgb,var(--k-a) 40%,transparent)}50%{box-shadow:0 10px 30px -8px var(--k-a),0 0 0 9px transparent}}
@keyframes kSig{0%,100%{transform:scaleY(1)}50%{transform:scaleY(.55)}}
@keyframes kShine{from{transform:translateX(0) skewX(-20deg)}to{transform:translateX(520%) skewX(-20deg)}}
@keyframes kGlow{0%,100%{opacity:1}50%{opacity:.55}}
@keyframes kFloat{0%,100%{transform:translateY(0)}50%{transform:translateY(-5px)}}
@keyframes kRip{to{transform:scale(1);opacity:0}}

/* ---------- micro animation ---------- */
.table.k-cards>tbody>tr{animation:kIn .5s cubic-bezier(.2,.8,.2,1) backwards;animation-delay:calc(var(--i,0)*45ms)}
.content-header{animation:kIn .5s cubic-bezier(.2,.8,.2,1) backwards}
#app .bg-gray-600,#app .bg-gray-700.shadow-lg{animation:kIn .5s cubic-bezier(.2,.8,.2,1) backwards}
.k-sig i{transform-origin:bottom;animation:kSig 1.6s ease-in-out infinite}
.k-sig i:nth-child(2){animation-delay:.15s}.k-sig i:nth-child(3){animation-delay:.3s}.k-sig i:nth-child(4){animation-delay:.45s}
#k-music.playing{animation:kPulse 2.2s ease-in-out infinite}
#app [data-kb=primary],.btn-primary,.kz-save,html.k-auth .k-lg-card button[type=submit]{position:relative;overflow:hidden}
#app [data-kb=primary]::after,.btn-primary::after,.kz-save::after,html.k-auth .k-lg-card button[type=submit]::after{content:"";position:absolute;top:0;left:-45%;width:35%;height:100%;pointer-events:none;background:linear-gradient(100deg,transparent,rgba(255,255,255,.38),transparent);opacity:0;transform:skewX(-20deg)}
#app [data-kb=primary]:hover::after,.btn-primary:hover::after,.kz-save:hover::after,html.k-auth .k-lg-card button[type=submit]:hover::after{opacity:1;animation:kShine .8s ease}
.k-rip{position:absolute;border-radius:50%;background:currentColor;opacity:.25;transform:scale(0);animation:kRip .6s ease-out forwards;pointer-events:none}
#logo + div>div svg,#k-menu a svg,#k-menu button svg,.k-item svg{transition:transform .3s cubic-bezier(.2,.8,.2,1)}
#logo + div>div:hover svg{transform:rotate(-14deg) scale(1.18)}
#k-menu a:hover svg,#k-menu button:hover svg,.k-item:hover svg{transform:scale(1.2) rotate(-6deg)}
#app [data-kb] svg{transition:transform .3s}
#app [data-kb]:hover:not(:disabled) svg{transform:scale(1.2)}
[class*="GreyRowBox"]:active{transform:scale(.985)!important}
html.k-auth .k-lg-card{animation:kIn .7s cubic-bezier(.2,.9,.3,1.1) backwards}
html.k-auth .k-lg-head{animation:kIn .6s .08s cubic-bezier(.2,.8,.2,1) backwards}
html.k-auth .k-lg-logo{animation:kFloat 3.6s ease-in-out infinite}
html.k-auth .k-lg-card input:not(#k){transition:border-color .25s,box-shadow .25s,background-position .3s}
html.k-auth .k-lg-card input:not(#k):focus{background-position:20px center!important}

/* ---------- poles tampilan ---------- */
[class*="GreyRowBox"] .icon{background:color-mix(in srgb,var(--k-a) 14%,transparent)!important;color:var(--k-a)!important;border-radius:16px!important}
[class*="GreyRowBox"] [class*="bg-green-500"]{box-shadow:0 0 14px rgba(34,197,94,.7);animation:kGlow 2s ease-in-out infinite}
[class*="GreyRowBox"] [class*="bg-yellow-500"]{box-shadow:0 0 14px rgba(234,179,8,.7);animation:kGlow 1.4s ease-in-out infinite}
[class*="GreyRowBox"] [class*="bg-red-500"]{box-shadow:0 0 14px rgba(239,68,68,.6)}
#logo>a{filter:drop-shadow(0 0 14px color-mix(in srgb,var(--k-a) 45%,transparent))}
.content-header>h1::after{content:"";display:block;width:44px;height:3px;border-radius:3px;margin-top:12px;background:linear-gradient(90deg,var(--k-a),var(--k-a2))}
.table.k-cards>tbody>tr{box-shadow:inset 0 2px 0 color-mix(in srgb,var(--k-a) 45%,transparent)}
.table.k-cards .btn-xs{width:34px;height:34px;padding:0!important;display:inline-grid!important;place-items:center;border-radius:12px!important}
.label-success::before{content:"";display:inline-block;width:6px;height:6px;margin-right:6px;border-radius:50%;background:#fff;vertical-align:1px;animation:kGlow 2s ease-in-out infinite}
KZ_EOF_CSS

# ------------------------------ kronos-v5.js --------------------------
cat > "$T/kronos-v5.js" <<'KZ_EOF_JS'
/* Kronos v5.1: menu berikon, kartu tabel, tombol, login, tile ping, ikon notifikasi */
(function () {
  'use strict';
  var K = window.KRONOS || {};
  var $ = function (s, r) { return (r || document).querySelector(s); };
  function svg(p) { return '<svg viewBox="0 0 24 24">' + p + '</svg>'; }
  var IC = {
    server: '<path d="M12 3l9 5-9 5-9-5zM3 12l9 5 9-5M3 16l9 5 9-5"/>',
    user: '<circle cx="12" cy="8" r="4"/><path d="M4 21a8 8 0 0 1 16 0"/>',
    shield: '<path d="M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z"/>',
    out: '<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4M16 17l5-5-5-5M21 12H9"/>',
    play: '<path d="M7 4l13 8-13 8z"/>',
    restart: '<path d="M3 12a9 9 0 1 0 3-6.7M3 4v5h5"/>',
    stop: '<rect x="6" y="6" width="12" height="12" rx="2"/>'
  };
  var BTN_IC = { start: IC.play, restart: IC.restart, stop: IC.stop, kill: IC.stop };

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

  /* 2) tabel daftar admin -> kartu (baris judul tidak jadi kartu) */
  function allTh(r) { return r.cells.length > 0 && [].every.call(r.cells, function (c) { return c.tagName === 'TH'; }); }
  function cards() {
    [].forEach.call(document.querySelectorAll('.box .table.table-hover'), function (t) {
      if (t.dataset.k5) return;
      var tb = t.tBodies[0]; if (!tb) return;
      var rows = [].slice.call(tb.rows);
      var hr = rows.filter(allTh)[0];
      var data = rows.filter(function (r) { return !allTh(r) && r.cells.length > 1; });
      if (!data.length) return;
      if (t.querySelector('tbody input:not([type=hidden]),tbody select,tbody textarea')) return; /* tabel yang bisa diedit: biarkan */
      var hs = [].map.call(t.querySelectorAll('thead th'), function (h) { return h.textContent.trim(); });
      if (!hs.length && hr) hs = [].map.call(hr.cells, function (h) { return h.textContent.trim(); });
      t.dataset.k5 = '1'; t.classList.add('k-cards');
      rows.forEach(function (r) { if (allTh(r)) r.classList.add('k-hrow'); });
      data.forEach(function (r, n) {
        r.style.setProperty('--i', Math.min(n, 14));
        var tds = r.cells, title = null;
        [].forEach.call(tds, function (c, i) {
          c.setAttribute('data-l', hs[i] || '');
          if (!title && hs[i] && c.querySelector('a')) title = c;
        });
        (title || tds[0]).classList.add('k-t');
      });
    });
  }

  /* 3) tombol bawaan panel client: beri jenis (primary/grey/danger/success/warn) + ikon */
  var SKIP = '#k-side,#k-menu,#k-burger,#k-music,.k-eye,.k-out2,#k-gate';
  function classify(c) {
    var m = String(c).match(/[\d.]+/g); if (!m || m.length < 3) return '';
    var r = +m[0], g = +m[1], b = +m[2], a = m.length > 3 ? +m[3] : 1; if (a < 0.25) return '';
    if (r > 150 && g < 110 && b < 110) return 'danger';
    if (g > r + 30 && g > b + 10) return 'success';
    if (r > 180 && g > 120 && b < 90) return 'warn';
    if (b > r + 50) return 'primary';
    return 'grey';
  }
  function buttons() {
    var app = $('#app'); if (!app) return;
    [].forEach.call(app.querySelectorAll('button,a[class*="Button"]'), function (e) {
      if (e.dataset.kb || e.closest(SKIP)) return;
      var k = classify(getComputedStyle(e).backgroundColor); if (!k) return;
      e.dataset.kb = k;
      var ic = BTN_IC[e.textContent.trim().toLowerCase()];
      if (ic && !e.querySelector('svg')) {
        e.insertAdjacentHTML('afterbegin', svg(ic));
        if (e.parentElement) e.parentElement.classList.add('k-pwr');
      }
    });
  }

  /* 4) tile Ping di console server */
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

  /* 5) halaman login: di tengah, tanpa gambar/tanggal, header sendiri */
  function login() {
    var on = /^\/auth\//.test(location.pathname);
    document.documentElement.classList.toggle('k-auth', on);
    if (!on) return;
    var f = $('#app form'); if (!f) return;
    var wrap = f.parentElement; if (!wrap || wrap.dataset.k5) return; wrap.dataset.k5 = '1';
    wrap.classList.add('k-lg-wrap'); f.classList.add('k-lg-form');
    var card = f.firstElementChild; if (card) card.classList.add('k-lg-card');
    var img = card && card.querySelector('img');
    if (img) { var h = img; while (h.parentElement && h.parentElement !== card) h = h.parentElement; h.classList.add('k-hide'); }
    [].forEach.call(wrap.children, function (c) {
      if (c.tagName === 'H2') c.classList.add('k-hide');
      if (c.tagName === 'P' && c.querySelector('a[href*="pterodactyl.io"]')) c.classList.add('k-hide');
    });
    var head = document.createElement('div'); head.className = 'k-lg-head';
    head.innerHTML = '<span class="k-lg-logo"></span><b></b><span></span>';
    head.children[0].textContent = K.ini || 'P';
    head.children[1].textContent = K.name || 'Pterodactyl';
    head.children[2].textContent = 'Masuk untuk melanjutkan';
    wrap.insertBefore(head, wrap.firstChild);
  }
  function eye() {
    [].forEach.call(document.querySelectorAll('.k-eye'), function (b) {
      var inp = b.parentElement && b.parentElement.querySelector('input'); if (!inp || !inp.offsetHeight) return;
      b.style.top = (inp.offsetTop + inp.offsetHeight / 2) + 'px'; b.style.right = '10px';
    });
  }

  /* 6) ikon + judul di notifikasi musik (mode tanpa shell) */
  function rr(x, w, r) { x.beginPath(); x.moveTo(r, 0); x.arcTo(w, 0, w, w, r); x.arcTo(w, w, 0, w, r); x.arcTo(0, w, 0, 0, r); x.arcTo(0, 0, w, 0, r); x.closePath(); }
  function iconURL(ini, a, b) {
    var c = document.createElement('canvas'); c.width = c.height = 512; var x = c.getContext('2d');
    var g = x.createLinearGradient(0, 0, 512, 512); g.addColorStop(0, a); g.addColorStop(1, b);
    x.fillStyle = g; rr(x, 512, 112); x.fill();
    x.fillStyle = '#03101f'; x.textAlign = 'center'; x.textBaseline = 'middle';
    x.font = '800 ' + (String(ini).length > 1 ? 230 : 290) + 'px Inter,Arial,sans-serif'; x.fillText(ini, 256, 272);
    return c.toDataURL('image/png');
  }
  var metaKey = '';
  function media() {
    if (window !== window.parent) return;
    if (!(K.music && K.music.on && K.music.src)) return;
    if (!('mediaSession' in navigator) || !window.MediaMetadata) return;
    var s = getComputedStyle(document.documentElement), a = s.getPropertyValue('--k-a').trim() || '#22d3ee', b = s.getPropertyValue('--k-a2').trim() || '#3b82f6';
    var key = [K.name, K.ini, a, b].join('|'); if (key === metaKey) return; metaKey = key;
    var u = iconURL(K.ini || 'P', a, b);
    navigator.mediaSession.metadata = new MediaMetadata({ title: K.name || 'Pterodactyl', artist: location.hostname, artwork: [{ src: u, sizes: '512x512', type: 'image/png' }] });
    [].forEach.call(document.querySelectorAll('link[rel*="icon"]'), function (l) { l.remove(); });
    var l = document.createElement('link'); l.rel = 'icon'; l.href = u; document.head.appendChild(l);
  }

  /* 7) ripple saat disentuh */
  var RIP = '[data-kb],.btn,.k-item,#k-burger,.kz-save,#k-menu a,#k-menu button,#logo + div>div,.main-header .sidebar-toggle';
  document.addEventListener('pointerdown', function (e) { return;
    var t = e.target.closest && e.target.closest(RIP); if (!t || t.disabled) return;
    if (matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    var r = t.getBoundingClientRect(), d = Math.max(r.width, r.height) * 1.5, s = document.createElement('span');
    s.className = 'k-rip';
    s.style.cssText = 'width:' + d + 'px;height:' + d + 'px;left:' + (e.clientX - r.left - d / 2) + 'px;top:' + (e.clientY - r.top - d / 2) + 'px';
    if (getComputedStyle(t).position === 'static') t.style.position = 'relative';
    t.style.overflow = 'hidden'; t.appendChild(s);
    setTimeout(function () { s.remove(); }, 650);
  }, true);

  var tmr;
  function run() { menu(); cards(); buttons(); login(); eye(); paint(); media(); }
  function init() {
    run(); measure(); setInterval(measure, 3000);
    new MutationObserver(function () { clearTimeout(tmr); tmr = setTimeout(run, 120); })
      .observe(document.body, { childList: true, subtree: true });
    addEventListener('resize', eye);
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

# ------------------------------ PERMISSION & CACHE --------------------
chown -R "$OWNER" public/themes/kronos resources/views/kronos resources/views/admin/kronos.blade.php app/Http/Controllers/Admin/KronosController.php 2>/dev/null || true
chmod -R 775 public/themes/kronos/uploads
clear_cache
php artisan route:list >/dev/null 2>&1 && ok "Route valid" || warn "Cek 'php artisan route:list' untuk error"

echo
ok "KRONOS terpasang. Buka /admin/kronos (menu: Tema Kronos)."
echo "Tips upload besar: naikkan upload_max_filesize & post_max_size di php.ini, lalu restart php-fpm & nginx (client_max_body_size)."
echo "Hapus tema: bash thema.sh uninstall"
