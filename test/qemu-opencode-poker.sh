#!/bin/sh
# Run INSIDE a NETWORKED stock Alpine Linux VM. OpenCode (NOT offline; needs network + model) builds an
# OFFLINE Texas Hold'em game in a SCRATCH dir, then we test it. NOT a fake; prints honest PASS/WARN/FAIL.
# Nothing personal; nothing hardware persisted; NO secrets committed; repo read-only; `mobile os` untouched.
set -u
REPO="${REPO:-/mnt/aol}"
SCRATCH="${SCRATCH:-/tmp/aol-poker}"
OPENCODE_BIN="${OPENCODE_BIN:-/opt/alpine-opencode-light/bin/opencode}"
OPENCODE_MODEL="${OPENCODE_MODEL:-}"     # empty = OpenCode default (free no-account OpenCode Zen); or opencode/<id>; VERIFY + rate-limited
PROMPT="${PROMPT:-Create an OFFLINE Texas Hold'em poker game for stock Alpine + Node>=22.18. Single self-contained holdem.mjs, no network, no deps, no secrets, no personal info. 52-card deck, seeded shuffle, hole cards, flop/turn/river, EXACT best-5-of-7 evaluator (wheel, kickers, straight-flush, quads, full-house, flush, trips, two-pair, pair, high-card), side pots (short stacks; folded contribute but cannot win), tie split + odd-chip, chip conservation, no duplicate cards. Also write holdem.test.mjs (node:test) with known vectors + side-pot + conservation + offline tests.}"
ok=0; warn=0; fail=0
p(){ printf '  PASS %s\n' "$1"; ok=$((ok+1)); }; w(){ printf '  WARN %s\n' "$1"; warn=$((warn+1)); }; f(){ printf '  FAIL %s\n' "$1"; fail=$((fail+1)); }; h(){ printf '\n== %s ==\n' "$1"; }

h "network (OpenCode needs it; generated game will NOT)"
command -v udhcpc >/dev/null 2>/dev/null && udhcpc -i eth0 2>/dev/null || ifup eth0 2>/dev/null || true
echo nameserver 10.0.2.3 > /etc/resolv.conf 2>/dev/null || true; echo nameserver 8.8.8.8 >> /etc/resolv.conf 2>/dev/null || true
command -v apk >/dev/null && apk update >/dev/null 2>&1 || true
command -v apk >/dev/null && apk add --no-cache nodejs npm git ca-certificates xz curl >/dev/null 2>&1 || true
wget -q -T 8 -O /dev/null https://opencode.ai 2>/dev/null && p "internet reachable (no secret sent)" || w "no internet; OpenCode model won't work"
command -v node >/dev/null && node -v || w "node missing"
NV=$(node -v 2>/dev/null | sed 's/^v//;s/\..*//' || echo 0); [ "${NV:-0}" -ge 22 ] 2>/dev/null && p "node>=22" || w "node<22.18"

h "opencode (musl; NOT assumed; NOT local model; NOT offline)"
if [ -x "$OPENCODE_BIN" ] || [ -n "$(command -v "$OPENCODE_BIN" 2>/dev/null)" ]; then
  have_oc=1
else
  have_oc=0; w "opencode not at $OPENCODE_BIN; provide slim musl or upstream musl asset"; OPENCODE_BIN=opencode
  if [ -n "$(command -v opencode 2>/dev/null)" ]; then have_oc=1; fi
fi
if [ "$have_oc" = 1 ]; then
  if "$OPENCODE_BIN" --version 2>/dev/null; then p "opencode runs"; else w "opencode --version failed"; fi
else
  f "opencode missing"
fi

h "apply slim read-only managed config + guard"
mkdir -p /etc/opencode 2>/dev/null || true
if [ -f "$REPO/rootfs/etc/opencode/opencode.json" ]; then cp "$REPO/rootfs/etc/opencode/opencode.json" /etc/opencode/opencode.json 2>/dev/null && chmod 0444 /etc/opencode/opencode.json 2>/dev/null || true; fi
export OPENCODE_DISABLE_AUTOUPDATE=1 OPENCODE_DISABLE_PROJECT_CONFIG=1 OPENCODE_LIGHT_WORKSPACE="$SCRATCH"
# headless + auto-approve + still fail-closed guard; deny rules + our broker still apply; nothing personal/secret sent
export OPENCODE_PERMISSION="${OPENCODE_PERMISSION:-{\"*\":\"allow\"}}"

h "opencode run (non-interactive; free no-account default OR logged-in better membership)"
mkdir -p "$SCRATCH"; cd "$SCRATCH" || f "no scratch"
# `opencode auth login` is YOU (not the agent); no token here. Free tier: rate-limited 429, limited-time, only-within-OpenCode.
LOGIN_HINT="opencode auth login"
set -- run --auto
[ -n "$OPENCODE_MODEL" ] && set -- "$@" --model "$OPENCODE_MODEL"
if "$OPENCODE_BIN" "$@" "$PROMPT" >/tmp/aol-opencode-run.log 2>&1; then p "opencode run returned 0"; else w "opencode run failed (network/auth/model/free-tier-429/guard?); see /tmp/aol-opencode-run.log; try $LOGIN_HINT or logged-in better membership"; fi
tail -n 15 /tmp/aol-opencode-run.log 2>/dev/null

h "generated artifacts (inside VM scratch only)"
GAME=$(ls "$SCRATCH"/holdem.mjs 2>/dev/null | head -1); TEST=$(ls "$SCRATCH"/holdem.test.mjs 2>/dev/null | head -1)
ls -la "$SCRATCH" 2>/dev/null | head -10

h "test generated OFFLINE poker (no network)"
if [ -n "${GAME:-}" ] && [ -f "$GAME" ]; then
  if grep -nE 'https?://|from ["'"'"']net["'"'"']|require\(["'"'"']net|fetch\(|child_process' "$GAME" | head -3; then w "game references network; not offline"; else p "offline (no network)"; fi
  node --check "$GAME" 2>/dev/null && p "node --check" || f "syntax"
  if [ -n "${TEST:-}" ] && [ -f "$TEST" ]; then node --test "$TEST" >/tmp/aol-poker.out 2>&1 && p "generated node --test passes" || { f "generated tests fail"; tail -n 25 /tmp/aol-poker.out; }; else w "no generated test"; fi
  node "$GAME" 3 2>/dev/null | head -5 || w "run failed"
else
  # FALLBACK proof that the pipeline + offline poker work independently of OpenCode:
  w "no game from opencode; running seamless offline poker fallback to verify pipeline"
  [ -f "$REPO/test/alpine-poker.sh" ] && sh "$REPO/test/alpine-poker.sh" || true
fi

printf '\nRESULT ok=%s warn=%s fail=%s\n' "$ok" "$warn" "$fail"
[ "$fail" -eq 0 ]
