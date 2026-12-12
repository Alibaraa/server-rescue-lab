# Incident 5: Out of memory, database killed

**Video:** LOOM_LINK

> Use a 1 GB RAM Droplet for this scenario.

## Symptoms
The site goes down at random times with **"Error establishing a database connection"**, often during traffic peaks.
Restarting fixes it for a while, then it happens again.

## Reproduce in the lab
```bash
bash lab/break.sh 5      # wait ~30 seconds
```

## Diagnose
```bash
systemctl status mariadb
# Main process exited, code=killed, status=9/KILL

journalctl -k | grep -iE 'out of memory|killed process' | tail
# Out of memory: Killed process 1234 (mariadbd)

free -h                   # little RAM, Swap: 0B
swapon --show             # nothing
ps aux --sort=-%mem | head
```

## Root cause
The server ran out of RAM and the Linux **OOM killer** killed the biggest process it could, which was the database.
There was no swap to absorb the spike.

## Fix
```bash
systemctl start mariadb

# Add a 1 GB swap file
fallocate -l 1G /swapfile && chmod 600 /swapfile
mkswap /swapfile && swapon /swapfile
echo '/swapfile none swap sw 0 0' >> /etc/fstab
sysctl vm.swappiness=10 && echo 'vm.swappiness=10' > /etc/sysctl.d/99-swap.conf

# Right-size MariaDB for a small server
printf '[mysqld]\ninnodb_buffer_pool_size=128M\n' > /etc/mysql/mariadb.conf.d/99-small-server.cnf
systemctl restart mariadb
```
Then find what used the memory: too many PHP-FPM workers (see incident 6), a plugin, or a cron job.

## Prevent
- Always configure swap on small Droplets.
- Add a memory alert at 85% (DigitalOcean Monitoring).
- If memory is still tight after tuning, resize the Droplet. Recommend this to the client honestly.

## Client report (template)
> The site went down because the server ran out of memory and Linux shut down the database to protect itself. I added swap space, tuned the database for your server size, and set a memory alert. If traffic keeps growing, upgrading to a 2 GB server (about $X/month more) would give you comfortable headroom.
