#!/usr/bin/env bash
# Pakai desain ASLI thema.html, lalu sambungkan ke API panel.
# Pasang: bash kruzzy-thema.sh [--vps]   Hapus: bash kruzzy-thema.sh --uninstall
set -euo pipefail
P="${PTERO_DIR:-/var/www/pterodactyl}"
URL="${THEMA_URL:-https://raw.githubusercontent.com/Kruzzyx/install-tema/refs/heads/main/thema.html}"
[ "$(id -u)" = 0 ] || { echo "Jalankan sebagai root."; exit 1; }
[ -f "$P/public/index.php" ] || { echo "Panel tidak ada di $P"; exit 1; }
if [ "${1:-}" = "--uninstall" ]; then
  rm -f "$P/public/thema.html" "$P/public/kruzzy-host.json" /etc/cron.d/kruzzy-host /usr/local/bin/kruzzy-host.sh
  echo "Tema dihapus."; exit 0
fi
SRC=$(mktemp); OUT=$(mktemp)
if [ -f ./thema.html ]; then cp ./thema.html "$SRC"; else curl -fsSL "$URL" -o "$SRC" || { echo "thema.html asli belum ada di GitHub."; exit 1; }; fi
grep -q 'id="adm-body"' "$SRC" || { echo "Itu bukan thema.html desain asli."; exit 1; }
grep -q 'KRUZZY-API' "$SRC" && { echo "Pakai thema.html asli, bukan hasil install."; exit 1; }
sed '/<\/body>/,$d' "$SRC" > "$OUT"
cat >> "$OUT" <<'KRUZZY_JS'
<style>.pv{display:none}section{padding-bottom:30px}.arow{flex-wrap:wrap}#cpane textarea{min-height:300px}</style>
<script>/* KRUZZY-API */
(function(){
var C='/api/client',me=null,ws=null,host=null,gen=0,showUI=show;
SERVERS.length=0;cur=null;
async function api(u,m,b,raw){
  var x=decodeURIComponent((document.cookie.match(/XSRF-TOKEN=([^;]+)/)||[])[1]||'');
  var h={Accept:'application/json','X-Requested-With':'XMLHttpRequest','X-XSRF-TOKEN':x};
  if(b!==undefined)h['Content-Type']=raw?'text/plain':'application/json';
  var r=await fetch(u,{method:m||'GET',headers:h,body:b===undefined?undefined:raw?b:JSON.stringify(b)}),t=await r.text();
  if(!r.ok){var e='Gagal ('+r.status+')';try{e=JSON.parse(t).errors[0].detail}catch(_){}throw new Error(e)}
  if(raw==='get')return t;try{return JSON.parse(t)}catch(_){return {}}
}
onunhandledrejection=function(e){toast(e.reason.message)};
var MB=function(b){return Math.round(b/1048576)},ST=function(s){return s==='running'?'run':s==='offline'?'off':'start'};

/* data server */
async function load(){
  var p=1,n=1,all=[];
  do{var r=await api(C+'?per_page=50&page='+p+(me.admin?'&type=admin-all':''));all=all.concat(r.data);n=r.meta.pagination.total_pages}while(p++<n);
  var list2=all.map(function(o){var a=o.attributes,al=(((a.relationships||{}).allocations||{}).data||[])[0],q=al?al.attributes:null;
    return {id:a.identifier,n:a.name,d:a.description||a.node,node:a.node,a:q?(q.ip_alias||q.ip)+':'+q.port:'',mine:a.server_owner,s:'off',cpu:0,up:0,ram:[0,a.limits.memory],disk:[0,a.limits.disk],lim:a.limits.cpu}});
  await Promise.all(list2.map(async function(s){try{apply(s,(await api(C+'/servers/'+s.id+'/resources')).attributes)}catch(_){}}));
  SERVERS.length=0;[].push.apply(SERVERS,list2);
  var nd=document.querySelectorAll('.rn .chip b')[1];if(nd)nd.textContent=new Set(list2.map(function(s){return s.node})).size;
  try{var h=await fetch('/kruzzy-host.json',{cache:'no-store'});host=h.ok?await h.json():null}catch(_){host=null}
}
function apply(s,a){var r=a.resources;s.s=ST(a.current_state);s.cpu=r.cpu_absolute;s.ram[0]=MB(r.memory_bytes);s.disk[0]=MB(r.disk_bytes);s.up=Date.now()-r.uptime}
draw=function(){
  var v=mode==='vps',set=role==='user'?SERVERS.filter(function(s){return s.mine}):SERVERS;
  var sum=function(f){return set.reduce(function(t,s){return t+f(s)},0)},g=function(x){return +(x/1024).toFixed(1)};
  var ru,rt,du,dt,c;
  if(v){var h=host||{ru:0,rt:0,du:0,dt:0,load:0,core:1};ru=g(h.ru);rt=g(h.rt);du=h.du;dt=h.dt;c=Math.min(100,Math.round(h.load/h.core*100))}
  else{ru=g(sum(function(s){return s.ram[0]}));rt=g(sum(function(s){return s.ram[1]}));du=g(sum(function(s){return s.disk[0]}));dt=g(sum(function(s){return s.disk[1]}));var lim=sum(function(s){return s.lim||100});c=lim?Math.round(sum(function(s){return s.cpu})/lim*100):0}
  var pc=function(a,b){return b?Math.min(100,Math.round(a/b*100)):0};
  $('nt').textContent=v?(host?'Angka asli dari VPS.':'Data VPS belum aktif. Pasang dengan --vps.'):'Total pemakaian server di panel (batas 0 = tanpa batas).';$('up').textContent='';
  $('rv').textContent=ru+' / '+rt+' GB';cells('rc',pc(ru,rt));$('cv').textContent=c+'%';cells('cc',c);$('dv').textContent=du+' / '+dt+' GB';cells('dc',pc(du,dt));
  $('rs').textContent=$('cs').textContent=$('ds').textContent='';
  $('sa').textContent=set.filter(function(s){return s.s==='run'}).length+'/'+set.length;
  $('mini').innerHTML='<span>RAM <b>'+pc(ru,rt)+'%</b></span><span>CPU <b>'+c+'%</b></span><span>Disk <b>'+pc(du,dt)+'%</b></span>';
};

/* navigasi dan login */
show=function(k){
  if(k==='lg'&&me)k='db';
  if(k!=='ld'&&k!=='lg'&&!me)k='lg';
  if(k==='sc'&&!cur)k='db';
  if(k!=='sc')closeWs();
  if(k==='ad'){if(!me.admin)k='db';else admI=12}
  showUI(k);
};
async function enterApp(){
  me=(await api(C+'/account')).attributes;
  role=me.admin?'admin':'user';mode=me.admin?'vps':'usr';
  document.body.classList.toggle('u',!me.admin);$('a-em').value=me.email;
  if(!me.admin)$('syst').textContent='STATUS SERVERMU';
  await load();
}
$('admdd').hidden=true;
$('admdd').insertAdjacentHTML('afterend','<button class="btn alt pgadd" id="realadm" type="button">Buka panel admin</button><button class="btn pgadd" id="admhome" type="button">Dashboard</button>');
$('realadm').onclick=function(){location.href='/admin'};$('admhome').onclick=function(){show('db')};
$('go').onclick=async function(){
  var m=$('msg');m.textContent='';
  try{
    await fetch('/sanctum/csrf-cookie');
    var r=await api('/auth/login','POST',{user:$('u').value.trim(),password:$('p').value});
    if(!r.data.complete)await api('/auth/login/checkpoint','POST',{confirmation_token:r.data.confirmation_token,authentication_code:prompt('Kode 2FA')||''});
    await enterApp();$('p').value='';show('db');
  }catch(e){m.textContent=e.message+' (jika reCAPTCHA aktif, masuk lewat /auth/login)'}
};
$('tout').onclick=async function(){await api('/auth/logout','POST',{});location.reload()};
document.querySelector('.lk').children[0].href='/auth/password';
setInterval(function(){if(me&&scr.db.classList.contains('on'))load().then(list)},15000);

/* halaman server */
function closeWs(){gen++;if(ws){ws.onclose=null;ws.close();ws=null}}
function send(e,a){if(ws&&ws.readyState===1)ws.send(JSON.stringify({event:e,args:[a]}));else toast('Console belum terhubung')}
pwrSt=function(){$('pst').disabled=cur.s!=='off';$('prs').disabled=cur.s!=='run';$('psp').disabled=cur.s==='off'};
power=function(a){send('set state',a)};
sendC=function(){var v=$('scmd').value.trim();if(!v)return;send('send command',v);$('scmd').value=''};
$('ssend').onclick=sendC;
srvStart=function(){
  closeWs();var s=cur,my=gen,net=null,at=0;
  s.log=[];s.h={cpu:Array(30).fill(0),ram:Array(30).fill(0),net:Array(30).fill(0)};
  $('sn').textContent=s.n;stDot();pwrSt();ctab(0);
  var w=$('sterm');w.innerHTML='';w.dataset.rdy='1';$('live').className='live';srvStats();
  (async function open(){
    var d=(await api(C+'/servers/'+s.id+'/websocket')).data;if(my!==gen)return;
    var k=ws=new WebSocket(d.socket),ok=false;
    k.onopen=function(){send('auth',d.token)};
    k.onclose=function(){$('live').className='live';setTimeout(function(){if(my===gen)open()},3000)};
    k.onmessage=async function(m){
      var j=JSON.parse(m.data),e=j.event,x=(j.args||[])[0];
      if(e==='auth success'){if(!ok){ok=true;$('live').className='live on';send('send logs',null);send('send stats',null)}}
      else if(/console output|install output|daemon message/.test(e))addLn(s,x.replace(/\x1b\[[0-9;?]*[A-Za-z]/g,''));
      else if(e==='status'){s.s=ST(x);stDot();pwrSt()}
      else if(e==='stats'){var t=JSON.parse(x),n=t.network.rx_bytes+t.network.tx_bytes,now=Date.now();
        var rate=net===null?0:Math.max(0,(n-net)/1024/((now-at)/1000||1));net=n;at=now;
        apply(s,{current_state:t.state,resources:t});
        s.h.cpu.push(s.cpu);s.h.ram.push(s.ram[0]);s.h.net.push(rate);['cpu','ram','net'].forEach(function(q){s.h[q].shift()});
        stDot();pwrSt();srvStats()}
      else if(/token expir/.test(e))send('auth',(await api(C+'/servers/'+s.id+'/websocket')).data.token);
      else if(/jwt error|daemon error/.test(e))toast(x);
    };
  })().catch(function(e){toast(e.message)});
};

/* tab server */
function rows(el,top,items){
  el.innerHTML='';
  var mk=function(t,f,c){var b=document.createElement('button');b.type='button';b.className=c;b.textContent=t;b.onclick=function(){Promise.resolve(f()).catch(function(e){toast(e.message)})};return b};
  top.forEach(function(t){el.appendChild(mk(t[0],t[1],'btn pgadd'))});
  items.forEach(function(i){var d=document.createElement('div');d.className='arow';
    d.innerHTML='<div class="tx"><div class="name">'+esc(i[0])+'</div><div class="desc">'+esc(i[1])+'</div></div>';
    i[2].forEach(function(t){d.appendChild(mk(t[0],t[1],'chip'))});el.appendChild(d)});
  if(!items.length)el.insertAdjacentHTML('beforeend','<div class="empty">Belum ada data.</div>');
}
async function files(dir){
  var s=cur,b=C+'/servers/'+s.id+'/files',el=$('cpane'),q=encodeURIComponent;
  var r=await api(b+'/list?directory='+q(dir));if(s!==cur)return;
  var full=function(n){return (dir+'/'+n).replace(/\/+/g,'/')};
  var edit=async function(n){
    var t=await api(b+'/contents?file='+q(full(n)),'GET',undefined,'get').catch(function(e){if(n.isNew)return '';throw e});
    el.innerHTML='<textarea class="fld"></textarea>';var ta=el.firstChild;ta.value=t;
    [['Simpan',async function(){await api(b+'/write?file='+q(full(n)),'POST',ta.value,true);toast('Tersimpan')}],['Kembali',function(){return files(dir)}]].forEach(function(a){var x=document.createElement('button');x.className='btn pgadd';x.textContent=a[0];x.onclick=function(){a[1]().catch(function(e){toast(e.message)})};el.appendChild(x)});
  };
  var top=[['+ File baru',async function(){var n=prompt('Nama file');if(!n)return;await api(b+'/write?file='+q(full(n)),'POST','',true);await edit(n)}]];
  if(dir!=='/')top.push(['Naik',function(){return files(dir.replace(/\/[^/]+$/,'')||'/')}]);
  rows(el,top,r.data.map(function(o){var f=o.attributes;return [f.name,f.is_file?(f.size/1024).toFixed(1)+' KB':'Folder',[
    [f.is_file?'Edit':'Buka',function(){return f.is_file?edit(f.name):files(full(f.name))}],
    ['Hapus',async function(){if(!confirm('Hapus '+f.name+'?'))return;await api(b+'/delete','POST',{root:dir,files:[f.name]});await files(dir)}]]]}));
}
async function crud(el,url,label,make,view,rm){
  var r=await api(url),again=function(){return crud(el,url,label,make,view,rm)};
  rows(el,[[label,async function(){if(await make()!==false)await again()}]],r.data.map(function(o){var a=o.attributes,v=view(a);
    return [v[0],v[1],[['Hapus',async function(){if(!confirm('Yakin hapus?'))return;await rm(a);await again()}]]]}));
}
ctab=function(i){
  document.querySelectorAll('#ctabs button').forEach(function(x,k){x.classList.toggle('on',k===i)});
  $('cmain').hidden=i!==0;$('cpane').hidden=i===0;if(!i)return;
  var el=$('cpane'),b=C+'/servers/'+cur.id;el.innerHTML=skelRows(3);
  var del=function(p,k){return function(a){return api(b+p+a[k],'DELETE')}};
  var job=i===1?files('/'):
  i===2?crud(el,b+'/databases','+ Buat database',async function(){var n=prompt('Nama database');if(!n)return false;await api(b+'/databases','POST',{database:n,remote:'%'})},function(a){return [a.name,a.host.address+':'+a.host.port+' | '+a.username]},del('/databases/','id')):
  i===3?crud(el,b+'/schedules','+ Buat jadwal',async function(){var n=prompt('Nama jadwal'),c=n&&(prompt('Cron: menit jam tanggal bulan hari','0 3 * * *')||'').trim().split(/\s+/);if(!c||c.length!==5)return false;await api(b+'/schedules','POST',{name:n,minute:c[0],hour:c[1],day_of_month:c[2],month:c[3],day_of_week:c[4],is_active:true})},function(a){return [a.name,Object.values(a.cron).join(' ')]},del('/schedules/','id')):
  i===4?crud(el,b+'/users','+ Tambah pengguna',async function(){var m=prompt('Email');if(!m)return false;await api(b+'/users','POST',{email:m,permissions:['control.console','control.start','control.stop','control.restart']})},function(a){return [a.username,a.email]},del('/users/','uuid')):
  crud(el,b+'/backups','+ Buat backup',function(){return api(b+'/backups','POST',{})},function(a){return [a.name,a.completed_at?size(MB(a.bytes)):'Diproses...']},del('/backups/','uuid'));
  job.catch(function(e){el.innerHTML='<div class="empty">'+esc(e.message)+'</div>'});
};

/* akun */
var A=C+'/account';
$('b-em').onclick=async function(){await api(A+'/email','PUT',{email:$('a-em').value,password:$('a-emp').value});$('a-emp').value='';toast('Email diperbarui.')};
$('b-pw').onclick=async function(){await api(A+'/password','PUT',{current_password:$('a-pc').value,password:$('a-pn').value,password_confirmation:$('a-pk').value});toast('Password diperbarui.');setTimeout(function(){location.reload()},1500)};
r2fa=function(){if(!me)return;$('p2fa').innerHTML='<button class="btn alt" type="button">Atur di halaman akun panel</button>';$('p2fa').firstChild.onclick=function(){location.href='/account'}};
function keys(path,box,view,rm){return async function(){if(!me)return;var r=await api(A+path);rows($(box),[],r.data.map(function(o){var a=o.attributes,v=view(a);return [v[0],v[1],[['Hapus',async function(){if(!confirm('Yakin hapus?'))return;await rm(a);await keys(path,box,view,rm)()}]]]}))}}
renderKeys=keys('/api-keys','l-api',function(a){return [a.identifier,a.description]},function(a){return api(A+'/api-keys/'+a.identifier,'DELETE')});
renderSsh=keys('/ssh-keys','l-ssh',function(a){return [a.name,a.fingerprint]},function(a){return api(A+'/ssh-keys/remove','POST',{fingerprint:a.fingerprint})});
$('l-api').onclick=$('l-ssh').onclick=null;
$('b-api').onclick=async function(){
  var ips=$('a-ai').value.split('\n').map(function(x){return x.trim()}).filter(Boolean);
  var r=await api(A+'/api-keys','POST',{description:$('a-ad').value.trim(),allowed_ips:ips});
  prompt('Salin sekarang, tidak ditampilkan lagi',r.attributes.identifier+r.meta.secret_token);$('a-ad').value=$('a-ai').value='';await renderKeys()};
$('b-ssh').onclick=async function(){await api(A+'/ssh-keys','POST',{name:$('a-sn').value.trim(),public_key:$('a-sk').value.trim()});$('a-sn').value=$('a-sk').value='';await renderSsh()};

enterApp().then(function(){if(!scr.ld.classList.contains('on'))show('db')}).catch(function(){me=null});
})();
</script>
</body>
</html>
KRUZZY_JS
install -m 644 "$OUT" "$P/public/thema.html"
chown --reference="$P/public/index.php" "$P/public/thema.html"
rm -f "$SRC" "$OUT"
if [ "${1:-}" = "--vps" ]; then
  cat > /usr/local/bin/kruzzy-host.sh <<'HOST'
#!/bin/sh
set -- "$1" $(LC_ALL=C free -m | awk '/^Mem:/{print $3, $2}') $(df -BG --output=used,size / | tail -1 | tr -d G)
printf '{"ru":%s,"rt":%s,"du":%s,"dt":%s,"load":%s,"core":%s}\n' "$2" "$3" "$4" "$5" "$(cut -d' ' -f1 /proc/loadavg)" "$(nproc)" > "$1/public/kruzzy-host.json"
chmod 644 "$1/public/kruzzy-host.json"
HOST
  chmod 755 /usr/local/bin/kruzzy-host.sh
  echo "* * * * * root /usr/local/bin/kruzzy-host.sh '$P'" > /etc/cron.d/kruzzy-host
  /usr/local/bin/kruzzy-host.sh "$P"
fi
echo "Selesai. Buka /thema.html di domain panel."
