# Personas — Who You Are Determines Your Tier

Three personas cover most of the organization. Find yours, adopt the mapped
tier, and use the callouts inside each tier page — every page also carries OS
tabs (macOS / Linux / WSL2) so you never read another platform's instructions.

| Persona | Typical day | Home tier | Ceiling |
|---|---|---|---|
| [Developer](#developer) | Features, fixes, prototypes in git repos | [Tier 1](tiers/tier1.md) | Tier 2 for remote reach; Tier 3 for unattended loops |
| [Systems administrator](#systems-administrator) | Supervised changes on managed hosts | [Tier 2](tiers/tier2.md) | Tier 3 (usually as the *owner* of the Tier 3 box) |
| [Scientist / analyst](#scientist-analyst) | Notebooks, conda envs, shared datasets | [Tier 1 variant](#scientist-analyst) (below) | Tier 2 if holding data-API keys |

## Developer

The reference persona — the tier pages are written to you. Start at the
[quickstart for your OS](quickstart/macos.md), adopt
[Tier 1](tiers/tier1.md) as your daily posture, and watch the
[graduation triggers](tiers/graduation.md).

## Systems administrator

You live at [Tier 2](tiers/tier2.md): the agent proposes remote commands, you
approve each one, and the credentials it holds are dedicated, scoped, and
short-lived. Credential scoping is 80% of your tier. You are also, in most
teams, the natural owner of the [Tier 3](tiers/tier3.md) environment — the
audit question ("show me the egress allowlist, where the logs land, who reviews
the diff") is your acceptance checklist for anyone requesting it.

## Scientist / analyst

You are a **Tier 1 variant**, not a smaller developer. Same two built-in layers
([permissions + sandbox](tiers/tier1.md#prerequisite-the-two-built-in-security-layers)),
different surface:

- **Environments:** conda/venv instead of npm. Allow your environment manager,
  not the world: `Bash(conda run -n analysis *)`, `Bash(python -m pytest:*)`.
- **Notebooks:** agents edit `.ipynb` like any file — permission prompts apply.
  Prefer `plan` mode while exploring someone else's notebook.
- **Shared datasets must stay read-only.** This is the scientist-specific
  control: the sandbox (Oct 2025) limits *writes* to the working directory by
  default, so a dataset directory outside your project is already
  write-protected at the OS level. Make it explicit anyway — explicit denies
  survive someone later widening `allowWrite`:

```json
{
  "permissions": {
    "defaultMode": "default",
    "allow": [
      "Bash(conda run -n analysis *)",
      "Bash(python -m pytest:*)", "Bash(jupyter nbconvert:*)"
    ],
    "deny": [
      "Read(./.env)", "Read(~/.aws/**)",
      "Edit(/data/shared/**)",
      "Bash(curl:*)", "Bash(wget:*)"
    ]
  },
  "sandbox": {
    "enabled": true,
    "filesystem": {
      "denyWrite": ["/data/shared", "~/datasets"]
    }
  }
}
```

`sandbox.filesystem.denyWrite` blocks every sandboxed process — including
compiled code your notebook calls — from touching the dataset tree (enforced at
the OS, per docs Jul 2026); the `Edit(/data/shared/**)` deny covers the agent's
native file tools, which do not pass through the sandbox. Two directions, as
always.

!!! tip "Scientists' graduation trigger"
    The moment your agent holds a key to a shared database or an internal data
    API — even read-only — you inherit the
    [Tier 2 credential-scoping rules](tiers/tier2.md#credential-scoping-ia-5-ac-61).
    Ask for a dedicated read-only account; never lend it yours (IA-2
    accountability).

## Security reviewer / cloud admin

Not workflow personas, but you two get dedicated pages:
[Appendix D — sandbox internals](appendices/D-sandbox-internals.md) for the
reviewer approving this guide, and
[Future enforcement](future-enforcement.md) for the admin who will eventually
own `managed-settings.json`.
