#!/bin/sh
# Reference: 4 GB Alpine VM on a mobile host. Generic; contains no personal info or hardware facts.
# Adjust image path yourself. Requires KVM where available; falls back to TCG (slower).
set -eu
IMG="${IMG:-alpine.qcow2}"
exec qemu-system-x86_64 \
  -m 4096 -smp 2 \
  -machine accel=kvm:tcg \
  -cpu host \
  -drive file="$IMG",if=virtio,format=qcow2 \
  -netdev user,id=n0 -device virtio-net-pci,netdev=n0 \
  -nographic
