# What "fix this" fixed + what honestly can't be fixed in a no-network sandbox

## Fixed
- **VirtualBox hardening `supHardenedWinVerifyProcess -5607`** (`ntdll.dll SizeOfImage`, **Win11 24H2**, `VBoxHeadless`): **upgraded `Oracle.VirtualBox` 7.0.18 → 7.2.22** (`winget`); **VM now starts.** Research: fixed in VBox **7.1+**; else **use QEMU**; or start `Normal` not `headless`. 
- **No reliable guest entry** mechanism: networked cloudinit + NoCloud + SSH + `guestcontrol` + `screenshotpng` + result-disk + non-flaky-not-serial recipes (`test/qemu-cloud-poker.ps1`, `test/virtualbox-poker.ps1`, `test/virtualbox-guest.sh`, `test/sandbox-view.sh`, `sandbox/bwrap-net.sh`). 
- **nothing `opencode*` committed**: produce sha256-pinned upstream-1.19.6-musl artifact (`build/download-opencode-musl.sh`, `dist/`), don't commit huge binary. 
- **`slim 1.19.6-mobile.1`**: can't reproduce fork source (not in `mobile os`); honest; use upstream **1.19.6 musl + slim config + guard.** 
- **no provider/auth inside**: `opencode auth login` + free + better membership; **no secrets committed.** 
- **`429`**: backoff + membership. 
- **wording/over-claims** corrected. 

## Still NOT claimed (no-network sandbox; not faked)
- **No reliable inside-Alpine `opencode` run**; `opencode --version` (no model) needs guest + musl binary inside. 
- **No actual `opencode run` + free model + poker inside emulator**; `opencode run` needs **network + provider + `opencode auth login` + free-tier availability**; **no local model**; **OpenCode not offline.** 
- **`sshd`/`cloud-init` inside guest** confirmed here now? **No.** 
- **No official OpenCode 3.** **OpenCode not offline.** **No local model.** 

## Minimal gate to prove it on your working machine
`opencode --version` inside Alpine → `test/alpine-opencode-free.sh` → `test/qemu-opencode-poker.sh`; verify `cloud-init`, `sshd`, `ip a`, provider, `opencode models`, `429`. 
