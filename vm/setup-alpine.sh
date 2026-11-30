#!/bin/sh
# Inside a 4 GB Alpine VM: minimal setup. No personal info, no secrets, no hardware probing.
set -eu
apk update
apk add --no-cache musl busybox apk-tools nodejs npm ca-certificates git openrc xz curl
# Kernel inside the VM should be >= 5.9 for close_range (helper-start speed); not required.
# No swap on a 4 GB VM for an agent; let earlyoom kill runaway builds, not the agent.
apk add --no-cache earlyoom 2>/dev/null || true
rc-update add earlyoom default 2>/dev/null || true
ulimit -Sn 1024 2>/dev/null || true
echo "Minimal Alpine ready. 4 GB VM; agent-only footprint is far below. Nothing personal written."
