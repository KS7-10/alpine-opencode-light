# Accounts & better memberships: better models + higher rate limits

**Free first is the default, not the only option.** Logged-in accounts with better memberships are
**fully supported and not omitted**. The slim build **strips nothing** related to providers/accounts.

## What you can do (human, in OpenCode — not an agent tool)
- **No account (default):** use OpenCode's built-in **free** model(s); **no key**, **no login**.
- **Log in:** `opencode auth login` (OpenCode's own flow; stores a token in **OpenCode's own state**,
  e.g. `~/.local/share/opencode/auth.json`, **not in this repo**). 
- **Better membership:** a paid/higher tier (OpenCode's own, or your provider's) unlocks **better
  models** and **higher rate limits**. Pick provider + model with `/model` or in
  `~/.config/opencode/opencode.json`.
- **Bring your own provider/key:** any OpenCode-supported provider; your key stays in OpenCode's
  state, **never committed**.

## What's different here vs upstream OpenCode (and what isn't)
- **Not changed:** provider/auth/model selection; membership handling; rate-limit handling;
  `opencode auth login`; `/model`. 
- **Slimmed (this project):** `share:disabled`, `autoupdate:false`, `lsp/formatter/snapshot:false`,
  no local model, no web UI, plus the **guard**. **No artificial throttling added.** Better models /
  higher limits come from your **membership + provider**, not from anything we removed. 
- **Managed read-only** `/etc/opencode/opencode.json` pins **safety** keys (no share/autoupdate/
  project-config injection); it does **not** pin your model or block your login. We pin **no**
  provider and **no** key. 
- `OPENCODE_DISABLE_PROJECT_CONFIG=1` stops an untrusted **repo** injecting providers/plugins; your
  own global config + account still work. 
- `OPENCODE_DISABLE_AUTOUPDATE=1` doesn't affect model access. 

## Secrets safety (unchanged)
- Account tokens are **secrets**. **No token is committed**; repo has no key; managed config has no
  key. The ported guard marks `auth.json`, `credentials(.json)`, `.credentials.json`, `*.key/pem`,
  `id_*`, `~/.config/opencode`, `~/.local/share/opencode/...auth`, `~/.config/gh`, `.env`, etc.
  `isSecret`/`isProtected` → agent `read`/`write`/`edit`/`bash` on them is **denied**; `.gitignore`
  + `.git/info/exclude` + CI no-secrets checks keep them out of git. **You** log in; **OpenCode**
  reads its own token; **the agent can't exfiltrate it.** 
- `share:disabled` prevents re-publishing; it does **not** stop your **provider** receiving your
  prompts/context. **Better models** via cloud still send context to that provider. Free != offline.

## Honest status
- **Exact OpenCode 1.19.6 auth flow, provider list, membership tier names, model ids, and
  rate-limit semantics cannot be verified offline**; not invented. **Verify** `opencode auth login`,
  `/model`, your membership, and limits on your 4 GB Alpine VM. 
- We didn't wire anything provider-specific; we simply **don't omit** logged-in/better-membership
  usage that upstream OpenCode already supports.
