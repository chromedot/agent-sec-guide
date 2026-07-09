# Agentic Coding Security Guide

Tiered security guidance for agentic coding tools — [Claude Code](https://code.claude.com/docs) as the
reference implementation — at a large, heterogeneous organization: every OS,
developers **and** scientists. Control references are to
[NIST SP 800-53 Rev. 5](https://csrc.nist.gov/pubs/sp/800/53/r5/upd1/final).

This guide is optimized for **ease of implementation and low maintenance over
completeness**. It demands nothing beyond built-in tooling until Tier 3.
No Docker Desktop, anywhere, at any tier.

> **The core principle: technical controls must scale inversely with human
> oversight.** When a human reviews every agent action, the human *is* the
> control. As the human leaves the loop, their judgment must be replaced with
> technical enforcement: OS sandboxing, egress restriction, credential scoping,
> audit logging.

## The tiers

| Tier | Who | Human in loop? | Primary controls | 800-53 anchor |
|---|---|---|---|---|
| **1** | Dev doing short fixes on a laptop | Yes, every action | Built-in permission prompts + `/sandbox` | AC-6, CM-3 (Low) |
| **2** | Sysadmin letting the agent SSH out; dev granting read-only DB/API keys | Yes, per command | Scoped credentials, session recording, allow/deny rules, hooks | AC-6(1), IA-5, AU-14, SI-10 (Moderate) |
| **3** | Autonomous loops on dedicated on-prem hardware, foundation model via USAi | **No** | Hardware isolation, egress allowlist, ephemeral state, strict sandbox, full audit, post-hoc review | SC-7, SC-39, CM-7, AU-2/3/12, CM-3 (Moderate) |

**One-line risk model:** a prompt-injected agent will try to (a) damage the
system it runs on, (b) exfiltrate credentials or data over the network, or
(c) poison the code it produces. Sandboxing addresses (a), egress control
addresses (b), and **only human review of output addresses (c)** — which is why
even Tier 3 keeps a human at the merge gate.

## Which tier am I in?

```mermaid
flowchart TD
    START["What are you doing today?"] --> REACH{"Where does the<br/>agent need to reach?"}
    REACH -->|"My repo, my laptop,<br/>nothing off-box"| T1["Tier 1<br/>Built-in prompts + /sandbox"]
    REACH -->|"SSH to managed hosts,<br/>read-only DB or API creds"| T2["Tier 2<br/>Tier 1 + scoped credentials<br/>+ session recording"]
    REACH -->|"Unattended loops,<br/>no human watching"| T3["Tier 3<br/>Dedicated hardware,<br/>egress allowlist, strict sandbox"]
    T1 --> OS{"Which OS?"}
    OS -->|macOS| MAC["quickstart/macos<br/>zero install"]
    OS -->|Linux| LIN["quickstart/linux<br/>one apt install"]
    OS -->|Windows| WSL["quickstart/windows-wsl2<br/>+ mandatory hardening"]
    OS -->|"Windows, no WSL"| WINNAT["quickstart/windows-native<br/>Tier 1 only, no sandbox"]
    T2 --> T2Q["tiers/tier2"]
    T3 --> T3Q["tiers/tier3 + tier3-podman"]
```

## Contents

- `docs/` — the published site (mkdocs-material, GitLab Pages). Start at
  `docs/index.md`, which routes by persona and OS.
- `docs/tiers/` — the three tiers plus consolidated graduation triggers.
- `docs/quickstart/` — per-OS setup, each one screen or less.
- `docs/wsl-security.md` — why WSL2 is less secure *by default* than macOS for
  agentic work, and the mandatory hardening.
- `docs/tier3-podman.md` — rootless Podman recipes for Tier 3 (no Docker
  Desktop; Podman is Apache-2.0 licensed).
- `examples/` — copy-paste `settings.json` per tier, hardened `wsl.conf`,
  Tier 3 `Containerfile`, SI-10 validation hook.
- `scripts/doctor.sh` — audit your environment against your tier:
  `./scripts/doctor.sh --tier 1` (see `appendices/C-doctor.md`).
- `appendices/` — continuation prompt for maintainers (A), other-tool parallels
  (B), doctor.sh control mapping (C), sandbox internals for security reviewers (D).

## Building the site

```bash
pip install mkdocs-material mkdocs-mermaid2-plugin
mkdocs build --strict   # or: mkdocs serve
```

GitLab CI publishes `public/` from the default branch (`.gitlab-ci.yml`).

## House style

Every product-feature claim carries a **date in parentheses** — this tooling
changes monthly. Anything that could not be dated from primary docs is marked
`(verify)`. Re-verify anything older than ~3 months against
<https://code.claude.com/docs/en/sandboxing> and the
[Claude Code changelog](https://github.com/anthropics/claude-code/blob/main/CHANGELOG.md).
