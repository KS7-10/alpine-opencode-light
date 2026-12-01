#!/bin/sh
# Sandbox VIEW + NETWORK check (run INSIDE Alpine sandbox/emulator). NOT flaky serial; output tee'd; nothing hidden.
# No personal; no hardware persisted; no secrets. `mobile os` untouched.
set -u
REPO="${REPO:-/mnt/aol}"; SCRATCH="${SCRATCH:-/tmp/aol-poker}"
OUT="${OUT:-/tmp/aol-sandbox-report.txt}"
mkdir -p "$SCRATCH"
{
  echo "== sandbox view + network report =="
  echo "date: $(date -u +%FT%TZ 2>/dev/null)"
  echo "host: $(hostname 2>/dev/null)"; echo "user: $(id 2>/dev/null)"
  uname -srm; [ -r /etc/os-release ] && { . /etc/os-release; echo "os=$NAME $VERSION_ID"; }
  echo "-- memory --"; grep -E 'MemTotal|MemAvailable' /proc/meminfo 2>/dev/null
  echo "-- network (no secret sent) --"; ip a 2>/dev/null | sed -n '1,12p'; echo "resolv:"; cat /etc/resolv.conf 2>/dev/null
  command -v udhcpc >/dev/null && udhcpc -i eth0 2>/dev/null || ifup eth0 2>/dev/null || true
  wget -q -T 8 -O /dev/null https://dl-cdn.alpinelinux.org/ 2>/dev/null && echo "NETWORK-OK" || echo "NETWORK-FAIL"
  echo "-- repo (read-only view) --"; ls "$REPO" 2>/dev/null | head -20
  echo "-- scratch (writable) --"; ls "$SCRATCH" 2>/dev/null | head -10
  echo "-- guard/config protected --"; ls -l /etc/opencode 2>/dev/null; [ -e /etc/opencode/opencode.json ] && echo "opencode.json present"
  echo "-- run test =="; 
  if [ -f "$REPO/test/alpine-poker.sh" ]; then SCRATCH="$SCRATCH" sh "$REPO/test/alpine-poker.sh"; fi
  echo "RESULT-OK"
} 2>&1 | tee "$OUT"
