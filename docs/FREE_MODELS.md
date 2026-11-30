# Models: free first, logged-in accounts allowed

**OpenCode is not a model.** The slim build keeps **upstream OpenCode's free, no-account provider**
**and** all logged-in provider support; it strips nothing. **No local model.**

## Default (free first)
- **No API key, no paid provider required, no account, no local model, no secrets.**
- Managed `/etc/opencode/opencode.json`: `share:disabled`, `autoupdate:false`, **no provider pinned,
  no key**; `OPENCODE_DISABLE_AUTOUPDATE=1`, `OPENCODE_DISABLE_PROJECT_CONFIG=1`.
- **Nothing downloaded; no model RAM; nothing committed; no hardware/personal data sent to GitHub.** (Inside the VM, hardware + personal info can be read; secrets still blocked.)

## Logged-in accounts with better memberships — NOT omitted
- **Log in** (`opencode auth login`, human-only) and use **better models** + **higher rate limits**
  your membership/provider grants. Pick provider + model in-app (`/model`) or your own
  `~/.config/opencode/opencode.json`. **Free stays available; login is optional, not required.**
- We add **no throttling**; limits are the provider's. Account token = secret, **not committed**,
  agent **can't read/write** it. See `docs/ACCOUNTS.md`.

## Honest caveats
- **Free != offline; OpenCode itself is NOT offline.** Free cloud needs **network**; no local model; the agent can't run offline. **What it creates (e.g. offline Texas Hold'em) can run offline.** No-network VM: free cloud won't work; this
  project intentionally adds **no local model** fallback.
- **Exact free-model ids, providers, membership tiers, model names, rate limits at OpenCode 1.19.6
  cannot be verified offline.** Verify in-app (`/model`) + `opencode auth login` + CI **without
  committing any secret**. Don't invent ids.
- Free cloud / better-model cloud **sends your prompts/context to the provider**; `share:disabled` +
  guard prevent re-publishing + secret exfiltration, not provider receipt. Check terms.
