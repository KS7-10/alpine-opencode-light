# Test free OpenCode model on Alpine — and what "opencode3" actually is

## "opencode3" = ? 
**No official OpenCode 3.** `anomalyco/opencode` has **OpenCode 1** (`opencode-ai`, latest `v1.19.6`)
and **OpenCode 2** (`@opencode/cli`, latest `v2.4.3`); no `v3`, no `@opencode/cli` 3.x; `opencode.ai/install`
→ V1; V2 `npm i -g @opencode/cli`. `alpine-opencode-light` uses **OpenCode 1.19.6 musl**. `mobile os`
`1.19.6-mobile.1` slim fork source isn't in its repo. **Don't invent "opencode3."** If you meant
OpenCode **1 vs 2 vs "3"**, test OpenCode **1.19.6** (this project) and note V2 differs. 

## Free model (verified live; honest)
- Provider **`opencode`**, no key. `opencode run --auto --model opencode/<id>`. 
- **`opencode/mimo-v2.6-flash-free`** (recommended). **`https://opencode.ai/zen/v1/models` returns 110; free:**
  `big-pickle`, `mimo-v2.6-flash-free`, `deepseek-v4.1-flash-free`, `iceman-free`, `beam-free`,
  `flint-40b-free`, `nemotron-3.5-super-vl-free`, `nemotron-3.5-lightning-free`, `hy4-flash-free`,
  `seaglass-alpha-free`, `jev-1.13-free`, … **rotates; verify `opencode models`.** 
- **`OPENCODE_DISABLE_FREE_MODELS=1` hides free; not set.** `OPENCODE_DISABLE_AUTOUPDATE=1` doesn't gate. 
- **Free can `429`** `FreeUsageLimitError`/`Free usage limit reached. Subscribe to OpenCode Go`; **only
  inside OpenCode** (raw API → `403 FreeTierError`); **limited time**; `opencode auth login` or better
  membership → higher limits. **OpenCode NOT offline; no local model.** 
- **No personal/secret to GitHub; nothing hardware persisted; `share:disabled`+guard.** But **cloud
  free provider receives prompts.** 

## Test inside Alpine
`test/alpine-opencode-free.sh`: `opencode --version` (no model!); `udhcpc`; `nameserver 10.0.2.3`;
`https://opencode.ai/zen/v1/models`; `opencode run --auto --model opencode/mimo-v2.6-flash-free`. 
On networked Alpine + musl opencode + provider. **`test/qemu-opencode-poker.sh`** then builds poker. 

## Status
**OpenCode `--version` inside Alpine not completable in this sandbox; `opencode run` + free model not
proven** (no reliable guest entry; nothing `opencode*` committed; slim `1.19.6-mobile.1` not built; no
provider auth inside; `429` possible). **Free model id + catalog verified live; no official OpenCode 3.**
