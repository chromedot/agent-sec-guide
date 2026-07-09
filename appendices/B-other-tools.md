# Appendix B — Other Agentic Coding Tools: Parallels and Challenges

!!! warning "Community-maintained"
    Claude Code is this guide's reference implementation and the only tool the
    core pages track in detail. The sections below are **community-maintained
    stubs**: parallels and links out, deliberately **no duplicated tutorials**
    — that is how this appendix stays cheap to maintain. If you adopt one of
    these tools seriously, contribute date-verified corrections; anything here
    older than ~3 months should be treated as `(verify)`.

The tiers are tool-agnostic. Every agentic coding tool has *some* analog of the
three Claude Code mechanisms this guide builds on — map them and the tier
logic transfers:

| Guide concept (Claude Code) | Cline | VS Code / Copilot agent mode | Gemini CLI | Codex CLI |
|---|---|---|---|---|
| Permission prompts / modes (Feb 2025) | Per-category auto-approve toggles (verify) | Tool/terminal approval prompts; workspace trust | Approval prompts; `settings.json` policies (verify) | `approval_policy` in `config.toml` (verify) |
| OS sandbox `/sandbox` (Oct 2025) | **None** — approval-only | **None built-in** — approval-only; dev containers as substitute | `--sandbox`: Seatbelt on macOS, container elsewhere (verify) | Seatbelt on macOS; Landlock/seccomp on Linux (verify) |
| YOLO flag (`--dangerously-skip-permissions`, Feb 2025) | "Auto-approve all" toggle (verify) | `chat.tools.autoApprove` (experimental, 2025) (verify) | `--yolo` flag (verify) | `--full-auto` / bypass modes (verify) |
| Managed org settings (2025) | — (verify) | VS Code enterprise policy / GPO | — (verify) | — (verify) |

**Tier rule of thumb for any tool:** no OS-level sandbox analog → treat it
like [native Windows](../quickstart/windows-native.md): Tier 1 only,
permission features always on, and the tool's YOLO switch is banned everywhere
(there is no Tier 3 environment story without kernel-level enforcement you can
make strict).

## Cline (VS Code extension)

Open-source agentic extension (2024–). Approval-based: per-action prompts with
per-category auto-approve settings; no OS sandbox layer (verify).
**Parallel:** its auto-approve categories ≈ Claude Code allow rules; there is
no analog of strict sandbox mode, so Cline tops out at Tier 1/2 postures with
a human watching. `doctor.sh` prints an INFO when it detects the extension.
**Per-OS:** same everywhere (Electron/VS Code); WSL2 users inherit every issue
in [WSL2 security](../wsl-security.md).
Links: <https://github.com/cline/cline>

## GitHub Copilot Chat / agent mode (VS Code)

Copilot agent mode (GA in VS Code, 2025) executes multi-step edits and
terminal commands with approval prompts; workspace trust gates whether a
folder's tasks/settings can run at all. Terminal auto-approval exists as an
experimental setting (2025) (verify) — treat it as this ecosystem's YOLO
toggle and ban it the same way. No OS sandbox; Microsoft's supported isolation
answer is dev containers / Codespaces (verify).
**Parallel:** workspace trust ≈ "which repos may run anything at all";
enterprise policy (GPO/MDM for VS Code settings) ≈ `managed-settings.json`.
**Per-OS:** native Windows is a first-class Copilot platform but has no
sandbox — the [native Windows ceiling](../quickstart/windows-native.md)
(Tier 1) applies to *all* agentic use there, not just Claude Code.
Links: <https://code.visualstudio.com/docs/copilot/chat/chat-agent-mode>

## Gemini CLI

Google's terminal agent (Jun 2025, Apache-2.0). Has a real sandbox story:
`--sandbox` uses Seatbelt profiles on macOS and container-based isolation
(Docker or **Podman** — no Docker Desktop needed) elsewhere (verify); `--yolo`
auto-approves everything.
**Parallel:** `--sandbox` + approval prompts ≈ `/sandbox` regular-permissions
mode; `--yolo` inside its sandbox ≈ Tier 3's bypass-inside-container pattern —
the [Tier 3 environment requirements](../tiers/tier3.md) (dedicated host,
network egress allowlist, off-box logs) apply unchanged.
**Per-OS:** container sandbox on Linux/WSL2 needs a runtime — prefer rootless
Podman per this guide; macOS Seatbelt profiles vary in strictness (verify).
Links: <https://github.com/google-gemini/gemini-cli>

## Codex CLI (OpenAI)

OpenAI's terminal agent (2025, rewritten in Rust mid-2025). Sandboxing via
Seatbelt on macOS and Landlock/seccomp on Linux (verify); approval modes range
from suggest-only to full-auto via `approval_policy`/`--full-auto` (verify).
**Parallel:** closest architecture to Claude Code's two layers — map its
approval policy to permission modes and its Seatbelt/Landlock layer to
`/sandbox`, then apply the tier table directly. Verify whether its sandbox has
a strict-mode equivalent (no unsandboxed fallback) before any Tier 3 use.
**Per-OS:** Landlock requires a modern kernel — check availability inside
WSL2 (verify); native Windows support historically via WSL2 only (verify).
Links: <https://github.com/openai/codex>

## What transfers without translation

Whatever the tool: the [tier model](../index.md) (controls scale
inversely with oversight), [credential scoping](../tiers/tier2.md),
[WSL2 hardening](../wsl-security.md) (the boundary problems are the
platform's, not the agent's), the
[Tier 3 facility requirements](../tiers/tier3.md), and the rule that
**only human review of output addresses poisoned code**.
