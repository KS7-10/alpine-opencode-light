#!/bin/sh
# Run INSIDE a NETWORKED minimal stock Alpine Linux VM (QEMU; 4 GB). 
# OpenCode (NOT offline; needs network + a model) creates an OFFLINE Texas Hold'em game in a SCRATCH dir,
# then we test it. Nothing is created on the host; repo read-only; NO secrets; NO personal info.
# This harness does NOT fake results: if OpenCode can't run / no model auth / no network, it says so.
set -u
REPO="${REPO:-/mnt/aol}"                 # read-only repo mount
SCRATCH="${SCRATCH:-/tmp/aol-poker}"     # game created HERE (inside VM), not on host, not in repo
OPENCODE_BIN="${OPENCODE_BIN:-opencode}" # slim musl binary or stock; we do NOT assume it exists
MODEL="${OPENCODE_MODEL:-}"              # optional; empty = OpenCode default (free no-account) — VERIFY
PROMPT="${PROMPT:-Create an OFFLINE Texas Hold'em poker game script for stock Alpine + Node >=22.18. Single self-contained holdem.mjs, no network, no deps, no secrets. Include: 52-card deck, seeded shuffle, hole cards, flop/turn/river, EXACT best-5-of-7 hand evaluator (high-card..straight-flush incl. wheel, kickers), side pots (short stacks, folded contribute but can't win), tie split + odd-chip, chip conservation, offline deterministic simulate CLI. Also write holdem.test.mjs with node:test incl known vectors + side-pot + conservation tests.}"
ok=0; warn=0; fail=0
p(){ printf '  PASS %s\n' "$1"; ok=$((ok+1)); }
w(){ printf '  WARN %s\n' "$1"; warn=$((warn+1)); }
f(){ printf '  FAIL %s\n' "$1"; fail=$((fail+1)); }
h(){ printf '\n== %s ==\n' "$1"; }

h "network (OpenCode needs it; game will be offline)"
if ip a 2>/dev/null | grep -q 'inet 10\.0\.2\.' || ip a 2>/dev/null | grep -qE 'inet (10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.)'; then p "eth0 has IP"; else
  w "no IP; trying udhcpc"; udhcpc -i eth0 2>/dev/null || ifup eth0 2>/dev/null || true
fi
echo 'nameserver 10.0.2.3' > /etc/resolv.conf 2>/dev/null || true
echo "nameserver 8.8.8.8" >> /etc/resolv.conf 2>/dev/null || true
# real reachability test (NO secret sent)
if command -v wget >/dev/null; then wget -q -T 8 -O /dev/null https://dl-cdn.alpinelinux.org/ 2>/dev/null && p "internet reachable" || w "no internet"; fi

h "packages"
command -v node >/dev/null || apk add --no-cache nodejs npm ca-certificates >/dev/null 2>&1 || true
command -v node >/dev/null && p "node $(node -v)" || f "node missing"
command -v git >/dev/null || apk add --no-cache git >/dev/null 2>&1 || true

h "opencode (slim musl / stock; NOT assumed)"
if ! command -v "$OPENCODE_BIN" >/dev/null; then
  w "opencode not found; installing stock 'opencode' if available"
  apk add --no-cache opencode >/dev/null 2>&1 || w "no opencode package; provide slim musl binary via OPENCODE_BIN + our build script"
fi
if command -v "$OPENCODE_BIN" >/dev/null; then "$OPENCODE_BIN" --version 2>/dev/null && p "opencode runs" || w "opencode --version failed"; else f "opencode not available"; fi

h "opencode creates OFFLINE poker inside VM scratch"
mkdir -p "$SCRATCH"; cd "$SCRATCH" || f "no scratch"
# apply our slim managed config + guard if shipped
export OPENCODE_DISABLE_AUTOUPDATE=1 OPENCODE_DISABLE_PROJECT_CONFIG=1
export OPENCODE_LIGHT_WORKSPACE="$SCRATCH"
[ -n "$MODEL" ] && export OPENCODE_MODEL="$MODEL"
if command -v "$OPENCODE_BIN" >/dev/null; then
  # non-interactive; OPENCODE MAY NOT SUPPORT 'run' or model auth in your build — capture honestly
  if "$OPENCODE_BIN" run "$PROMPT" > /tmp/aol-opencode-run.log 2>&1; then p "opencode run returned 0"; else w "opencode run failed; see /tmp/aol-opencode-run.log"; fi
  tail -n 15 /tmp/aol-opencode-run.log 2>/dev/null
fi

h "created artifacts (inside VM only)"
ls -la "$SCRATCH" 2>/dev/null | head -20
GAME=$(ls "$SCRATCH"/holdem.mjs "$SCRATCH"/*.mjs 2>/dev/null | head -1)

h "test the generated OFFLINE poker (no network)"
if [ -n "${GAME:-}" ] && [ -f "$GAME" ]; then
  # OFFLINE check: no network imports in generated game
  if grep -nE 'https?://|require\(["'"'"']net|from ["'"'"']net|fetch\(|child_process' "$GAME" | head -3; then w "game references network/child_process; not fully offline"; else p "no network in game"; fi
  node --check "$GAME" 2>/dev/null && p "node --check" || f "syntax"
  if [ -f "$SCRATCH/holdem.test.mjs" ]; then
    node --test "$SCRATCH/holdem.test.mjs" >/tmp/aol-poker-test.out 2>&1 && p "generated tests pass" || { f "generated tests fail"; tail -n 25 /tmp/aol-poker-test.out; }
  else w "no generated test file; quality can't be auto-verified"; fi
else
  w "no game produced; cannot test (opencode/model/network missing?)"
fi

h "run generated game offline once"
if [ -n "${GAME:-}" ] && [ -f "$GAME" ]; then node "$GAME" 2 2>/dev/null | head -5 || w "game run failed"; fi

printf '\nRESULT ok=%s warn=%s fail=%s\n' "$ok" "$warn" "$fail"
[ "$fail" -eq 0 ]
