#!/bin/sh
# Run INSIDE a minimal stock Alpine Linux VM (4 GB). NO secrets, NO personal/hardware data persisted.
# Prints a compact PASS/WARN/FAIL report to console only. Does NOT write to the repo.
set -u
REPO="${REPO:-$PWD}"
ok=0; warn=0; fail=0
p(){ printf '  PASS %s\n' "$1"; ok=$((ok+1)); }
w(){ printf '  WARN %s\n' "$1"; warn=$((warn+1)); }
f(){ printf '  FAIL %s\n' "$1"; fail=$((fail+1)); }
h(){ printf '\n== %s ==\n' "$1"; }

h "OS / kernel / arch"
[ -r /etc/os-release ] && { . /etc/os-release; echo "  os=$NAME $VERSION_ID"; } || w "no /etc/os-release"
uname -srm
ARCH=$(uname -m); case "$ARCH" in x86_64|amd64) A=x64;; aarch64|arm64) A=arm64;; *) w "arch=$ARCH";; esac
KREL=$(uname -r); echo "  kernel=$KREL"
KMAJ=${KREL%%.*}; KREST=${KREL#*.}; KMIN=${KREST%%.*}; KMIN=${KMIN%%[!0-9]*}
if [ "${KMAJ:-0}" -gt 5 ] || { [ "${KMAJ:-0}" -eq 5 ] && [ "${KMIN:-0}" -ge 9 ]; }; then p "kernel>=5.9"; else w "kernel<5.9; rely on ulimit -Sn 1024"; fi

h "musl / libc"
if ls /lib/ld-musl-* >/dev/null 2>&1; then p "musl libc"; else w "not musl (Alpine expected)"; fi

h "memory (4 GB target; console only, not stored)"
grep -E 'MemTotal|MemAvailable|SwapTotal' /proc/meminfo 2>/dev/null || w "no /proc/meminfo"
MT=$(awk '/MemTotal/{print int($2/1024)}' /proc/meminfo 2>/dev/null || echo 0)
if [ "${MT:-0}" -ge 3000 ] 2>/dev/null; then p "RAM>=~3GB"; else w "RAM<3GB; 4 GB VM recommended"; fi

h "limits"
if ulimit -Sn 1024 2>/dev/null; then p "ulimit -Sn 1024 ok"; else w "ulimit failed"; fi
echo "  nofile=$(ulimit -Sn 2>/dev/null)"
grep NoNewPrivs /proc/self/status 2>/dev/null || true

h "node >= 22.18"
if command -v node >/dev/null; then
  NV=$(node -v | sed 's/^v//'); NM=${NV%%.*}; NREST=${NV#*.}; NMIN=${NREST%%.*}; NMIN=${NMIN%%[!0-9]*}
  echo "  node=v$NV"
  if [ "${NM:-0}" -gt 22 ] || { [ "${NM:-0}" -eq 22 ] && [ "${NMIN:-0}" -ge 18 ]; }; then p "node>=22.18"; else f "node<22.18"; fi
else f "node not found"; fi

h "slim opencode"
if command -v opencode >/dev/null; then opencode --version 2>/dev/null && p "opencode present" || w "opencode --version failed"; else w "opencode binary not installed (build script provided; not required for guard tests)"; fi

h "guard + broker tests"
if command -v node >/dev/null && [ -d "$REPO" ]; then
  cd "$REPO" || f "cannot cd $REPO"
  if node --test "guard/test/*.test.ts" "broker/test/*.test.mjs" >/tmp/aol-test.out 2>&1; then p "guard+broker tests"; tail -n 6 /tmp/aol-test.out; else f "tests failed"; tail -n 20 /tmp/aol-test.out; fi
  node --check broker/broker.mjs 2>/dev/null && p "node --check broker" || w "broker check skipped"
fi

h "no secrets / no personal / no hardware committed"
if command -v git >/dev/null && git -C "$REPO" rev-parse >/dev/null 2>&1; then
  if git -C "$REPO" grep -nIE 'gho_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|BEGIN (RSA |OPENSSH |EC |DSA )?PRIVATE KEY-----' -- ':!guard/src/redact.ts' ':!guard/test' ':!.github' | grep .; then f "secret-like content"; else p "no secrets"; fi
fi

h "free + logged-in (manual; NO secret entered here)"
echo "  default free no-account; then: opencode auth login ; /model ; verify better models + higher rate limits."
echo "  NOT checked automatically; requires network + your membership. No token read or printed."

printf '\nRESULT ok=%s warn=%s fail=%s\n' "$ok" "$warn" "$fail"
[ "$fail" -eq 0 ]
