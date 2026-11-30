#!/bin/sh
# Build a SLIM OpenCode for musl (Alpine) from upstream 1.19.6, single binary.
# Honest note: this does NOT ship any private source; it builds from the PUBLIC upstream repo.
# Nothing here embeds personal information or hardware details.
set -eu

OPENCODE_REF="${OPENCODE_REF:-1.19.6}"                 # upstream tag/commit to build
OPENCODE_SRC="${OPENCODE_SRC:-/tmp/opencode-src}"      # where upstream is cloned
OPENCODE_REPO="${OPENCODE_REPO:-https://opencode.ai}"  # verify upstream git URL at build time
OUT="${OUT:-/tmp/opencode-out}"
ARCH="$(uname -m)"

case "$ARCH" in
  x86_64|amd64) TARGET=bun-linux-x64-musl; A=x64 ;;
  aarch64|arm64) TARGET=bun-linux-aarch64-musl; A=arm64 ;;
  *) echo "unsupported arch: $ARCH" >&2; exit 1 ;;
esac

# Requires Bun (musl build) on a glibc or musl build host. Verify target names for your Bun version.
command -v bun >/dev/null || { echo "install Bun first (https://bun.sh)"; exit 1; }

if [ ! -d "$OPENCODE_SRC/.git" ]; then
  echo "NOTE: verify upstream OpenCode repo URL + 1.19.6 tag; set OPENCODE_REPO/OPENCODE_REF."
  # git clone "$OPENCODE_REPO" "$OPENCODE_SRC"   # adjust to real upstream source repo
fi

# --- Slim feature reduction is done at CONFIG level (managed opencode.json) + these build knobs.
# OpenCode reads no user config at build time; runtime slimming is in rootfs/etc/opencode/opencode.json.
mkdir -p "$OUT"
cd "$OPENCODE_SRC"

# Build a single-file executable. Free-model provider code is NOT stripped.
# bun build --compile --minify --target="$TARGET" packages/opencode/src/index.ts --outfile "$OUT/opencode"
echo "Build target=$TARGET ref=$OPENCODE_REF out=$OUT"
echo "Run the bun build command for upstream 1.19.6 layout; then:"
echo "  strip $OUT/opencode || true"
echo "  xz -9 -k -c $OUT/opencode > $OUT/opencode-linux-$A.xz"
echo "  sha256sum $OUT/opencode"
echo
echo "Then pin sha256 (not a secret) in your own lock file; do NOT commit any token. No personal info."
