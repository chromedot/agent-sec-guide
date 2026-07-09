# Quickstart: macOS

!!! tip "Zero install for sandboxing"
    macOS ships Seatbelt in the OS — Claude Code's `/sandbox` (Oct 20, 2025)
    uses it directly. Nothing to install beyond Claude Code itself.

```bash
npm install -g @anthropic-ai/claude-code
cd your-project
claude          # starts in default (Manual) mode — keep it there
```

Inside the session:

```text
/sandbox        # enable sandboxing; pick auto-allow or regular permissions
/permissions    # inspect active rules and their source files
```

Copy the Tier 1 settings into your project and commit them:

```bash
mkdir -p .claude
cp /path/to/agentic-coding-guide/examples/settings.tier1.json .claude/settings.json
```

Verify:

```bash
./scripts/doctor.sh --tier 1
```

That's the whole quickstart. Details below the fold.

---

## Which sandbox mode?

- **Regular permissions** — sandbox boundaries *plus* every command still
  prompts. Start here for your first week.
- **Auto-allow** — sandboxed commands run without prompting (~84% fewer
  prompts, per Anthropic, Oct 2025). Fine on trusted repos; deny rules,
  destructive-command checks, and content-scoped ask rules like
  `Bash(git push *)` still prompt (per docs, Jul 2026).

## macOS-specific notes

- **Seatbelt details** (for the curious or the security reviewer):
  [Appendix D](../appendices/D-sandbox-internals.md). Claude Code's profile
  derives from Chrome's Seatbelt policy lineage.
- **Go-based CLIs (`gh`, `gcloud`, `terraform`) may fail TLS verification**
  under Seatbelt (per docs, Jul 2026). List them in
  `sandbox.excludedCommands` to run outside the sandbox — they'll go through
  normal permission prompts instead.
- **`open` / `osascript` / browser auth flows fail with error `-600`** — the
  sandbox blocks Apple Events by default (per docs, Jul 2026). Prefer
  `excludedCommands` for the one tool that needs it; `allowAppleEvents: true`
  removes code-execution isolation and is not worth it at Tier 1.
- Keychain/TCC still apply on top of everything the sandbox does.

## Next steps

- Adopt the [Tier 1 working posture](../tiers/tier1.md#working-posture)
- Watch your [graduation triggers](../tiers/graduation.md)
