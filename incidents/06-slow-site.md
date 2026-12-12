# Incident 6: Site very slow under traffic

**Video:** LOOM_LINK

## Symptoms
Pages take 10+ seconds or time out (504) when traffic increases, but CPU isn't maxed.

## Reproduce in the lab
```bash
bash lab/break.sh 6
```

## Diagnose
```bash
curl -o /dev/null -s -w 'TTFB: %{time_starttransfer}s\n' http://localhost/   # slow
htop                                     # only ONE php-fpm worker busy, CPU mostly idle
tail -n 5 /var/log/php8.3-fpm.log
# WARNING: [pool www] server reached pm.max_children setting (1), consider raising it
grep -E '^pm' /etc/php/8.3/fpm/pool.d/www.conf
tail -n 5 /var/log/nginx/error.log       # upstream timed out
```

## Root cause
PHP-FPM can only handle one request at a time (`pm.max_children = 1`), so every visitor waits in a queue.
In real life it's usually the opposite of what people expect: the limit is too low for the traffic, or too
high for the RAM (which leads to incident 5).

## Fix
Size the workers from the RAM you can spare:
```bash
# average memory per php-fpm worker (MB)
ps -C php-fpm8.3 -o rss= | awk '{s+=$1} END {print s/NR/1024 " MB"}'
# max_children ≈ (RAM for PHP) / (avg worker MB) → e.g. 600 MB / 50 MB ≈ 12

sed -i -E 's/^pm = .*/pm = dynamic/; s/^pm.max_children = .*/pm.max_children = 12/' /etc/php/8.3/fpm/pool.d/www.conf
systemctl restart php8.3-fpm
curl -o /dev/null -s -w 'TTFB: %{time_starttransfer}s\n' http://localhost/
```
Bonus: add page caching (a caching plugin or Nginx `fastcgi_cache`) so most visitors never hit PHP.

## Measure before/after (great for the case study)
```bash
ab -n 500 -c 20 http://127.0.0.1/ | grep -E 'Requests per second|Time per request'
```

## Client report (template)
> Your site was slow because PHP could only handle 1 visitor at a time. I sized the PHP workers to your server's memory and enabled caching. Response time went from X s to Y s, and the server now handles Z requests/second (before: W).
