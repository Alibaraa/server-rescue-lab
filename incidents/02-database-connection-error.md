# Incident 2: "Error establishing a database connection"

**Video:** LOOM_LINK

## Symptoms
WordPress shows a white page: **"Error establishing a database connection"**.

## Reproduce in the lab
```bash
bash lab/break.sh 2
```

## Diagnose
Three possible causes: the DB is down, the credentials are wrong, or the DB is corrupted. Check them in that order:
```bash
systemctl status mariadb                     # 1. Is the database running? → yes

cd /var/www/wordpress
wp config get DB_USER --allow-root           # 2. What credentials does WordPress use?
wp config get DB_NAME --allow-root
mysql -u wpuser -p"$(wp config get DB_PASSWORD --allow-root)" wordpress -e 'SELECT 1;'
# ERROR 1045 (28000): Access denied for user 'wpuser'@'localhost'
```

## Root cause
The database user's password no longer matches `wp-config.php`. In real life someone changed it in
phpMyAdmin or a hosting panel, or restored an old `wp-config.php`.

## Fix
Make the DB password match `wp-config.php` again. Don't edit the config, because other tools may depend on it:
```bash
PASS=$(wp config get DB_PASSWORD --allow-root --path=/var/www/wordpress)
mysql -e "ALTER USER 'wpuser'@'localhost' IDENTIFIED BY '${PASS}'; FLUSH PRIVILEGES;"
curl -s http://localhost | grep -o '<title>.*</title>'
```

## Prevent
- Keep credentials in one documented place (password manager).
- If the DB was down instead: check `journalctl -u mariadb` and disk/memory (see incidents 3 and 5).

## Client report (template)
> The site couldn't connect to its database because the database password had been changed but WordPress still had the old one. I restored the matching credentials, so no data was lost and the site is back online.
