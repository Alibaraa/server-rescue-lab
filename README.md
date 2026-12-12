# 🛟 Server Rescue Lab

Real-world Linux web server incidents, **reproduced, diagnosed and fixed** on DigitalOcean.
Each incident includes a short video, the exact commands, the root cause, prevention, and the report I send to the client.

**Stack:** Ubuntu 24.04 · Nginx · PHP-FPM · MariaDB · WordPress · Let's Encrypt · UFW

| # | Incident | What the client sees | Video |
|---|---|---|---|
| 1 | [502 Bad Gateway](incidents/01-502-bad-gateway.md) | "502 Bad Gateway" on every page | LOOM_LINK |
| 2 | [Database connection error](incidents/02-database-connection-error.md) | "Error establishing a database connection" | LOOM_LINK |
| 3 | [Disk full](incidents/03-disk-full.md) | Can't log in, uploads fail | LOOM_LINK |
| 4 | [SSL not renewing](incidents/04-ssl-renewal-broken.md) | "Your connection is not private" | LOOM_LINK |
| 5 | [Out of memory](incidents/05-out-of-memory.md) | Site goes down randomly at peak times | LOOM_LINK |
| 6 | [Slow under traffic](incidents/06-slow-site.md) | 10+ second page loads, timeouts | LOOM_LINK |

## My process on a client server
1. **Snapshot / backup first**, before touching anything
2. **Read-only triage** with [`toolkit/diagnose.sh`](toolkit/diagnose.sh)
3. Find the **root cause**, not just restart services
4. Fix → test → monitor
5. Plain-English **report** + prevention steps

## Run the lab yourself
```bash
# On a fresh Ubuntu 24.04 Droplet (1 GB RAM), as root:
git clone https://github.com/YOUR_USER/server-rescue-lab && cd server-rescue-lab
bash setup/install-lab.sh                          # or: bash setup/install-lab.sh lab.example.com you@example.com
bash lab/break.sh list
bash lab/break.sh 1        # break it
bash lab/break.sh reset    # heal it
```

> ⚠️ `lab/break.sh` deliberately breaks things. Run it only on a throwaway lab server.

---
Need help with your server? → [Upwork profile](UPWORK_LINK)
