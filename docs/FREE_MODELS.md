# Free models first (no account, no key, no local model)

**OpenCode is not a model.** The slim build keeps **upstream OpenCode's free, no-account provider**; it strips nothing related to free models. **No API key, no paid provider, no account, no local model, no secrets.**

## Defaults in this project
- Managed `/etc/opencode/opencode.json`: `share:disabled`, `autoupdate:false`, no provider pinned, **no key**. 
- `OPENCODE_DISABLE_AUTOUPDATE=1`, `OPENCODE_DISABLE_PROJECT_CONFIG=1` (untrusted repos can't inject providers/plugins/secrets). `OPENCODE_LIGHT_TRUSTED` is off by default.
- **Nothing downloaded**; no model RAM; no hardware probing.

## Honest caveats
- **Free != offline.** Free cloud still needs **network** to reach OpenCode's provider. On a no-network VM, free models won't work — and this project intentionally **does not** add a local model fallback (you said local models are bloat).
- **Exact free-model ids + current availability at OpenCode 1.19.6 cannot be verified offline.** Verify in-app (`/model`) and in CI **without any secret** on your 4 GB Alpine VM. Don't invent a model id here.
- Free cloud still **sends your prompts/context to OpenCode's provider**; `share:disabled` + the guard prevent re-publishing and secret exfiltration, not the provider receiving context. Check OpenCode's terms.
