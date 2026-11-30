# Test: OpenCode creates an OFFLINE Texas Hold'em game inside a networked QEMU Alpine VM

**Goal:** see **how OpenCode functions** inside **minimal stock Alpine Linux (QEMU, 4 GB, no GUI)**, on a
**networked** VM, making an **offline** poker game, and **find bugs to fix / quality to optimize**.

**Corrections honored:**
- **OpenCode itself is NOT offline.** It needs **network** + a **model provider** (this project: **free
  no-account** + **logged-in/better-membership**; **no local model**; `opencode auth login`; verify
  reachability). It **can't run the agent offline**. (**Not `alpine-opencode-light` being offline.**)
- **The generated Texas Hold'em game IS offline** (no network, no deps, no secrets, no personal info).
- **The game is created INSIDE the emulator**, in a **scratch dir** (`/tmp/aol-poker`); **nothing is
  created on my host**; repo is **read-only**; **`mobile os` untouched**; **no secrets**.
- **Not on my Windows host**; **tested on Alpine Linux** in QEMU.

## What must be true (honest, not assumed)
1. **QEMU networking** inside the VM. **Give the emulator a network connection** (you said your VM has
   network; still must be up inside):
   ```sh
   # QEMU host side:
   -netdev user,id=n0 -device virtio-net-pci,netdev=n0
   # optionally for SSH from host: ,hostfwd=tcp::2222-:22
   # inside Alpine (stock live/cloud):
   udhcpc -i eth0            # or ifup eth0 / dhcpcd eth0
   echo 'nameserver 10.0.2.3' > /etc/resolv.conf      # QEMU user-net DNS; add 8.8.8.8
   ip a                       # verify eth0 has 10.0.2.x
   wget -q -O /dev/null https://dl-cdn.alpinelinux.org/ && echo online   # no secret sent
   ```
   (`-machine accel=kvm:tcg`, `-m 4096 -smp 2`, `-nographic`, no GPU needed.)
2. **OpenCode inside Alpine.** Our slim **musl `1.19.6-mobile.1` isn't built** + nothing committed;
   Alpine community has **no `opencode`** package. Provide `OPENCODE_BIN=/path/opencode` (our slim
   musl build via `build/opencode-musl.sh`, or a verified musl build) **or** install stock if your
   Alpine has it. 
3. **A model.** Free no-account + logged-in better-membership need **network** + **provider reachable**
   + **`opencode auth login`** (you, not the agent); **exact free-model id + non-interactive `run` +
   auth at 1.19.6 can't be verified offline.** `OPENCODE_DISABLE_AUTOUPDATE=1`,
   `OPENCODE_DISABLE_PROJECT_CONFIG=1`. **No secret committed; no personal info.**

## Run
```sh
# inside the networked Alpine VM, repo read-only at /mnt/aol, scratch separate:
REPO=/mnt/aol OPENCODE_BIN=opencode sh /mnt/aol/test/qemu-poker-test.sh
# offline game check uses NO network for the generated artifact.
```

## What the harness checks + reports (no faking)
- network up (udhcpc + nameserver + real reachability; **no secret sent**); 
- node>=22.18; opencode present + `--version`; 
- `opencode run` non-interactive **attempt** (honest if `run`/auth/model missing); 
- generated `holdem.mjs` + `holdem.test.mjs` in scratch; **offline** (no `http`, `net`, `fetch`,
  `child_process` in game); `node --check`; **`node --test`** generated tests; run once offline; 
- **PASS/WARN/FAIL**; `fail==0` gate. 

## Bugs/quality to look for (report, don't auto-fix silently)
- OpenCode not running on Alpine (musl/glibc, kernel, `close_range`, `ulimit`, netlink, `Bun`, no
  provider/auth, no network); **non-interactive `run` unsupported**; **free-model id wrong**; rate
  limits; `share`; **`OPENCODE_DISABLE_PROJECT_CONFIG`** interactions; **guard** false allow/deny. 
- **Poker correctness**: best-5-of-7, kicker order, **wheel**, **straight flush**, quads, full house,
  flush vs straight, tie split, **odd-chip**, **side pots** (short stacks, folded contribute/can't
  win), **chip conservation**, **no duplicate cards**, **seeded shuffle**; **offline** (no network in
  game); lightweight. 
- **Quality**: structure, determinism, tests, no `eval`, no secrets, no personal info. 

**I will not claim "tested on phone-identical VM" or "OpenCode created + verified poker" unless it
actually happens.** (Couldn't run actual OpenCode-in-Alpine here offline; harness + networked QEMU
recipe provided; **verify `opencode run`, auth, free model on your VM**.)
