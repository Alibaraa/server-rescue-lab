# Incident 3: Disk full

**Video:** LOOM_LINK

## Symptoms
Weird, inconsistent errors: you can't log in to wp-admin, uploads and saving posts fail, the database refuses writes or won't start.

## Reproduce in the lab
```bash
bash lab/break.sh 3
```

## Diagnose
```bash
df -h                                          # / is 100% full
du -xh / --max-depth=1 2>/dev/null | sort -h | tail
du -xh /var/log --max-depth=1 | sort -h | tail
find / -xdev -type f -size +200M -exec ls -lh {} \; 2>/dev/null
ncdu -x /                                      # interactive view
lsof +L1                                       # deleted files still holding space
```

## Root cause
One log file grew until the disk filled up. In real life this is a debug log left on, `debug.log` in
`wp-content`, an un-rotated app log, or old backups.

## Fix
```bash
ls -lh /var/log/app-debug-dump.log
truncate -s 0 /var/log/app-debug-dump.log      # empty it (safer than rm if a process holds it open)
rm /var/log/app-debug-dump.log
systemctl restart mariadb php8.3-fpm
df -h
journalctl --vacuum-size=200M                  # also trim the systemd journal
```

## Prevent
Set up logrotate for the app log:
```bash
cat > /etc/logrotate.d/app <<'EOF'
/var/log/app-*.log {
    daily
    rotate 7
    compress
    missingok
    notifempty
    maxsize 100M
}
EOF
```
Also add an alert at 80% disk usage (DigitalOcean Monitoring → Alert policies).

## Client report (template)
> The server's disk was 100% full because a log file had grown to X GB, which stopped the database from saving data. I cleared it safely, set up automatic log rotation, and added an alert at 80% disk usage so this won't happen silently again.
