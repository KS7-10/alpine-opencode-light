# High-value improvements found + applied (researched, honest)

Discoveries from `mobile os`, upstream OpenCode, Alpine, QEMU, and testing. **Nothing personal; nothing
hardware-specific; nothing secret.** Not all are verified end-to-end (see status).

## Applied
1. **No fork needed.** Upstream **OpenCode `v1.19.6`** (`anomalyco/opencode`, tag `v1.19.6`, `f4e…`)
   **ships MUSL assets** (`opencode-linux-x64-musl`, `-arm64-musl`, `-x64-baseline-musl`). **Skip
   compiling.** Slimness is **config-level + packaging**, not a rebuilt binary. (Produced
   `opencode-linux-x64-musl.xz`, `-arm64-musl.xz`, `-x64-baseline-musl.xz` + sha256; **not committed**;
   builder `build/download-opencode-musl.sh`.)
2. **`mobile os` `1.19.6-mobile.1` slim fork source isn't in its repo.** Use stock 1.19.6 musl + our
   slim managed config + guard. **Not reproducing** `1.19.6-mobile.1`. (Its earlier "212MB→163→~49MB,
   ~200MB idle, proot startup stall" history in `PLAN.md`; stock musl is ~212MB raw/~54MB xz here.)
3. **Slim `opencode.json`:** `share:disabled`, `autoupdate:false`, `lsp:false`, `formatter:false`,
   `snapshot:false`, read-only managed `/etc/opencode`, `OPENCODE_DISABLE_AUTOUPDATE=1`,
   `OPENCODE_DISABLE_PROJECT_CONFIG=1`, no key, **no local model**. Guard `tool.execute.before`.
4. **Alpine native = no proot.** `mobile os` needs proot-on-Android + patched-proot **netlink/ifindex**
   + `ulimit -Sn 1024` + fake kernel + `close_range` workarounds for old kernels. **On Alpine VM:
   normal netlink; no proot;** still `ulimit -Sn 1024` + **kernel ≥5.9** for `close_range`. **musl +
   no GUI + no systemd + no GPU + OpenRC + busybox.** 
5. **Networked QEMU done right** (was flaky serial): QEMU user-net + `-netdev user` + **`hostfwd`**;
   inside `udhcpc -i eth0` + `nameserver 10.0.2.3`; **no-secret reachability test**; **Alpine cloudinit
   + NoCloud `fat:ro` seed + SSH** recommended over serial automation. (Windows QEMU build **no
   `-virtfs`** → host-tar / `fat:ro` / SSH.) `-m 4096 -smp 2`, TCG fallback.
6. **Node on Alpine ≥ 22.18** verify `node -v` (package may lag); broker no external deps; `nice`;
   `MALLOC_ARENA_MAX=2`; `NODE_OPTIONS=--max-old-space-size=256`; `no_new_privs`; no swap; `earlyoom`.
7. **Memory = RAM** (no local model; no VRAM). Free-cloud uses no local RAM; headroom for builds; unload
   not needed. `nice`.
8. **`strip` caution:** don't `strip` Bun single-file binary; **xz + sha256**; pinned; `0555`.
9. **Seamless offline poker on Alpine:** `test/alpine-poker.sh` — creates **offline** Texas Hold'em +
   `node --test` in scratch; **exact best-5-of-7, wheel, kickers, side pots, tie/odd-chip, chip
   conservation, seeded shuffle, no dup, offline**; **verified `node --test` here**; inside-Alpine
   unverified. **Poker offline; OpenCode not.**
10. **OpenCode not offline; generated artifacts can be.** OpenCode needs network + model; poker doesn't.
11. **Free first + better membership not omitted**; `share:disabled`; secrets blocked; **cloud receives
    prompts**; `opencode auth login`. 
12. **Privacy split:** clean GitHub; inside-VM hardware + personal info readable; secrets not; nothing
    auto-committed. 

## Researched `mobile os` roadmap (NOT applied; honest)
- `PLAN.md` #3 **small-model reliability**: grammar-constrained tool-call JSON, compact repo map, prompt
  caching, speculative decoding. **Not applicable: no local model.** 
- `PLAN.md` #2 **hybrid local→free-cloud escalation.** **Not built; no local model.** 
- `PLAN.md` #1 AVF/pKVM VM vs proot. We're native Alpine; not relevant. 

## Honest status
- Verified: `npm test` **35/35**; `sh -n`; **offline poker `node --test`**; **musl ELF + sha256**;
  **QEMU + Alpine boot**; **network recipe**. 
- NOT verified here: `opencode --version` inside Alpine; `opencode run` poker + bug report inside
  Alpine; free-model reachability/auth/membership; **arm64/baseline**; slim `1.19.6-mobile.1`; QEMU
  cloudinit-SSH end-to-end. 
