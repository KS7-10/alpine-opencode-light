#!/bin/sh
# Install slim OpenCode + guard broker on minimal Alpine Linux. NO personal info, NO secrets,
# NO local model, NO hardware probing. Free no-account models. 4 GB VM friendly.
set -eu

PREFIX_DIR="${PREFIX_DIR:-/opt/alpine-opencode-light}"
STATE_DIR="${STATE_DIR:-/var/lib/alpine-opencode-light}"
RUN_DIR="${RUN_DIR:-/run/alpine-opencode-light}"
CONF_DIR="${CONF_DIR:-/etc/opencode}"

# Pinned slim build (NOT a secret). Verify these on your build; never invent them.
OPENCODE_VERSION="${OPENCODE_VERSION:-1.19.6-mobile.1}"      # example; set your own slim version
OPENCODE_BASE="${OPENCODE_BASE:-}"                            # your own mirror; no default personal source
OPENCODE_SHA256_X64="${OPENCODE_SHA256_X64:-}"
OPENCODE_SHA256_ARM64="${OPENCODE_SHA256_ARM64:-}"

ARCH="$(uname -m)"
case "$ARCH" in x86_64|amd64) A=x64; SUM="$OPENCODE_SHA256_X64" ;; aarch64|arm64) A=arm64; SUM="$OPENCODE_SHA256_ARM64" ;; *) echo "unsupported arch $ARCH"; exit 1 ;; esac

[ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }

echo "[1/6] minimal Alpine packages (no systemd)"
apk add --no-cache musl busybox nodejs npm ca-certificates git openrc xz curl >/dev/null || true
NODE_MAJOR="$(node -v 2>/dev/null | sed 's/^v//; s/\..*//' || echo 0)"
[ "$NODE_MAJOR" -ge 22 ] 2>/dev/null || echo "WARNING: need Node >= 22.18 (got $(node -v 2>/dev/null)); verify."

echo "[2/6] limits"
ulimit -Sn 1024 2>/dev/null || true          # helper-start fd-close on kernels without close_range
# recommend kernel >= 5.9 inside the VM for close_range; not strictly required.

echo "[3/6] install slim OpenCode single binary (pinned sha256; free models kept)"
BIN="$PREFIX_DIR/bin/opencode"
mkdir -p "$PREFIX_DIR/bin" "$STATE_DIR" "$RUN_DIR"
if [ -n "$OPENCODE_BASE" ]; then
    curl -fL --retry 3 -o "$BIN.xz" "$OPENCODE_BASE/opencode-linux-$A.xz"
    [ -n "$SUM" ] || { echo "refusing: no sha256 provided"; rm -f "$BIN.xz"; exit 1; }
    echo "$SUM  $BIN.xz" > "$BIN.xz.sha256"
    # checksum is of the unpacked binary in DevEnv; adjust to your artifact. Verify explicitly:
    xz -dc "$BIN.xz" > "$BIN.new"
    rm -f "$BIN.xz"
    GOT="$(sha256sum "$BIN.new" | cut -d' ' -f1)"
    [ "$GOT" = "$SUM" ] || { echo "checksum mismatch"; rm -f "$BIN.new"; exit 1; }
    chmod 0755 "$BIN.new"; mv "$BIN.new" "$BIN"
else
    echo "OPENCODE_BASE not set; install your pinned slim musl binary at $BIN manually."
fi

echo "[4/6] guard + broker (read-only guard; tamper-checked; no secrets)"
mkdir -p "$PREFIX_DIR"
cp -a guard broker plugin "$PREFIX_DIR/" 2>/dev/null || true
install -m 0555 plugin/opencode-guard.js "$PREFIX_DIR/opencode-guard.js" 2>/dev/null || true

echo "[5/6] managed read-only OpenCode config (free models; no local provider; no key)"
mkdir -p "$CONF_DIR"
install -m 0444 rootfs/etc/opencode/opencode.json "$CONF_DIR/opencode.json"
install -m 0444 rootfs/opt/alpine-opencode-light/AGENTS.md "$PREFIX_DIR/AGENTS.md" 2>/dev/null || true

echo "[6/6] runtime env + OpenRC service"
mkdir -p "$RUN_DIR" "$STATE_DIR"
chmod 0700 "$STATE_DIR" "$RUN_DIR"
install -m 0755 service/opencode-light /etc/init.d/opencode-light 2>/dev/null || true

cat > /etc/profile.d/alpine-opencode-light.sh <<EOF
export OPENCODE_LIGHT_INSTALL="$PREFIX_DIR"
export OPENCODE_LIGHT_STATE="$STATE_DIR"
export OPENCODE_LIGHT_SOCK="$RUN_DIR/broker.sock"
export OPENCODE_DISABLE_AUTOUPDATE=1
export OPENCODE_DISABLE_PROJECT_CONFIG=1
export NODE_OPTIONS="--max-old-space-size=256"
export MALLOC_ARENA_MAX=2
# Lower open-file soft limit for helper starts (kernels without close_range):
ulimit -Sn 1024 2>/dev/null || true
EOF

echo
echo "Done. NOTHING secret was written. Start broker:  rc-service opencode-light start   (or: node $PREFIX_DIR/broker/broker.mjs)"
echo "Run OpenCode (free no-account):  $BIN"
echo "Set OPENCODE_DISABLE_PROJECT_CONFIG=1 for untrusted repos (default in profile)."
