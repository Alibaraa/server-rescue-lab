# Incident 4: SSL certificate not renewing

**Video:** LOOM_LINK

> Needs a domain. Run `setup/install-lab.sh your.domain you@email` first. A free subdomain works.

## Symptoms
The browser shows **"Your connection is not private"** (expired certificate), or `http://` links stop working.
Let's Encrypt certificates last 90 days, so renewal problems show up suddenly months after setup.

## Reproduce in the lab
```bash
bash lab/break.sh 4
```

## Diagnose
```bash
certbot certificates                     # expiry date and days left
systemctl list-timers | grep -i certbot  # is auto-renewal scheduled? → nothing
systemctl status certbot.timer           # disabled
certbot renew --dry-run                  # fails: timeout during connect
ufw status numbered                      # DENY 80/tcp at the top
```

## Root cause
Two problems together:
1. The renewal timer was disabled, so nothing tries to renew.
2. Port 80 is blocked, so Let's Encrypt can't reach the server for the HTTP challenge even when renewal runs.

Both happen in real life after "security hardening" done without understanding certbot.

## Fix
```bash
ufw delete deny 80/tcp
systemctl enable --now certbot.timer
certbot renew --dry-run                  # "Congratulations, all simulated renewals succeeded"
certbot renew                            # renew now if close to expiry
systemctl reload nginx
```

## Prevent
- Keep port 80 open (Nginx redirects it to HTTPS anyway).
- Monitor certificate expiry (Uptime Kuma can alert at 14 days).

## Client report (template)
> Your SSL certificate stopped renewing because the automatic renewal was disabled and port 80 was blocked by the firewall. I re-enabled renewal, opened the port Let's Encrypt needs, and confirmed with a test renewal. I also set an alert 14 days before any future expiry.
