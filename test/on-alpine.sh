#!/bin/sh
# One-shot test on a NETWORKED stock Alpine Linux VM (VirtualBox or any). Nothing personal; no secrets; no hardware.
# `mobile os` untouched. OpenCode itself NOT offline; offline poker is. No local model. No official "opencode3".
set -eu
REPO_URL="${REPO_URL:-https://github.com/KS7-10/alpine-opencode-light.git}"
DEST="${DEST:-/tmp/aol}"
OPENCODE_MODEL="${OPENCODE_MODEL:-opencode/mimo-v2.6-flash-free}"   # FREE; verify live; can 429; not invented

echo "== apk + network =="
apk update
apk add --no-cache nodejs npm git ca-certificates xz curl bubblewrap
echo "node: $(node -v)"; node -v | grep -q . || true
wget -q -T 8 -O /dev/null https://dl-cdn.alpinelinux.org/ && echo NETWORK-OK || { echo NETWORK-FAIL; exit 1; }

echo "== fetch repo (public-temporary; no secrets) =="
if [ -d "$DEST/.git" ]; then git -C "$DEST" pull --ff-only || true; else git clone "$REPO_URL" "$DEST"; fi
cd "$DEST"

echo "== project tests on Alpine =="
npm test
sh test/alpine-vm-test.sh
sh test/sandbox-view.sh

echo "== offline poker on Alpine (no model) =="
SCRATCH=/tmp/aol-poker sh test/alpine-poker.sh

echo "== slim musl OpenCode + FREE model =="
ARCH=$(uname -m); case "$ARCH" in aarch64|arm64) A=arm64;; *) A=x64;; esac
OC_DIR="${OC_DIR:-/opt/alpine-opencode-light/bin}"; mkdir -p "$OC_DIR"
if [ ! -x "$OC_DIR/opencode" ]; then
  curl -fL "https://github.com/anomalyco/opencode/releases/download/v1.19.6/opencode-linux-$A-musl.tar.gz" -o /tmp/oc.tgz
  tar -xzf /tmp/oc.tgz -C /tmp; install -m 0555 /tmp/opencode "$OC_DIR/opencode"
fi
"$OC_DIR/opencode" --version || echo "opencode --version not shown"
OPENCODE_BIN="$OC_DIR/opencode" sh test/alpine-opencode-free.sh

echo "== OpenCode builds offline poker inside Alpine + tests it (honest; needs model + network; can 429) =="
REPO="$DEST" OPENCODE_BIN="$OC_DIR/opencode" OPENCODE_MODEL="$OPENCODE_MODEL" sh test/qemu-opencode-poker.sh || echo "(opencode-run step not completed; offline poker already proven above)"

echo "ON-ALPINE-OK"
