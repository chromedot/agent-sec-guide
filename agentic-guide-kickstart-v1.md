# agentic-guide-kickstart-v1.md
# Handoff: Build the NIST Agentic Coding Security Guide Repo
# Style: one-shot loop prompt for autonomous Claude Code session
# Companion file: doctor.sh v0.1 (Appendix C seed — place at scripts/doctor.sh)

## MISSION

Build a GitLab repository `agentic-coding-guide` that publishes an mkdocs-material
GitLab Pages site: a tiered security guide for agentic coding tools (Claude Code as
reference implementation) at a large, heterogeneous org (every OS, developers AND
scientists). Optimize for EASE OF IMPLEMENTATION and LOW MAINTENANCE over
completeness. The prior guidance failed because it demanded rootless Docker from
everyone; this guide demands nothing beyond built-in tooling until Tier 3.

## NON-NEGOTIABLE DESIGN DECISIONS (do not relitigate)

1. **Tiers scale controls inversely with human oversight.** Tier 1 = human in loop,
   built-in controls only (800-53 Low). Tier 2 = remote reach with scoped read-only
   creds, still human-approved (Moderate). Tier 3 = full autonomy, dedicated
   environment, compensating technical controls (Moderate). Source doc:
   `secure-agentic-coding-tiers.md` (provided in repo seed) — adapt into docs/tiers/.
2. **No Docker Desktop anywhere** (no licenses). Tier 3 containerization = rootless
   **Podman** (Apache-2). On macOS Tier 3, `podman machine` (Apple Virtualization
   framework). Tiers 1–2 require ZERO container runtime.
3. **Rootless-Docker note (must appear prominently in Tier 1 page):** container
   isolation is NOT required at Tier 1 because (a) the human approves every material
   action — the operator is the control (AC-6/CM-3); (b) Claude Code's built-in
   `/sandbox` (Oct 2025) already provides kernel-level filesystem+network isolation
   via Seatbelt/bubblewrap, covering the same threat (prompt-injected command
   execution) with zero setup on macOS and one apt install on Linux; (c) a container
   mandate at this tier has near-zero marginal security value and near-certain
   noncompliance — anyone below Tier 3 will ignore it, and guidance that is ignored
   trains users to ignore ALL guidance. Containers earn their complexity only when
   the human leaves the loop (Tier 3).
4. **No config management assumed.** managed-settings.json is documented as a
   FUTURE enforcement path; current posture is "verify yourself" via doctor.sh and
   `/permissions`. Write the docs so flipping to enforced mode later is a one-page
   edit (docs/future-enforcement.md stub).
5. **Windows/WSL2 is a first-class, security-critical path** at EVERY tier, not a
   footnote. See WSL SECURITY CONTENT below. Native Windows: no sandbox support —
   permitted at Tier 1 only, with permission-rules-only caveat box, and doctor.sh
   flags it WARN.
6. **Tool scope:** Claude Code is the reference implementation throughout. Cline,
   VS Code extensions (GitHub Copilot Chat, Copilot agent mode), Gemini CLI, Codex
   CLI are referenced with parallels drawn (each has some analog of
   permission-modes / workspace-trust / sandboxing — map them) in Appendix B, one
   stub page each, explicitly marked community-maintained. Do not let these grow
   maintenance surface: parallels + links out, no duplicated tutorials.
7. **Dates in parentheses** on every product-feature claim, per house style.
   Anything you cannot date from docs, mark `(verify)`.

## REPO STRUCTURE (create exactly; adjust only if mkdocs demands)

```
agentic-coding-guide/
├── README.md                  # exec summary, tier table, mermaid decision flowchart
├── mkdocs.yml                 # material theme, mermaid2 plugin, tabs nav
├── .gitlab-ci.yml             # pages job: pip install mkdocs-material mkdocs-mermaid2-plugin; mkdocs build; publish public/
├── docs/
│   ├── index.md               # = README content, "WHERE DO I WORK?" persona router
│   ├── quickstart/
│   │   ├── macos.md           # zero-install: /sandbox uses built-in Seatbelt
│   │   ├── linux.md           # apt install bubblewrap socat; userns note (Ubuntu 24 AppArmor restriction)
│   │   ├── windows-wsl2.md    # install path + MANDATORY hardening (below)
│   │   └── windows-native.md  # Tier 1 only; no sandbox; big caveat box
│   ├── tiers/
│   │   ├── tier1.md tier2.md tier3.md   # from seed doc; add persona callouts
│   │   └── graduation.md      # "you've outgrown this tier when..." consolidated
│   ├── personas.md            # dev / sysadmin / scientist → tier mapping;
│   │                          # scientist = Tier 1 variant: conda/venv, notebooks,
│   │                          # read-only dataset dirs via sandbox denies
│   ├── wsl-security.md        # the deep guide, all tiers (content below)
│   ├── tier3-podman.md        # rootless podman recipes, Containerfile, egress netns
│   └── future-enforcement.md  # managed-settings.json stub
├── examples/
│   ├── settings.tier1.json  settings.tier2.json  settings.tier3.json
│   ├── managed-settings.example.json
│   ├── hooks/validate_remote_cmd.py      # SI-10 reference hook
│   ├── wsl.conf.hardened                 # see WSL content
│   ├── Containerfile.tier3
│   └── podman-run-tier3.sh               # ro source mount, --network with egress allowlist
├── scripts/
│   └── doctor.sh              # SEEDED v0.1 provided — extend per DOCTOR SPEC
└── appendices/
    ├── A-continuation-prompt.md   # this file, updated each session (version bump)
    ├── B-other-tools.md           # Cline/VSCode/Copilot/Gemini/Codex parallels & challenges per OS
    ├── C-doctor.md                # doctor.sh usage + what each check maps to (800-53)
    └── D-sandbox-internals.md     # Seatbelt & bubblewrap deep dive (spec below)
```

## GRAPHIC/MARKDOWN ELEMENTS (mkdocs-material)

- Mermaid flowchart on index: "What are you doing today?" → tier routing.
- Mermaid sequence diagram in D: command → permission engine → sandbox → kernel.
- Material admonitions: `!!! danger` for bypass-mode warnings, `!!! tip` for
  quickstarts, `!!! note "800-53"` for control mappings.
- Content tabs (`=== "macOS"` / `=== "Linux"` / `=== "WSL2"`) inside tier pages so
  each page serves all OSs without triplication — THIS is the "where they work"
  requirement: a reader picks their OS tab and their persona callout and never
  reads irrelevant material.
- Tier table on index identical to seed doc.

## WSL SECURITY CONTENT (docs/wsl-security.md) — REQUIRED CLAIMS + REFERENCES

Thesis, stated plainly: **WSL2 is less secure BY DEFAULT than macOS for agentic
work.** Not because the VM is weak, but because the default configuration
deliberately dissolves the Windows/Linux boundary in both directions:

1. `/mnt/c` mounted read-write with the user's Windows token by default (DrvFS) —
   an agent that escapes or runs unsandboxed writes directly into the Windows
   profile. macOS has no equivalent "second OS writable by default."
2. Interop enabled by default: Linux processes can execute Windows binaries
   (`cmd.exe`, `powershell.exe`) via binfmt — a sandbox-adjacent bypass channel.
   Ref: Ubuntu WSL security overview (disable via /etc/wsl.conf [interop]
   enabled=false): https://documentation.ubuntu.com/wsl/stable/explanation/security-overview/
3. `appendWindowsPath=true` by default — Windows executables silently on the agent's
   PATH.
4. Telemetry gap: commands inside the WSL2 VM are largely invisible to Windows-side
   EDR/Sysmon (only `wsl.exe` is logged), weakening the AU story. Refs: Qualys
   parts 1–2:
   https://blog.qualys.com/vulnerabilities-threat-research/2022/03/22/implications-of-windows-subsystem-for-linux-for-adversaries-defenders-part-1
   https://blog.qualys.com/vulnerabilities-threat-research/2022/04/20/implications-of-windows-subsystem-for-linux-for-adversaries-defenders-part-2
   Also F-Secure "WSL2: the other other attack surface" and SpecterOps WSL2
   tradecraft coverage (find canonical URLs; cite).
5. Reverse direction: any Windows process can read/write the ENTIRE distro
   filesystem via \\wsl$ — Windows-side malware can tamper with agent config,
   hooks, and settings.json. (Contrast: macOS TCC/SIP.)
6. `wsl.exe -u root` = free root in the distro; no sudo password.

Hardening block (all tiers on WSL2; ship as examples/wsl.conf.hardened):
```ini
[interop]
enabled = false
appendWindowsPath = false
[automount]
# Tier 1: options = "metadata,ro"  (read-only /mnt/c)
# Tier 3: enabled = false          (no Windows mounts at all)
options = "metadata,ro"
[boot]
systemd = true
```
Plus: keep repos on ext4 (~/src) never /mnt/c; per-tier .wslconfig notes
(memory cap, networkingMode); `wsl --update` cadence (kernel has no livepatch —
Ubuntu doc); note that bubblewrap requires WSL2 not WSL1, and EMPIRICALLY TEST
whether interop is reachable from inside a bwrap sandbox — document the result
either way (open item from planning session).
Frame per tier: Tier 1 = apply wsl.conf.hardened + sandbox; Tier 2 = same + agent
SSH keys live in ext4 only, never DrvFS; Tier 3 = WSL2 is NOT an approved Tier 3
substrate (use a real Linux host/VM) — state this as policy with the telemetry-gap
citation as rationale.

## DOCTOR SPEC (extend seeded scripts/doctor.sh; document in appendices/C-doctor.md)

Contract: bash 3.2-compatible (macOS default), zero deps beyond coreutils (jq
optional, degrade to grep), `doctor.sh [--tier 1|2|3] [--json]`, exit 0 clean /
1 warns / 2 fails. Each check prints PASS/WARN/FAIL + one-line remediation + the
800-53 control it audits. v0.1 seed covers: OS/WSL detection, sandbox
prerequisites, claude presence, settings.json deny-rule audit, WSL hardening
audit, tier-3 strict-sandbox + egress canary + secrets-presence checks. Future
session: add --json, add Cline/VS Code detection stubs, add self-update check,
CI job that shellchecks it.

## APPENDIX D SPEC (Seatbelt & bubblewrap deep dive)

Audience: security reviewers who must approve this guide. Cover: Seatbelt
(TrustedBSD MAC framework; `sandbox-exec`; note Claude Code's profile derives
from Chrome's renderer policy — cite claudecodecamp analysis + Anthropic
engineering post Oct 2025); bubblewrap (userns, mount ns, Flatpak lineage;
socat unix-socket network bridging; Ubuntu 24.04 AppArmor
`unprivileged_userns` restriction and its interaction); how the two map onto
Claude Code's TWO SANDBOX MODES (auto-allow vs regular-permissions — identical
boundaries, prompting differs) and the settings that matter
(`allowUnsandboxedCommands`, `failIfUnavailable`, `denyRead` Read-tool caveat,
`excludedCommands`); what the sandbox does NOT cover (Read tool, MCP tools,
WebFetch — verify current state in docs); a mermaid diagram of the enforcement
path; and the layered model: permissions (policy) → sandbox (OS) → container
(Tier 3) → network (facility).

## LOOP INSTRUCTIONS

1. Scaffold repo + mkdocs + CI; commit "scaffold".
2. Port seed doc into tiers/; add OS tabs + persona callouts; commit per page.
3. Write quickstarts (each ≤ 1 screen before the fold); wsl-security.md;
   tier3-podman.md. Verify every dated claim against
   https://code.claude.com/docs/en/sandboxing and changelog; commit.
4. Examples: all settings files must be valid JSON (jq . as test); hook script
   must run under python3 with a unit smoke test; commit.
5. Extend doctor.sh per spec; shellcheck clean; test on current host; commit.
6. Appendices B, C, D; regenerate A with version bump and NEXT-SESSION notes;
   commit.
7. `mkdocs build --strict` must pass. Final commit "v1.0 site".
ACCEPTANCE: strict build passes; doctor.sh runs clean on this host; no page
requires Docker Desktop anywhere; Tier 1 pages contain zero container content
except the rootless-docker note; every feature claim carries a date or (verify).
