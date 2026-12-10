#!/usr/bin/env bash
# Hapus tema Pterodactyl: pasang ulang file panel resmi dengan versi yang sama.
# Pakai:  sudo bash uninstall-tema.sh
# Opsi :  PANEL_DIR=/path/panel VERSI=1.x.y sudo -E bash uninstall-tema.sh
set -euo pipefail

PANEL_DIR="${PANEL_DIR:-/var/www/pterodactyl}"

gagal() { echo "ERROR: $*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || gagal "Jalankan sebagai root (sudo)."
[ -f "$PANEL_DIR/artisan" ] && [ -f "$PANEL_DIR/.env" ] || gagal "Panel tidak ditemukan di $PANEL_DIR"
for c in php composer curl tar; do
  command -v "$c" >/dev/null || gagal "Perintah '$c' tidak ada."
done
cd "$PANEL_DIR"

VERSI="${VERSI:-$(sed -n "s/.*'version' => '\([^']*\)'.*/\1/p" config/app.php | head -n1)}"
[[ "$VERSI" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || gagal "Versi tidak terdeteksi. Isi manual: VERSI=1.x.y"
PEMILIK="$(stat -c '%U:%G' storage)"

echo "Panel   : $PANEL_DIR (v$VERSI, pemilik $PEMILIK)"
echo "Catatan : addon/modifikasi lain di panel juga akan hilang."
read -rp "Lanjutkan? (y/N) " jawab
[[ "$jawab" =~ ^[Yy]$ ]] || exit 0

# 1. Unduh dulu, supaya panel tidak disentuh kalau unduhan gagal
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
curl -fL -o "$TMP/panel.tar.gz" \
  "https://github.com/pterodactyl/panel/releases/download/v$VERSI/panel.tar.gz"
tar -tzf "$TMP/panel.tar.gz" >/dev/null || gagal "File unduhan rusak."

# 2. Backup
BACKUP="/root/pterodactyl-backup-$(date +%Y%m%d-%H%M%S).tar.gz"
echo "Membuat backup ke $BACKUP ..."
( umask 077; tar -czf "$BACKUP" -C "$(dirname "$PANEL_DIR")" "$(basename "$PANEL_DIR")" )

# 3. Ganti file tema dengan file asli
php artisan down
rm -rf app resources routes public/assets
tar -xzf "$TMP/panel.tar.gz" -C "$PANEL_DIR"
chmod -R 755 storage/* bootstrap/cache

# 4. Bangun ulang
COMPOSER_ALLOW_SUPERUSER=1 composer install --no-dev --optimize-autoloader --no-interaction
php artisan view:clear
php artisan config:clear
php artisan route:clear
php artisan migrate --seed --force
chown -R "$PEMILIK" "$PANEL_DIR"
php artisan queue:restart
php artisan up

echo "Selesai. Tekan Ctrl+F5 di browser. Backup: $BACKUP"
