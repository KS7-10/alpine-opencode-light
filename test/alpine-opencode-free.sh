#!/bin/sh
# Test a FREE OpenCode Zen model inside Alpine. NOT "opencode3" (no official OpenCode 3; OpenCode 1.19.6 here).
# OpenCode NOT offline; needs network + provider; free no-account OR logged-in better membership; no local model.
# Nothing personal; nothing secret printed/committed; no hardware persisted; `mobile os` untouched.
set -u
OPENCODE_BIN="${OPENCODE_BIN:-opencode}"
# Free, no-account OpenCode Zen ids (VERIFY LIVE; list ROTATES; `opencode models`; not invented; can `429`).
# recommended: opencode/mimo-v2.6-flash-free ; alt: opencode/deepseek-v4.1-flash-free ; opencode/big-pickle ...
OPENCODE_MODEL="${OPENCODE_MODEL:-opencode/mimo-v2.6-flash-free}"
SCRATCH="${SCRATCH:-/tmp/aol-free}"; REPO="${REPO:-/mnt/aol}"

command -v apk >/dev/null 2>/dev/null && { apk add --no-cache nodejs npm git ca-certificates xz curl >/dev/null 2>&1 || true; }
command -v udhcpc >/dev/null 2>/dev/null && udhcpc -i eth0 2>/dev/null || ifup eth0 2>/dev/null || true
echo nameserver 10.0.2.3 > /etc/resolv.conf 2>/dev/null || true; echo nameserver 8.8.8.8 >> /etc/resolv.conf 2>/dev/null || true

export OPENCODE_DISABLE_AUTOUPDATE=1 OPENCODE_DISABLE_PROJECT_CONFIG=1
# OPENCODE_DISABLE_FREE_MODELS=1 would HIDE free; we do NOT set it. `opencode auth login` optional (you, not agent).

echo "== Alpine + opencode version (no model needed) =="
uname -srm; [ -r /etc/os-release ] && { . /etc/os-release; echo "os=$NAME $VERSION_ID"; }; ls /lib/ld-musl-* 2>/dev/null && echo MUSL-OK
"$OPENCODE_BIN" --version 2>/dev/null || echo "opencode not found at $OPENCODE_BIN; provide musl opencode"

echo "== network + free provider reachability (no secret sent) =="
wget -q -T 8 -O /dev/null https://opencode.ai/zen/v1/models 2>/dev/null && echo NETWORK-OK || echo NETWORK-FAIL
echo "free model list (verify live): $OPENCODE_MODEL ; https://opencode.ai/zen/v1/models"

echo "== `opencode run` with FREE model (non-interactive; honest) =="
mkdir -p "$SCRATCH"; cd "$SCRATCH" || exit 1
# FREE TIER CAN `429`; ONLY INSIDE OPENCODE; LIMITED TIME; NOT A FREE API. Our guard still applies (fail-closed).
if "$OPENCODE_BIN" run --auto --model "$OPENCODE_MODEL" "Reply with the single word OK. Do not use tools." >/tmp/aol-free.log 2>&1; then
  echo "opencode run returned 0"; tail -n 8 /tmp/aol-free.log
else
  echo "opencode run failed (network/provider/free-429/guard/unknown-model?); see /tmp/aol-free.log"
  echo "free tier: 'Free usage limit reached. Subscribe to OpenCode Go' / 429; verify model id + `opencode auth login` or better membership"
  tail -n 12 /tmp/aol-free.log
fi
