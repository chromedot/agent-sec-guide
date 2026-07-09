# Agentic Coding Security Guide

Tiered security guidance for agentic coding tools — [Claude Code](https://code.claude.com/docs) as the
reference implementation — for a large, heterogeneous organization: every OS,
developers **and** scientists. Control references are to
[NIST SP 800-53 Rev. 5](https://csrc.nist.gov/pubs/sp/800/53/r5/upd1/final).

This guide is optimized for **ease of implementation and low maintenance over
completeness**. It demands nothing beyond built-in tooling until Tier 3.
No Docker Desktop, anywhere, at any tier.

!!! abstract "Verified against Claude Code v2.1.197; docs & changelog as of Jul 2026"
    Product-feature claims carry a date in parentheses and were checked against
    the [sandboxing docs](https://code.claude.com/docs/en/sandboxing),
    [settings reference](https://code.claude.com/docs/en/settings), and the
    changelog on that date. This tooling changes monthly — re-verify anything
    older than ~3 months, and treat `(verify)` markers as "confirm before you
    rely on it." Found something stale? [Governance → report a problem](governance.md#how-to-report-a-problem-or-contribute-a-fix).

!!! note "The core principle"
    **Technical controls must scale inversely with human oversight.** When a
    human reviews every agent action, the human *is* the control — the tooling's
    default permission prompts satisfy least privilege (AC-6) and change control
    (CM-3) informally. As the human leaves the loop, their judgment must be
    replaced with technical enforcement: OS sandboxing (SC-39), egress
    restriction (SC-7), credential scoping (IA-5), audit logging (AU-2/AU-12).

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

## What are you doing today?

```mermaid
flowchart TD
    START["What are you doing today?"] --> REACH{"Where does the<br/>agent need to reach?"}
    REACH -->|"My repo, my laptop,<br/>nothing off-box"| T1["Tier 1<br/>Built-in prompts + /sandbox"]
    REACH -->|"SSH to managed hosts,<br/>read-only DB or API creds"| T2["Tier 2<br/>Tier 1 + scoped credentials<br/>+ session recording"]
    REACH -->|"Unattended loops,<br/>no human watching"| T3["Tier 3<br/>Dedicated hardware,<br/>egress allowlist, strict sandbox"]
    T1 --> OS{"Which OS?"}
    OS -->|macOS| MAC["Quickstart: macOS<br/>(zero install)"]
    OS -->|Linux| LIN["Quickstart: Linux<br/>(one apt install)"]
    OS -->|Windows| WSL["Quickstart: WSL2<br/>(+ mandatory hardening)"]
    OS -->|"Windows, no WSL"| WINNAT["Quickstart: native Windows<br/>(Tier 1 only, no sandbox)"]
    T2 --> T2Q["Tier 2 page"]
    T3 --> T3Q["Tier 3 page +<br/>Tier 3 with Podman"]
```

## WHERE DO I WORK? — persona router

Pick your row; each destination page has OS tabs (macOS / Linux / WSL2) so you
only ever read your own platform.

| You are… | Typical work | Start here | Your ceiling |
|---|---|---|---|
| **Developer** | Features, bug fixes, prototypes on a laptop | [Quickstart for your OS](quickstart/macos.md), then [Tier 1](tiers/tier1.md) | [Tier 2](tiers/tier2.md) when you need remote reach; [Tier 3](tiers/tier3.md) for unattended loops |
| **Systems administrator** | Supervised changes on managed hosts over SSH | [Tier 2](tiers/tier2.md) — credential scoping is 80% of it | [Tier 3](tiers/tier3.md) only with a dedicated environment |
| **Scientist / analyst** | Notebooks, conda/venv envs, shared datasets | [Personas](personas.md) — the Tier 1 scientist variant (read-only dataset dirs via sandbox denies) | Stay at Tier 1 unless your data leaves the box |
| **Security reviewer** | Approving this guide | [Appendix D — sandbox internals](appendices/D-sandbox-internals.md) | — |
| **Cloud admin / IT** | Org-wide policy | [Future enforcement](future-enforcement.md) (managed settings) | — |

!!! tip "Not sure? Run the doctor."
    `./scripts/doctor.sh --tier 1` audits your machine against this guide and
    prints one-line remediations with the 800-53 control each check maps to.
    See [Appendix C](appendices/C-doctor.md).

## House style

Every product-feature claim carries a **date in parentheses** — this tooling
changes monthly. Anything that could not be dated from primary documentation is
marked `(verify)`. Re-verify anything older than ~3 months against the
[sandboxing docs](https://code.claude.com/docs/en/sandboxing) and the
[Claude Code changelog](https://github.com/anthropics/claude-code/blob/main/CHANGELOG.md).
