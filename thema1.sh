#!/usr/bin/env bash
# Update v3 Liquid Glass. Jalankan SETELAH thema.sh: bash thema-update.sh
set -e
P="${PANEL_DIR:-/var/www/pterodactyl}"
cd "$P"
C=app/Http/Controllers/Admin/LiquidThemeController.php
V=resources/views/liquid
T=public/themes/liquid
[ "$(id -u)" = 0 ] || { echo "Jalankan sebagai root"; exit 1; }
[ -f "$C" ] && [ -f "$T/liquid.js" ] || { echo "Pasang thema.sh dulu"; exit 1; }
B="storage/liquid-backup-v3-$(date +%s)"; mkdir -p "$B"; cp -r "$C" "$V" "$T/liquid.js" routes/admin.php "$B/"

cat > "$C" <<'PHP'
<?php

namespace Pterodactyl\Http\Controllers\Admin;

use Illuminate\Http\Request;
use Pterodactyl\Models\Node;
use Pterodactyl\Models\User;
use Pterodactyl\Models\Server;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Cache;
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

        return array_merge(['enabled' => true, 'color' => 'aurora', 'bg' => null, 'type' => null, 'music' => null, 'lock' => true], $s ?: []);
    }

    private function allowed(Request $r): bool
    {
        return $r->user()->id === 1 || !self::settings()['lock'];
    }

    private function save(array $s, string $msg)
    {
        file_put_contents(storage_path('app/liquid.json'), json_encode($s));

        return redirect()->route('admin.liquid')->with('lq', $msg);
    }

    public function index(Request $r)
    {
        return view('liquid.admin', ['s' => self::settings(), 'colors' => self::COLORS, 'can' => $this->allowed($r), 'owner' => $r->user()->id === 1]);
    }

    public function reset(Request $r)
    {
        abort_unless($this->allowed($r), 403);
        array_map('unlink', glob(public_path('themes/liquid/uploads/*')) ?: []);

        return $this->save(['enabled' => false, 'lock' => self::settings()['lock']], 'Kembali ke tema bawaan.');
    }

    public function update(Request $r)
    {
        abort_unless($this->allowed($r), 403, 'Hanya admin utama yang boleh mengubah tema.');
        $r->validate(['color' => 'required|in:' . implode(',', array_keys(self::COLORS)), 'bg' => 'nullable|file|max:92160', 'music' => 'nullable|file|max:92160']);
        $s = self::settings();
        $s['enabled'] = true;
        $s['color'] = $r->input('color');
        if ($r->user()->id === 1) {
            $s['lock'] = $r->boolean('lock');
        }
        $dir = public_path('themes/liquid/uploads');

        if ($file = $r->file('bg')) {
            $ext = strtolower($file->getClientOriginalExtension());
            $video = in_array($ext, ['mp4', 'webm']);
            abort_unless($video || in_array($ext, ['jpg', 'jpeg', 'png', 'webp', 'gif']), 422, 'Format background tidak didukung.');
            $name = 'bg-' . time() . '.' . $ext;
            if ($video) {
                $this->ffmpeg([$file->getRealPath(), '-an', '-c:v', 'copy', "$dir/$name"]);
            } else {
                abort_unless(str_starts_with($file->getMimeType(), 'image/'), 422, 'File bukan gambar.');
                $file->move($dir, $name);
            }
            $s['bg'] = "/themes/liquid/uploads/$name";
            $s['type'] = $video ? 'video' : 'image';
        }

        // dari mp3 atau video: hanya suaranya yang diambil
        if ($file = $r->file('music')) {
            $name = 'music-' . time() . '.mp3';
            $this->ffmpeg([$file->getRealPath(), '-vn', '-c:a', 'libmp3lame', '-b:a', '128k', "$dir/$name"]);
            $s['music'] = "/themes/liquid/uploads/$name";
        }

        return $this->save($s, 'Tema disimpan.');
    }

    public function stats()
    {
        return response()->json(Cache::remember('liquid.stats', 8, function () {
            $cpu = fn () => array_map('intval', array_slice(preg_split('/\s+/', trim(file('/proc/stat')[0])), 1, 8));
            $a = $cpu();
            usleep(250000);
            $b = $cpu();
            $total = max(1, array_sum($b) - array_sum($a));
            $idle = ($b[3] + $b[4]) - ($a[3] + $a[4]);
            preg_match_all('/^(\w+):\s+(\d+)/m', file_get_contents('/proc/meminfo'), $m);
            $mem = array_combine($m[1], $m[2]);

            $on = $ram = $load = $disk = $down = 0;
            foreach (Node::all() as $node) {
                try {
                    $list = Http::withToken($node->getDecryptedKey())->timeout(4)
                        ->get($node->getConnectionAddress() . '/api/servers')->throw()->json();
                    foreach ($list as $x) {
                        $on += ($x['state'] ?? '') === 'running' ? 1 : 0;
                        $ram += $x['utilization']['memory_bytes'] ?? 0;
                        $load += $x['utilization']['cpu_absolute'] ?? 0;
                        $disk += $x['utilization']['disk_bytes'] ?? 0;
                    }
                } catch (\Throwable $e) {
                    $down++;
                }
            }
            $count = Server::count();

            return [
                'vps' => [
                    'ram' => [($mem['MemTotal'] - $mem['MemAvailable']) * 1024, $mem['MemTotal'] * 1024],
                    'cpu' => round(100 * (1 - $idle / $total), 1),
                    'cores' => max(1, preg_match_all('/^processor/m', file_get_contents('/proc/cpuinfo'))),
                    'disk' => [disk_total_space('/') - disk_free_space('/'), disk_total_space('/')],
                ],
                'server' => [
                    'total' => $count, 'on' => $on, 'off' => max(0, $count - $on),
                    'suspended' => Server::where('status', 'suspended')->count(),
                    'ram' => $ram, 'ramLimit' => Server::sum('memory') * 1048576,
                    'cpu' => round($load, 1), 'disk' => $disk, 'diskLimit' => Server::sum('disk') * 1048576,
                    'nodes' => Node::count(), 'down' => $down, 'users' => User::count(),
                ],
            ];
        }));
    }

    private function ffmpeg(array $args): void
    {
        $p = new Process(array_merge(['ffmpeg', '-y', '-i'], $args));
        $p->setTimeout(240);
        $p->run();
        abort_unless($p->isSuccessful(), 422, 'ffmpeg gagal. Pastikan file video punya suara.');
    }
}
PHP

cat > $V/inject.blade.php <<'BLADE'
@php
    $lq = \Pterodactyl\Http\Controllers\Admin\LiquidThemeController::settings();
    $c = \Pterodactyl\Http\Controllers\Admin\LiquidThemeController::COLORS[$lq['color']];
@endphp
@if($lq['enabled'])
<link rel="stylesheet" href="/themes/liquid/liquid.css?v=3">
<link rel="stylesheet" href="/themes/liquid/liquid3.css?v=3">
<style>:root{--a:{{ $c[0] }};--b:{{ $c[1] }}}</style>
<script>window.LQ={!! json_encode($lq, JSON_HEX_TAG) !!}</script>
<script defer src="https://cdnjs.cloudflare.com/ajax/libs/gsap/3.12.5/gsap.min.js"></script>
<script defer src="https://cdn.jsdelivr.net/npm/motion@11.11.17/dist/motion.js"></script>
<script defer src="https://cdn.jsdelivr.net/npm/lenis@1.1.13/dist/lenis.min.js"></script>
<script defer src="/themes/liquid/liquid.js?v=3"></script>
<script defer src="/themes/liquid/liquid3.js?v=3"></script>
@endif
BLADE

cat > $V/admin.blade.php <<'BLADE'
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
  </div></div>
  <div class="box"><div class="box-header"><h3 class="box-title">Musik</h3></div><div class="box-body">
    <input type="file" name="music" accept="audio/*,video/*,.mp3,.mp4">
    <p class="text-muted">MP3 atau video (hanya suaranya yang diambil). {{ $s['music'] ? 'Musik terpasang.' : 'Belum ada musik.' }}</p>
  </div></div>
  <div class="box lq-wide"><div class="box-body">
    <label class="lq-switch"><input type="checkbox" name="lock" value="1" @checked($s['lock']) @disabled(!$owner)><i></i> Hanya admin 1 yang boleh edit tema</label>
    <button type="submit" class="btn btn-default lq-reset" formaction="{{ route('admin.liquid.reset') }}" onclick="return confirm('Hapus background dan musik, lalu pakai tema bawaan?')">Tema bawaan</button>
    <button type="submit" class="btn btn-primary">Simpan tema</button>
  </div></div>
</fieldset>
</form>
@endsection
BLADE

cat > $T/liquid3.css <<'CSS'
/* Admin seimbang */
.content{max-width:1400px;margin:0 auto}
@media(min-width:768px){
 .content .row{display:flex;flex-wrap:wrap}
 .content .row::before,.content .row::after{display:none}
 .content .row>form:has(>[class*="col-"]){display:contents}
 .content .row>[class*="col-"],.content .row>form>[class*="col-"]{display:flex;flex-direction:column}
 .content .row [class*="col-"]>.box:last-child{flex:1}
}
.content .box{width:100%;border-top-width:1px!important}

/* Tombol, pencarian, baris server */
.btn-info{background:var(--b)!important;border:0!important;color:#fff!important}
.btn-danger{background:#e11d48!important;border:0!important}
.btn-warning{background:#d97706!important;border:0!important}
.btn.lq-reset{background:transparent!important;border:1px solid var(--a)!important;color:var(--t)!important}
#app input[type=text],#app input[type=search]{border:1px solid var(--l)!important;border-radius:14px!important}
#app input:focus,.form-control:focus{border-color:var(--a)!important;box-shadow:0 0 0 3px color-mix(in srgb,var(--a) 30%,transparent)!important}
#app a[href^="/server/"][class*="Row"]{border-left:4px solid var(--a)!important}
#app a[href^="/server/"][class*="Row"]:hover{background:rgba(255,255,255,.16)!important}
#app .bg-blue-500,#app .bg-primary-500{background:linear-gradient(135deg,var(--a),var(--b))!important;color:#0b1020!important}
.sidebar-menu>li.active>a>i,#app h2{color:var(--a)!important}

/* Kotak data live */
#lq-stats{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,340px),1fr));gap:14px;align-items:start;max-width:1200px;width:calc(100% - 24px);margin:14px auto;color:var(--t)}
#lq-stats details{background:var(--g);border:1px solid var(--l);border-radius:18px;backdrop-filter:blur(18px)}
#lq-stats summary{display:list-item;cursor:pointer;padding:15px 18px;font-weight:600}
#lq-stats .in{padding:0 18px 16px}
#lq-stats p{display:flex;justify-content:space-between;gap:10px;margin:10px 0 5px}
#lq-stats .bar{height:9px;border-radius:9px;background:#ffffff1f;overflow:hidden}
#lq-stats .bar i{display:block;height:100%;background:linear-gradient(90deg,var(--a),var(--b));transition:width .5s}
#lq-music{position:fixed;right:16px;bottom:16px;z-index:9997;padding:10px 16px;border-radius:30px;border:1px solid var(--a);background:rgba(14,18,36,.9);color:#fff}
CSS

cat > $T/liquid3.js <<'JS'
(() => {
  const s = window.LQ || {};

  if (s.music) {
    const au = Object.assign(new Audio(s.music), { loop: true, volume: 0.5 });
    const btn = Object.assign(document.createElement('button'), { id: 'lq-music', type: 'button' });
    let on = localStorage.getItem('lqMusic') !== 'off';
    const label = () => btn.textContent = on ? '♫ Musik: on' : '♫ Musik: off';
    const apply = () => on ? au.play().catch(() => {}) : au.pause();
    au.currentTime = +sessionStorage.getItem('lqTime') || 0;
    btn.onclick = () => { on = !on; localStorage.setItem('lqMusic', on ? 'on' : 'off'); label(); apply(); };
    // browser baru mengizinkan suara setelah ada sentuhan
    addEventListener('pointerdown', e => { if (e.target !== btn && au.paused) apply(); }, true);
    addEventListener('pagehide', () => sessionStorage.setItem('lqTime', au.currentTime));
    document.body.appendChild(btn); label(); apply();
  }

  const gb = n => (n / 1073741824).toFixed(1) + ' GB';
  const row = (k, v, pct) => `<p><span>${k}</span><b>${v}</b></p>` +
    (pct === undefined ? '' : `<div class="bar"><i style="width:${Math.min(100, pct || 0)}%"></i></div>`);
  const box = Object.assign(document.createElement('div'), { id: 'lq-stats' });
  box.innerHTML = ['Data VPS', 'Data Server'].map(t => `<details><summary>${t}</summary><div class="in">Memuat...</div></details>`).join('');
  const [vps, srv] = box.querySelectorAll('.in');
  let denied = false, busy = false;

  const load = async () => {
    if (denied || busy || document.hidden || !box.isConnected || !box.querySelector('[open]')) return;
    busy = true;
    try {
      const res = await fetch('/admin/liquid/stats', { headers: { Accept: 'application/json' } });
      if (res.status === 403) { denied = true; box.remove(); return; }
      if (!res.ok) throw new Error(res.status);
      const { vps: v, server: x } = await res.json();
      vps.innerHTML = row('RAM', `${gb(v.ram[0])} / ${gb(v.ram[1])}`, 100 * v.ram[0] / v.ram[1]) +
        row(`Core (${v.cores})`, v.cpu + '%', v.cpu) +
        row('Disk', `${gb(v.disk[0])} / ${gb(v.disk[1])}`, 100 * v.disk[0] / v.disk[1]);
      srv.innerHTML = row('Total server', x.total) + row('Online', x.on) + row('Offline', x.off) + row('Suspended', x.suspended) +
        row('RAM terpakai', gb(x.ram) + (x.ramLimit ? ' / ' + gb(x.ramLimit) : ''), x.ramLimit ? 100 * x.ram / x.ramLimit : 0) +
        row('CPU semua server', x.cpu + '%') +
        row('Disk terpakai', gb(x.disk) + (x.diskLimit ? ' / ' + gb(x.diskLimit) : ''), x.diskLimit ? 100 * x.disk / x.diskLimit : 0) +
        row('Node', x.nodes) + row('Node tidak terhubung', x.down) + row('User', x.users);
    } catch (e) {
      vps.textContent = srv.textContent = 'Gagal memuat data, dicoba lagi...';
    } finally { busy = false; }
  };
  box.addEventListener('toggle', load, true);
  setInterval(load, 5000);

  const place = () => {
    const path = location.pathname.replace(/\/$/, '');
    if (denied || (path !== '' && path !== '/admin')) return box.remove();
    if (box.isConnected) return;
    if (path === '/admin') document.querySelector('.content')?.prepend(box);
    else document.querySelector('#logo')?.parentElement.parentElement.after(box);
  };
  new MutationObserver(place).observe(document.body, { childList: true, subtree: true });
  place();
})();
JS

# buang pemutar musik lama
sed -i '/^  if (s\.music) {$/,/^  }$/d' $T/liquid.js

sed -i '/LiquidThemeController/d' routes/admin.php
cat >> routes/admin.php <<'PHP'
Route::get('/liquid', [\Pterodactyl\Http\Controllers\Admin\LiquidThemeController::class, 'index'])->name('admin.liquid');
Route::post('/liquid', [\Pterodactyl\Http\Controllers\Admin\LiquidThemeController::class, 'update'])->name('admin.liquid.update');
Route::post('/liquid/reset', [\Pterodactyl\Http\Controllers\Admin\LiquidThemeController::class, 'reset'])->name('admin.liquid.reset');
Route::get('/liquid/stats', [\Pterodactyl\Http\Controllers\Admin\LiquidThemeController::class, 'stats'])->name('admin.liquid.stats');
PHP

chown -R "$(stat -c '%U:%G' storage)" $T $V "$C"
php artisan view:clear; php artisan route:clear; php artisan cache:clear
echo "Update selesai. Tekan Ctrl+F5 di browser. Backup: $B"
