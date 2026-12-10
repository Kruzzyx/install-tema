#!/bin/bash
# Tema Kruzzy Cyber (Pterodactyl 1.15.3).  bash kruzzy.sh   |   bash kruzzy.sh copot
set -e
P=/var/www/pterodactyl
W="$P/resources/views/templates/wrapper.blade.php"
[ -f "$W" ] || { echo "Panel tidak ditemukan di $P"; exit 1; }

if [ "$1" = "copot" ]; then
  sed -i '/themes\/kruzzy\/kruzzy.css/d' "$W"
  rm -rf "$P/public/themes/kruzzy"
  cd "$P" && php artisan view:clear
  echo "Tema sudah dicopot."
  exit 0
fi

[ -f "$W.asli" ] || cp -p "$W" "$W.asli"
mkdir -p "$P/public/themes/kruzzy"
cat > "$P/public/themes/kruzzy/kruzzy.css" <<'KRUZZY_CSS'
/* Kruzzy Cyber - tema untuk Pterodactyl Panel 1.15.3 */
@import url('https://fonts.googleapis.com/css2?family=Orbitron:wght@500;800&family=Rajdhani:wght@500;600;700&display=swap');
:root{--kz-bg:#06070c;--kz-panel:#0c0f19;--kz-deep:#080b14;--kz-text:#e6f4ff;--kz-mut:#7f93b8;--kz-red:#ff2b3d;--kz-blue:#2d6bff;--kz-cy:#19f0ff;--kz-line:#1c2640;
  --kz-cut:polygon(14px 0,100% 0,100% calc(100% - 14px),calc(100% - 14px) 100%,0 100%,0 14px)}

/* latar */
html body{background:var(--kz-bg)!important;color:var(--kz-text)!important;font-family:'Rajdhani',system-ui,sans-serif!important;font-weight:500;font-size:16px}
body::before{content:"";position:fixed;inset:0;z-index:-2;background:radial-gradient(ellipse at 50% 0,#1a1030 0,transparent 55%),radial-gradient(ellipse at 80% 100%,#2a0710 0,transparent 50%),var(--kz-bg)}
body::after{content:"";position:fixed;left:-50%;right:-50%;bottom:0;height:55%;z-index:-1;pointer-events:none;background:linear-gradient(var(--kz-line) 1px,transparent 1px) 0 0/100% 38px,linear-gradient(90deg,var(--kz-line) 1px,transparent 1px) 0 0/46px 100%;transform:perspective(380px) rotateX(62deg);transform-origin:bottom;opacity:.6;-webkit-mask-image:linear-gradient(transparent,#000 70%);mask-image:linear-gradient(transparent,#000 70%)}
body p,body .font-sans{font-family:'Rajdhani',system-ui,sans-serif!important}
h1,h2,h3,.font-header{font-family:'Orbitron',sans-serif!important;letter-spacing:1px}

/* navbar atas */
div:has(>div>#logo){background:rgba(6,7,12,.94)!important;border-bottom:1px solid var(--kz-line)}
#logo a{display:inline-flex;align-items:center;gap:8px;font-family:'Orbitron',sans-serif!important;font-size:15px!important;font-weight:800;letter-spacing:2px;text-transform:uppercase;line-height:1.2}
#logo a::before{content:"";flex:none;width:30px;height:30px;background:url('https://apikruzzy.vercel.app/153d32.png') center/contain no-repeat}
[class*="NavigationBar__RightNavigation"]>*:hover{background:rgba(25,240,255,.08)!important}
[class*="NavigationBar__RightNavigation"] .active{color:var(--kz-cy)!important;box-shadow:inset 0 -2px var(--kz-cy)!important}
@media (max-width:480px){[class*="NavigationBar__RightNavigation"]>*{padding-left:.7rem!important;padding-right:.7rem!important}#logo a{font-size:12px!important;letter-spacing:1px;padding-left:10px!important;padding-right:4px!important;gap:6px}#logo a::before{width:24px;height:24px}#logo{min-width:0;overflow:hidden;white-space:nowrap}}
[class*="SubNavigation-sc"]{background:var(--kz-panel)!important;border-bottom:1px solid var(--kz-line)}
[class*="SubNavigation-sc"] .active{color:var(--kz-cy)!important;box-shadow:inset 0 -2px var(--kz-cy)!important}

/* login */
[class*="LoginFormContainer___StyledH-"]{font-size:20px!important;letter-spacing:3px;text-transform:uppercase}
[class*="LoginFormContainer___StyledDiv-"]{flex-direction:column;border-radius:0!important;border:1px solid transparent;background:linear-gradient(var(--kz-panel),var(--kz-panel)) padding-box,linear-gradient(135deg,var(--kz-cy),var(--kz-blue) 45%,var(--kz-red)) border-box!important;clip-path:var(--kz-cut);padding:24px 20px!important;max-width:420px;margin-left:auto!important;margin-right:auto!important}
[class*="LoginFormContainer___StyledImg"]{width:88px!important;filter:drop-shadow(0 0 14px rgba(25,240,255,.6));content:url('https://apikruzzy.vercel.app/153d32.png')}
[class*="LoginFormContainer___StyledDiv2"]::after{content:"PTERODACTYL KRUZZY";display:block;margin-top:10px;text-align:center;font:800 19px 'Orbitron',sans-serif;letter-spacing:2px;color:#fff;text-shadow:-2px 0 var(--kz-red),2px 0 var(--kz-cy)}

/* form */
[class*="Label-sc"]{color:var(--kz-mut)!important;letter-spacing:2px}
input[class*="Input-sc"],textarea[class*="Input__Textarea"],select[class*="Select-sc"]{background-color:var(--kz-deep)!important;color:#fff!important;border:1px solid var(--kz-line)!important;border-left:3px solid var(--kz-blue)!important;border-radius:0!important}
input[class*="Input-sc"][type=checkbox],input[class*="Input-sc"][type=radio]{border-left-width:1px!important}
input[class*="Input-sc"]:focus,textarea[class*="Input__Textarea"]:focus{border-color:var(--kz-cy)!important;box-shadow:0 0 0 1px var(--kz-cy),0 0 18px rgba(25,240,255,.25)!important}

/* tombol */
[class*="Button__ButtonStyle"],button.flex-1{border-radius:0!important;clip-path:polygon(10px 0,100% 0,100% calc(100% - 10px),calc(100% - 10px) 100%,0 100%,0 10px);font-family:'Orbitron',sans-serif;letter-spacing:2px}
[class*="LoginFormContainer"] [class*="Button__ButtonStyle"]{background:linear-gradient(90deg,var(--kz-red),#c4132a)!important;border:0!important;color:#fff!important;font-weight:800}

/* daftar server & kotak */
[class*="GreyRowBox-sc"]{background:var(--kz-panel)!important;border:1px solid var(--kz-line)!important;border-left:3px solid var(--kz-blue)!important;border-radius:0!important}
a[class*="GreyRowBox-sc"]:hover{border-color:var(--kz-cy)!important;background:#10152a!important}
[class*="GreyRowBox-sc"] .icon{background:#131b30!important;color:var(--kz-cy);border-radius:0!important;clip-path:polygon(50% 0,100% 50%,50% 100%,0 50%)}
[class*="ContentBox___StyledDiv-"],[class*="TitledGreyBox___StyledDiv-"],[class*="MessageBox__Container"],[class*="Modal__ModalContainer"]>div{background-color:var(--kz-panel)!important;border-radius:0!important}
[class*="ContentBox___StyledDiv-"],[class*="TitledGreyBox___StyledDiv-"]{border:1px solid var(--kz-line);border-left:3px solid var(--kz-blue)}
[class*="TitledGreyBox___StyledDiv2"]{background:var(--kz-deep)!important;border-color:var(--kz-line)!important;color:var(--kz-cy)}

/* warna abu bawaan panel */
.bg-gray-600,.bg-gray-700.shadow-lg,.bg-neutral-700{background-color:var(--kz-panel)!important}
.bg-gray-900,.bg-neutral-900{background-color:var(--kz-deep)!important}
.bg-gray-600.shadow-lg{border:1px solid var(--kz-line);border-radius:0!important}
input.bg-gray-900{border-bottom:2px solid var(--kz-blue)!important}
input.bg-gray-900:focus{border-bottom-color:var(--kz-cy)!important}
KRUZZY_CSS
chmod 755 "$P/public/themes/kruzzy"; chmod 644 "$P/public/themes/kruzzy/kruzzy.css"
sed -i '/themes\/kruzzy\/kruzzy.css/d' "$W"
sed -i "s#</head>#    <link rel=\"stylesheet\" href=\"/themes/kruzzy/kruzzy.css?v=$(date +%s)\">\n    </head>#" "$W"
grep -q 'themes/kruzzy' "$W" || { echo "Gagal menambahkan tema ke wrapper.blade.php"; exit 1; }
cd "$P" && php artisan view:clear
echo "Tema terpasang. Muat ulang halaman panel."
