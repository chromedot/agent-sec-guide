# Appendix C — doctor.sh: Usage and 800-53 Mapping

`scripts/doctor.sh` (v0.2) audits the machine it runs on against this guide's
tier expectations. It is the **"verify yourself"** half of the current
posture — until [managed enforcement](../future-enforcement.md) flips on, the
doctor is how you (and your lead) know a workstation matches its tier.

## Usage

```bash
./scripts/doctor.sh                # tier 1 audit, human-readable
./scripts/doctor.sh --tier 2
./scripts/doctor.sh --tier 3      # run INSIDE the tier 3 environment
./scripts/doctor.sh --tier 1 --json | jq .
```

**Contract:** bash 3.2-compatible (macOS default bash), zero dependencies
beyond coreutils — `jq` is used when present, with a grep/sed fallback.
Shellcheck-clean (v0.11.0). Exit codes:

| Exit | Meaning |
|---|---|
| `0` | all checks pass |
| `1` | warnings only |
| `2` | at least one failure |
| `64` | usage error |

`--json` prints one JSON object:
`{"doctor_version","tier","platform","results":[{status,check,remediation,control}],"summary":{fail,warn}}`
— statuses are `PASS`/`INFO`/`WARN`/`FAIL`; `INFO` never affects the exit
code.

## What each check audits (800-53 mapping)

### Section 1 — platform substrate (SC-39, SC-7, AC-6, CM-7)

| Check | Control | Why |
|---|---|---|
| macOS: `sandbox-exec` present | SC-39 | Seatbelt is the `/sandbox` (Oct 2025) enforcement primitive |
| Linux/WSL2: `bubblewrap`, `socat` installed | SC-39, SC-7 | sandbox filesystem isolation + network proxy relay (per docs, Jul 2026) |
| AppArmor `unprivileged_userns` restriction (Ubuntu 24.04+) | SC-39 | blocks bwrap's user namespaces; profile fix in [Linux quickstart](../quickstart/linux.md#ubuntu-2404-apparmor) |
| WSL2: `wsl.conf` interop disabled | AC-6 | Linux→Windows binary execution is a sandbox-adjacent bypass channel ([WSL2 security](../wsl-security.md)) |
| WSL2: `appendWindowsPath=false` | CM-7 | Windows executables off the agent's PATH (least functionality) |
| WSL2: `/mnt/c` not writable | AC-6 | escaped/unsandboxed agent cannot write the Windows profile; FAIL at tier 3 |
| WSL2: working dir not on DrvFS | AC-6 | repos on ext4 — boundary + performance |
| WSL2: interop-inside-plain-bwrap probe (v0.2, empirical) | SC-39 | plain bwrap does **not** block the interop socket (tested Jul 2026); warns to disable interop and install the seccomp filter |
| WSL2: Zone.Identifier ADS artifacts (v0.2) | SI-12 | Windows→WSL file transfer leaves `*:Zone.Identifier` provenance files; WARN so they aren't committed ([DrvFS quirks](../wsl-security.md#drvfs-quirks)) |
| WSL1 / native Windows / unknown | SC-39 | no sandbox support; tier ceilings per [quickstarts](../quickstart/windows-native.md) |

The AppArmor row reads the actual `kernel.apparmor_restrict_unprivileged_userns`
sysctl, so it is correct on any distro — it simply no-warns where the key is
absent (e.g. Pengwin/Debian, where the guide was built). The "Ubuntu 24.04+"
label names the common trigger, not a distro dependency.

### Section 2 — Claude Code config (CM-6, AC-6, AC-3, SC-39)

| Check | Control | Why |
|---|---|---|
| `claude` installed **and Linux-native** (v0.2) | SC-39, CM-6 | FAILs if `command -v claude` resolves under `/mnt/` — the Windows build drives Linux over interop, bypassing Linux sandbox/permission enforcement ([WSL2 security](../wsl-security.md#drvfs-quirks)) |
| managed-settings.json detection (v0.2) | CM-6 | INFO today; the [enforcement point](../future-enforcement.md) when the org flips the switch |
| settings.json valid JSON | CM-6 | corrupt settings silently fall back to defaults |
| `defaultMode` vs tier | AC-6 | bypass modes are Tier 3-only; tier 3 *expects* `bypassPermissions` in its environment |
| `.env` deny rules present | AC-3 | the model reads the working directory by design |
| Bash-side denies or `sandbox.credentials` (v2.1.187, 2026) | AC-3 | `Read(.env)` does not block `Bash(cat .env)` — both directions |
| sandbox block enabled (v0.2, best-effort) | SC-39 | grep of the nearest settings file; `/sandbox` → Config tab is authoritative |

### Section 3 — tier 3 environment (AC-3, SC-39, SC-7, IA-5)

| Check | Control | Why |
|---|---|---|
| `allowUnsandboxedCommands: false` | AC-3 | strict sandbox mode — no human at the escape-hatch prompt (per docs, Jul 2026) |
| `failIfUnavailable: true` | SC-39 | default soft-fail silently removes the primary control |
| Egress canary — raw TCP to `1.1.1.1:443` (v0.2) | SC-7, SC-7(5) | deny-all/allow-by-exception must hold at the network layer; raw TCP defeats block-page proxies that fooled the v0.1 HTTP canary |
| No SSH private keys in `~/.ssh` | IA-5 | no credentials of value on the box |
| No `.env` under `$HOME` | IA-5 | gateway key only |

### Section 4 — ecosystem notes (CM-6, all INFO)

Detection stubs for Cline / GitHub Copilot (VS Code extensions dir), Gemini
CLI, Codex CLI — pointers into [Appendix B](B-other-tools.md) so parallel
tools get the same review. Plus a self-update reminder when running from a
git checkout.

## Limitations (honest ones)

- Settings audit greps the **nearest** settings file (project → local →
  user); it does not compute the full merged resolution. Before an unattended
  campaign, confirm in `/sandbox` → Config tab.
- The egress canary tests one address/port; it proves "not deny-all," not
  "allowlist correct."
- The interop probe tests *plain* bwrap, not Claude Code's generated profile
  ([details](../wsl-security.md#interop-inside-the-sandbox)).

!!! note "About this guide's own build-host run"
    The guide was built with the **Windows** Claude Code binary driving the
    Pengwin distro over interop. So the v1 `claude installed` check measured the
    *Windows* build, and the host legitimately FAILs the new Linux-native check
    (`claude` under `/mnt/`) plus the two `wsl.conf` hardening rows (interop and
    `appendWindowsPath` left at defaults, because hardening them would break the
    operator's Windows-hosted `claude`/`npm`). Every other doctor check —
    bubblewrap/socat presence, the interop probe, the sandbox/settings audit —
    ran in real Linux bash on the real kernel and is valid. Re-run
    `doctor.sh --tier 1` after installing a Linux-native `claude` for a clean
    baseline.

v0.3 TODOs live at the bottom of the script.
