# Privacy / no personal info / no hardware info

This repo and the artifacts it builds **omit personal information and hardware information**.

- **Nothing personal committed**: no real names, emails, phone numbers, addresses, usernames, tokens, keys, `.env`, SSH keys, `keys/`, `secrets/`, VM disk images, or machine paths. (GitHub requires the *owner* account to create a repo; repo **contents** carry no personal info.)
- **Nothing hardware-specific**: no phone/device model, CPU, GPU, RAM size of *your* machine, serial, MAC/IP, or "hardware profile" is read, stored, committed, or sent. The phrase "4 GB RAM" is a **target budget**, not a measurement of your hardware. The ported guard's generic policy vocabulary (e.g. it *knows* the word "camera") is not hardware *info about you*, and phone/device tools are **not wired** on Alpine.
- **No secrets in config**: managed `opencode.json` has no key; free models need no account.
  **This does NOT omit logged-in accounts**: `opencode auth login` + better-membership providers are supported; the **account token is a secret stored by OpenCode in its own state, never committed**, and the guard blocks the agent from reading/writing it.
- **Commit identity**: use a neutral local git identity for this repo; the GitHub *noreply* isn't personal email. Don't commit personal git authors.

## Kept out of git
`.env`, `*.key`, `*.pem`, `keys/`, `secrets/`, `credentials*`, `.credentials.json`, `auth.json`, `*.token`, `.git-credentials`, `.ssh/`, `.local/share/opencode/`, logs, `node_modules`, VM images, `dist/`, `state/`. (`.gitignore` + `.git/info/exclude`.)

**Scan before pushing** (CI `no-secrets` job + a local scan for machine paths, emails, tokens, device names; test fixtures that look like fake secrets are not real secrets). Keep the repo **private** until you're ready to test, and review the committed file list first.
