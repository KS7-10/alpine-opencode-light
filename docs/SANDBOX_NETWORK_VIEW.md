# Add NETWORK + VIEW to the sandbox (Alpine + emulator)

`alpine-opencode-light` is **not** a hidden sandbox. Two layers; `mobile os` untouched; nothing personal;
nothing hardware persisted; no secrets.

## A) test emulator sandbox (QEMU / VirtualBox)
**Network (not flaky):** networked emulator + `hostfwd`/`natpf1` + cloud-init + DHCP + DNS; **SSH** over
network; `guestcontrol`; **not raw serial**. QEMU `-netdev user,id=n0,hostfwd=tcp::2222-:22` +
`-device virtio-net-pci`; inside `udhcpc -i eth0` + `nameserver 10.0.2.3`; `cloud-init status --wait`.
**OpenCode needs network for a model**; **no local model.** 
**View (not flaky; nothing hidden):**
- **no raw serial automation** (flaky `ESC[6n`); use **SSH + `scp`**; 
- **QEMU VNC:** `-display none -vnc :1` → VNC viewer `127.0.0.1:5901`; QEMU monitor `screendump out.ppm`; 
  or `-spice`; `-nographic` serial **last**; 
- **VirtualBox:** `VBoxManage guestcontrol` + `VBoxManage controlvm <vm> screenshotpng out.png` + headless 
  (on a host where VBox launches; **here VBox hardening blocks** `supHardenedWinVerifyProcess -5607`); 
- **writable result disk** (`fat:rw`/scratch + `tee`; host reads output; `qemu-img convert -O raw`); 
- `test/sandbox-view.sh` prints **network + repo + scratch + guard + test** + `tee` report; 
- **human-observable always:** `tee`, audit log, `cloud-init-output.log`, `sshd` logs. 

## B) `alpine-opencode-light` agent sandbox
**Current:** native **4 GB Alpine VM** is the boundary; `OPENCODE_DISABLE_PROJECT_CONFIG=1`; scratch
workspace; repo/config read-only; managed `/etc/opencode`; guard; `share:disabled`. **No proot on
Alpine; no local model.** 
**Add network + view:**
- **network:** OpenCode `opencode run` needs provider network; `--share-net` if using `bwrap`; nothing
  secret sent to GitHub; no local model; **free no-account OR logged-in better membership**. 
- **view:** nothing hidden; `tool.execute.before`; `opencode.json`; audit; read-only repo; `tee`. 
- **optional isolation `sandbox/bwrap-net.sh`** (`apk add bubblewrap`; **`--unshare-all --share-net`**;
  `--ro-bind` system+repo+`/etc/opencode`+guard read-only; `--bind` scratch; **no secrets bound**; 
  `OPENCODE_DISABLE_*`). **Not** a replacement for VM/guard; hardened as practical. **Not verified here.** 

## Visual (if a generated script needs visuals; headless Alpine, no GUI)
**OpenCode can create a visual artifact; it needs view to be seen.** Lightweight honest route: **render
headless + tiny local web view**, not a desktop on Alpine. 
- **generated artifact** PNG/SVG/HTML; **`xvfb-run`** (`apk add xvfb xvfb-run xauth`) or `weston
  --backend=headless` if it needs a display; **screenshot** `scrot`/`ffmpeg`/CDP; 
- **`noVNC` + `websockify`** to mirror an X display, OR **tiny `127.0.0.1` web dashboard** + **SSH
  `-L`**; **QEMU `-vnc`** for the emulator; **not `0.0.0.0`.** 
See earlier `docs`/visual plan. **No GPU; no local model.** 

## Hard lines
- nothing hidden; no secrets; no personal info on GitHub; no hardware persisted; repo read-only; guard
  not editable; `OPENCODE_DISABLE_PROJECT_CONFIG=1`; **no local model**; OpenCode not offline. 
