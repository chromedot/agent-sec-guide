# Tier 1 — Local Development, Built-In Security Only

**800-53 baseline: Low.** &nbsp; Controls: AC-3, AC-6, CM-3, CM-7, SC-39.

**Who you are:** a developer doing short projects, bug fixes, prototypes, and
exploratory work on a laptop. No production credentials in reach of the agent.
The information system, in 800-53 terms, is your dev workstation — a Low-impact
system.

!!! info "Persona callouts"
    - **Developer** — this page is written for you. Read top to bottom once,
      then live in the [quickstart for your OS](../quickstart/macos.md).
    - **Scientist / analyst** — you are a Tier 1 variant: conda/venv instead of
      npm, notebooks instead of services, shared dataset directories that must
      stay read-only. Read this page, then the
      [scientist section of Personas](../personas.md#scientist-analyst).
    - **Sysadmin** — if the agent touches anything off-box, you are already
      [Tier 2](tier2.md). This page is your foundation, not your destination.

**Why the built-ins are sufficient:** you review every material action.
Human-in-the-loop approval *is* your AC-6 (least privilege) and CM-3 (change
control) implementation, and the sandbox provides SC-39 (process isolation) as
defense in depth. AC-3 (access enforcement) is satisfied by the permission rule
engine; CM-7 (least functionality) by the sandbox network allowlist.

## Prerequisite: the two built-in security layers

They are **separate and complementary** — permissions decide whether an action
is *asked about*; the sandbox decides what an action can *physically touch*.
(Security reviewers: the deep dive is
[Appendix D](../appendices/D-sandbox-internals.md).)

### Layer 1 — Permission modes and rules (Feb 2025, expanded through 2026)

Claude Code is read-only by default and prompts before edits and commands. The
permission **mode** sets session posture:

- `default` — prompts for anything non-trivial. The Tier 1 baseline. (Renamed
  to **Manual** in the UI, v2.1.200, 2026 — same behavior.)
- `plan` — structurally read-only; the agent can analyze but not modify. Use
  for code review and design work. (Cycle modes with Shift+Tab.)
- `acceptEdits` — file edits auto-approved; shell commands still prompt. The
  productive Tier 1/2 middle ground.
- `dontAsk` and `bypassPermissions` — reduced/no prompting. `bypassPermissions`
  is the config-file equivalent of the `--dangerously-skip-permissions` flag
  ("YOLO mode"). **Tier 3 only, and only inside the Tier 3 environment.**
- Auto Mode (research preview, Mar 2026) — a classifier auto-approves "safe"
  actions. Treat as convenience, not a security boundary; a classifier is not
  an 800-53 control.

Declarative **allow/deny rules** in `settings.json` apply on top of the mode.
Critically, **deny rules are enforced even in `bypassPermissions` mode** (per
docs, verified Jul 2026) — they are your last-line policy in Tier 3. Settings
resolve in a hierarchy (managed → project → local → user), so an enterprise
`managed-settings.json` (2025) can enforce org-wide denies that individual
developers cannot override — see [Future enforcement](../future-enforcement.md).

**PreToolUse hooks** (Jul 2025) run before the permission system and can
programmatically allow, deny, or rewrite any tool call — this is where SI-10
(input validation) is implemented for tool calls. Known deny-rule bugs have
been reported (GitHub issues, 2025–2026); for security-critical restrictions,
pair deny rules with a hook (see `examples/hooks/validate_remote_cmd.py` in
this repo).

### Layer 2 — OS-level sandboxing (`/sandbox`, Oct 20, 2025)

Announced alongside the open-sourced
[`sandbox-runtime`](https://github.com/anthropic-experimental/sandbox-runtime)
library (Apache-2.0) and Claude Code on the web. Built on macOS Seatbelt and
Linux [bubblewrap](https://github.com/containers/bubblewrap); runs on macOS,
Linux, and WSL2 — **not** WSL1 or native Windows (per docs, verified Jul 2026).
Enforcement is at the kernel/syscall level, not a prompt:

- **Filesystem isolation** — writes limited to the working directory and
  session temp dir; reads of paths you deny are blocked for Bash subprocesses.
  Default *read* access is the whole machine minus denied paths (per docs,
  Jul 2026) — deny your secrets explicitly (see below).
- **Network isolation** — all Bash traffic routed through a local proxy with a
  domain allowlist; no domains are pre-allowed, and first use of a new domain
  prompts (approval then persists for the session, v2.1.191, 2026). Anthropic's
  design note is worth quoting to executives: filesystem isolation without
  network isolation lets an agent exfiltrate; network isolation without
  filesystem isolation lets an agent escape. **You need both.**

Two sandbox modes: **auto-allow** (sandboxed commands run without prompting —
Anthropic reported an ~84% reduction in permission prompts internally,
Oct 2025) and **regular permissions** (sandbox restrictions apply *and* you
still approve each command). Both enforce identical boundaries; the difference
is only prompting.

!!! warning "Two gotchas every tier must know"
    1. **The escape hatch.** When a command fails due to sandbox restrictions,
       the agent may retry it unsandboxed via `dangerouslyDisableSandbox`,
       which falls back to a permission prompt. Fine in Tiers 1–2 where a human
       sees the prompt. In Tier 3 there is no human — set
       `"allowUnsandboxedCommands": false` (shown as *Strict sandbox mode* in
       the `/sandbox` Overrides tab, per docs Jul 2026).
    2. **`sandbox.filesystem.denyRead` does not restrict Claude's native Read
       tool** — only Bash subprocesses (Read/Edit/Write use the permission
       system, not the sandbox; per docs, Jul 2026). To keep secrets away from
       the model itself, use permission deny rules (`Read(./.env)`) *in
       addition to* sandbox settings. Symmetrically, a `Read` deny rule does
       not stop `Bash(cat .env)`. This asymmetry is the single most common
       misconfiguration. **Cover both directions.**

## Quickstart (5 minutes)

Pick your OS tab. Full walkthroughs with troubleshooting:
[macOS](../quickstart/macos.md) · [Linux](../quickstart/linux.md) ·
[WSL2](../quickstart/windows-wsl2.md) ·
[native Windows](../quickstart/windows-native.md).

=== "macOS"

    Nothing to install for sandboxing — Seatbelt is built into the OS.

    ```bash
    npm install -g @anthropic-ai/claude-code
    claude          # starts in default (Manual) mode — keep it there
    /sandbox        # enable sandboxing; pick a mode
    /permissions    # inspect active rules and their source files
    ```

=== "Linux"

    One package install for the sandbox (bubblewrap + socat, per docs Jul 2026):

    ```bash
    sudo apt-get install bubblewrap socat   # dnf on Fedora
    npm install -g @anthropic-ai/claude-code
    claude
    /sandbox        # Dependencies tab shows anything missing
    /permissions
    ```

    On **Ubuntu 24.04+**, the default AppArmor policy blocks the unprivileged
    user namespaces bubblewrap needs — see the
    [Linux quickstart](../quickstart/linux.md#ubuntu-2404-apparmor) for the
    one-time profile fix.

=== "WSL2"

    Same packages as Linux, **plus mandatory WSL hardening** — WSL2's defaults
    dissolve the Windows/Linux boundary in both directions. Do not skip
    [the hardening block](../wsl-security.md#the-hardening-block).

    ```bash
    sudo apt-get install bubblewrap socat
    npm install -g @anthropic-ai/claude-code
    # apply examples/wsl.conf.hardened to /etc/wsl.conf, then: wsl --shutdown
    claude
    /sandbox
    ```

    Keep repos on ext4 (`~/src`), never `/mnt/c`. WSL1 is not supported by the
    sandbox (per docs, Jul 2026) — check with `wsl -l -v`.

=== "Windows (native)"

    The sandbox does **not** run on native Windows (per docs, Jul 2026).
    Permission rules are your only technical layer — permitted at **Tier 1
    only**, and `doctor.sh` flags it WARN. Strongly prefer WSL2. See the
    [native Windows quickstart](../quickstart/windows-native.md) for the full
    caveat box.

Project `.claude/settings.json` — commit this so the whole team inherits it
(copy from `examples/settings.tier1.json` in this repo):

```json
{
  "permissions": {
    "defaultMode": "default",
    "allow": [
      "Bash(git status)", "Bash(git diff:*)",
      "Bash(npm test:*)", "Bash(npm run lint:*)"
    ],
    "deny": [
      "Read(./.env)", "Read(./.env.*)", "Read(./secrets/**)",
      "Bash(curl:*)", "Bash(wget:*)", "Bash(ssh:*)",
      "Bash(rm -rf:*)", "Bash(git push:*)"
    ]
  }
}
```

(Glob spacing matters: `Bash(ls *)` matches `ls -la` but not `lsof`. The engine
recognizes shell operators — `Bash(safe-cmd *)` will not auto-approve
`safe-cmd && evil`.)

!!! tip "Your first build or install will pause for a network prompt — this is expected"
    The sandbox pre-allows **no** network domains (per docs, Jul 2026). The
    first time a command needs a new host — `npm install` hitting
    `registry.npmjs.org`, `pip`/`conda` hitting PyPI/conda, `cargo`/`go`
    fetching crates/modules — Claude Code prompts once, and (v2.1.191, 2026)
    remembers your Yes for the rest of the session. This is the sandbox working,
    not breaking. To skip the prompts on a trusted project, pre-allow your
    registries in settings:

    ```json
    {
      "sandbox": {
        "enabled": true,
        "network": {
          "allowedDomains": [
            "registry.npmjs.org",
            "pypi.org", "files.pythonhosted.org",
            "conda.anaconda.org", "repo.anaconda.com"
          ]
        }
      }
    }
    ```

    Add only the registries you actually use — a narrow allowlist is the point
    (CM-7). Scientists: the conda/PyPI entries above are the ones you'll want;
    see [Personas → Scientist](../personas.md#scientist-analyst).

## Working posture

- **Unfamiliar codebase or design discussion → `plan` mode.** Structurally
  incapable of modifying anything; the cheapest control that exists.
- **Active coding → `default` or `acceptEdits` + sandbox in
  regular-permissions mode.** You still see prompts, but denied operations fail
  at the OS instead of asking.
- **Trusted repo, high iteration → sandbox auto-allow mode.** Note (per docs,
  Jul 2026): auto-allow operates independently of your permission mode —
  sandboxed Bash runs without prompting even in `default` mode. Deny rules are
  always respected; destructive `rm`/`rmdir` targeting `/`, `$HOME`, and
  critical paths still force a prompt, as do content-scoped ask rules like
  `Bash(git push *)`.
- **Grow the allow list reactively:** add a rule the *second* time a prompt
  annoys you, not the first. A speculative allow list is a policy you never
  reviewed.
- **Never** use `--dangerously-skip-permissions` on your daily-driver machine.
  It exists for Tier 3 environments.

!!! note "Why containers are NOT required at this tier (the rootless-Docker note)"
    Prior internal guidance mandated rootless Docker for all agentic coding.
    This guide deliberately does not, because at Tier 1:

    1. **The human approves every material action — the operator is the
       control** (AC-6, CM-3). A container adds isolation the approval loop
       already provides.
    2. **Claude Code's built-in `/sandbox` (Oct 2025) already provides
       kernel-level filesystem + network isolation** via Seatbelt/bubblewrap,
       covering the same threat — prompt-injected command execution — with
       zero setup on macOS and one `apt install` on Linux.
    3. **A container mandate at this tier has near-zero marginal security value
       and near-certain noncompliance.** Anyone below Tier 3 will ignore it,
       and guidance that is ignored trains users to ignore *all* guidance.

    Containers earn their complexity only when the human leaves the loop —
    that is [Tier 3](tier3.md), and there we use rootless
    [Podman](../tier3-podman.md), not Docker Desktop.

**Executive translation:** at this tier your organization's exposure is a
developer's workstation and whatever the developer can already access. The
mandate should be: sandbox on, deny rules for secret files committed to every
repo, bypass mode banned on endpoints via `managed-settings.json`
([future enforcement](../future-enforcement.md)).

## You've outgrown Tier 1 when…

- The agent needs to touch anything off-box (SSH, prod/staging APIs, databases)
- You're handing it any credential you'd be upset to see on Pastebin
- You catch yourself wanting to leave it running unattended
- Approval fatigue: you're approving prompts without reading them (this is a
  *signal to change tiers*, not to hit Shift+Tab into bypass)

→ Next: [Tier 2](tier2.md) · consolidated [graduation triggers](graduation.md)
