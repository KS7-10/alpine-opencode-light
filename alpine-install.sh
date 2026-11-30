#!/bin/sh
# Seamless install on stock/lightweight Alpine Linux. NOTHING personal; NOTHING hardware; NO secrets; NO local model.
# Public-repo install (temporary public for testing; can be switched back to private). OpenCode NOT offline.
#
#   curl -fsSL https://raw.githubusercontent.com/OWNER/alpine-opencode-light/main/alpine-install.sh | sh
#   wget -qO-  https://raw.githubusercontent.com/OWNER/alpine-opencode-light/main/alpine-install.sh | sh
# (OWNER = your GitHub owner; we don't embed personal info in the script. Replace OWNER.)
#
# OR run inside a checked-out repo:  sh alpine-install.sh   (uses local files; no network for repo)
set -eu

OWNER="${OWNER:-}"                         # your GitHub owner; no default personal value
REPO_SLUG="${REPO_SLUG:-alpine-opencode-light}"
REF="${REF:-main}"
PREFIX_DIR="${PREFIX_DIR:-/opt/alpine-opencode-light}"
STATE_DIR="${STATE_DIR:-/var/lib/alpine-opencode-light}"

[ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }

echo "[0] minimal Alpine packages (no systemd; no secrets)"
apk add --no-cache musl busybox apk-tools nodejs npm ca-certificates git openrc xz curl >/dev/null 2>&1 || true
NM=$(node -v 2>/dev/null | sed 's/^v//;s/\..*//' || echo 0); [ "${NM:-0}" -ge 22 ] 2>/dev/null || echo "WARNING: need Node >=22.18 (got $(node -v 2>/dev/null)); verify"
ulimit -Sn 1024 2>/dev/null || true   # helper-start on kernels without close_range (kernel>=5.9 recommended)

# get repo
TMPREPO=""
if [ -f ./install.sh ] && [ -f ./guard/src/policy.ts ]; then
  SRC="."
else
  [ -n "$OWNER" ] || { echo "set OWNER=<github-owner> (no personal default)"; exit 1; }
  TMPREPO=$(mktemp -d); trap 'rm -rf "$TMPREPO"' EXIT
  echo "[1] fetch repo $OWNER/$REPO_SLUG@$REF (no secret sent)"
  curl -fL "https://github.com/$OWNER/$REPO_SLUG/archive/refs/heads/$REF.tar.gz" | tar -xz -C "$TMPREPO"
  SRC=$(ls -d "$TMPREPO"/*/ | head -1)
fi

echo "[2] run install (read-only managed config + guard; no hardware probing; no secrets)"
( cd "$SRC" && PREFIX_DIR="$PREFIX_DIR" STATE_DIR="$STATE_DIR" sh ./install.sh )

echo "[3] slim musl opencode binary (upstream v1.19.6; pinned sha256; NOT strip; NOT local model)"
( cd "$SRC" && OUT=/tmp/aol-dist sh ./build/download-opencode-musl.sh ) || echo "builder needs curl+xz+sha256sum+tar; verify"
# install produced artifact for this arch
ARCH=$(uname -m); case "$ARCH" in aarch64|arm64) P=opencode-linux-arm64-musl;; *) P=opencode-linux-x64-musl;; esac
XZ="/tmp/aol-dist/$P.xz"
if [ -f "$XZ" ]; then
  mkdir -p "$PREFIX_DIR/bin"
  xz -dc "$XZ" > "$PREFIX_DIR/bin/opencode.new" && chmod 0555 "$PREFIX_DIR/bin/opencode.new" && mv "$PREFIX_DIR/bin/opencode.new" "$PREFIX_DIR/bin/opencode"
fi

echo
echo "== verify (honest) =="
"$PREFIX_DIR/bin/opencode" --version 2>/dev/null || echo "opencode --version not verified here; run on Alpine"
echo "npm test in repo: (cd $SRC && npm test)   # guard+broker; Node>=22.18"
echo
echo "DONE. NOTHING personal/secret/hardware written. OPENCODE NOT OFFLINE: needs network + model."
echo "  - start broker:  rc-service opencode-light start   (or: node $PREFIX_DIR/broker/broker.mjs)"
echo "  - run OpenCode:  $PREFIX_DIR/bin/opencode"
echo "  - free no-account default; logged-in better membership -> better models + higher rate limits: opencode auth login"
echo "  - offline poker test: SCRATCH=/tmp/aol-poker sh $SRC/test/alpine-poker.sh   (independent; no opencode needed)"
echo "  - seamless poker-on-opencode test: REPO=$SRC OPENCODE_BIN=$PREFIX_DIR/bin/opencode sh $SRC/test/qemu-poker-test.sh"
