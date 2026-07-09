# Quickstart: Windows (native)

!!! danger "Tier 1 only — no OS sandbox exists on native Windows"
    Claude Code's sandbox runs on macOS, Linux, and WSL2 — **not native
    Windows** (per docs, Jul 2026). On this platform the permission rule
    engine is your *only* technical layer: nothing enforces boundaries at the
    OS level once you approve a command. Native Windows is therefore permitted
    at **Tier 1 only**, and `doctor.sh` flags it WARN. If you can run WSL2,
    [do that instead](windows-wsl2.md).

If native Windows is genuinely your constraint:

```powershell
npm install -g @anthropic-ai/claude-code
cd your-project
claude          # starts in default (Manual) mode — KEEP IT THERE
```

Inside the session:

```text
/permissions    # your only technical layer — inspect it and know it
```

Copy the Tier 1 settings into your project and commit them:

```powershell
mkdir .claude -Force
copy examples\settings.tier1.json .claude\settings.json   # from your clone of this repo
```

That's the whole quickstart. Constraints below the fold.

---

## Working constraints on native Windows

- **Never leave `default` (Manual) mode.** `acceptEdits` is tolerable for
  short bursts in trusted repos; sandbox auto-allow does not exist here, and
  bypass modes are out of the question on any tier.
- **Deny rules carry all the weight** — keep the `.env`/secrets denies and the
  `Bash(curl:*)`-style egress denies from `settings.tier1.json`, and remember
  the [two-direction asymmetry](../tiers/tier1.md): `Read` denies don't stop
  `Bash(type .env)` (or `Get-Content`) and vice versa.
- **PowerShell caveat:** permission-rule matching against PowerShell command
  strings has had bypasses (e.g., built-in `cd` changing directory undetected,
  fixed v2.1.149, 2026). Update Claude Code frequently on this platform.
- **No graduation path in place:** Tier 2 requires the sandbox's egress gate
  and Tier 3 requires strict sandbox mode — neither exists natively. Moving up
  a tier *means moving to WSL2 or Linux*.

## The honest comparison

| | Native Windows | WSL2 (hardened) |
|---|---|---|
| Permission rules (Feb 2025) | ✔ | ✔ |
| OS sandbox (Oct 2025) | ✘ | ✔ |
| Egress allowlist for Bash | ✘ | ✔ |
| Tier ceiling | 1 | 2 ([3 is off-WSL](../tiers/tier3.md)) |

!!! tip "Native-Windows shop that genuinely needs remote reach (Tier 2)?"
    If IT policy or VDI rules out WSL2 but your work needs the agent to reach
    off-box systems, don't run the remote work from the unsandboxed Windows
    host. Instead, **SSH/RDP into a Linux dev box (or VM) and run the agent
    there** — you inherit that box's sandbox and egress controls and get a real
    [Tier 2](../tiers/tier2.md) posture. Keep the native-Windows Claude Code for
    local Tier 1 editing only. (Emerging alternative: some tools now have an
    OS-enforced sandbox on native Windows — e.g. Codex's token/ACL sandbox,
    May 2026, per [Appendix B](../appendices/B-other-tools.md) — but Claude Code
    is not among them as of Jul 2026.) Anything outside this belongs in the
    [exception process](../governance.md#how-to-request-an-exception).

## Next steps

- [Set up WSL2](windows-wsl2.md) — the supported path to Tiers 1–2 on Windows
- Adopt the [Tier 1 working posture](../tiers/tier1.md#working-posture)
