#!/bin/sh
# Produce a slim musl `opencode` binary artifact for LIGHTWEIGHT Linux (Alpine esp.; any musl/glibc-less
# or musl distro; x86_64 + aarch64; baseline-x64 for old CPUs). Runs on stock Alpine + apk.
# NOTHING personal; NOTHING hardware-specific; NO secrets; NO local model. OpenCode itself is NOT offline.
#
# Source: upstream OpenCode v1.19.6 (anomalyco/opencode), which SHIPS musl assets:
#   opencode-linux-x64-musl.tar.gz / opencode-linux-arm64-musl.tar.gz / opencode-linux-x64-baseline-musl.tar.gz
# We do NOT rebuild a fork; slimness = upstream musl + our managed read-only opencode.json + guard +
# OPENCODE_DISABLE_AUTOUPDATE=1 + OPENCODE_DISABLE_PROJECT_CONFIG=1 + no local model. (mobile os's
# 1.19.6-mobile.1 slim fork source isn't in this repo; NOT reproduced.)
#
# NOTE: do NOT `strip` a Bun single-file binary (embedded data can be corrupted); xz-compress instead.
# NOTE: verify `opencode --version` on the target Alpine + arch before trusting. Pin sha256.
set -eu

OC_VERSION="${OC_VERSION:-1.19.6}"
OC_TAG="${OC_TAG:-v$OC_VERSION}"
OC_REPO="${OC_REPO:-https://github.com/anomalyco/opencode}"   # verified tag v1.19.6 -> f4e363c...
OC_BASE="${OC_BASE:-$OC_REPO/releases/download/$OC_TAG}"
OUT="${OUT:-dist}"
INSTALL_DIR="${INSTALL_DIR:-/opt/alpine-opencode-light/bin}"
ARCH="$(uname -m)"

case "$ARCH" in
  x86_64|amd64)  PKG=opencode-linux-x64-musl; A=x64 ;;
  aarch64|arm64) PKG=opencode-linux-arm64-musl; A=arm64 ;;
  *) echo "unsupported arch: $ARCH" >&2; exit 1 ;;
esac
BASELINE="${BASELINE:-0}"
[ "$BASELINE" = 1 ] && [ "$A" = x64 ] && PKG=opencode-linux-x64-baseline-musl

# tooling on Alpine
if command -v apk >/dev/null; then apk add --no-cache curl xz tar coreutils >/dev/null 2>&1 || true; fi
command -v curl >/dev/null || { echo "need curl"; exit 1; }
command -v xz   >/dev/null || { echo "need xz"; exit 1; }
command -v sha256sum >/dev/null || { echo "need sha256sum (coreutils; busybox sha256sum ok)"; exit 1; }

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
mkdir -p "$OUT"
ASSET="$PKG.tar.gz"
echo "Downloading $OC_BASE/$ASSET (no secret sent)..."
curl -fL --retry 3 -o "$TMP/$ASSET" "$OC_BASE/$ASSET"

echo "Extracting..."
tar -xzf "$TMP/$ASSET" -C "$TMP"
BIN="$TMP/opencode"; [ -f "$BIN" ] || BIN=$(find "$TMP" -name opencode -type f | head -1)
[ -f "$BIN" ] || { echo "opencode binary not found in asset"; exit 1; }
chmod 0755 "$BIN"

OUTXZ="$OUT/$PKG.xz"
echo "xz -9 -> $OUTXZ"
xz -9 -c "$BIN" > "$OUTXZ"
sha256sum "$OUTXZ" | awk '{print $1"  "$2}' > "$OUTXZ.sha256"
# also emit raw-binary sha256 for verification after decompress
sha256sum "$BIN" | awk '{print $1"  opencode"}' > "$OUT/$PKG.raw.sha256"

echo
echo "ARTIFACT: $OUTXZ"
echo "  size:   $(wc -c < "$OUTXZ") bytes (raw binary $(wc -c < "$BIN") bytes)"
echo "  sha256: $(cut -d' ' -f1 "$OUTXZ.sha256")  (of .xz)"
echo "  raw:    $(cut -d' ' -f1 "$OUT/$PKG.raw.sha256")  (of decompressed opencode)"
echo
echo "Install on Alpine (lightweight):"
echo "  apk add --no-cache musl xz nodejs ca-certificates"
echo "  mkdir -p $INSTALL_DIR"
echo "  xz -dc $OUTXZ > $INSTALL_DIR/opencode && chmod 0555 $INSTALL_DIR/opencode"
echo "  $INSTALL_DIR/opencode --version            # VERIFY on Alpine + this arch"
echo "  # then apply managed read-only /etc/opencode/opencode.json + guard (install.sh); OpenCode NOT offline."
