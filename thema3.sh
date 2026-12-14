#!/usr/bin/env bash
# Tema KruzzyX untuk Pterodactyl Panel 1.11 / 1.12
# Pakai:  bash thema.sh            (pasang / perbarui)
#         bash thema.sh uninstall  (lepas)
set -euo pipefail
P="${PANEL:-/var/www/pterodactyl}"
WR="$P/resources/views/templates/wrapper.blade.php"
AD="$P/resources/views/layouts/admin.blade.php"
RT="$P/routes/admin.php"
die(){ echo "GAGAL: $*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || die "jalankan sebagai root"
[ -f "$P/artisan" ] && [ -f "$WR" ] && [ -f "$AD" ] && [ -f "$RT" ] || die "panel tidak ditemukan di $P"
refresh(){ cd "$P"; php artisan view:clear; php artisan route:clear; php artisan config:clear; php artisan cache:clear; }

if [ "${1:-}" = uninstall ]; then
  sed -i '/KX-START/,/KX-END/d' "$WR" "$AD" "$RT"
  rm -rf "$P/public/kx" "$P/resources/views/partials/kx.blade.php" "$P/resources/views/admin/kx.blade.php" "$P/app/Http/Controllers/Admin/KxThemeController.php"
  refresh; echo "Tema KruzzyX dilepas."; exit 0
fi

ask(){ local v=""; read -rp "$1 (Enter = kosong): " v || true; v="${v#@}"; printf '%s' "$v" | tr -cd 'A-Za-z0-9_'; }
echo "== Username Telegram untuk footer =="
TG_INSTALL=$(ask "Install panel/tema")
TG_DEV=$(ask "Hubungi dev")
TG_CHANNEL=$(ask "Channel info")

command -v ffmpeg >/dev/null || { apt-get update -y && apt-get install -y ffmpeg; }
command -v curl >/dev/null || apt-get install -y curl

BK="/root/kx-backup-$(date +%s)"; mkdir -p "$BK"; cp "$WR" "$AD" "$RT" "$BK/"
mkdir -p "$P/public/kx/uploads" "$P/public/kx/vendor" "$P/resources/views/partials" "$P/storage/app"

for f in "gsap@3.12.5/dist/gsap.min.js gsap.js" "motion@11.11.17/dist/motion.js motion.js" "lenis@1.1.14/dist/lenis.min.js lenis.js"; do
  set -- $f
  curl -fsSL "https://cdn.jsdelivr.net/npm/$1" -o "$P/public/kx/vendor/$2" || echo "Peringatan: $2 gagal diunduh, animasinya dilewati."
done

# ---------------------------------------------------------------- CSS
cat > "$P/public/kx/kx.css" <<'CSS'
@import url('https://fonts.googleapis.com/css2?family=Bricolage+Grotesque:opsz,wght@12..96,400;12..96,600;12..96,800&display=swap');
:root{--bg:#eef0e6;--card:#fbfcf6;--soft:#e3e8d8;--ink:#17201b;--a:#1f5eff;--b:#ffc83d;--on:#fff;--line:2px solid var(--ink);--sh:4px 4px 0 var(--ink);--r:14px}
html[data-kx=daun]{--a:#146c43;--b:#c8e86b}
html[data-kx=senja]{--bg:#fff0e8;--card:#fffaf6;--soft:#fbe0d2;--a:#c4361b;--b:#ffb347}
html[data-kx=anggur]{--bg:#f3edf8;--card:#fdfaff;--soft:#e8dcf2;--a:#6b2d8f;--b:#ff8fb1}
html[data-kx=toska]{--bg:#e6f4f2;--card:#f8fffd;--soft:#d3ebe7;--a:#00696f;--b:#ffd166}
html[data-kx=malam]{--bg:#11161f;--card:#1a2230;--soft:#222c3d;--ink:#e9eef7;--a:#3d6fe0;--b:#e0a92e}

html body,html body.bg-neutral-800,.skin-blue .wrapper,.content-wrapper,.main-sidebar,.main-footer{background:var(--bg)!important;color:var(--ink)!important;font-family:'Bricolage Grotesque',system-ui,sans-serif!important}
#kx-bg{position:fixed;inset:0;z-index:-2;width:100%;height:100%;object-fit:cover}
#kx-veil{position:fixed;inset:0;z-index:-1;background:var(--bg);opacity:var(--veil,.75)}
html.kx-media body,html.kx-media .wrapper,html.kx-media .content-wrapper{background:transparent!important}
body::after{content:"";position:fixed;inset:0;pointer-events:none;z-index:99999;opacity:.09;mix-blend-mode:multiply;background:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='160' height='160'%3E%3Cfilter id='n'%3E%3CfeTurbulence baseFrequency='.85' numOctaves='3' stitchTiles='stitch'/%3E%3C/filter%3E%3Crect width='100%25' height='100%25' filter='url(%23n)'/%3E%3C/svg%3E")}

/* Panel klien: teks, kartu, form */
#app :is(p,span,h1,h2,h3,h4,h5,h6,label,div,a,td,th,li,small,strong,code,svg):not(.xterm *):not(.CodeMirror *):not(button *){color:var(--ink)!important}
#app .kx-s,#app [class*="GreyRowBox"],#app [class*="TitledGreyBox"],#app [class*="ContentBox"],#app [class*="LoginFormContainer"] form>div{background:var(--card)!important;border:var(--line)!important;border-radius:var(--r)!important;box-shadow:var(--sh)}
#app .kx-s .kx-s{box-shadow:none;background:var(--soft)!important}
#app [class*="NavigationBar"]{background:var(--card)!important;border-bottom:var(--line)}
#app [class*="SubNavigation"]{background:var(--soft)!important;border-bottom:var(--line)}
#app [class*="SubNavigation"] a.active{background:var(--a)!important;color:var(--on)!important;border-radius:99px;box-shadow:none}
#app [class*="LoginFormContainer"] h2{font-size:2rem;font-weight:800}
#app [class*="LoginFormContainer"] form>div{padding:28px!important}

input:not([type=checkbox]):not([type=radio]):not([type=range]),textarea,select,.form-control,.input-group-addon,.select2-selection,.select2-search__field{background:var(--card)!important;color:var(--ink)!important;border:var(--line)!important;border-radius:10px!important;min-height:40px}
input:focus,textarea:focus,select:focus,button:focus-visible,a:focus-visible{outline:3px solid var(--a)!important;outline-offset:2px}
button:not(.close):not(.navbar-toggle),.btn,input[type=submit],input[type=file]::file-selector-button{background:var(--b)!important;color:#17201b!important;border:2px solid #17201b!important;border-radius:10px!important;box-shadow:3px 3px 0 #17201b!important;font-weight:600!important;transition:transform .12s,box-shadow .12s}
button *,.btn *{color:inherit!important}
button[type=submit],.btn-primary,.btn-success{background:var(--a)!important;color:#fff!important}
.btn-danger,button[color=red]{background:#d92d20!important;color:#fff!important}
button:active,.btn:active{transform:translate(3px,3px);box-shadow:none!important}
button:disabled,.btn.disabled{opacity:.5}
input[type=file]{padding:8px;width:100%}
input[type=file]::file-selector-button{padding:8px 14px;margin-right:10px;cursor:pointer}
input[type=range],input[type=checkbox]{accent-color:var(--a)}

.xterm,.xterm-viewport,[class*="Console"] .xterm-screen{background:#10151c!important}
#app [class*="terminal"],#terminal{background:#10151c!important;border-radius:var(--r)}
.CodeMirror,.CodeMirror-gutters{background:#151b24!important}
.CodeMirror pre,.CodeMirror-line{color:#e6edf3}

/* Daftar server: bento */
#app div:has(>a[href^="/server/"]+a[href^="/server/"]){display:grid!important;grid-template-columns:repeat(auto-fit,minmax(min(100%,320px),1fr));gap:16px}
#app div:has(>a[href^="/server/"]+a[href^="/server/"])>a{margin:0!important}
#app a[href^="/server/"]:first-child:nth-last-child(n+3){grid-column:1/-1}

/* Admin: semua permukaan, supaya tidak ada yang putih */
.main-header .logo,.main-header .navbar{background:var(--a)!important;color:#fff!important}
.main-header a,.main-header .logo *{color:#fff!important}
.sidebar-menu>li.header{background:transparent!important;color:var(--ink)!important;opacity:.6}
.sidebar-menu>li>a{color:var(--ink)!important;background:transparent!important;border:0!important;margin:3px 8px;border-radius:10px}
.sidebar-menu>li.active>a,.sidebar-menu>li>a:hover{background:var(--a)!important;color:#fff!important}
.box,.nav-tabs-custom,.modal-content,.info-box,.small-box,.panel,.well,.callout,.alert,.dropdown-menu,.select2-dropdown,.sweet-alert{background:var(--card)!important;color:var(--ink)!important;border:var(--line)!important;border-radius:var(--r)!important;box-shadow:var(--sh)!important}
.box-header,.box-body,.box-footer,.modal-header,.modal-body,.modal-footer,.panel-heading,.panel-body,.tab-content,.nav-tabs-custom>.nav-tabs li a,.nav-tabs-custom>.nav-tabs li.active a{background:transparent!important;color:var(--ink)!important;border-color:var(--soft)!important}
.nav-tabs-custom>.nav-tabs li.active a{background:var(--soft)!important}
.table,.table tr,.table td,.table th,.table-hover>tbody>tr:hover{background:transparent!important;color:var(--ink)!important;border-color:var(--soft)!important}
.table-hover>tbody>tr:hover{background:var(--soft)!important}
.content-header h1,.content-header small,.box-title,.breadcrumb a,.breadcrumb li,label,h4,.sweet-alert h2,.dropdown-menu>li>a{color:var(--ink)!important}
.breadcrumb,.pagination>li>a,.pagination>li>span,.list-group-item,code,pre,.select2-results__option,.select2-selection__choice{background:var(--soft)!important;color:var(--ink)!important;border-color:var(--ink)!important}
.pagination>.active>span,.select2-results__option--highlighted{background:var(--a)!important;color:#fff!important}
.select2-selection__rendered{color:var(--ink)!important}
.text-muted,.help-block{color:var(--ink)!important;opacity:.7}
.ace_editor,.ace_gutter{background:#151b24!important;color:#e6edf3!important}

/* Tambahan tema */
#kx-skel{position:fixed;inset:0;z-index:99990;background:var(--bg);display:grid;grid-template-columns:2fr 1fr;grid-auto-rows:110px;gap:14px;align-content:start;padding:80px 16px}
#kx-skel i{border-radius:var(--r);background:linear-gradient(100deg,var(--soft) 30%,var(--card) 50%,var(--soft) 70%) 0/300% 100%;animation:kx 1.1s linear infinite}
#kx-skel i:first-child{grid-row:span 2}#kx-skel i:nth-child(4){grid-column:1/-1}
@keyframes kx{to{background-position:-150% 0}}
#kx-foot{display:flex;flex-wrap:wrap;gap:10px;justify-content:center;padding:20px 12px 90px}
#kx-foot a{background:var(--card);color:var(--ink);border:var(--line);box-shadow:var(--sh);border-radius:99px;padding:8px 14px}
#kx-snd{position:fixed;right:14px;bottom:14px;z-index:99991;padding:10px 14px}
@media(prefers-reduced-motion:reduce){*{animation:none!important;transition:none!important}}
CSS

# ---------------------------------------------------------------- JS
cat > "$P/public/kx/kx.js" <<'JS'
(()=>{
const c=window.KX||{},d=document,h=d.documentElement,b=d.body;
const el=(t,p={})=>Object.assign(d.createElement(t),p);
const calm=matchMedia('(prefers-reduced-motion: reduce)').matches;
if(c.bg){
  h.classList.add('kx-media');h.style.setProperty('--veil',c.veil/100);
  const v=c.bg.endsWith('.mp4');
  const m=el(v?'video':'img',{id:'kx-bg',src:c.bg,alt:''});
  if(v){m.muted=m.autoplay=m.loop=m.playsInline=true;}
  b.prepend(m,el('div',{id:'kx-veil'}));
}
const sk=el('div',{id:'kx-skel',innerHTML:'<i></i>'.repeat(4)});b.append(sk);
const done=()=>sk.remove();addEventListener('load',()=>setTimeout(done,250));setTimeout(done,3000);

const foot=el('div',{id:'kx-foot'});
[['Install panel/tema',c.tg_install],['Hubungi dev',c.tg_dev],['Channel info',c.tg_channel]].forEach(([l,u])=>{
  if(u)foot.append(el('a',{href:'https://t.me/'+encodeURIComponent(u),target:'_blank',rel:'noopener',textContent:l+': @'+u}));
});
(d.querySelector('.content-wrapper')||b).append(foot);

if(c.music){
  const a=el('audio',{src:c.music,loop:true});a.volume=c.volume/100;
  const bt=el('button',{id:'kx-snd',type:'button'});let off=sessionStorage.kxOff==='1';
  const label=()=>bt.textContent=a.paused?'Putar musik':'Jeda musik';
  const play=()=>a.play().catch(()=>{});
  a.addEventListener('loadedmetadata',()=>a.currentTime=+sessionStorage.kxT||0,{once:true});
  a.onplay=a.onpause=label;
  bt.onclick=e=>{e.stopPropagation();off=!a.paused;sessionStorage.kxOff=off?1:0;off?a.pause():play();};
  addEventListener('pagehide',()=>sessionStorage.kxT=a.currentTime);
  if(c.autoplay&&!off){play();addEventListener('pointerdown',e=>{if(e.target!==bt&&!off)play();},{once:true});}
  label();b.append(a,bt);
}

// Tandai semua kotak gelap bawaan React, apa pun nama class-nya
const app=d.getElementById('app');
if(app){
  let q=0;
  const paint=()=>{q=0;app.querySelectorAll('div:not(.kx-s),ul,table,nav').forEach(n=>{
    if(n.closest('.xterm,.CodeMirror,#terminal'))return;
    const m=getComputedStyle(n).backgroundColor.match(/[\d.]+/g);if(!m)return;
    const [r,g,bl,al=1]=m.map(Number);
    if(al>.4&&r<130&&g<145&&bl<160&&bl>=r&&bl-r<60&&n.offsetHeight>30&&n.offsetWidth<innerWidth*.98)n.classList.add('kx-s');
  });
  if(window.gsap&&!calm){const f=[...app.querySelectorAll('.kx-s:not([data-in])')].slice(0,14);f.forEach(n=>n.dataset.in=1);
    if(f.length)gsap.from(f,{y:14,opacity:0,duration:.4,stagger:.04,ease:'power2.out',clearProps:'all'});}
  };
  new MutationObserver(()=>{if(!q)q=setTimeout(paint,80);}).observe(app,{childList:true,subtree:true});paint();
}else if(window.gsap&&!calm){
  gsap.from('.content .box,.content .small-box,.content .info-box',{y:16,opacity:0,duration:.45,stagger:.05,clearProps:'all'});
}
if(!calm){
  if(window.Motion){
    const sel='button,.btn';
    d.addEventListener('pointerover',e=>{const n=e.target.closest(sel);if(n&&!n.contains(e.relatedTarget))Motion.animate(n,{scale:1.03},{duration:.15});});
    d.addEventListener('pointerout',e=>{const n=e.target.closest(sel);if(n&&!n.contains(e.relatedTarget))Motion.animate(n,{scale:1},{duration:.15});});
  }
  if(window.Lenis){
    const l=new Lenis({prevent:n=>!!n.closest?.('.xterm,.CodeMirror,.ace_editor,.modal,textarea,.main-sidebar,.table-responsive,[role=dialog]')});
    const raf=t=>{l.raf(t);requestAnimationFrame(raf);};requestAnimationFrame(raf);
  }
}
})();
JS

# ---------------------------------------------------------------- Blade partial
cat > "$P/resources/views/partials/kx.blade.php" <<'BLADE'
@php
    $kx = json_decode(@file_get_contents(storage_path('app/kx.json')) ?: '[]', true) ?: [];
    $kx += ['color'=>'laut','veil'=>75,'volume'=>60,'autoplay'=>true,'bg'=>'','music'=>'','tg_install'=>'','tg_dev'=>'','tg_channel'=>''];
@endphp
<link rel="stylesheet" href="/kx/kx.css?v={{ @filemtime(public_path('kx/kx.css')) }}">
<script>window.KX={!! json_encode($kx, JSON_HEX_TAG|JSON_HEX_AMP) !!};document.documentElement.dataset.kx=window.KX.color;</script>
<script src="/kx/vendor/gsap.js"></script>
<script src="/kx/vendor/motion.js"></script>
<script src="/kx/vendor/lenis.js"></script>
<script src="/kx/kx.js?v={{ @filemtime(public_path('kx/kx.js')) }}"></script>
BLADE

# ---------------------------------------------------------------- Controller
cat > "$P/app/Http/Controllers/Admin/KxThemeController.php" <<'PHP'
<?php

namespace Pterodactyl\Http\Controllers\Admin;

use Illuminate\Http\Request;
use Symfony\Component\Process\Process;
use Pterodactyl\Http\Controllers\Controller;

class KxThemeController extends Controller
{
    private function load(): array
    {
        $d = json_decode(@file_get_contents(storage_path('app/kx.json')) ?: '[]', true) ?: [];
        return $d + ['color'=>'laut','veil'=>75,'volume'=>60,'autoplay'=>true,'lock'=>true,'bg'=>'','music'=>'','tg_install'=>'','tg_dev'=>'','tg_channel'=>''];
    }

    public function index(Request $r)
    {
        $s = $this->load();
        return view('admin.kx', ['s' => $s, 'can' => !$s['lock'] || $r->user()->id === 1, 'owner' => $r->user()->id === 1]);
    }

    public function save(Request $r)
    {
        $s = $this->load();
        abort_if($s['lock'] && $r->user()->id !== 1, 403, 'Hanya admin ID 1 yang boleh mengubah tema.');
        $v = $r->validate([
            'color' => 'required|in:laut,daun,senja,anggur,toska,malam',
            'veil' => 'required|integer|between:0,100',
            'volume' => 'required|integer|between:0,100',
            'tg_install' => ['nullable','regex:/^@?\w{1,32}$/'],
            'tg_dev' => ['nullable','regex:/^@?\w{1,32}$/'],
            'tg_channel' => ['nullable','regex:/^@?\w{1,32}$/'],
            'bg' => 'nullable|file|max:92160',
            'music' => 'nullable|file|max:30720',
        ]);
        foreach (['color','veil','volume'] as $k) $s[$k] = $v[$k];
        foreach (['tg_install','tg_dev','tg_channel'] as $k) $s[$k] = ltrim((string) ($v[$k] ?? ''), '@');
        $s['autoplay'] = $r->boolean('autoplay');
        if ($r->user()->id === 1) $s['lock'] = $r->boolean('lock');

        set_time_limit(0);
        if ($f = $r->file('bg')) {
            $e = strtolower($f->getClientOriginalExtension());
            if (in_array($e, ['mp4','webm','mov','mkv'])) {
                $new = $this->ffmpeg($f->getRealPath(), 'mp4', ['-an','-vf','scale=min(1280\,iw):-2','-c:v','libx264','-preset','veryfast','-crf','28','-pix_fmt','yuv420p','-movflags','+faststart']);
            } else {
                abort_unless(in_array($e, ['jpg','jpeg','png','webp','gif','avif']) && str_starts_with((string) $f->getMimeType(), 'image/'), 422, 'Format latar tidak didukung.');
                $new = '/kx/uploads/' . bin2hex(random_bytes(8)) . '.' . $e;
                $f->move(public_path('kx/uploads'), basename($new));
            }
            $this->drop($s['bg']);
            $s['bg'] = $new;
        }
        if ($f = $r->file('music')) {
            abort_unless(in_array(strtolower($f->getClientOriginalExtension()), ['mp3','wav','ogg','m4a','aac','flac','opus']), 422, 'Format audio tidak didukung.');
            $new = $this->ffmpeg($f->getRealPath(), 'mp3', ['-vn','-c:a','libmp3lame','-b:a','128k']);
            $this->drop($s['music']);
            $s['music'] = $new;
        }
        foreach (['bg','music'] as $k) {
            if ($r->boolean("del_$k")) { $this->drop($s[$k]); $s[$k] = ''; }
        }
        file_put_contents(storage_path('app/kx.json'), json_encode($s), LOCK_EX);
        return redirect()->route('admin.kx')->with('kx', 'Tema tersimpan.');
    }

    private function ffmpeg(string $in, string $ext, array $opt): string
    {
        $url = '/kx/uploads/' . bin2hex(random_bytes(8)) . ".$ext";
        $p = new Process(array_merge(['ffmpeg','-y','-protocol_whitelist','file','-i',$in], $opt, [public_path(ltrim($url, '/'))]));
        $p->setTimeout(280);
        $p->run();
        abort_unless($p->isSuccessful(), 422, 'ffmpeg gagal memproses file.');
        return $url;
    }

    private function drop(string $url): void
    {
        if ($url !== '') @unlink(public_path('kx/uploads/' . basename($url)));
    }
}
PHP

# ---------------------------------------------------------------- Halaman admin
cat > "$P/resources/views/admin/kx.blade.php" <<'BLADE'
@extends('layouts.admin')

@section('title') Tema KruzzyX @endsection

@section('content-header')
    <h1>Tema KruzzyX <small>Latar, warna, musik, dan footer.</small></h1>
@endsection

@section('content')
<style>.kxg{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,300px),1fr));gap:18px}.kxg .box{margin:0}.kxw{grid-column:1/-1}.kxc label{display:inline-block;margin:0 14px 10px 0}</style>
@if(session('kx')) <div class="alert">{{ session('kx') }}</div> @endif
@if($errors->any()) <div class="alert">{{ $errors->first() }}</div> @endif
@unless($can) <div class="alert">Tema dikunci. Hanya admin ID 1 yang boleh mengubah.</div> @endunless
<form method="POST" action="{{ route('admin.kx.save') }}" enctype="multipart/form-data">
@csrf
<fieldset @unless($can) disabled @endunless>
<div class="kxg">
    <div class="box kxw"><div class="box-header"><h3 class="box-title">Warna</h3></div><div class="box-body kxc">
        @foreach(['laut'=>'#1f5eff','daun'=>'#146c43','senja'=>'#c4361b','anggur'=>'#6b2d8f','toska'=>'#00696f','malam'=>'#11161f'] as $n=>$hex)
            <label><input type="radio" name="color" value="{{ $n }}" @if($s['color']===$n) checked @endif>
            <span style="display:inline-block;width:22px;height:22px;border-radius:6px;background:{{ $hex }};vertical-align:middle"></span> {{ ucfirst($n) }}</label>
        @endforeach
    </div></div>
    <div class="box"><div class="box-header"><h3 class="box-title">Latar belakang</h3></div><div class="box-body">
        <input type="file" name="bg" accept=".jpg,.jpeg,.png,.webp,.gif,.avif,.mp4,.webm,.mov,.mkv">
        <p class="help-block">Gambar atau video, maksimal 90 MB. Suara video dibuang otomatis.</p>
        <label>Ketebalan lapisan</label><input type="range" name="veil" min="0" max="100" value="{{ $s['veil'] }}" style="width:100%">
        @if($s['bg']) <label><input type="checkbox" name="del_bg" value="1"> Hapus latar</label> @endif
    </div></div>
    <div class="box"><div class="box-header"><h3 class="box-title">Musik</h3></div><div class="box-body">
        <input type="file" name="music" accept=".mp3,.wav,.ogg,.m4a,.aac,.flac,.opus">
        <p class="help-block">Maksimal 30 MB, diubah ke mp3 oleh ffmpeg.</p>
        <label>Volume</label><input type="range" name="volume" min="0" max="100" value="{{ $s['volume'] }}" style="width:100%">
        <label><input type="checkbox" name="autoplay" value="1" @if($s['autoplay']) checked @endif> Putar otomatis</label>
        @if($s['music']) <br><label><input type="checkbox" name="del_music" value="1"> Hapus musik</label> @endif
    </div></div>
    <div class="box"><div class="box-header"><h3 class="box-title">Telegram di footer</h3></div><div class="box-body">
        @foreach(['tg_install'=>'Install panel/tema','tg_dev'=>'Hubungi dev','tg_channel'=>'Channel info'] as $k=>$l)
            <label>{{ $l }}</label><input class="form-control" name="{{ $k }}" value="{{ $s[$k] }}" placeholder="tanpa @">
        @endforeach
    </div></div>
    <div class="box"><div class="box-header"><h3 class="box-title">Akses</h3></div><div class="box-body">
        <label><input type="checkbox" role="switch" name="lock" value="1" @if($s['lock']) checked @endif @unless($owner) disabled @endunless> Hanya admin ID 1 yang boleh edit tema</label>
    </div></div>
</div>
<p style="margin-top:18px"><button type="submit" class="btn btn-primary">Simpan tema</button></p>
</fieldset>
</form>
@endsection
BLADE

# ---------------------------------------------------------------- Pasang
KX_A="$TG_INSTALL" KX_B="$TG_DEV" KX_C="$TG_CHANNEL" KX_F="$P/storage/app/kx.json" php -r '
$f=getenv("KX_F"); $s=json_decode(@file_get_contents($f)?:"[]",true)?:[];
$s["tg_install"]=getenv("KX_A"); $s["tg_dev"]=getenv("KX_B"); $s["tg_channel"]=getenv("KX_C");
file_put_contents($f,json_encode($s));'

KX_WR="$WR" KX_AD="$AD" php -r '
foreach([getenv("KX_WR"),getenv("KX_AD")] as $f){
  $t=file_get_contents($f);
  if(strpos($t,"KX-START")===false){
    $i=strrpos($t,"</body>"); if($i===false){fwrite(STDERR,"</body> tidak ada di $f\n");exit(1);}
    $t=substr_replace($t,"{{-- KX-START --}}\n@include(\"partials.kx\")\n{{-- KX-END --}}\n",$i,0);
  }
  if($f===getenv("KX_AD") && strpos($t,"admin.kx")===false){
    $li="\n{{-- KX-START --}}\n<li class=\"{{ Route::currentRouteName() === \x27admin.kx\x27 ? \x27active\x27 : \x27\x27 }}\"><a href=\"{{ route(\x27admin.kx\x27) }}\"><i class=\"fa fa-paint-brush\"></i> <span>Tema KruzzyX</span></a></li>\n{{-- KX-END --}}";
    $t=preg_replace_callback("~admin\.api\.index.*?</li>~s",fn($m)=>$m[0].$li,$t,1,$n);
    if(!$n) fwrite(STDERR,"Menu tidak bisa disisipkan, buka /admin/kx langsung.\n");
  }
  file_put_contents($f,$t);
}'

grep -q "KX-START" "$RT" || cat >> "$RT" <<'ROUTE'

// KX-START
Route::get('/kx', [\Pterodactyl\Http\Controllers\Admin\KxThemeController::class, 'index'])->name('admin.kx');
Route::post('/kx', [\Pterodactyl\Http\Controllers\Admin\KxThemeController::class, 'save'])->name('admin.kx.save');
// KX-END
ROUTE

chown -R www-data:www-data "$P/public/kx" "$P/storage/app/kx.json"
refresh
echo "Selesai. Buka /admin/kx. Cadangan file asli: $BK"
