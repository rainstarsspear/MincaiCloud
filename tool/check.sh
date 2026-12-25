#!/bin/sh
export LC_ALL=C
echo "MincaiCloud preflight"
grep '^PRETTY_NAME=' /etc/os-release
uname -m
printf 'CPU: '; nproc
awk '/^(MemTotal|MemAvailable|SwapTotal):/ {printf "%s %.1f GiB\n",$1,$2/1048576}' /proc/meminfo
for d in / /www /var/lib/docker; do
 [ -d "$d" ] || continue
 df -Pk "$d" | awk -v d="$d" 'END{printf "%s free: %.1f GiB\n",d,$4/1048576}'
done
if command -v docker >/dev/null 2>&1; then
 docker --version
 docker info --format 'Engine {{.OSType}}/{{.Architecture}}' 2>/dev/null || echo 'Docker engine unavailable or permission denied'
 docker compose version 2>/dev/null || echo 'Compose unavailable'
 docker compose up --help 2>/dev/null | grep -q -- '--wait-timeout' && echo 'Compose wait: supported' || echo 'Compose wait: not confirmed'
else
 echo 'Docker CLI missing'
fi
for bin in chromium chromium-browser google-chrome node; do
 if command -v "$bin" >/dev/null 2>&1; then echo "$bin present"; fi
done
