#!/usr/bin/env bash
# Liquid Glass untuk Pterodactyl 1.x
# Pasang: bash thema.sh      Lepas: bash thema.sh uninstall
set -e
P="${PANEL_DIR:-/var/www/pterodactyl}"
W="$P/resources/views/templates/wrapper.blade.php"
A="$P/resources/views/layouts/admin.blade.php"
R="$P/routes/admin.php"
C="$P/app/Http/Controllers/Admin/LiquidThemeController.php"
[ "$(id -u)" = 0 ] || { echo "Jalankan sebagai root"; exit 1; }
[ -f "$W" ] && [ -f "$A" ] && [ -f "$R" ] || { echo "Panel tidak ditemukan di $P"; exit 1; }
cd "$P"

clean() {
  sed -i '/liquid\.inject/d;/admin\.liquid/d;/themes\/magma/d' "$W" "$A"
  sed -i '/LiquidThemeController/d' "$R"
}
refresh() { php artisan view:clear; php artisan route:clear; php artisan config:clear; }

if [ "$1" = uninstall ]; then
  clean; rm -rf "$C" public/themes/liquid resources/views/liquid; refresh
  echo "Tema dilepas."; exit 0
fi

command -v ffmpeg >/dev/null || { apt-get update && apt-get install -y ffmpeg; }
B="$P/storage/liquid-backup-$(date +%s)"; mkdir -p "$B"; cp "$W" "$A" "$R" "$B/"
mkdir -p public/themes/liquid/uploads resources/views/liquid

cat > "$C" <<'PHP'
<?php

namespace Pterodactyl\Http\Controllers\Admin;

use Illuminate\Http\Request;
use Symfony\Component\Process\Process;
use Pterodactyl\Http\Controllers\Controller;

class LiquidThemeController extends Controller
{
    public const COLORS = [
        'aurora' => ['#67e8f9', '#a78bfa'], 'ocean' => ['#38bdf8', '#3b82f6'],
        'sakura' => ['#f9a8d4', '#c084fc'], 'emerald' => ['#6ee7b7', '#14b8a6'],
        'sunset' => ['#fdba74', '#fb7185'], 'gold' => ['#fde68a', '#f59e0b'],
    ];

    public static function settings(): array
    {
        $f = storage_path('app/liquid.json');
        $s = is_file($f) ? json_decode(file_get_contents($f), true) : [];

        return array_merge(['color' => 'aurora', 'bg' => null, 'type' => null, 'music' => null, 'lock' => true, 'off' => false, 'avatar' => null, 'login_text' => ''], $s ?: []);
    }

    private function allowed(Request $r): bool
    {
        return $r->user()->id === 1 || !self::settings()['lock'];
    }

    public function index(Request $r)
    {
        return view('liquid.admin', ['s' => self::settings(), 'colors' => self::COLORS, 'can' => $this->allowed($r), 'owner' => $r->user()->id === 1]);
    }

    public function update(Request $r)
    {
        abort_unless($this->allowed($r), 403, 'Hanya admin utama yang boleh mengubah tema.');
        $r->validate(['color' => 'required|in:' . implode(',', array_keys(self::COLORS)), 'bg' => 'nullable|file|max:92160', 'music' => 'nullable|file|max:92160', 'avatar' => 'nullable|file|max:10240', 'login_text' => 'nullable|string|max:80']);
        $s = self::settings();
        $s['color'] = $r->input('color');
        if ($r->user()->id === 1) {
            $s['lock'] = $r->boolean('lock');
        }
        $dir = public_path('themes/liquid/uploads');
        $act = $r->input('act', 'save');
        if ($act === 'reset') {
            foreach (glob("$dir/*") ?: [] as $old) {
                @unlink($old);
            }
            $s = ['color' => 'aurora', 'bg' => null, 'type' => null, 'music' => null, 'lock' => $s['lock'], 'off' => true];
        } elseif ($act === 'on') {
            $s['off'] = false;
        } elseif ($act === 'no_bg') {
            $s['bg'] = $s['type'] = null;
        } elseif ($act === 'no_avatar') {
            $s['avatar'] = null;
        } elseif ($act === 'no_music') {
            $s['music'] = null;
        } else {
            $s['off'] = false;
        }

        if ($act === 'save' && ($file = $r->file('bg'))) {
            $ext = strtolower($file->getClientOriginalExtension());
            $video = in_array($ext, ['mp4', 'webm']);
            abort_unless($video || in_array($ext, ['jpg', 'jpeg', 'png', 'webp', 'gif']), 422, 'Format background tidak didukung.');
            $name = 'bg-' . time() . '.' . $ext;
            if ($video) {
                // -an membuang suara video
                $this->ffmpeg([$file->getRealPath(), '-an', '-c:v', 'copy', "$dir/$name"]);
            } else {
                abort_unless(str_starts_with($file->getMimeType(), 'image/'), 422, 'File bukan gambar.');
                $file->move($dir, $name);
            }
            $s['bg'] = "/themes/liquid/uploads/$name";
            $s['type'] = $video ? 'video' : 'image';
        }

        if ($act === 'save' && ($file = $r->file('music'))) {
            $name = 'music-' . time() . '.mp3';
            $this->ffmpeg([$file->getRealPath(), '-vn', '-map', '0:a:0', '-c:a', 'libmp3lame', '-b:a', '128k', "$dir/$name"]);
            $s['music'] = "/themes/liquid/uploads/$name";
        }

        if ($act === 'save') {
            $s['login_text'] = trim(strip_tags((string) $r->input('login_text', '')));
            if ($file = $r->file('avatar')) {
                $ext = strtolower($file->getClientOriginalExtension());
                abort_unless(in_array($ext, ['jpg', 'jpeg', 'png', 'webp', 'gif']) && str_starts_with($file->getMimeType(), 'image/'), 422, 'Format avatar tidak didukung.');
                $name = 'avatar-' . time() . '.' . $ext;
                $file->move($dir, $name);
                $s['avatar'] = "/themes/liquid/uploads/$name";
            }
        }

        file_put_contents(storage_path('app/liquid.json'), json_encode($s));

        return redirect()->route('admin.liquid')->with('lq', 'Tema disimpan.');
    }

    public function stats()
    {
        $cpu = function () {
            $v = array_map('intval', array_slice(preg_split('/\s+/', trim(explode("\n", file_get_contents('/proc/stat'))[0])), 1));

            return [array_sum($v), $v[3] + ($v[4] ?? 0)];
        };
        $a = $cpu();
        usleep(300000);
        $b = $cpu();
        $m = [];
        foreach (file('/proc/meminfo') as $line) {
            if (preg_match('/^(\w+):\s+(\d+)/', $line, $x)) {
                $m[$x[1]] = $x[2] * 1024;
            }
        }

        return response()->json([
            'cpu' => round(100 * (1 - ($b[1] - $a[1]) / max(1, $b[0] - $a[0])), 1),
            'cores' => max(1, count(preg_grep('/^processor/', file('/proc/cpuinfo')))),
            'uptime' => (int) file_get_contents('/proc/uptime'),
            'ram' => [$m['MemTotal'], $m['MemTotal'] - $m['MemAvailable']],
            'disk' => [disk_total_space('/'), disk_total_space('/') - disk_free_space('/')],
        ]);
    }

    private function ffmpeg(array $args): void
    {
        $p = new Process(array_merge(['ffmpeg', '-y', '-i'], $args));
        $p->setTimeout(240);
        $p->run();
        abort_unless($p->isSuccessful(), 422, 'ffmpeg gagal memproses file (videonya punya suara?).');
    }
}
PHP

cat > resources/views/liquid/inject.blade.php <<'BLADE'
@php
    $lq = \Pterodactyl\Http\Controllers\Admin\LiquidThemeController::settings();
    $c = \Pterodactyl\Http\Controllers\Admin\LiquidThemeController::COLORS[$lq['color']];
@endphp
@if(!$lq['off'])
<link rel="stylesheet" href="/themes/liquid/liquid.css?v=14">
<style>:root{--a:{{ $c[0] }};--b:{{ $c[1] }}}</style>
<script>window.LQ={!! json_encode($lq + ['admin' => auth()->check() && (bool) auth()->user()->root_admin], JSON_HEX_TAG) !!}</script>
<script defer src="https://cdnjs.cloudflare.com/ajax/libs/gsap/3.12.5/gsap.min.js"></script>
<script defer src="https://cdn.jsdelivr.net/npm/motion@11.11.17/dist/motion.js"></script>
<script defer src="https://cdn.jsdelivr.net/npm/lenis@1.1.13/dist/lenis.min.js"></script>
<script defer src="/themes/liquid/liquid.js?v=14"></script>
@endif
BLADE

cat > resources/views/liquid/admin.blade.php <<'BLADE'
@extends('layouts.admin')
@section('title') Tema @endsection
@section('content-header') <h1>Tema Liquid Glass</h1> @endsection
@section('content')
@if(session('lq'))<div class="alert alert-success">{{ session('lq') }}</div>@endif
@unless($can)<div class="alert alert-warning">Terkunci: hanya admin ID 1 yang boleh mengubah tema.</div>@endunless
<form method="POST" action="{{ route('admin.liquid.update') }}" enctype="multipart/form-data">
@csrf
<fieldset @disabled(!$can) class="lq-bento">
  <div class="box lq-wide"><div class="box-header"><h3 class="box-title">Background sekarang</h3></div><div class="box-body"><div class="lq-preview">
    @if($s['type'] === 'video')<video src="{{ $s['bg'] }}" muted autoplay loop playsinline></video>@elseif($s['bg'])<img src="{{ $s['bg'] }}" alt="Background">@endif
  </div></div></div>
  <div class="box lq-wide"><div class="box-header"><h3 class="box-title">Warna</h3></div><div class="box-body lq-colors">
    @foreach($colors as $n => $c)
      <label><input type="radio" name="color" value="{{ $n }}" @checked($s['color'] === $n)>
      <span style="background:linear-gradient(135deg,{{ $c[0] }},{{ $c[1] }})"></span>{{ ucfirst($n) }}</label>
    @endforeach
  </div></div>
  <div class="box"><div class="box-header"><h3 class="box-title">Background</h3></div><div class="box-body">
    <input type="file" name="bg" accept=".jpg,.jpeg,.png,.webp,.gif,.mp4,.webm">
    <p class="text-muted">Gambar atau video, maks 90 MB. Suara video dibuang.</p>
    <button type="submit" name="act" value="no_bg" class="btn btn-default btn-sm">Hapus background</button>
  </div></div>
  <div class="box"><div class="box-header"><h3 class="box-title">Musik</h3></div><div class="box-body">
    <input type="file" name="music" accept="audio/*,video/*,.mp3,.m4a,.mp4,.webm">
    <p class="text-muted">{{ $s['music'] ? 'Musik terpasang.' : 'Belum ada musik.' }} Bisa dari MP3 atau video MP4: hanya suaranya yang diambil, gambar videonya tidak dipakai.</p>
    <button type="submit" name="act" value="no_music" class="btn btn-default btn-sm">Hapus musik</button>
  </div></div>
  <div class="box"><div class="box-header"><h3 class="box-title">Avatar login</h3></div><div class="box-body">
    @if($s['avatar'])<div class="lq-av" style="width:96px;margin-bottom:10px"><img src="{{ $s['avatar'] }}" alt="Avatar"></div>@endif
    <input type="file" name="avatar" accept=".jpg,.jpeg,.png,.webp,.gif">
    <p class="text-muted">Tampil di halaman login dengan bingkai kotak. Maks 10 MB. Pakai gambar polos, bukan screenshot yang ada tulisannya.</p>
    <button type="submit" name="act" value="no_avatar" class="btn btn-default btn-sm">Hapus avatar</button>
  </div></div>
  <div class="box"><div class="box-header"><h3 class="box-title">Teks login</h3></div><div class="box-body">
    <input type="text" name="login_text" class="form-control" maxlength="80" value="{{ $s['login_text'] }}" placeholder="Login to Continue">
    <p class="text-muted">Tampil di form login tepat di bawah avatar. Teks panjang otomatis mengecil. Kosong = judul bawaan.</p>
  </div></div>
  <div class="box lq-wide"><div class="box-header"><h3 class="box-title">Contoh tampilan login</h3></div><div class="box-body">
    <div class="lq-mock">
      <div class="lq-av"><img id="lq-pv" alt="" @if($s['avatar'])src="{{ $s['avatar'] }}"@endif></div>
      <h2 class="lq-title" id="lq-pvt">{{ $s['login_text'] ?: 'Login to Continue' }}</h2>
      <div class="lq-fi"></div><div class="lq-fi"></div><div class="lq-fb">LOGIN</div>
    </div>
    <p class="text-muted" style="text-align:center;margin-top:10px">Pilih gambar atau ketik teks: contoh ini langsung berubah sebelum disimpan.</p>
    <script>
    (function(){
      var f=document.querySelector('input[name=avatar]'),t=document.querySelector('input[name=login_text]'),img=document.getElementById('lq-pv'),h=document.getElementById('lq-pvt');
      var fit=function(){var s=26;h.style.fontSize=s+'px';while(s>13&&h.scrollHeight>h.clientHeight+1){h.style.fontSize=(--s)+'px'}};
      if(f)f.addEventListener('change',function(){var x=f.files[0];if(x){img.src=URL.createObjectURL(x)}});
      if(t)t.addEventListener('input',function(){h.textContent=t.value||'Login to Continue';fit()});
      fit();
    })();
    </script>
  </div></div>
  <div class="box lq-wide"><div class="box-body">
    <label class="lq-switch"><input type="checkbox" name="lock" value="1" @checked($s['lock']) @disabled(!$owner)><i></i> Hanya admin 1 yang boleh edit tema</label>
    <div class="lq-actions">
      @if($s['off'])<button type="submit" name="act" value="on" class="btn btn-success">Aktifkan Liquid Glass</button>@endif
      <button type="submit" name="act" value="reset" class="btn btn-danger" onclick="return confirm('Kembali ke tema bawaan dan hapus semua background dan musik?')">Tema bawaan</button>
      <button type="submit" name="act" value="save" class="btn btn-primary">Simpan tema</button>
    </div>
  </div></div>
</fieldset>
</form>
@endsection
BLADE

cat > public/themes/liquid/liquid.css <<'CSS'
@import url('https://fonts.googleapis.com/css2?family=Outfit:wght@400;500;600;700&display=swap');
:root{--g:linear-gradient(135deg,rgba(255,255,255,.14),rgba(255,255,255,.05));--s:rgba(14,18,36,.55);--l:rgba(255,255,255,.2);--t:#eef2ff}
html{background:radial-gradient(at 15% 10%,color-mix(in srgb,var(--b) 55%,#080a18),transparent 55%),radial-gradient(at 90% 85%,color-mix(in srgb,var(--a) 45%,#080a18),transparent 55%),#080a18 fixed;min-height:100%}
body,.wrapper,.content-wrapper,.right-side,#app>div{background:transparent!important}
body{color:var(--t)!important;font-family:Outfit,system-ui,sans-serif!important}
#lq-bg{position:fixed;inset:0;width:100%;height:100%;object-fit:cover;z-index:-1;filter:brightness(.6)}
body::after{content:"";position:fixed;inset:0;pointer-events:none;z-index:99999;opacity:.08;background:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='160' height='160'%3E%3Cfilter id='n'%3E%3CfeTurbulence baseFrequency='.8'/%3E%3C/filter%3E%3Crect width='160' height='160' filter='url(%23n)'/%3E%3C/svg%3E")}

/* Kaca: client + admin */
.box,.small-box,.info-box,.nav-tabs-custom,.panel,.well,.callout,
[class*="GreyRowBox"],[class*="TitledGreyBox_"],[class*="stat_block"],[class*="chart_container"],[class*="FileRow"],[class*="LoginFormContainer"] form>div,[class*="ServerConsole"] [class*="terminal"]{background:var(--g)!important;border:1px solid var(--l)!important;border-radius:20px!important;box-shadow:inset 0 1px 1px rgba(255,255,255,.35),0 10px 30px rgba(0,0,0,.25)!important;backdrop-filter:blur(18px) saturate(170%);-webkit-backdrop-filter:blur(18px) saturate(170%);color:var(--t)!important}
.box:focus-within{position:relative;z-index:30}
[class*="FileRow"]{border-radius:12px!important}
.main-header .navbar,.main-header .logo,.main-sidebar,[class*="NavigationBar"]:not(a),[class*="SubNavigation"]{background:var(--s)!important;backdrop-filter:blur(22px) saturate(170%)}
.sidebar-menu>li.header{background:transparent!important}
.sidebar-menu>li>a{border-radius:12px;margin:2px 8px;transition:.25s}
.sidebar-menu>li:hover>a,.sidebar-menu>li.active>a{background:var(--g)!important;border-left-color:var(--a)!important;color:#fff!important}
[class*="SubNavigation"] a.active{box-shadow:inset 0 -2px var(--a)!important}

/* Bagian admin yang biasanya masih putih */
.box-header,.box-body,.box-footer,.table,.table tr,.table th,.table td,.table-responsive,.nav-tabs-custom>.tab-content,.nav-tabs-custom>.nav-tabs,.panel-body,.panel-heading,.panel-footer,.modal-header,.modal-body,.modal-footer,.main-footer,.content-header{background:transparent!important;border-color:var(--l)!important;color:var(--t)!important}
.table-hover>tbody>tr:hover,.nav-tabs-custom>.nav-tabs>li.active>a,.nav-stacked>li>a:hover{background:rgba(255,255,255,.1)!important;color:#fff!important}
.nav-tabs-custom>.nav-tabs>li.active{border-top-color:var(--a)!important}
.nav a,.box-title,.content-header>h1,label,h1,h2,h3,h4,.nav-tabs-custom>.nav-tabs>li>a{color:var(--t)!important}
.modal-content,.dropdown-menu,.select2-dropdown,.swal2-popup,.sweet-alert,[class*="Modal__ModalContainer"]>div,[class*="DropdownMenu"],[role="menu"]{background:rgba(24,28,52,.94)!important;border:1px solid var(--l)!important;border-radius:16px!important;color:var(--t)!important}
.dropdown-menu a,.sweet-alert h2,.sweet-alert p,.select2-results__option,[role="menu"] *{color:var(--t)!important}
input:not([type=checkbox]):not([type=radio]):not([type=file]),select,textarea,.form-control,.input-group-addon,.select2-selection,.select2-search__field,.pagination>li>a,.pagination>li>span,.btn-default,.list-group-item,pre,code,.CodeMirror,.CodeMirror-gutters,.ace_editor,.ace_gutter{background:var(--s)!important;border-color:var(--l)!important;color:var(--t)!important;border-radius:10px}
.select2-selection__rendered,.select2-selection__choice,.text-muted,.help-block,.small{color:#c3cbe6!important}
.select2-selection__choice,.select2-results__option--highlighted,.pagination>.active>a,.pagination>.active>span{background:var(--b)!important;color:#fff!important}
.small-box,.info-box{overflow:hidden}.info-box-icon{background:rgba(255,255,255,.12)!important}

.btn-primary,.btn-success,button[type=submit]{background:linear-gradient(135deg,var(--a),var(--b))!important;border:0!important;color:#0b1020!important;font-weight:600;border-radius:12px!important}
.btn,button{transition:transform .18s,filter .18s}.btn:hover,button:hover{filter:brightness(1.12)}.btn:active,button:active{transform:scale(.96)}
:focus-visible{outline:2px solid var(--a)!important}
[class*="LoginFormContainer"] form>div{padding:2rem!important}
[class*="LoginFormContainer"] label{color:var(--t)!important}
.xterm-viewport{background:transparent!important}.xterm canvas{mix-blend-mode:screen}

/* Bento */
#app div:has(>a[href^="/server/"][class*="Row"]){display:grid;grid-template-columns:repeat(auto-fill,minmax(min(100%,520px),1fr));gap:14px}
#app div:has(>a[href^="/server/"][class*="Row"])>a{margin:0!important}
#app div:has(>a[href^="/server/"][class*="Row"])>a:first-child{grid-column:1/-1;min-height:120px}
.lq-bento{display:grid;grid-template-columns:repeat(auto-fit,minmax(280px,1fr));gap:16px}.lq-bento .box{margin:0}.lq-wide{grid-column:1/-1}
.lq-colors{display:flex;flex-wrap:wrap;gap:16px}.lq-colors label{text-align:center;cursor:pointer}.lq-colors input{position:absolute;opacity:0}
.lq-colors span{display:block;width:64px;height:64px;border-radius:20px;border:3px solid transparent;transition:.25s}
.lq-colors input:checked+span{border-color:#fff;transform:scale(1.1)}.lq-colors input:focus-visible+span{outline:2px solid #fff}
.lq-switch input{position:absolute;opacity:0}.lq-switch i{display:inline-block;width:46px;height:26px;border-radius:20px;background:#555d7a;vertical-align:middle;position:relative;margin-right:8px;transition:.25s}
.lq-switch i::after{content:"";position:absolute;width:20px;height:20px;left:3px;top:3px;border-radius:50%;background:#fff;transition:.25s}
.lq-switch input:checked+i{background:var(--b)}.lq-switch input:checked+i::after{left:23px}

/* Skeleton */
#lq-skel{position:fixed;inset:0;z-index:9998;background:#0b0e1f;display:grid;grid-template-columns:2fr 1fr;grid-auto-rows:140px;gap:16px;padding:80px 6vw;align-content:start;transition:opacity .35s}
#lq-skel i{border-radius:20px;background:linear-gradient(100deg,#ffffff0d 30%,#ffffff26 50%,#ffffff0d 70%) 0 0/200% 100%;animation:lq 1.1s linear infinite}
@keyframes lq{to{background-position:-200% 0}}
@media(max-width:700px){#lq-skel{grid-template-columns:1fr}}
/* ===== v2: menu server ===== */
[class*="SubNavigation"]{background:transparent!important;backdrop-filter:none;box-shadow:none!important;padding:10px 12px}
[class*="SubNavigation"]>div{display:flex!important;flex-wrap:nowrap;align-items:center;gap:6px;overflow-x:auto;max-width:1200px;margin:0 auto;padding:6px;border:1px solid var(--l);border-radius:18px;background:var(--g);backdrop-filter:blur(18px) saturate(170%);scrollbar-width:none}
[class*="SubNavigation"]>div>a,[class*="SubNavigation"]>div>div>a{flex:0 0 auto;margin:0!important;padding:9px 15px!important;border-radius:12px;color:var(--t)!important;transition:background .2s}
[class*="SubNavigation"] a:hover{background:rgba(255,255,255,.12)}
[class*="SubNavigation"] a.active{background:linear-gradient(135deg,var(--a),var(--b))!important;color:#0b1020!important;box-shadow:none!important;font-weight:600}

/* Activity dan panel abu-abu */
#app .bg-gray-700,#app .bg-gray-800,#app .bg-neutral-700,[data-lq]{background:var(--g)!important;border-color:var(--l)!important;backdrop-filter:blur(16px) saturate(160%);-webkit-backdrop-filter:blur(16px) saturate(160%)}
#app .bg-gray-700{border:1px solid var(--l);border-radius:20px;overflow:hidden}
#app .border-gray-800,#app .border-gray-700{border-color:rgba(255,255,255,.12)!important}
#app button[data-lq]{border:1px solid var(--l)!important;border-radius:12px!important}

/* Navbar */
[class*="NavigationBar"] a:hover,[class*="NavigationBar"] button:hover,[class*="NavigationBar"] a.active{background:rgba(255,255,255,.1)!important;box-shadow:inset 0 -2px var(--a)!important}
#logo a{background:linear-gradient(135deg,var(--a),var(--b));-webkit-background-clip:text;background-clip:text;color:transparent!important;font-weight:700}

/* Admin: header kotak, pencarian, breadcrumb */
.content-header>.breadcrumb{position:static;float:none;background:var(--g)!important;border:1px solid var(--l);border-radius:14px;margin-top:10px}
.breadcrumb a,.breadcrumb>.active{color:var(--t)!important}
.box-header.with-border{display:flex;flex-wrap:wrap;align-items:center;gap:10px;padding:16px}
.box-header .box-tools{position:static!important;margin-left:auto;display:flex;flex-wrap:wrap;gap:8px;align-items:center}
.box-header .box-tools form{display:flex;gap:8px;align-items:center}
.box-header .box-tools .input-group{display:flex;width:auto!important;gap:6px}
.box-header .box-tools input.form-control{width:200px!important;min-width:0;height:38px;float:none;border-radius:12px!important}
.box-header .box-tools .input-group-btn{width:auto;display:flex;gap:6px}
.box-header .box-tools .btn{height:38px;border-radius:12px!important;margin:0!important}
.alert{background:var(--g)!important;border:1px solid var(--a)!important;border-radius:16px!important;color:var(--t)!important}
.label{border-radius:8px;padding:4px 9px}
.table>tbody>tr>td,.table>tbody>tr>th{padding:13px 12px;vertical-align:middle}
@media(max-width:767px){
 .box-header .box-tools,.box-header .box-tools form,.box-header .box-tools .input-group{width:100%!important;margin:0}
 .box-header .box-tools input.form-control{flex:1;width:100%!important}
 .content{padding:12px}
}

/* Halaman Tema */
.lq-bento{border:0;padding:0;margin:0;min-width:0}
.lq-bento .box{padding:8px;overflow:hidden}
.lq-colors{display:grid;grid-template-columns:repeat(3,1fr);gap:12px}
@media(min-width:768px){.lq-colors{grid-template-columns:repeat(6,1fr)}}
.lq-colors label{margin:0}.lq-colors span{width:100%;height:72px;margin-bottom:6px}
.lq-colors input:checked+span{transform:none;box-shadow:0 0 22px var(--a)}
.lq-bento input[type=file]{width:100%;padding:22px 14px;border:2px dashed var(--l);border-radius:16px;background:rgba(0,0,0,.18);color:var(--t)}
.lq-bento input[type=file]::file-selector-button{background:linear-gradient(135deg,var(--a),var(--b));border:0;border-radius:10px;padding:8px 14px;margin-right:12px;color:#0b1020;font-weight:600}
.lq-bento .lq-wide:last-child .box-body{display:flex;flex-wrap:wrap;gap:16px;align-items:center;justify-content:space-between}
@media(max-width:600px){.lq-bento .btn-primary{width:100%;padding:12px}}
.lq-preview{height:180px;border-radius:16px;background:linear-gradient(135deg,var(--a),var(--b));overflow:hidden}
.lq-preview img,.lq-preview video{width:100%;height:100%;object-fit:cover}
/* ===== v3 ===== */
.content-header,.content{padding-left:14px!important;padding-right:14px!important}
.main-footer{padding:16px 14px!important}
.box{margin-bottom:16px}
.box-header.with-border{padding:14px 16px!important;border-bottom:1px solid var(--l)!important}
.box-body{padding:16px}.box-body.table-responsive,.box-body.no-padding{padding:0}
.table-responsive{border:0!important;overflow-x:auto}
.table>thead>tr>th:first-child,.table>tbody>tr>td:first-child{padding-left:16px}
.table>thead>tr>th:last-child,.table>tbody>tr>td:last-child{padding-right:16px}
.row{margin-left:-7px;margin-right:-7px}[class*="col-"]{padding-left:7px;padding-right:7px}
.content-header>h1{margin:0 0 8px}
.lq-actions{display:flex;flex-wrap:wrap;gap:10px;margin-left:auto}
@media(max-width:600px){.lq-actions,.lq-actions .btn{width:100%}}
#lq-widget{margin-bottom:16px;border:1px solid var(--l);border-radius:22px;background:var(--g);backdrop-filter:blur(18px) saturate(170%);-webkit-backdrop-filter:blur(18px) saturate(170%);box-shadow:inset 0 1px 1px rgba(255,255,255,.35),0 10px 30px rgba(0,0,0,.25);overflow:hidden;color:var(--t)}
#lq-widget summary{cursor:pointer;list-style:none;padding:16px 18px;display:flex;align-items:center;justify-content:space-between;gap:12px}
#lq-widget summary::-webkit-details-marker{display:none}
#lq-widget summary::after{content:"";flex:none;width:9px;height:9px;border:solid currentColor;border-width:0 2px 2px 0;transform:rotate(45deg);transition:transform .3s}
#lq-widget[open] summary::after{transform:rotate(-135deg)}
.lq-head{display:grid;gap:4px}.lq-head b{font-size:15px;letter-spacing:.08em}.lq-sub{color:#c3cbe6;font-size:13px}
.lq-tabs{display:grid;grid-auto-flow:column;grid-auto-columns:1fr;gap:8px;padding:0 18px}
.lq-tab{padding:11px 8px;border-radius:14px;border:1px solid var(--l)!important;background:rgba(0,0,0,.18)!important;color:var(--t)!important;font-weight:600;letter-spacing:.06em;font-size:13px}
.lq-tab.on{background:linear-gradient(135deg,var(--a),var(--b))!important;color:#0b1020!important;border-color:transparent!important}
.lq-body{padding:14px 18px 18px;display:grid;gap:4px}
.lq-row{display:flex;justify-content:space-between;gap:10px;font-size:14px;margin-top:8px}.lq-row span{color:#c3cbe6;letter-spacing:.06em}
.lq-bar{height:9px;border-radius:9px;background:rgba(255,255,255,.12);overflow:hidden;margin-top:4px}
.lq-bar i{display:block;height:100%;border-radius:9px;background:linear-gradient(90deg,var(--a),var(--b));transition:width .6s}
.lq-bar i.hot{background:linear-gradient(90deg,#fb923c,#ef4444)}
.lq-cap{color:#9aa4c7;font-size:12px}
.lq-chips{display:flex;flex-wrap:wrap;gap:8px;margin-top:12px}
.lq-chip{padding:7px 14px;border-radius:999px;background:rgba(0,0,0,.2);border:1px solid var(--l);font-size:13px}.lq-chip b{color:var(--a)}
#lq-music{position:fixed;left:14px;bottom:14px;z-index:9997;padding:8px 14px;border-radius:999px;border:1px solid var(--l)!important;background:var(--s)!important;color:var(--t)!important;backdrop-filter:blur(16px);font-weight:600}
#lq-music.off{opacity:.6}
/* halaman Tema saja (tata letak admin lain tidak diubah) */
.lq-colors::before,.lq-colors::after,.lq-bento .box-body::before,.lq-bento .box-body::after{display:none!important}
.lq-switch{display:flex;align-items:center;gap:10px;margin:0;cursor:pointer}.lq-switch i{margin:0;flex:none}
.lq-actions .btn{flex:1 1 auto;padding:10px 16px}
.lq-bento .lq-wide:last-child .box-body{display:flex;flex-wrap:wrap;gap:16px;align-items:center}
/* login */
.grecaptcha-badge{visibility:hidden!important}
.lq-title{width:100%;min-width:220px;margin:0;padding:14px 4px 4px;font-family:Outfit,system-ui,sans-serif!important;font-size:26px;font-weight:600;letter-spacing:.01em;line-height:1.2;text-align:center;overflow-wrap:anywhere;background:linear-gradient(135deg,#fff 35%,var(--a));-webkit-background-clip:text;background-clip:text;-webkit-text-fill-color:transparent;display:-webkit-box;-webkit-line-clamp:3;-webkit-box-orient:vertical;overflow:hidden}
.lq-av{position:relative;aspect-ratio:1;border-radius:24px;overflow:hidden}
.lq-av img{display:block;width:100%;height:100%;object-fit:cover;border-radius:24px}
#app .lq-av{display:block;width:min(110px,40%);min-width:96px;margin:0 auto}
#app form button[type=submit][data-lq-state]{position:relative;color:transparent!important;pointer-events:none}
#app form button[type=submit][data-lq-state]::after{content:"PROSES (CEK RECAPTCHA)";position:absolute;inset:0;display:grid;place-items:center;color:#0b1020;font-weight:700;font-size:13px;letter-spacing:.05em;animation:lqp 1s infinite}
#app form button[type=submit][data-lq-state=ok]{background:linear-gradient(135deg,#6ee7b7,#14b8a6)!important}
#app form button[type=submit][data-lq-state=ok]::after{content:"LOGIN BERHASIL \2713";animation:none}
@keyframes lqp{50%{opacity:.45}}
/* ===== v5: bento admin, tombol, contoh login ===== */
.content .box>.box-header{padding:16px 20px 12px!important;display:flex!important;flex-wrap:wrap;align-items:center;gap:12px;border-bottom:1px solid var(--l)!important}
.content .box>.box-header::before,.content .box>.box-header::after{display:none!important}
.content .box>.box-header .box-title{margin:0!important;font-size:18px;font-weight:600;flex:1 1 auto}
.content .box>.box-header .box-tools{position:static!important;float:none!important;margin:0 0 0 auto!important;padding:0!important;display:flex;flex-wrap:wrap;align-items:center;gap:8px}
.content .box>.box-header:has(form) .box-tools{flex:1 1 100%;margin:0!important}
.content .box>.box-header .box-tools form{flex:1 1 260px;display:flex;gap:10px;margin:0!important}
.content .box>.box-header .box-tools .input-group{display:flex!important;flex:1;gap:10px;width:auto!important;float:none!important}
.content .box>.box-header .box-tools .input-group .form-control{flex:1;width:auto!important;float:none!important;min-width:0;height:42px}
.content .box>.box-header .box-tools .input-group-btn{display:flex;width:auto!important;gap:10px}
.content .box>.box-header .box-tools .btn{height:42px;white-space:nowrap;margin:0!important}
.content .box-body.table-responsive{padding:6px 10px 12px!important}
.content .table>thead>tr>th,.content .table>tbody>tr>td{padding:14px!important}
.content .table>thead>tr>th{font-size:12px;letter-spacing:.06em;text-transform:uppercase;color:#c3cbe6!important}
.btn{border-radius:12px!important;font-weight:600;transition:transform .18s,filter .18s,box-shadow .2s}
.btn-info,.btn-warning,.btn-primary,.btn-success{background:linear-gradient(135deg,var(--a),var(--b))!important;border:0!important;color:#0b1020!important}
.btn-danger{background:linear-gradient(135deg,#fb7185,#e11d48)!important;border:0!important;color:#fff!important}
.btn-default{background:var(--g)!important;border:1px solid var(--l)!important;color:var(--t)!important}
.btn:hover{filter:brightness(1.12);box-shadow:0 6px 20px rgba(0,0,0,.3)}
[data-lqb]{border:0!important;border-radius:12px!important;font-weight:600;transition:transform .18s,filter .18s,box-shadow .2s}
[data-lqb=p]{background:linear-gradient(135deg,var(--a),var(--b))!important;color:#0b1020!important}
[data-lqb=d]{background:linear-gradient(135deg,#fb7185,#e11d48)!important;color:#fff!important}
[data-lqb]:hover{filter:brightness(1.12);box-shadow:0 6px 20px rgba(0,0,0,.3)}
[data-lqb]:active{transform:scale(.97)}
[data-lqb][disabled]{opacity:.45;filter:grayscale(.6)}
.lq-mock{max-width:320px;margin:4px auto 0;padding:20px;border-radius:22px;border:1px solid var(--l);background:rgba(0,0,0,.22);text-align:center}
.lq-mock .lq-av{width:120px;margin:0 auto;background:rgba(255,255,255,.08);border:1px dashed var(--l)}
.lq-mock .lq-av img:not([src]){opacity:0}
.lq-mock .lq-title{min-width:0}
.lq-mock .lq-fi{height:38px;margin-top:12px;border-radius:10px;border:1px solid var(--l);background:rgba(0,0,0,.25)}
.lq-mock .lq-fb{height:40px;margin-top:14px;border-radius:12px;background:linear-gradient(135deg,var(--a),var(--b));color:#0b1020;font-weight:700;display:grid;place-items:center}
/* ===== v6: form login lebih kecil dan input cantik ===== */
#app [class*="LoginFormContainer"] form>div{display:block!important;width:100%;max-width:100%;margin:0!important;padding:1.6rem 1.4rem!important}
#app [class*="LoginFormContainer"] form>div>div{width:100%}
#app [class*="LoginFormContainer"] label{font-size:11px!important;letter-spacing:.12em;text-transform:uppercase;color:#aab4d8!important;margin-bottom:6px!important}
#app [class*="LoginFormContainer"] input{height:52px;padding:0 16px!important;border-radius:14px!important;border:1px solid rgba(255,255,255,.16)!important;background-color:rgba(255,255,255,.06)!important;color:var(--t)!important;font-size:15px;box-shadow:inset 0 1px 2px rgba(0,0,0,.25),inset 0 1px 0 rgba(255,255,255,.08);transition:border-color .2s,box-shadow .2s,background-color .2s}
#app [class*="LoginFormContainer"] input:focus{outline:none;border-color:var(--a)!important;background-color:rgba(255,255,255,.1)!important;box-shadow:0 0 0 4px color-mix(in srgb,var(--a) 22%,transparent),inset 0 1px 2px rgba(0,0,0,.25)!important}
#app [class*="LoginFormContainer"] input::placeholder{color:#8993b8}
#app [class*="LoginFormContainer"] input:-webkit-autofill{-webkit-text-fill-color:#fff;caret-color:#fff;border-color:rgba(255,255,255,.16)!important;transition:background-color 600000s 0s,color 600000s 0s}
#app [class*="LoginFormContainer"] input[name=username]{background-image:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='%23a9b4dc' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'%3E%3Ccircle cx='12' cy='8' r='4'/%3E%3Cpath d='M4 21a8 8 0 0 1 16 0'/%3E%3C/svg%3E")!important;background-repeat:no-repeat!important;background-position:16px center!important;background-size:18px!important;padding-left:46px!important}
#app [class*="LoginFormContainer"] input[name=password]{background-image:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='%23a9b4dc' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'%3E%3Crect x='4' y='11' width='16' height='10' rx='2'/%3E%3Cpath d='M8 11V7a4 4 0 0 1 8 0v4'/%3E%3C/svg%3E")!important;background-repeat:no-repeat!important;background-position:16px center!important;background-size:18px!important;padding-left:46px!important}
#app form button[type=submit]{height:52px;border-radius:14px!important;letter-spacing:.08em;box-shadow:0 8px 24px color-mix(in srgb,var(--a) 35%,transparent)}
#app [class*="LoginFormContainer"] form a{color:#aab4d8!important;font-size:12px;letter-spacing:.08em;text-transform:uppercase;transition:color .2s}
#app [class*="LoginFormContainer"] form a:hover{color:var(--a)!important}
.lq-mock .lq-fi{height:44px;border-radius:14px}.lq-mock .lq-fb{height:46px;border-radius:14px}
/* ===== v7: ukuran kartu login dan tombol lihat password ===== */
#app div[class*="LoginFormContainer"]:has(>form){width:min(92%,440px)!important;max-width:none!important;margin:4vh auto 0!important;padding:0!important}
[data-lq-eye]{position:relative}
#app [class*="LoginFormContainer"] input[name=password]{padding-right:50px!important}
.lq-eye{position:absolute;width:36px;height:36px;padding:0;border:0;border-radius:10px;background:transparent;color:#a9b4dc;display:grid;place-items:center;cursor:pointer;transition:color .2s,background .2s}
.lq-eye:hover{color:var(--a);background:rgba(255,255,255,.08)}
@media(prefers-reduced-motion:reduce){*{animation:none!important;transition:none!important}}
CSS

cat > public/themes/liquid/liquid.js <<'JS'
(() => {
  const s = window.LQ || {}, calm = matchMedia('(prefers-reduced-motion: reduce)').matches;
  // keluar dari bingkai tema lain (themes/*/shell.html) supaya alamat tidak dobel
  try {
    if (top !== self && /\/themes\/.*shell\.html/.test(top.location.pathname) && !sessionStorage.getItem('lqEsc')) {
      sessionStorage.setItem('lqEsc', 1); top.location.replace(location.href); return;
    }
  } catch (e) {}
  const add = (tag, props) => document.body.appendChild(Object.assign(document.createElement(tag), props));

  const skel = add('div', { id: 'lq-skel', innerHTML: '<i></i>'.repeat(6) });
  setTimeout(() => { skel.style.opacity = 0; setTimeout(() => skel.remove(), 350); }, 600);

  if (s.bg) add(s.type === 'video' ? 'video' : 'img', { id: 'lq-bg', src: s.bg, muted: true, loop: true, autoplay: true, playsInline: true, alt: '' });

  if (s.music) {
    const au = add('audio', { src: s.music, loop: true, volume: 0.5 });
    const btn = add('button', { id: 'lq-music', type: 'button' });
    const on = () => localStorage.getItem('lqMusic') !== 'off';
    const paint = () => { btn.textContent = on() ? '\u266A ON' : '\u266A OFF'; btn.classList.toggle('off', !on()); };
    au.currentTime = +sessionStorage.getItem('lqTime') || 0;
    const kick = () => { if (on()) au.play().then(() => ['pointerdown', 'keydown'].forEach(e => removeEventListener(e, kick, true))).catch(() => {}); };
    ['pointerdown', 'keydown'].forEach(e => addEventListener(e, kick, true));
    btn.onclick = () => { localStorage.setItem('lqMusic', on() ? 'off' : 'on'); if (on()) au.play().catch(() => {}); else au.pause(); paint(); };
    addEventListener('pagehide', () => sessionStorage.setItem('lqTime', au.currentTime));
    paint(); kick();
  }

  // kotak gabungan DATA VPS | DATA SERVER (awalnya tertutup)
  const by = n => n >= 1073741824 ? (n / 1073741824).toFixed(1) + ' GB' : Math.round(n / 1048576) + ' MB';
  const mb = n => n >= 1024 ? (n / 1024).toFixed(1) + ' GB' : Math.round(n) + ' MB';
  const up = t => { const d = Math.floor(t / 86400), h = Math.floor(t % 86400 / 3600), m = Math.floor(t % 3600 / 60); return d ? d + 'h ' + h + 'j' : h ? h + 'j ' + m + 'm' : m + 'm'; };
  const bar = (k, v, t, cap) => `<div class="lq-row"><span>${k}</span><b>${t}</b></div><div class="lq-bar"><i class="${v > 85 ? 'hot' : ''}" style="width:${Math.min(v, 100)}%"></i></div>${cap ? `<small class="lq-cap">${cap}</small>` : ''}`;
  const chip = (k, v) => `<span class="lq-chip">${k} <b>${v}</b></span>`;
  const st = { tab: s.admin ? 'vps' : 'srv', vps: null, srv: null };
  const H = { Accept: 'application/vnd.pterodactyl.v1+json' };

  const getVps = async () => {
    try { const r = await fetch('/admin/liquid/stats', { headers: { Accept: 'application/json' } }); if (!r.ok) throw 0; st.vps = await r.json(); }
    catch (e) { st.vps = false; }
  };
  const getSrv = async () => {
    try {
      const l = await (await fetch('/api/client?per_page=50' + (s.admin ? '&type=admin-all' : ''), { headers: H })).json();
      const rs = await Promise.all(l.data.slice(0, 30).map(x => fetch('/api/client/servers/' + x.attributes.identifier + '/resources', { headers: H }).then(r => r.json()).then(j => [x.attributes, j.attributes]).catch(() => [x.attributes, null])));
      const o = { on: 0, total: rs.length, ram: 0, rmax: 0, cpu: 0, disk: 0, dmax: 0, rx: 0, tx: 0, nodes: new Set(l.data.map(x => x.attributes.node)).size };
      rs.forEach(([a, u]) => {
        o.rmax += a.limits.memory; o.dmax += a.limits.disk;
        if (!u) return;
        if (u.current_state === 'running') o.on++;
        const q = u.resources;
        o.ram += q.memory_bytes / 1048576; o.disk += q.disk_bytes / 1048576; o.cpu += q.cpu_absolute; o.rx += q.network_rx_bytes; o.tx += q.network_tx_bytes;
      });
      st.srv = o;
    } catch (e) { st.srv = false; }
  };

  const view = () => {
    const w = document.getElementById('lq-widget');
    if (!w) return;
    const v = st.vps, z = st.srv, el = w.querySelector('.lq-body');
    if (v) w.querySelector('.lq-sub').textContent = 'RAM ' + Math.round(100 * v.ram[1] / v.ram[0]) + '% · CPU ' + Math.round(v.cpu) + '% · Disk ' + Math.round(100 * v.disk[1] / v.disk[0]) + '%' + (v.uptime ? ' · uptime ' + up(v.uptime) : '');
    else if (!s.admin) w.querySelector('.lq-sub').textContent = 'Data server kamu';
    w.querySelectorAll('.lq-tab').forEach(b => b.classList.toggle('on', b.dataset.t === st.tab));
    if (st.tab === 'vps') {
      el.innerHTML = v === false ? 'Data VPS tidak tersedia.' : !v ? 'Memuat...'
        : bar('RAM', 100 * v.ram[1] / v.ram[0], by(v.ram[1]) + ' / ' + by(v.ram[0]), 'dari RAM VPS')
        + bar('CORE', v.cpu, v.cpu.toFixed(0) + '%', 'rata-rata ' + v.cores + ' core VPS')
        + bar('DISK', 100 * v.disk[1] / v.disk[0], by(v.disk[1]) + ' / ' + by(v.disk[0]), 'dari disk VPS')
        + (z ? `<div class="lq-chips">${chip('Server aktif', z.on + '/' + z.total)}${chip('Node', z.nodes)}</div>` : '');
    } else {
      el.innerHTML = z === false ? 'Data server tidak tersedia.' : !z ? 'Memuat...'
        : `<div class="lq-chips" style="margin:0 0 4px">${chip('Online', z.on + '/' + z.total)}${chip('Offline', z.total - z.on)}${chip('Node', z.nodes)}</div>`
        + bar('RAM terpakai', z.rmax ? 100 * z.ram / z.rmax : 0, mb(z.ram) + ' / ' + (z.rmax ? mb(z.rmax) : '\u221E'))
        + bar('CPU total', z.cpu, z.cpu.toFixed(0) + '%')
        + bar('DISK terpakai', z.dmax ? 100 * z.disk / z.dmax : 0, mb(z.disk) + ' / ' + (z.dmax ? mb(z.dmax) : '\u221E'))
        + `<div class="lq-chips">${chip('Network \u2193', by(z.rx))}${chip('\u2191', by(z.tx))}</div>`;
    }
  };
  const refresh = async () => {
    const w = document.getElementById('lq-widget');
    if (!w) return;
    await Promise.all([s.admin ? getVps() : 0, w.open ? getSrv() : 0]);
    view();
  };
  const mount = () => {
    const old = document.getElementById('lq-widget');
    if (location.pathname !== '/') return old && old.remove();
    const host = document.querySelector('[class*="ContentContainer"]');
    if (old || !host) return;
    const w = document.createElement('details');
    w.id = 'lq-widget';
    w.innerHTML = '<summary><span class="lq-head"><b>SERVER</b><small class="lq-sub">Ketuk untuk membuka</small></span></summary>'
      + '<div class="lq-tabs">' + (s.admin ? '<button type="button" class="lq-tab" data-t="vps">DATA VPS</button>' : '') + '<button type="button" class="lq-tab" data-t="srv">DATA SERVER PANEL</button></div>'
      + '<div class="lq-body">Memuat...</div>';
    w.addEventListener('click', e => { const b = e.target.closest('.lq-tab'); if (b) { st.tab = b.dataset.t; view(); refresh(); } });
    host.prepend(w);
    view(); refresh();
  };
  addEventListener('toggle', e => { if (e.target.id === 'lq-widget') { view(); refresh(); } }, true);
  setInterval(mount, 1000);
  setInterval(() => { const w = document.getElementById('lq-widget'); if (w && w.open) refresh(); }, 5000);

  // halaman login: teks custom, avatar kotak, reCAPTCHA di belakang layar, status tombol
  let bt;
  const setBtn = v => { const b = document.querySelector('#app form button[type=submit]'); if (b) { if (v) b.dataset.lqState = v; else delete b.dataset.lqState; } };
  const fit = el => { let f = 26; el.style.fontSize = f + 'px'; while (f > 13 && el.scrollHeight > el.clientHeight + 1) el.style.fontSize = --f + 'px'; };
  // buang sisa tema lama (themes/kruzzy/shell.html) yang menempel di halaman
  const purge = () => {
    document.querySelectorAll('iframe[src*="shell.html"],iframe[src*="themes/kruzzy"]').forEach(x => x.remove());
    const w = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
    for (let n; (n = w.nextNode());) {
      if (!n.nodeValue.includes('themes/kruzzy/shell.html') || n.parentElement.closest('script,style')) continue;
      let top = n.parentElement;
      for (let e = top; e && e !== document.body && e.id !== 'app'; e = e.parentElement) if (['fixed', 'absolute', 'sticky'].includes(getComputedStyle(e).position)) top = e;
      top.style.display = 'none';
    }
  };
  const login = () => {
    if (!location.pathname.startsWith('/auth/')) return;
    purge();
    const pw = document.querySelector('#app form input[name=password]');
    if (pw) {
      const svg = p => '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">' + p + '</svg>';
      const eye = svg('<path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/>');
      const off = svg('<path d="M9.9 4.2A10 10 0 0 1 12 4c6.4 0 10 8 10 8a17.7 17.7 0 0 1-3 4M6.6 6.6A17.7 17.7 0 0 0 2 12s3.6 8 10 8a9.7 9.7 0 0 0 5.4-1.6M1 1l22 22"/><path d="M14.1 14.1a3 3 0 1 1-4.2-4.2"/>');
      pw.parentElement.dataset.lqEye = 1;
      let b = pw.parentElement.querySelector('.lq-eye');
      if (!b) {
        b = document.createElement('button');
        b.type = 'button'; b.className = 'lq-eye'; b.title = 'Lihat password'; b.innerHTML = eye;
        b.onclick = () => { const show = pw.type === 'password'; pw.type = show ? 'text' : 'password'; b.innerHTML = show ? off : eye; };
        pw.after(b);
      }
      b.style.top = pw.offsetTop + (pw.offsetHeight - 36) / 2 + 'px';
      b.style.left = pw.offsetLeft + pw.offsetWidth - 42 + 'px';
    }
    const img = document.querySelector('#app form img');
    if (!img) return;
    let anchor = img;
    if (s.avatar) {
      let d = document.querySelector('.lq-av');
      if (!d) {
        d = document.createElement('div');
        d.className = 'lq-av'; d.innerHTML = '<img alt="">'; d.firstChild.src = s.avatar;
        img.before(d); img.style.display = 'none';
      }
      anchor = d;
    }
    const h = document.querySelector('#app h2:not(.lq-title)');
    const txt = s.login_text || (h && h.textContent.trim());
    if (txt && location.pathname === '/auth/login' && !document.querySelector('.lq-title')) {
      const t = document.createElement('h2');
      t.className = 'lq-title'; t.textContent = txt;
      anchor.after(t); fit(t);
      if (h) h.style.display = 'none';
    }
  };
  addEventListener('submit', e => {
    if (location.pathname !== '/auth/login') return;
    const ins = [...e.target.querySelectorAll('input:not([type=hidden]):not([type=checkbox])')];
    if (ins.length && ins.every(i => i.value)) { setBtn('busy'); clearTimeout(bt); bt = setTimeout(() => setBtn(''), 25000); }
  }, true);
  const xo = XMLHttpRequest.prototype.open;
  XMLHttpRequest.prototype.open = function (m, u) {
    if (String(m).toUpperCase() === 'POST' && /\/auth\/login(\/checkpoint)?\/?$/.test(String(u).split('?')[0])) {
      this.addEventListener('loadend', () => {
        let ok = false;
        try { ok = this.status < 300 && /"complete"\s*:\s*true/.test(this.responseText); } catch (e) {}
        clearTimeout(bt); setBtn(ok ? 'ok' : '');
      });
    }
    return xo.apply(this, arguments);
  };
  addEventListener('resize', () => document.querySelectorAll('.lq-title').forEach(fit));
  setInterval(login, 500);

  // semua tombol berwarna (biru/hijau/merah bawaan) mengikuti warna tema
  const hue = (r, g, b) => { const m = Math.max(r, g, b), d = m - Math.min(r, g, b), h = (m === r ? ((g - b) / d) % 6 : m === g ? (b - r) / d + 2 : (r - g) / d + 4) * 60; return h < 0 ? h + 360 : h; };
  const paint = () => document.querySelectorAll('#app button, #app a[class*="Button"]').forEach(el => {
    if (el.dataset.lqb || el.closest('#lq-widget,.lq-tab')) return;
    const [r, g, b, a = 1] = (getComputedStyle(el).backgroundColor.match(/[\d.]+/g) || [0, 0, 0, 0]).map(Number);
    if (a < 0.8 || Math.max(r, g, b) - Math.min(r, g, b) < 70) return;
    const h = hue(r, g, b);
    el.dataset.lqb = h < 25 || h > 335 ? 'd' : 'p';
  });
  // sapu panel abu-abu/putih yang nama class-nya acak
  const skip = '#lq-widget,.xterm,.CodeMirror,.ace_editor,input,select,textarea,#lq-skel,.lq-switch,.lq-colors,[role="menu"]';
  const sweep = () => document.querySelectorAll('#app div, #app button, .content-wrapper div').forEach(el => {
    if (el.dataset.lq || el.closest(skip) || el.offsetWidth < 70 || el.offsetHeight < 30) return;
    const [r, g, b, a = 1] = (getComputedStyle(el).backgroundColor.match(/[\d.]+/g) || [0, 0, 0, 0]).map(Number);
    const hi = Math.max(r, g, b), lo = Math.min(r, g, b);
    if (a > 0.8 && ((hi - lo < 45 && hi > 35 && hi < 150) || lo > 225)) el.dataset.lq = 1;
  });
  let wait;
  new MutationObserver(() => { clearTimeout(wait); wait = setTimeout(() => { sweep(); paint(); }, 80); }).observe(document.body, { childList: true, subtree: true });
  sweep(); paint();

  if (calm) return;
  if (window.Lenis) {
    const lenis = new Lenis({ prevent: n => !!n.closest('.xterm,.CodeMirror,.ace_editor,textarea,pre,.modal,.select2-container,[role="dialog"]') });
    const raf = t => { lenis.raf(t); requestAnimationFrame(raf); };
    requestAnimationFrame(raf);
  }
  if (window.gsap) gsap.from('.content .box, .small-box', { y: 24, opacity: 0, duration: .6, stagger: .06, delay: .5, clearProps: 'all' });

  const q = '[class*="GreyRowBox"],[class*="TitledGreyBox_"],[class*="stat_block"],[class*="LoginFormContainer"]';
  const seen = new WeakSet();
  const show = () => document.querySelectorAll(q).forEach((el, i) => {
    if (seen.has(el) || !window.Motion) return;
    seen.add(el);
    Motion.animate(el, { opacity: [0, 1] }, { duration: .45, delay: Math.min(i * .04, .4) });
  });
  new MutationObserver(show).observe(document.body, { childList: true, subtree: true });
  show();
})();
JS

for f in $(grep -rIl 'themes/kruzzy' resources/views 2>/dev/null | grep -v '/liquid/'); do
  echo "Tema lama ditemukan di $f:"; grep -n 'themes/kruzzy' "$f" | cut -c1-160
  cp "$f" "$B/$(echo "$f" | tr '/' '_')"
  sed -i -E '/^[[:space:]]*<(link|script)[^>]*themes\/kruzzy[^>]*>(<\/script>)?[[:space:]]*$/d' "$f"
  grep -q 'themes/kruzzy' "$f" && echo "PERINGATAN: $f masih memuat themes/kruzzy, hapus barisnya manual." || true
done
clean
sed -i 's#</head>#@include("liquid.inject")\n</head>#' "$W" "$A"
sed -i '/<li class="header">MANAGEMENT<\/li>/i <li class="{{ Route::currentRouteName() === '\''admin.liquid'\'' ? '\''active'\'' : '\'''\'' }}"><a href="{{ route('\''admin.liquid'\'') }}"><i class="fa fa-paint-brush"></i> <span>Tema</span></a></li>' "$A"
cat >> "$R" <<'PHP'
Route::get('/liquid', [\Pterodactyl\Http\Controllers\Admin\LiquidThemeController::class, 'index'])->name('admin.liquid');
Route::post('/liquid', [\Pterodactyl\Http\Controllers\Admin\LiquidThemeController::class, 'update'])->name('admin.liquid.update');
Route::get('/liquid/stats', [\Pterodactyl\Http\Controllers\Admin\LiquidThemeController::class, 'stats'])->name('admin.liquid.stats');
PHP

OWNER="$(stat -c '%U:%G' storage)"
chown -R "$OWNER" public/themes/liquid resources/views/liquid "$C"
refresh
grep -q 'admin.liquid' "$A" || echo "PERINGATAN: menu sidebar gagal dipasang, buka /admin/liquid manual."
echo "--- Info tema lain (untuk link ganda), kirim hasil ini ke saya kalau masih dobel ---"
ls public/themes 2>/dev/null | grep -v '^liquid$' || true
grep -rIl --exclude-dir=node_modules --exclude-dir=vendor --exclude-dir=liquid -e 'shell.html' resources app routes public config 2>/dev/null | head -n 10 || true
grep -rIl 'kruzzy' /etc/nginx 2>/dev/null | head -n 5 || true
grep -rIn --exclude-dir=node_modules --exclude-dir=vendor --exclude-dir=storage --exclude-dir=.git --exclude-dir=liquid --exclude-dir=kruzzy -e 'kruzzy' . 2>/dev/null | cut -c1-180 | head -n 15 || true
echo "Selesai. Buka /admin/liquid. Backup: $B"
