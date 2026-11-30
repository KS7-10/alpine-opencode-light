# Third-party software

alpine-opencode-light's own code is Apache-2.0 (see LICENSE, NOTICE). No personal information is
included. Third-party components keep their own licenses:

| Component | How used | License | Source |
|---|---|---|---|
| OpenCode | upstream **1.19.6**, built slim for musl as a single binary; pinned + sha256; not vendored | MIT | https://opencode.ai |
| Bun | build-time only (`bun build --compile`); not shipped as a runtime dependency | MIT | https://github.com/oven-sh/bun |
| Node.js | runtime for broker + plugin glue (Alpine `nodejs`, >= 22.18) | MIT | https://nodejs.org |
| DevEnv (`mobile os`) | guard policy engine + OpenCode integration reused under Apache-2.0 | Apache-2.0 | source project "mobile os"/DevEnv |
| Alpine Linux | base OS / packages | various (musl, busybox, …) | https://alpinelinux.org |
| QEMU (optional) | reference 4 GB VM script only; not bundled | GPLv2 | https://www.qemu.org |

No model weights are bundled or downloaded. Free models are served by OpenCode's provider; no API
key is required and no account is needed. Check OpenCode's terms for those free models.
