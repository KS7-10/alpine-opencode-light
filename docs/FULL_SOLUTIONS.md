# Full solutions for every remaining obstacle (honest, verifiable-inside-networked-Alpine)

Your list, point by point. **Nothing personal; nothing hardware; nothing secret; `mobile os` untouched.**
"Working" = concrete + reproducible **on a networked Alpine VM**; where something **can't** be proven in
a no-network sandbox, that's stated — we don't fake it.

---

## 1. emulator-in-guest provisioning not confirmed  →  networked cloudinit + NoCloud + verified SSH + fallbacks

**Root cause we hit:** driving a stock Alpine guest over a raw `-nographic` **serial** pipe is flaky
(`ESC[6n`, echo, `[6n`, timing); **Windows QEMU has no `-virtfs`**; **VirtualBox hardening** blocked
`VBoxHeadless` (`supHardenedWinVerifyProcess -5607`, `ntdll.dll SizeOfImage`); we couldn't see inside
the guest to know which step failed. 

**Working solution (not flaky):**
- **Choose QEMU (already works) OR VirtualBox on a host where it launches** (VirtualBox: reinstall on a
  clean machine; nothing to do with Alpine; `VBoxManage guestcontrol` then available). 
- **QEMU networked, no serial automation:**
  ```sh
  qemu-system-x86_64 -machine accel=kvm:tcg -cpu max -m 4096 -smp 2 \
    -drive file=alpine.qcow2,if=virtio,format=qcow2 \
    -drive file=seed.iso,if=virtio,format=raw,readonly=on \
    -netdev user,id=n0,hostfwd=tcp::2222-:22 -device virtio-net-pci,netdev=n0 \
    -display none -monitor none -no-reboot
  ```
  + **Alpine `alpine-3.24.2-x86_64-cloudinit-metal-r0.qcow2`.**
- **cloud-init NoCloud seed ISO** (`cidata`, `#cloud-config`, `user-data`, `meta-data`; `pycdlib`;
  `mkisofs`/`genisoimage`/`oscdimg`; **not** `-virtfs`): `openssh`, `PermitRootLogin`, `PubkeyAuthentication`,
  `root` + `ssh_authorized_keys`, `chpasswd`, `package_update`, `packages`, `rc-service sshd start`.
- **Verify provisioning INSIDE before testing (don't assume):**
  ```sh
  cloud-init status --wait                 # cloud-init finished; cloud-init status / cloud-init-output.log
  ip a                                     # eth0 has DHCP IP; then networking
  udhcpc -i eth0                           # OR ifup eth0 / dhcpcd eth0
  echo nameserver 10.0.2.3 > /etc/resolv.conf   # QEMU user-net DNS; + 8.8.8.8
  rc-service sshd status                   # sshd running; /etc/ssh/sshd_config.d/
  wget -q -O /dev/null https://dl-cdn.alpinelinux.org/ && echo online   # no secret sent
  ```
- **Use SSH over network, not serial:** `ssh -i key -p 2222 root@127.0.0.1`; `scp repo.tar …`.
- **Fallbacks if no SSH:** `VBoxManage guestcontrol <vm> run …`; **writable result disk** (`qemu-img`
  scratch + **QEMU `fat:rw`**/second virtio disk; run test in `runcmd`; **`tee` output to a file on
  the disk**; host reads it; `qemu-img convert -O raw …` to read); **serial LAST, with `stty -echo`,
  `TERM=dumb`, answer `ESC[1;1R`, `ulimit`, `sleep`**. 
- **Our `test/qemu-cloud-poker.ps1` + `test/qemu-opencode-poker.sh` implement this.** 
- **Kernel ≥5.9** + `ulimit -Sn 1024`; **musl Alpine**; `no swap`. 

**Status:** mechanism + verification commands are provided; **we couldn't get a clean SSH-ready guest
in this no-view sandbox**, so `cloud-init`/`sshd` inside must be confirmed on your working host.

## 2. no model provider / auth inside  →  networked OpenCode + provider; `opencode auth login`; secrets-safe

**Root cause:** **OpenCode itself is NOT offline.** It needs **network** + a **model provider**. 
- **No provider/key is configured by our slim build**; **no account** needed only for **free** models. 
- **Model:** `opencode run`; `--model opencode/<id>`; OpenCode Zen `opencode/<id>`. 

**Working solution:**
- **Networked emulator** (above) + **OpenCode musl binary** + **network to provider**. 
- **Provider/auth:** **YOU** run `opencode auth login` (not the agent); provider API key via OpenCode's
  own secure storage; **BYO provider** allowed; **no token committed**; **no personal info in repo**. 
- **"no local model" is a constraint, not a bug** — see #4. 

**Verify:** `opencode --version` (no model!); reachability; `opencode auth login`; `opencode run
--model opencode/<id> "hi"`. 

## 3. free tier unverified / rate-limited  →  verify model id + handle 429 + better membership

**Researched:** OpenCode Zen **free `opencode/<id>`, no key**; **default free model**; **not stable /
disappears from catalog; explicitly selecting a removed one fails**; **`429 FreeUsageLimitError`**;
**free tier can only be used from within OpenCode**; **limited time**; `User-Agent OpenCode 1.19.0`. 

**Working solution:**
- **Don't invent ids.** Verify live `/models` + `opencode/<id>`. 
- **`opencode run --auto --model opencode/<id>`;** `OPENCODE_MODEL`. 
- **Rate-limit handling:** on `429`, **retry with exponential backoff**, reduce prompt/context, lower
  parallelism (we already keep `nice`, small context, no subagents), or **log in with a better
  membership → higher rate limits** (#2). 
- **Free tier isn't guaranteed forever; can't promise no `429`.** 
- **Keep our slim agent from making it worse:** `share:disabled`, small context, no local bloat. 

## 4. no local model  →  it's a constraint; working = no local + networked model; generated game still offline

**You explicitly said local models are bloat.** Honor it: **no `llama.cpp`, no GGUF, no Qwen, no
local provider, no VRAM.** 

**Working solution:** **no local model + networked OpenCode + free no-account OR logged-in better
membership (#2/#3).** 
- **BUT OpenCode itself can't run offline** (needs network + provider). **No local model ⇒ no
  offline OpenCode.** (Earlier claim corrected.) 
- **What CAN be offline is what OpenCode creates** — e.g. **offline Texas Hold'em** (no network, no
  deps, no secrets). 
- **Independent offline proof:** `test/alpine-poker.sh` builds + `node --test` + runs **offline
  poker inside Alpine** (`POKER-OK`, verified on Node; no OpenCode needed). 
- **Privacy:** no local model ⇒ **free/better cloud still receives prompts you send**; `share:disabled`
  + guard block re-publishing + secret exfiltration, not provider receipt. 

## 5. `opencode run` + guard interaction not verified  →  `--auto`/permissions + our fail-closed guard

**Researched:** `opencode run [msg]`; `--auto`/`--dangerously-skip-permissions`/`--yolo` auto-approve
non-denied; `OPENCODE_PERMISSION`; `opencode.json` `permission`. 

**Working solution:**
- `opencode run --auto "…"` + `OPENCODE_PERMISSION` + `OPENCODE_DISABLE_PROJECT_CONFIG=1` +
  `OPENCODE_DISABLE_AUTOUPDATE=1`. 
- **Our guard is NOT bypassed by `--auto`.** Managed read-only `/etc/opencode/opencode.json` +
  `opencode-guard.js` `tool.execute.before`; **fail-closed**. 
- **Non-interactive `opencode run`** + our slim broker `interactive=false` ⇒ **`ask` → deny** unless a
  **recorded human grant** (`state/grants.json`); **tier-3 deny**; **unknown tool deny**. 
- **Scratch workspace** (`/tmp`/`/mnt`, **not** `/etc/opencode`, not repo-readonly guard, not secrets)
  so generated poker writes are tier-0; **`OPENCODE_DISABLE_PROJECT_CONFIG`** blocks repo injection. 
- **Model-provider calls are separate** from our tool guard. 
- **Verify inside** (`test/qemu-opencode-poker.sh`): `opencode run --auto`, `node --check`, `node
  --test`, **offline generated game**, scan no-network in game. 

**Status:** mechanism + flags provided; **end-to-end with a real model + our guard must be confirmed on
a networked Alpine VM with provider auth.** 

---

## Harnesses
`test/qemu-opencode-poker.sh`, `test/qemu-cloud-poker.ps1`, `test/virtualbox-poker.ps1`,
`test/alpine-poker.sh`, `test/alpine-vm-test.sh`, `test/qemu-poker-test.sh`, `test/qemu-opencode-poker.sh`.

## Bottom line
All five have concrete working solutions; **the only hard "no" is `opencode` running with no model
and no network** (you said no local model + OpenCode isn't offline). **Offline poker works regardless
and is tested.** A live `opencode run`-inside-Alpine-emulator + real provider auth is the one thing
not provable in this no-network sandbox; everything else is reproducible on your networked VM. 
