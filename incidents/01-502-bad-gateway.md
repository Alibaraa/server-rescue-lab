# Incident 1: 502 Bad Gateway

**Video:** LOOM_LINK

## Symptoms
The site shows **"502 Bad Gateway"** from Nginx on every page. Static files might still load.

## Reproduce in the lab
```bash
bash lab/break.sh 1
```

## Diagnose
```bash
tail -n 20 /var/log/nginx/error.log
# connect() to unix:/run/php/php8.3-fpm.sock failed (2: No such file or directory)

systemctl status php8.3-fpm          # running... so PHP itself is up
ls -l /run/php/                      # which socket actually exists?
grep -E '^listen' /etc/php/8.3/fpm/pool.d/www.conf
grep -R fastcgi_pass /etc/nginx/sites-enabled/
```

## Root cause
Nginx and PHP-FPM disagree on the socket path. Nginx sends PHP requests to a socket that doesn't exist.
In real life this happens after a **PHP version upgrade** (php7.4 → php8.3) or a copied config.

## Fix
Point both sides at the same socket, test, then reload:
```bash
sed -i 's|^listen = .*|listen = /run/php/php8.3-fpm.sock|' /etc/php/8.3/fpm/pool.d/www.conf
systemctl restart php8.3-fpm
nginx -t && systemctl reload nginx
curl -I http://localhost      # HTTP/1.1 200 OK
```

## Prevent
- After any PHP upgrade, check `fastcgi_pass` in every Nginx site.
- Add uptime monitoring so you hear about the 502 before customers do.

## Client report (template)
> Your site returned 502 errors because Nginx was sending requests to an old PHP socket (left over from a PHP upgrade). I aligned the configuration, tested it, and the site is back up. Downtime fixed in X minutes. I recommend uptime monitoring so we're alerted immediately next time.
