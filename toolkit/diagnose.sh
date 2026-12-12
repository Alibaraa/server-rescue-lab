#!/usr/bin/env bash
# Read-only first-look triage for a Linux web server. Changes NOTHING.
# Safe to run on a client's server at the start of a job:
#   curl -sSL https://raw.githubusercontent.com/YOUR_USER/server-rescue-lab/main/toolkit/diagnose.sh | sudo bash
# Tip: save the output and attach it to your report for the client.

h() { printf '\n\033[1;34m== %s ==\033[0m\n' "$1"; }
have() { command -v "$1" >/dev/null 2>&1; }

h "System"
hostnamectl 2>/dev/null | grep -E 'Operating System|Kernel' || uname -a
uptime

h "Memory"
free -h
swapon --show 2>/dev/null | grep -q . || echo "⚠️  No swap configured"

h "Disk space"
df -h -x tmpfs -x devtmpfs -x squashfs
df --output=pcent,target -x tmpfs -x devtmpfs -x squashfs | awk 'NR>1 && int($1)>=90 {print "⚠️  " $2 " is " $1 " full"}'
h "Inodes"
df -i -x tmpfs -x devtmpfs -x squashfs | awk 'NR==1 || int($5)>=90'
have lsof && { n=$(lsof +L1 2>/dev/null | tail -n +2 | wc -l); [[ $n -gt 0 ]] && echo "⚠️  $n deleted files still held open (space not freed) — check: lsof +L1"; }

h "Top processes (CPU / memory)"
ps -eo pid,user,%cpu,%mem,rss,comm --sort=-%mem | head -8

h "Failed systemd units"
systemctl --failed --no-legend || true

h "Web stack services"
for s in nginx apache2 mariadb mysql php*-fpm redis-server; do
  for unit in $(systemctl list-unit-files --no-legend "${s}.service" 2>/dev/null | awk '{print $1}'); do
    printf '%-22s %s\n' "$unit" "$(systemctl is-active "$unit")"
  done
done

h "Listening ports"
ss -tulpn 2>/dev/null | awk 'NR==1 || /LISTEN/' | head -20

h "Nginx config test"
have nginx && nginx -t 2>&1 | tail -2

h "Last Nginx errors"
tail -n 15 /var/log/nginx/error.log 2>/dev/null || echo "no nginx error log"

h "PHP-FPM warnings"
for f in /var/log/php*-fpm.log; do [[ -f $f ]] && grep -E 'WARNING|ERROR' "$f" | tail -n 5; done

h "Out-of-memory kills (last 7 days)"
journalctl -k --since "7 days ago" 2>/dev/null | grep -iE 'out of memory|oom-kill|killed process' | tail -n 5 || true

h "SSL certificates"
if [[ -d /etc/letsencrypt/live ]]; then
  for c in /etc/letsencrypt/live/*/cert.pem; do
    [[ -f $c ]] || continue
    end=$(openssl x509 -enddate -noout -in "$c" | cut -d= -f2)
    days=$(( ( $(date -d "$end" +%s) - $(date +%s) ) / 86400 ))
    flag=""; [[ $days -lt 14 ]] && flag="⚠️ "
    echo "${flag}$(basename "$(dirname "$c")"): expires in $days days ($end)"
  done
  systemctl is-active certbot.timer >/dev/null 2>&1 || systemctl is-active snap.certbot.renew.timer >/dev/null 2>&1 \
    || echo "⚠️  No active certbot renewal timer"
else
  echo "No Let's Encrypt certificates found"
fi

h "Firewall"
have ufw && ufw status 2>/dev/null | head -15

h "Recent SSH login failures"
journalctl -u ssh -u sshd --since "24 hours ago" 2>/dev/null | grep -c 'Failed password' | xargs echo "Failed SSH passwords in last 24h:"

echo
echo "Done. Nothing was changed on this server."
