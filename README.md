# alpine-opencode-light

**Slim OpenCode on a minimal Alpine Linux VM (4 GB RAM).** Free no-account models **first**; **logged-in accounts with better memberships can use better models + higher rate limits**. No local models. No VRAM. **Nothing personal or hardware-specific on GitHub; no secrets.** Inside the VM, it **can read hardware info + personal info** locally (not committed, not sent to GitHub; secrets still not exfiltrated).

A trimmed take on the `mobile os` (DevEnv) "lightweight OpenCode" approach, retargeted from
proot-on-Android to **native Alpine Linux**, with **local inference removed**, **free models prioritized**, and **logged-in/better-membership accounts NOT omitted** (better models + higher rate limits).

## What this is

- A **single slim OpenCode binary** for **musl** (Alpine), pinned + sha256, `autoupdate` off.
  Built from **upstream OpenCode 1.19.6** with slimming applied at **config** level; **nothing
  paid is required**; **free, no-account models are kept, not stripped**.
- **Managed read-only** `/etc/opencode/opencode.json`: `share:disabled`, `lsp:false`,
  `formatter:false`, `snapshot:false`, `autoupdate:false`, no provider/key, guard plugin.
  `OPENCODE_DISABLE_AUTOUPDATE=1`, `OPENCODE_DISABLE_PROJECT_CONFIG=1`.
- A **slim guard**: the ported, dependency-free `guard/src/policy.ts` policy engine
  (**tests included**, 27 passing) + a minimal **broker** (`/v1/opencode-hook` over a **private
  Unix socket**), **fail-closed**, `opencodeToActions`, tiered policy, protected read-only guard
  files, no secrets, no MCP phone tools. Tier-1/2 need a **recorded human grant**; tier-3 denied.
- **Minimal Alpine**: musl + busybox, no systemd (OpenRC), no proot (native VM), `ulimit -Sn
  1024`, `no_new_privs`, `noatime`, tmpfs `/tmp`, no swap, `earlyoom`, `MALLOC_ARENA_MAX=2`,
  `NODE_OPTIONS=--max-old-space-size=256`, `nice`. Kernel in VM >= 5.9 (+ `ulimit`).
- **4 GB VM**: agent-only footprint far below; free-cloud uses no local RAM; headroom for builds.

## Free models first + logged-in accounts (not omitted)

OpenCode isn't a model. The slim build keeps **free, no-account** models **and** logged-in providers;
**nothing paid is stripped**. **Default = free, no key, no account.** **Logged-in accounts with
better memberships can use better models + higher rate limits** (`opencode auth login`, `/model`;
membership/limits are the provider's; we add no throttling; account token is a **secret, not
committed**, agent can't read/write it). **No local model, no `llama.cpp`, no GGUF, no VRAM.**
**Free != offline; OpenCode itself is NOT offline** (needs network for a model; free no-account cloud or logged-in/better-membership provider; no local model; `opencode auth login`; can't run the agent offline). **What OpenCode creates can be offline** — e.g. a generated **offline Texas Hold'em** game runs with no network/deps/secrets. **Local models are intentionally omitted.** See `docs/FREE_MODELS.md` +
`docs/ACCOUNTS.md`. **Exact free-model ids, providers, membership tiers, model names, rate limits at
OpenCode 1.19.6 must be verified in-app + `opencode auth login` without committing any secret**;
nothing invented.

## Privacy split: clean GitHub vs. open inside the VM

**On GitHub / in the repo:** nothing personal, nothing hardware-specific, nothing secret. No names,
emails, tokens, keys, machine paths, device model, CPU/GPU, RAM-of-yours, serial, MAC/IP, hardware
profile, VM disk. "4 GB RAM" is a **target budget**, not a measurement. Managed config has no key.
`.gitignore` + `.git/info/exclude` + CI scans + `git ls-files` review. Neutral local git identity.
Nothing personal/hardware is auto-committed or sent to GitHub. **Inside the VM:** the agent **may
read hardware info + personal info** locally; **not persisted to repo/GitHub**; **secrets are still
not exfiltrated** (`isSecret`); **you** log in to providers; `share:disabled`. **Cloud free/better
models still receive prompts you choose to send.** See `docs/PRIVACY.md`.
GitHub needs an **owner account** to create a repo; repo **contents** carry no personal info.
Keep the repo **private until ready to test**.

## Layout

| Path | What |
|---|---|
| `build/opencode-musl.sh` | slim musl single-binary build; pinned sha256; nothing personal |
| `rootfs/etc/opencode/opencode.json` | managed read-only slim config; **free default; no key** |
| `rootfs/opt/alpine-opencode-light/AGENTS.md` | tiny model-facing notes |
| `plugin/opencode-guard.js` | OpenCode plugin: `tool.execute.before`, context, idle; **fail closed** |
| `broker/broker.mjs` | slim Unix-socket broker; reuses `guard/src/policy.ts`; **fail closed**; audit |
| `guard/` | ported policy engine + `redact` + adversarial tests (Apache-2.0, from `mobile os`) |
| `service/opencode-light` | OpenRC service |
| `install.sh` | minimal Alpine install; no secrets; no hardware probing |
| `Dockerfile.alpine` | minimal OCI image; no secrets; no systemd |
| `vm/` | 4 GB VM setup + reference QEMU script; no personal/hardware facts |
| `docs/` | `ALPINE.md`, `FREE_MODELS.md`, `PRIVACY.md` |

## Build / test

```sh
npm test            # guard + broker (35) — runs on Alpine Node >= 22.18 too
npm run test:guard
npm run test:broker
```

On Alpine: `apk add --no-cache musl busybox nodejs npm ca-certificates git openrc xz`, then
`./install.sh`. **Verify `node -v` >= 22.18.**

## Honest status (not yet tested end-to-end on Alpine)

- Guard suite + broker smoke tests **pass on Node 26** here; **not yet run inside Alpine** (CI
  includes an `alpine` container job; not executed offline). 
- The **slim musl OpenCode build recipe is provided, not run**; upstream URL/name + exact
  free-model ids must be verified; **no opencode binary is committed**.
- **"ask" (tier 1/2) approvals are not interactive in v0.1**; they need a recorded grant
  (`state/grants.json`) else **deny**. **Snapshots/undo, MCP, proot-Android patches, phone tools
  not ported.** `guard/` still contains inert Android/phone policy strings; harmless on Alpine.
- No personal info, no hardware facts, no secrets in repo. **No local model.**
