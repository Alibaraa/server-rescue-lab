#!/usr/bin/env bash
# Builds the Server Rescue Lab: WordPress + Nginx + PHP-FPM + MariaDB on Ubuntu 24.04.
# Usage (as root on a FRESH test Droplet, never on a real client server):
#   bash install-lab.sh                       # HTTP only, uses the Droplet IP
#   bash install-lab.sh lab.example.com me@example.com   # + Let's Encrypt SSL (needed for incident 4)
set -euo pipefail

[[ $EUID -eq 0 ]] || { echo "Run as root (sudo -i)"; exit 1; }

DOMAIN="${1:-}"
EMAIL="${2:-}"
WEB_ROOT=/var/www/wordpress
BACKUP_DIR=/root/lab-backup
export DEBIAN_FRONTEND=noninteractive

echo "==> Installing packages"
apt-get update -q
apt-get install -y -q nginx mariadb-server php-fpm php-mysql php-curl php-gd \
  php-mbstring php-xml php-zip php-intl curl unzip apache2-utils ncdu htop lsof ufw

PHP_VER=$(php -r 'echo PHP_MAJOR_VERSION.".".PHP_MINOR_VERSION;')
PHP_SOCK="/run/php/php${PHP_VER}-fpm.sock"

echo "==> Creating database"
DB_PASS=$(openssl rand -hex 16)
mysql -e "CREATE DATABASE IF NOT EXISTS wordpress;
  CREATE USER IF NOT EXISTS 'wpuser'@'localhost' IDENTIFIED BY '${DB_PASS}';
  ALTER USER 'wpuser'@'localhost' IDENTIFIED BY '${DB_PASS}';
  GRANT ALL PRIVILEGES ON wordpress.* TO 'wpuser'@'localhost';
  FLUSH PRIVILEGES;"

echo "==> Installing WordPress"
curl -sSLo /usr/local/bin/wp https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar
chmod +x /usr/local/bin/wp
mkdir -p "$WEB_ROOT"
if [[ ! -f "$WEB_ROOT/wp-load.php" ]]; then
  wp core download --path="$WEB_ROOT" --allow-root --quiet
fi
rm -f "$WEB_ROOT/wp-config.php"
wp config create --path="$WEB_ROOT" --allow-root --quiet \
  --dbname=wordpress --dbuser=wpuser --dbpass="$DB_PASS" --dbhost=localhost

if [[ -n "$DOMAIN" ]]; then
  SITE_HOST="$DOMAIN"
else
  SITE_HOST=$(curl -s --max-time 3 http://169.254.169.254/metadata/v1/interfaces/public/0/ipv4/address \
    || hostname -I | awk '{print $1}')
fi
ADMIN_PASS=$(openssl rand -base64 18)
wp core install --path="$WEB_ROOT" --allow-root --quiet --skip-email \
  --url="http://${SITE_HOST}" --title="Server Rescue Lab" \
  --admin_user=admin --admin_password="$ADMIN_PASS" --admin_email="${EMAIL:-admin@example.com}"
chown -R www-data:www-data "$WEB_ROOT"

echo "==> Configuring Nginx"
cat > /etc/nginx/sites-available/wordpress <<EOF
server {
    listen 80;
    listen [::]:80;
    server_name ${DOMAIN:-_};
    root ${WEB_ROOT};
    index index.php;
    client_max_body_size 64M;

    location / {
        try_files \$uri \$uri/ /index.php?\$args;
    }

    location ~ \.php\$ {
        include snippets/fastcgi-php.conf;
        fastcgi_pass unix:${PHP_SOCK};
    }

    location ~ /\.ht { deny all; }
}
EOF
ln -sf /etc/nginx/sites-available/wordpress /etc/nginx/sites-enabled/wordpress
rm -f /etc/nginx/sites-enabled/default
nginx -t
systemctl reload nginx

echo "==> Firewall"
ufw allow OpenSSH >/dev/null
ufw allow 'Nginx Full' >/dev/null
ufw --force enable >/dev/null

if [[ -n "$DOMAIN" && -n "$EMAIL" ]]; then
  echo "==> SSL with Let's Encrypt (make sure DNS for $DOMAIN points to this server)"
  apt-get install -y -q certbot python3-certbot-nginx
  certbot --nginx -d "$DOMAIN" -m "$EMAIL" --agree-tos -n --redirect
  wp option update home "https://${DOMAIN}" --path="$WEB_ROOT" --allow-root --quiet
  wp option update siteurl "https://${DOMAIN}" --path="$WEB_ROOT" --allow-root --quiet
fi

echo "==> Saving clean copies of configs (used by: break.sh reset)"
mkdir -p "$BACKUP_DIR"
cp "/etc/php/${PHP_VER}/fpm/pool.d/www.conf" "$BACKUP_DIR/www.conf"
echo "$PHP_VER" > "$BACKUP_DIR/php_version"

cat > /root/lab-credentials.txt <<EOF
Site:        http://${SITE_HOST}
WP admin:    http://${SITE_HOST}/wp-admin   user: admin   pass: ${ADMIN_PASS}
DB:          wordpress / wpuser / ${DB_PASS}
EOF
chmod 600 /root/lab-credentials.txt

echo
echo "✅ Lab ready. Credentials saved in /root/lab-credentials.txt"
cat /root/lab-credentials.txt
