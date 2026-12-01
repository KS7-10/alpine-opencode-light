#!/bin/sh
# Run inside VirtualBox Alpine guest (Guest Additions) OR call VBoxManage guestcontrol. NOT flaky serial.
# Nothing personal; no secrets; no hardware persisted. `mobile os` untouched.
set -u
REPO="${REPO:-/mnt/aol}"; OPENCODE_BIN="${OPENCODE_BIN:-/opt/alpine-opencode-light/bin/opencode}"
# cloud-init + network first
command -v cloud-init >/dev/null 2>/dev/null && cloud-init status --wait 2>/dev/null || true
command -v udhcpc >/dev/null 2>/dev/null && udhcpc -i eth0 2>/dev/null || ifup eth0 2>/dev/null || true
echo nameserver 10.0.2.3 > /etc/resolv.conf 2>/dev/null || true
command -v rc-service >/dev/null 2>/dev/null && rc-service sshd status 2>/dev/null || true
echo "net:"; ip a 2>/dev/null | sed -n '1,10p'
wget -q -T 8 -O /dev/null https://dl-cdn.alpinelinux.org/ 2>/dev/null && echo NETWORK-OK || echo NETWORK-FAIL
echo "opencode:"; "$OPENCODE_BIN" --version 2>/dev/null || echo NO-OPENCODE
[ -f "$REPO/test/alpine-poker.sh" ] && SCRATCH=/tmp/aol-poker sh "$REPO/test/alpine-poker.sh" || true
echo VBOX-GUEST-OK
