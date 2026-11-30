# Replicate a minimal 4 GB stock Alpine VM and test

Goal: faithfully test `alpine-opencode-light` on **stock Alpine Linux, 4 GB RAM VM, no GUI, no swap,
no systemd, no GPU, no secrets**, mirroring a phone VM. **Read-only repo mount; nothing personal;
nothing committed.** `mobile os` is not touched.

## A. Local replica with QEMU (what we used)
Host (Windows/macOS/Linux). **QEMU 11.1.0** (`winget install SoftwareFreedomConservancy.QEMU`,
or your package manager). **Alpine `alpine-virt-3.24.0-x86_64.iso`** (`x86_64`; `aarch64` on
ARM phones), **sha256-verified**.

```sh
qemu-img create -f qcow2 alpine.qcow2 8G
qemu-system-x86_64 \
  -m 4096 -smp 2 -machine accel=kvm:tcg -cpu host \
  -drive file=alpine.qcow2,if=virtio,format=qcow2 \
  -cdrom alpine-virt-3.24.0-x86_64.iso \
  -netdev user,id=n0 -device virtio-net-pci,netdev=n0 \
  -nographic
# inside: setup-alpine (minimal; NO swap or tiny; OpenRC; kernel>=5.9); then reboot without -cdrom
```
- `-m 4096` = **4 GB VM**; `virtio`; **`accel=kvm:tcg`** (KVM if available; TCG fallback; **no GPU passthrough**);
  `-nographic` (serial; **no desktop**). Stock Alpine = musl + busybox + apk + OpenRC; **no systemd**.

## B. Read-only share repo in, nothing written back
```sh
# add to QEMU:  -virtfs local,path=/path/to/alpine-opencode-light,mount_tag=aol,security_model=none,readonly=on
# inside Alpine:
modprobe 9pnet_virtio
mkdir -p /mnt/aol && mount -t 9p -o trans=virtio,version=9p2000.L aol /mnt/aol
apk add --no-cache nodejs npm git ca-certificates   # verify `node -v` >= 22.18 on this Alpine release
REPO=/mnt/aol sh /mnt/aol/test/alpine-vm-test.sh
```

## C. On your real phone VM (replicate exactly)
Run `sh test/alpine-vm-test.sh` inside **your** Alpine VM. To make THIS a faithful replica, match:
- **VM app** (Android AVF Linux Terminal / QEMU-in-Termux / Limbo / UTM / other), **arch**, **kernel**,
  **KVM/TCG**, **Alpine version + init**, **4 GB RAM slice**, **swap off**. 
- `uname -m`, `uname -r`, `grep MemTotal /proc/meminfo`, `node -v`, `ldd --version`. 

## Honest
A **QEMU replica is NOT identical to your phone VM** (different app/arch/kernel/KVM). `mount_tag`/9p
support, `nodejs` package version, `close_range`, networking, and **no-account free reachability /
membership** must be verified inside the actual VM. No local model, no secrets, no hardware recorded.
