#!/usr/bin/env bash
# Breaks the lab server on purpose so you can practise (and record) the fix.
# ONLY run this on the lab Droplet built by setup/install-lab.sh.
#
#   bash break.sh list        show scenarios
#   bash break.sh 1..6        break the server
#   bash break.sh reset       undo every scenario and return to a healthy state
set -euo pipefail

[[ $EUID -eq 0 ]] || { echo "Run as root"; exit 1; }
BACKUP_DIR=/root/lab-backup
[[ -f $BACKUP_DIR/php_version ]] || { echo "Lab not installed (run setup/install-lab.sh first)"; exit 1; }

PHP_VER=$(cat "$BACKUP_DIR/php_version")
POOL="/etc/php/${PHP_VER}/fpm/pool.d/www.conf"
FPM="php${PHP_VER}-fpm"
WEB_ROOT=/var/www/wordpress
FILL_FILE=/var/log/app-debug-dump.log
DB_UNIT=mariadb

list() {
  cat <<'EOF'
1  502 Bad Gateway           (PHP-FPM socket mismatch)
2  Database connection error (DB password changed)
3  Disk full                 (runaway log file)
4  SSL renewal broken        (needs a domain + SSL from install)
5  Out of memory             (OOM killer kills the database)
6  Site very slow            (PHP-FPM worker limit + traffic spike)
EOF
}

b1() {
  sed -i "s|^listen = .*|listen = /run/php/php-fpm-legacy.sock|" "$POOL"
  systemctl restart "$FPM"
}

b2() {
  mysql -e "ALTER USER 'wpuser'@'localhost' IDENTIFIED BY '$(openssl rand -hex 12)'; FLUSH PRIVILEGES;"
}

b3() {
  local avail
  avail=$(df --output=avail -B1 / | tail -1)
  fallocate -l $(( avail - 8192 )) "$FILL_FILE"
  systemctl restart "$DB_UNIT" || true
}

b4() {
  command -v certbot >/dev/null || { echo "Scenario 4 needs SSL. Re-run install-lab.sh with a domain + email."; exit 1; }
  systemctl disable --now certbot.timer
  ufw insert 1 deny 80/tcp >/dev/null
}

b5() {
  local pid
  swapoff -a || true
  # Keep the database down after the kill so the outage is visible
  mkdir -p /etc/systemd/system/${DB_UNIT}.service.d
  printf '[Service]\nRestart=no\n' > /etc/systemd/system/${DB_UNIT}.service.d/lab-oom.conf
  systemctl daemon-reload
  pid=$(pgrep -o -x mariadbd || pgrep -o -x mysqld)
  echo 1000 > "/proc/${pid}/oom_score_adj"
  # A memory hog that grows until the kernel runs out of RAM
  nohup timeout 120 python3 -c '
import time
blocks = []
while True:
    blocks.append(b"x" * (32 << 20))
    time.sleep(0.05)
' >/dev/null 2>&1 &
  echo "Memory hog started. Wait ~30 seconds, then open the site."
}

b6() {
  sed -i -E "s/^pm = .*/pm = static/; s/^pm.max_children = .*/pm.max_children = 1/" "$POOL"
  systemctl restart "$FPM"
  nohup ab -q -n 3000 -c 40 http://127.0.0.1/ >/dev/null 2>&1 &
  echo "Traffic spike running in the background for a few minutes."
}

reset() {
  echo "==> Restoring healthy state"
  pkill -f "ab -q -n 3000" 2>/dev/null || true
  pkill -f 'blocks.append' 2>/dev/null || true
  cp "$BACKUP_DIR/www.conf" "$POOL"
  rm -f "$FILL_FILE"
  rm -f /etc/systemd/system/${DB_UNIT}.service.d/lab-oom.conf
  systemctl daemon-reload
  systemctl restart "$DB_UNIT" "$FPM"
  local pass
  pass=$(wp config get DB_PASSWORD --path="$WEB_ROOT" --allow-root)
  mysql -e "ALTER USER 'wpuser'@'localhost' IDENTIFIED BY '${pass}'; FLUSH PRIVILEGES;"
  ufw delete deny 80/tcp >/dev/null 2>&1 || true
  if command -v certbot >/dev/null; then systemctl enable --now certbot.timer; fi
  swapon -a 2>/dev/null || true
  systemctl reload nginx
  echo "✅ Lab is healthy again"
}

case "${1:-list}" in
  list) list ;;
  1|2|3|4|5|6) "b$1"; echo "💥 Scenario $1 applied. Now diagnose it as if you were on a client's server." ;;
  reset) reset ;;
  *) echo "Unknown option"; list; exit 1 ;;
esac
