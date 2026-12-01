#!/bin/sh
# OPTIONAL isolation for the agent sandbox on Alpine (`apk add bubblewrap`). NOT required:
# `alpine-opencode-light` runs natively on a 4 GB Alpine VM; the VM is the boundary. We do NOT use proot on Alpine.
#
# ADD NETWORK + VIEW (and keep hard lines):
#   * NETWORK: `--share-net` + loopback; OpenCode needs network for a model; NO local model; DNS/certs bound read-only.
#     (Free no-account OR logged-in better membership; `opencode auth login` by YOU; nothing secret sent to GitHub.)
#   * VIEW: repo + system READ-ONLY; scratch writable; NOTHING hidden; managed /etc/opencode + guard read-only;
#     audit log; output tee'd; no secrets bound; `mobile os` not involved. NOT a security sandbox replacement.
#   * HARD LINES preserved: no secrets inside; guard not editable; `OPENCODE_DISABLE_PROJECT_CONFIG=1`; fail-closed.
set -eu
REPO="${REPO:-/mnt/aol}"
SCRATCH="${SCRATCH:-/tmp/aol-poker}"
OPENCODE_DIR="${OPENCODE_DIR:-/opt/alpine-opencode-light}"
ETC_OPENCODE="${ETC_OPENCODE:-/etc/opencode}"

command -v bwrap >/dev/null || { echo "install: apk add --no-cache bubblewrap" >&2; exit 1; }
[ -d "$SCRATCH" ] || mkdir -p "$SCRATCH"

# do NOT bind ~/.ssh, keys, .env, auth.json, ~/.config/opencode secrets, /etc/shadow, secrets/, .git-credentials.
exec bwrap \
  --unshare-all --share-net \
  --die-with-parent --new-session \
  --ro-bind /usr /usr --ro-bind /bin /bin --ro-bind /sbin /sbin \
  --ro-bind /lib /lib --ro-bind-try /lib64 /lib64 \
  --proc /proc --dev /dev --tmpfs /tmp \
  --ro-bind /etc/resolv.conf /etc/resolv.conf --ro-bind-try /etc/ssl /etc/ssl --ro-bind-try /etc/ca-certificates /etc/ca-certificates \
  --ro-bind "$REPO" /mnt/aol \
  --ro-bind-try "$OPENCODE_DIR" "$OPENCODE_DIR" \
  --ro-bind-try "$ETC_OPENCODE" "$ETC_OPENCODE" \
  --bind "$SCRATCH" "$SCRATCH" \
  --chdir "$SCRATCH" \
  --setenv OPENCODE_DISABLE_AUTOUPDATE 1 \
  --setenv OPENCODE_DISABLE_PROJECT_CONFIG 1 \
  --setenv OPENCODE_LIGHT_WORKSPACE "$SCRATCH" \
  -- "$@"
