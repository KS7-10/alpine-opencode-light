# Minimal Alpine Linux VM (4 GB RAM)

Goal: smallest footprint; **no personal info, no hardware details, no secrets**; **no local model**; **free no-account models**.

## Base
- `alpine-base`, `musl`, `busybox`, `apk`, **no systemd** (OpenRC / tiny-init); `apk add --no-cache`; read-only root + `tmpfs /tmp`; `noatime`; **no swap** (or tiny); `no_new_privs`; `earlyoom`/`oomd`; caches cleaned; `-m 4096`; virtio; `smp 2–4`; `-cpu host` if KVM.
- **Kernel inside the VM >= 5.9** for `close_range` (helper-start speed). **Also keep `ulimit -Sn 1024`.** Real VM => normal netlink; **no proot/`ifindex` patch needed** (that's for proot-on-Android, which this target isn't). **No Android/Termux specifics.**
- Node **>= 22.18** (Alpine `nodejs` may lag — verify `node -v`; otherwise static Node). `ca-certificates`, `git`, `xz`, `curl`. No `npm install` at runtime for the slim OpenCode binary; broker has no external deps.

## Memory targets (agent-only; verify on real hardware)
- Slim OpenCode ~150–250 MB RSS; broker ~60–120 MB; Alpine ~15–40 MB; **total agent-only well under 0.5–0.8 GB** of 4 GB.
- **Free-cloud uses no local RAM.** Remaining headroom is for **project builds inside the VM**. Only one OpenCode + one broker process; skip MCP on this tier.
- No local model, no GPU, no VRAM. Nothing about your hardware is collected.

See `vm/setup-alpine.sh`, `vm/qemu-4gb.sh`, `service/opencode-light`, `install.sh`, `Dockerfile.alpine`.
