#!/usr/bin/env bash
# Pterodactyl Kruzzy: Cyber (panel 1.11.x)
# Pasang : sudo bash kruzzy-thema.sh [--vps]
# Hapus  : sudo bash kruzzy-thema.sh --uninstall
# --vps menampilkan RAM/CPU/disk host. Angkanya bisa dibaca publik.
set -euo pipefail
P="${PTERO_DIR:-/var/www/pterodactyl}"
[ "$(id -u)" = 0 ] || { echo "Jalankan sebagai root."; exit 1; }
[ -f "$P/public/index.php" ] || { echo "Panel tidak ada di $P (atur PTERO_DIR)."; exit 1; }

if [ "${1:-}" = "--uninstall" ]; then
  rm -f "$P/public/thema.html" "$P/public/kruzzy-host.json" /etc/cron.d/kruzzy-host /usr/local/bin/kruzzy-host.sh
  echo "Tema dihapus."; exit 0
fi
[ -f "$P/public/thema.html" ] && cp "$P/public/thema.html" "/root/thema.html.bak.$(date +%s)"

cat > "$P/public/thema.html" <<'KRUZZY_HTML'
<!DOCTYPE html>
<html lang="id">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Pterodactyl Kruzzy: Cyber</title>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Orbitron:wght@800&family=Rajdhani:wght@500;700&display=swap">
<style>
:root{--bg:#06070c;--pn:#0c0f19;--tx:#e6f4ff;--mu:#7f93b8;--red:#ff2b3d;--bl:#2d6bff;--cy:#19f0ff;--ln:#1c2640;color-scheme:dark}
*{box-sizing:border-box;margin:0;padding:0}
body{background:radial-gradient(ellipse at 50% 0,#1a1030,transparent 55%),var(--bg);min-height:100vh;color:var(--tx);font:500 16px Rajdhani,system-ui,sans-serif}
main{max-width:640px;margin:auto;padding:18px 14px 60px}
h1,h2{font-family:Orbitron,sans-serif;letter-spacing:2px;overflow-wrap:anywhere}
h1{font-size:22px;margin:8px 0 16px;text-shadow:-2px 0 var(--red),2px 0 var(--cy)}
h2{font-size:14px;color:var(--cy);margin:18px 0 10px}
.card{background:var(--pn);border:1px solid var(--ln);border-left:3px solid var(--bl);padding:12px;margin-bottom:8px;overflow-wrap:anywhere}
.card small{display:block;color:var(--mu)}
.bar{display:flex;flex-wrap:wrap;gap:6px;margin:8px 0}
button,.btn{font:700 14px Rajdhani,sans-serif;color:#fff;background:#13203f;border:0;padding:10px 14px;cursor:pointer;text-decoration:none;clip-path:polygon(8px 0,100% 0,calc(100% - 8px) 100%,0 100%)}
button.red{background:#8b0a1a}button.on{background:var(--bl)}
input,textarea{width:100%;font:inherit;color:#fff;background:#080b14;border:1px solid var(--ln);padding:11px;margin-bottom:8px}
textarea{min-height:300px;font:13px monospace}
:focus-visible{outline:2px solid var(--cy)}
.term{height:340px;overflow:auto;background:#000;padding:10px;font:12px/1.5 monospace;white-space:pre-wrap;overflow-wrap:anywhere}
#msg{position:fixed;left:12px;right:12px;bottom:12px;background:var(--pn);border:1px solid var(--cy);padding:10px;text-align:center}
#msg:empty{display:none}
</style>
</head>
<body>
<main id="app">Memuat...</main>
<div id="msg" role="status"></div>
<script>
const app=document.getElementById('app');
let me,ws,timer,view=0,tt;
const say=t=>{const m=document.getElementById('msg');m.textContent=t;clearTimeout(tt);tt=setTimeout(()=>m.textContent='',4000)};
function h(tag,p,...c){const e=document.createElement(tag);Object.assign(e,p||{});e.append(...c.flat().filter(x=>x!=null&&x!==false));return e}
const btn=(t,fn,cls)=>h('button',{type:'button',className:cls||'',onclick:async()=>{try{await fn()}catch(e){say(e.message)}}},t);
const link=(t,u)=>h('a',{className:'btn',href:u},t);
const inp=(ph,type='text')=>h('input',{placeholder:ph,type,ariaLabel:ph});
const row=(t,s,...b)=>h('div',{className:'card'},h('b',{},t),h('small',{},s||''),h('div',{className:'bar'},b));
const mb=b=>(b/1048576).toFixed(0)+' MB';
const q=encodeURIComponent;
const ask=t=>confirm(t);

async function api(url,method='GET',body,raw){
  const x=decodeURIComponent((document.cookie.match(/XSRF-TOKEN=([^;]+)/)||[])[1]||'');
  const head={Accept:'application/json','X-Requested-With':'XMLHttpRequest','X-XSRF-TOKEN':x};
  if(body!==undefined)head['Content-Type']=raw?'text/plain':'application/json';
  const r=await fetch(url,{method,headers:head,credentials:'same-origin',body:body===undefined?undefined:raw?body:JSON.stringify(body)});
  const t=await r.text();
  if(!r.ok){let m='Gagal ('+r.status+')';try{m=JSON.parse(t).errors[0].detail}catch(e){}
    const er=new Error(m);er.status=r.status;throw er}
  if(raw==='get')return t;
  try{return JSON.parse(t)}catch(e){return {}}
}
const C='/api/client';

function reset(){view++;clearInterval(timer);if(ws){ws.onclose=null;ws.close();ws=null}app.replaceChildren()}
function head(title){
  reset();
  app.append(h('h1',{},title),h('div',{className:'bar'},btn('Server',home),btn('Akun',account),
    me.admin&&link('Admin','/admin'),btn('Keluar',async()=>{await api('/auth/logout','POST',{});login()})));
}

async function login(){
  reset();
  await fetch('/sanctum/csrf-cookie',{credentials:'same-origin'});
  const page=await (await fetch('/auth/login')).text();
  const cfg=JSON.parse((page.match(/window\.SiteConfiguration\s*=\s*(\{.*?\});/s)||[])[1]||'{}');
  app.append(h('h1',{},'PTERODACTYL KRUZZY'));
  if(cfg.recaptcha&&cfg.recaptcha.enabled){
    app.append(row('reCAPTCHA aktif','Masuk lewat halaman asli, lalu buka /thema.html lagi.',link('Buka login','/auth/login')));return}
  const u=inp('Username atau email'),p=inp('Password','password');
  const go=btn('MASUK',async()=>{
    const r=await api('/auth/login','POST',{user:u.value.trim(),password:p.value});
    if(r.data.complete)return start();
    const code=inp('Kode 2FA 6 digit');
    app.replaceChildren(h('h1',{},'Verifikasi'),code,btn('Konfirmasi',async()=>{
      await api('/auth/login/checkpoint','POST',{confirmation_token:r.data.confirmation_token,authentication_code:code.value});start()}));
  });
  p.onkeydown=e=>{if(e.key==='Enter')go.click()};
  app.append(u,p,go);
}

async function home(){
  head('Dashboard');const v=view;
  const host=h('div');app.append(host);
  fetch('/kruzzy-host.json',{cache:'no-store'}).then(r=>r.ok?r.json():null).then(d=>{
    if(d&&me.admin)host.append(row('Status VPS',`RAM ${d.ru}/${d.rt} MB | Load ${d.load} (${d.core} core) | Disk ${d.du}/${d.dt} GB`))}).catch(()=>{});
  let page=1,pages=1,all=[];
  do{const r=await api(C+`?per_page=50&page=${page}`+(me.admin?'&type=admin-all':''));
    all.push(...r.data);pages=r.meta.pagination.total_pages}while(page++<pages);
  if(v!==view)return;
  app.append(h('h2',{},`Server (${all.length})`));
  if(!all.length)app.append(row('Belum ada server'));
  for(const {attributes:s} of all){
    const c=row(s.name,'Memeriksa status...',btn('Buka',()=>server(s)));app.append(c);
    api(`${C}/servers/${s.identifier}/resources`).then(({attributes:a})=>{
      c.querySelector('small').textContent=`${a.current_state} | CPU ${a.resources.cpu_absolute.toFixed(0)}% | RAM ${mb(a.resources.memory_bytes)} | Disk ${mb(a.resources.disk_bytes)}`
    }).catch(e=>c.querySelector('small').textContent=e.message);
  }
}

function server(s){
  head(s.name);
  const base=`${C}/servers/${s.identifier}`,box=h('div');
  const tabs={Console:consoleTab,Files:filesTab,Database:dbTab,Jadwal:schedTab,Backup:backupTab,Users:userTab};
  const bar=h('div',{className:'bar'});
  for(const [n,f] of Object.entries(tabs))bar.append(btn(n,async()=>{
    view++;if(ws){ws.onclose=null;ws.close();ws=null}
    [...bar.children].forEach(b=>b.className=b.textContent===n?'on':'');
    const el=h('div');box.replaceChildren(el);await f(el,base,s);
  }));
  app.append(bar,box);bar.firstChild.click();
}

async function consoleTab(el,base){
  const v=view,stat=h('div',{className:'card'},'Menghubungkan...'),term=h('div',{className:'term'}),cmd=inp('Ketik perintah, lalu Enter');
  const send=(event,arg)=>{if(ws&&ws.readyState===1)ws.send(JSON.stringify({event,args:[arg]}));else say('Console belum terhubung')};
  const log=t=>{const low=term.scrollHeight-term.scrollTop-term.clientHeight<40;
    term.append(h('div',{},t.replace(/\x1b\[[0-9;?]*[A-Za-z]/g,'')));
    while(term.children.length>400)term.firstChild.remove();if(low)term.scrollTop=term.scrollHeight};
  cmd.onkeydown=e=>{if(e.key==='Enter'&&cmd.value){send('send command',cmd.value);cmd.value=''}};
  el.append(h('div',{className:'bar'},['start','restart','stop','kill'].map(x=>btn(x,()=>{
    if(x!=='kill'||ask('Paksa matikan server?'))send('set state',x)},x==='stop'||x==='kill'?'red':''))),stat,term,cmd);
  async function connect(){
    const {data}=await api(base+'/websocket');if(v!==view)return;
    const sock=ws=new WebSocket(data.socket);
    sock.onopen=()=>send('auth',data.token);
    sock.onmessage=async m=>{
      const {event,args=[]}=JSON.parse(m.data);
      if(event==='auth success'&&!sock.ready){sock.ready=1;stat.textContent='Terhubung';send('send logs',null);send('send stats',null)}
      else if(event==='console output'||event==='install output'||event==='daemon message')log(args[0]);
      else if(event==='status')stat.textContent='Status: '+args[0];
      else if(event==='stats'){const d=JSON.parse(args[0]);stat.textContent=`${d.state} | CPU ${d.cpu_absolute.toFixed(0)}% | RAM ${mb(d.memory_bytes)} | Disk ${mb(d.disk_bytes)} | Net ${mb(d.network.rx_bytes)} masuk, ${mb(d.network.tx_bytes)} keluar`}
      else if(event==='token expiring'||event==='token expired'){const n=await api(base+'/websocket');send('auth',n.data.token)}
      else if(event==='jwt error'||event==='daemon error')say(args[0]);
    };
    sock.onclose=()=>{stat.textContent='Terputus, mencoba lagi...';setTimeout(()=>{if(v===view)connect().catch(e=>say(e.message))},3000)};
  }
  await connect();
}

async function filesTab(el,base,s,dir='/'){
  const v=view,r=await api(`${base}/files/list?directory=${q(dir)}`);if(v!==view)return;
  const go=d=>filesTab(el,base,s,d),path=n=>(dir+'/'+n).replace(/\/+/g,'/');
  const up=h('input',{type:'file',multiple:true,ariaLabel:'Unggah berkas'});
  up.onchange=async()=>{try{
    const t=await api(base+'/files/upload'),f=new FormData();[...up.files].forEach(x=>f.append('files',x));
    const x=await fetch(t.attributes.url+'&directory='+q(dir),{method:'POST',body:f});
    if(!x.ok)throw new Error('Unggah gagal ('+x.status+')');await go(dir)}catch(e){say(e.message)}};
  const edit=async name=>{
    const txt=name?await api(`${base}/files/contents?file=${q(path(name))}`,'GET',undefined,'get'):'';
    const fn=inp('Nama file'),ta=h('textarea',{value:txt,spellcheck:false});fn.value=name||'';fn.readOnly=!!name;
    el.replaceChildren(fn,ta,h('div',{className:'bar'},btn('Simpan',async()=>{
      if(!fn.value)return say('Isi nama file');
      await api(`${base}/files/write?file=${q(path(fn.value))}`,'POST',ta.value,true);say('Tersimpan')}),btn('Kembali',()=>go(dir))));
  };
  el.replaceChildren(h('h2',{},dir),h('div',{className:'bar'},
    dir!=='/'&&btn('Naik',()=>go(dir.replace(/\/[^/]+$/,'')||'/')),btn('File baru',()=>edit()),
    btn('Folder baru',async()=>{const n=prompt('Nama folder');if(n){await api(base+'/files/create-folder','POST',{root:dir,name:n});await go(dir)}})),up);
  for(const {attributes:f} of r.data)el.append(row(f.name,f.is_file?(f.size/1024).toFixed(1)+' KB':'Folder',
    f.is_file?btn('Edit',()=>edit(f.name)):btn('Buka',()=>go(path(f.name))),
    btn('Hapus',async()=>{if(ask('Hapus '+f.name+'?')){await api(base+'/files/delete','POST',{root:dir,files:[f.name]});await go(dir)}},'red')));
}

async function listTab(el,url,addText,add,item){
  const v=view,r=await api(url);if(v!==view)return;
  const again=()=>listTab(el,url,addText,add,item);
  el.replaceChildren(h('div',{className:'bar'},btn(addText,async()=>{if(await add()!==false)await again()})));
  if(!r.data.length)el.append(row('Belum ada data'));
  r.data.forEach(d=>el.append(item(d.attributes,again)));
}
const del=(url,again,method='DELETE',body)=>btn('Hapus',async()=>{if(ask('Yakin hapus?')){await api(url,method,body);await again()}},'red');

const dbTab=(el,b)=>listTab(el,b+'/databases?include=password','Buat database',async()=>{
  const n=prompt('Nama database');if(!n)return false;await api(b+'/databases','POST',{database:n,remote:'%'})},
  (d,again)=>row(d.name,`Host ${d.host.address}:${d.host.port} | User ${d.username}`,
    btn('Lihat password',()=>prompt('Password',d.relationships.password.attributes.password)),del(`${b}/databases/${d.id}`,again)));

const schedTab=(el,b)=>listTab(el,b+'/schedules','Buat jadwal',async()=>{
  const n=prompt('Nama jadwal');if(!n)return false;
  const c=(prompt('Cron: menit jam tanggal bulan hari','0 3 * * *')||'').trim().split(/\s+/);if(c.length!==5)return false;
  await api(b+'/schedules','POST',{name:n,minute:c[0],hour:c[1],day_of_month:c[2],month:c[3],day_of_week:c[4],is_active:true});
  say('Tambahkan tugas jadwal lewat panel asli')},
  (d,again)=>row(d.name,Object.values(d.cron).join(' '),link('Atur tugas',`/server/${b.split('/').pop()}/schedules/${d.id}`),del(`${b}/schedules/${d.id}`,again)));

const backupTab=(el,b)=>listTab(el,b+'/backups','Buat backup',async()=>{await api(b+'/backups','POST',{});say('Backup diproses')},
  (d,again)=>row(d.name,d.completed_at?mb(d.bytes):'Diproses...',
    btn('Unduh',async()=>{location.href=(await api(`${b}/backups/${d.uuid}/download`)).attributes.url}),del(`${b}/backups/${d.uuid}`,again)));

const userTab=(el,b)=>listTab(el,b+'/users','Tambah pengguna',async()=>{
  const email=prompt('Email pengguna');if(!email)return false;
  await api(b+'/users','POST',{email,permissions:['control.console','control.start','control.stop','control.restart']})},
  (d,again)=>row(d.username,d.email,del(`${b}/users/${d.uuid}`,again)));

async function account(){
  head('Akun');const A=C+'/account';
  const form=(title,fields,fn)=>{const i=fields.map(([p,t])=>inp(p,t));
    app.append(h('h2',{},title),...i,btn('Simpan',async()=>{await fn(i.map(x=>x.value));i.forEach(x=>x.value='')}))};
  form('Ubah email',[['Email baru','email'],['Password','password']],async([email,password])=>{await api(A+'/email','PUT',{email,password});say('Email diperbarui')});
  form('Ubah password',[['Password sekarang','password'],['Password baru','password'],['Ulangi password baru','password']],
    async([current_password,password,password_confirmation])=>{await api(A+'/password','PUT',{current_password,password,password_confirmation});say('Password diperbarui, silakan masuk lagi');login()});
  app.append(h('div',{className:'bar'},link('Atur 2FA di panel asli','/account')));
  const k=h('div'),sk=h('div');app.append(h('h2',{},'Kunci API'),k,h('h2',{},'Kunci SSH'),sk);
  await listTab(k,A+'/api-keys','Buat kunci API',async()=>{
    const description=prompt('Deskripsi');if(!description)return false;
    const r=await api(A+'/api-keys','POST',{description,allowed_ips:[]});
    prompt('Salin sekarang, tidak ditampilkan lagi',r.attributes.identifier+r.meta.secret_token)},
    (d,again)=>row(d.identifier,d.description,del(`${A}/api-keys/${d.identifier}`,again)));
  await listTab(sk,A+'/ssh-keys','Tambah kunci SSH',async()=>{
    const name=prompt('Nama kunci'),public_key=name&&prompt('Kunci publik');if(!public_key)return false;
    await api(A+'/ssh-keys','POST',{name,public_key})},
    (d,again)=>row(d.name,d.fingerprint,del(A+'/ssh-keys/remove',again,'POST',{fingerprint:d.fingerprint})));
}

async function start(){
  try{me=(await api(C+'/account')).attributes;await home()}
  catch(e){if(e.status===401)await login();else say(e.message)}
}
onunhandledrejection=e=>say(e.reason.message);
start();
</script>
</body>
</html>
KRUZZY_HTML

chmod 644 "$P/public/thema.html"
chown --reference="$P/public/index.php" "$P/public/thema.html"

if [ "${1:-}" = "--vps" ]; then
  cat > /usr/local/bin/kruzzy-host.sh <<'KRUZZY_HOST'
#!/bin/sh
read ru rt <<EOF
$(LC_ALL=C free -m | awk '/^Mem:/{print $3, $2}')
EOF
read du dt <<EOF
$(df -BG --output=used,size / | tail -1 | tr -d G)
EOF
printf '{"ru":%s,"rt":%s,"du":%s,"dt":%s,"load":%s,"core":%s}\n' "$ru" "$rt" "$du" "$dt" "$(cut -d' ' -f1 /proc/loadavg)" "$(nproc)" > "$1/public/kruzzy-host.json"
chmod 644 "$1/public/kruzzy-host.json"
KRUZZY_HOST
  chmod 755 /usr/local/bin/kruzzy-host.sh
  echo "* * * * * root /usr/local/bin/kruzzy-host.sh '$P'" > /etc/cron.d/kruzzy-host
  /usr/local/bin/kruzzy-host.sh "$P"
fi
echo "Selesai. Buka https://domain-panel-kamu/thema.html"
