# Appendix B — Other Agentic Coding Tools: Parallels and Challenges

!!! warning "Community-maintained"
    Claude Code is this guide's reference implementation and the only tool the
    core pages track in detail. The sections below are **community-maintained
    stubs**: parallels and links out, deliberately **no duplicated tutorials**
    — that is how this appendix stays cheap to maintain. If you adopt one of
    these tools seriously, contribute date-verified corrections; anything here
    older than ~3 months should be treated as `(verify)`.

    Tool claims below were cross-checked against vendor docs **Jul 2026**
    (secondary-source verification — confirm against the vendor's own docs for
    your version before relying on any control). Remaining `(verify)` markers
    are the items still unconfirmed.

The tiers are tool-agnostic. Every agentic coding tool has *some* analog of the
three Claude Code mechanisms this guide builds on — map them and the tier
logic transfers:

| Guide concept (Claude Code) | Cline | VS Code / Copilot agent mode | Gemini CLI | Codex CLI |
|---|---|---|---|---|
| Permission prompts / modes (Feb 2025) | Plan/Act modes; granular auto-approve for reads/writes/commands | Tool/terminal approval prompts; workspace trust | Approval prompts; `settings.json` policies | `approval_policy` in `config.toml` |
| OS sandbox `/sandbox` (Oct 2025) | **None** — approval-only | **None built-in** — Docker Sandboxes / Dev Containers as substitute | `--sandbox`: Seatbelt on macOS, Docker/Podman elsewhere (`GEMINI_SANDBOX`) | Seatbelt on macOS; Landlock/seccomp on Linux; native Windows OS tokens + ACLs (May 2026) |
| YOLO flag (`--dangerously-skip-permissions`, Feb 2025) | "YOLO Mode" toggle | `chat.tools.autoApprove` / `chat.tools.terminal.autoApprove` (regex) | `--yolo` / `GEMINI_YOLO_MODE` / Ctrl+Y | `--sandbox danger-full-access` / `--full-auto` |
| Managed org settings (2025) | — (verify) | VS Code enterprise policy / GPO | — (verify) | — (verify) |

**Tier rule of thumb for any tool:** no OS-level sandbox analog → treat it
like [native Windows](../quickstart/windows-native.md): Tier 1 only,
permission features always on, and the tool's YOLO switch is banned everywhere
(there is no Tier 3 environment story without kernel-level enforcement you can
make strict).

## Cline (VS Code extension)

Open-source agentic extension (2024–). Approval-based: structured **Plan** and
**Act** modes with granular auto-approve settings for reads, writes, and
commands; it relies purely on these approval gates, **no OS-level sandbox**
(confirmed Jul 2026). It also has a **YOLO Mode** toggle that bypasses all
confirmations.
**Parallel:** its auto-approve categories ≈ Claude Code allow rules; there is
no analog of strict sandbox mode, so Cline tops out at Tier 1/2 postures with
a human watching, and its YOLO Mode is banned (no kernel enforcement to fall
back on). `doctor.sh` prints an INFO when it detects the extension.
**Per-OS:** same everywhere (Electron/VS Code); WSL2 users inherit every issue
in [WSL2 security](../wsl-security.md).
Links: <https://github.com/cline/cline>

## GitHub Copilot Chat / agent mode (VS Code)

Copilot agent mode (GA in VS Code, 2025) executes multi-step edits and
terminal commands with approval prompts; workspace trust gates whether a
folder's tasks/settings can run at all. Terminal confirmations can be bypassed
with `chat.tools.autoApprove` or the regex-based `chat.tools.terminal.autoApprove`
settings (confirmed Jul 2026) — treat those as this ecosystem's YOLO toggle and
ban them the same way. No built-in OS sandbox; Microsoft's supported isolation
answer is **Docker Sandboxes and Dev Containers** (confirmed Jul 2026).
**Parallel:** workspace trust ≈ "which repos may run anything at all";
enterprise policy (GPO/MDM for VS Code settings) ≈ `managed-settings.json`.
**Per-OS:** native Windows is a first-class Copilot platform but has no
built-in sandbox — the [native Windows ceiling](../quickstart/windows-native.md)
(Tier 1) applies to *all* agentic use there unless you adopt Microsoft's
Dev Container / Docker Sandbox isolation, not just to Claude Code.
Links: <https://code.visualstudio.com/docs/copilot/chat/chat-agent-mode>

## Gemini CLI

Google's terminal agent (Jun 2025, Apache-2.0). Real sandbox story (confirmed
Jul 2026): `--sandbox` uses **Seatbelt** profiles on macOS and container
isolation on Linux/Windows, selected via the `GEMINI_SANDBOX` variable — it
runs on rootless **Podman**, so no Docker Desktop license is required. Prompts
are skipped with `--yolo`, the `GEMINI_YOLO_MODE` environment variable, or the
Ctrl+Y shortcut.
**Parallel:** `--sandbox` + approval prompts ≈ `/sandbox` regular-permissions
mode; `--yolo` inside its sandbox ≈ Tier 3's bypass-inside-container pattern —
the [Tier 3 environment requirements](../tiers/tier3.md) (dedicated host,
network egress allowlist, off-box logs) apply unchanged.
**Per-OS:** container sandbox on Linux/WSL2 needs a runtime — prefer rootless
Podman per this guide; macOS Seatbelt profiles vary in strictness (verify).
Links: <https://github.com/google-gemini/gemini-cli>

## Codex CLI (OpenAI)

OpenAI's terminal agent (2025, rewritten in Rust mid-2025). OS-level sandboxing
via **Seatbelt** on macOS and **Landlock/seccomp** on Linux; restrictions are
bypassed with `--sandbox danger-full-access` (confirmed Jul 2026).
**Update (May 2026):** Codex no longer relies exclusively on WSL2 for Windows —
it now supports **native Windows execution using restricted OS tokens and
filesystem ACLs**, making it the one tool here with an OS-enforced isolation
story on native Windows.
**Parallel:** closest architecture to Claude Code's two layers — map its
approval policy to permission modes and its Seatbelt/Landlock (or Windows
token/ACL) layer to `/sandbox`, then apply the tier table directly. Verify
whether its sandbox has a strict-mode equivalent (no unsandboxed fallback)
before any Tier 3 use (verify).
**Per-OS:** Landlock requires a modern kernel — check availability inside WSL2
(verify). Native Windows now has an OS-enforced boundary (token/ACL, May 2026),
which — unlike Claude Code and Copilot — could in principle support a Tier 2
posture on native Windows; validate the boundary strength before relying on it.
Links: <https://github.com/openai/codex>

## What transfers without translation

Whatever the tool: the [tier model](../index.md) (controls scale
inversely with oversight), [credential scoping](../tiers/tier2.md),
[WSL2 hardening](../wsl-security.md) (the boundary problems are the
platform's, not the agent's), the
[Tier 3 facility requirements](../tiers/tier3.md), and the rule that
**only human review of output addresses poisoned code**.
