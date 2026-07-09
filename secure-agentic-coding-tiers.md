# Running Coding Agents Securely: A Tiered Guide Mapped to NIST 800-53

**Audience:** Primarily developers using Claude Code; written so enterprise cloud admins and executives without a development background can follow the reasoning and see where policy boundaries belong.

**Scope:** Claude Code CLI (released Feb 2025, research preview; GA mid-2025) and its built-in security features, extended to remote-change and full-autonomy workflows. Control references are to NIST SP 800-53 Rev. 5. Tier 1 is written to a **Low** baseline; Tiers 2–3 to **Moderate**.

**Feature dates appear in parentheses** — this tooling changes monthly; anything dated before your read date should be re-verified against https://code.claude.com/docs/en/sandboxing and `/permissions` inside the CLI.

---

## Executive Summary (read this if you read nothing else)

**The core principle: technical controls must scale inversely with human oversight.**

When a human reviews every agent action, the human *is* the control — the tooling's default permission prompts satisfy least privilege (AC-6) and change control (CM-3) informally, and almost no additional engineering is needed. As you remove the human from the loop, you must replace their judgment with technical enforcement: OS-level sandboxing (SC-39), network egress restriction (SC-7), credential scoping (IA-5), and audit logging (AU-2/AU-12). Full autonomy ("YOLO mode") is acceptable **only** when the environment is engineered so that a fully compromised agent cannot cause unacceptable harm.

| Tier | Who | Human in loop? | Primary controls | 800-53 anchor |
|---|---|---|---|---|
| **1** | Dev doing short fixes on a laptop | Yes, every action | Built-in permission prompts + `/sandbox` | AC-6, CM-3 (Low) |
| **2** | Sysadmin letting the agent SSH out; dev granting read-only DB/API keys | Yes, per command | Scoped credentials, session recording, allow/deny rules, hooks | AC-6(1), IA-5, AU-14, SI-10 (Moderate) |
| **3** | Autonomous loops on dedicated on-prem hardware, foundation model via USAi | **No** | Hardware isolation, egress allowlist, ephemeral state, strict sandbox, full audit, post-hoc review | SC-7, SC-39, CM-7, AU-2/3/12, CM-3 (Moderate) |

**One-line risk model:** a prompt-injected agent will try to (a) damage the system it runs on, (b) exfiltrate credentials or data over the network, or (c) poison the code it produces. Sandboxing addresses (a), egress control addresses (b), and **only human review of output addresses (c)** — which is why even Tier 3 keeps a human at the merge gate.

**"You've outgrown this tier when..."** triggers are listed at the end of each tier. Developers: find yourself in the tier descriptions, adopt that tier's quickstart, and watch for your graduation triggers.

---

## Background: The Two Built-In Security Layers in Claude Code

Understanding these two layers is prerequisite for every tier. They are **separate and complementary** — permissions decide whether an action is *asked about*; the sandbox decides what an action can *physically touch*.

### Layer 1 — Permission modes and rules (Feb 2025, expanded through 2026)

Claude Code is read-only by default and prompts before edits and commands. The permission **mode** sets session posture:

- `default` — prompts for anything non-trivial. The Tier 1 baseline.
- `plan` — structurally read-only; the agent can analyze but not modify. Use for code review and design work. (Cycle modes with Shift+Tab.)
- `acceptEdits` — file edits auto-approved; shell commands still prompt. The productive Tier 1/2 middle ground.
- `dontAsk` and `bypassPermissions` — reduced/no prompting. `bypassPermissions` is the config-file equivalent of the `--dangerously-skip-permissions` flag ("YOLO mode"). **Tier 3 only, and only inside the Tier 3 environment.**
- Auto Mode (research preview, Mar 2026) — a classifier auto-approves "safe" actions. Treat as convenience, not a security boundary; a classifier is not an 800-53 control.

Declarative **allow/deny rules** in `settings.json` apply on top of the mode. Critically, **deny rules are enforced even in `bypassPermissions` mode** — they are your last-line policy in Tier 3. Settings resolve in a four-tier hierarchy (managed → project → local → user), so an enterprise `managed-settings.json` (2025) can enforce org-wide denies that individual developers cannot override — this is your CM-6 configuration-settings enforcement point and the main thing **cloud admins** own in this whole document.

**PreToolUse hooks** (Jul 2025) run before the permission system and can programmatically allow, deny, or rewrite any tool call — this is where SI-10 (input validation) is implemented for tool calls. Known deny-rule bugs have been reported (GitHub issues, 2025–2026); for security-critical restrictions, pair deny rules with a hook.

### Layer 2 — OS-level sandboxing (`/sandbox`, Oct 20 2025)

Announced alongside the open-sourced `sandbox-runtime` library (Apache-2, github.com/anthropic-experimental/sandbox-runtime) and Claude Code on the web. Built on macOS Seatbelt and Linux bubblewrap (`apt install bubblewrap` on Debian/Ubuntu; works in WSL2, **not** WSL1 or native Windows). Enforcement is at the kernel/syscall level, not a prompt:

- **Filesystem isolation** — writes limited to the working directory and session temp dir; reads of paths you deny are blocked for Bash subprocesses.
- **Network isolation** — all traffic routed through a local proxy with a domain allowlist; first use of a new domain prompts for approval. Anthropic's design note is worth quoting to executives: filesystem isolation without network isolation lets an agent exfiltrate; network isolation without filesystem isolation lets an agent escape. **You need both.**

Two sandbox modes: **auto-allow** (sandboxed commands run without prompting — Anthropic reports an 84% reduction in permission prompts internally) and **regular permissions** (sandbox restrictions apply *and* you still approve each command). Both enforce identical boundaries; the difference is only prompting.

Two gotchas every tier must know:

1. **The escape hatch.** When a command fails due to sandbox restrictions, the agent may retry it unsandboxed via `dangerouslyDisableSandbox`, which falls back to a permission prompt. Fine in Tiers 1–2 where a human sees the prompt. In Tier 3 there is no human — set `"allowUnsandboxedCommands": false` (shown as *Strict sandbox mode* in the `/sandbox` Overrides tab) so every command runs sandboxed or fails.
2. **`sandbox.denyRead` does not restrict Claude's native Read tool** — only Bash subprocesses. To keep secrets away from the model itself, use permission deny rules (`Read(./.env)`) *in addition to* sandbox settings. Similarly, a `Read` deny rule does not stop `Bash(cat .env)` — this asymmetry is the single most common misconfiguration. Cover both directions.

---

## Tier 1 — Local Development, Built-In Security Only (800-53 Low)

**Who you are:** a developer doing short projects, bug fixes, prototypes, and exploratory work on a laptop. No production credentials in reach of the agent. The information system, in 800-53 terms, is your dev workstation — a Low-impact system.

**Why the built-ins are sufficient:** you review every material action. Human-in-the-loop approval *is* your AC-6 (least privilege) and CM-3 (change control) implementation, and the sandbox provides SC-39 (process isolation) as defense in depth. AC-3 (access enforcement) is satisfied by the permission rule engine; CM-7 (least functionality) by the sandbox network allowlist.

### Quickstart (5 minutes)

```bash
# Install (npm) — https://www.npmjs.com/package/@anthropic-ai/claude-code
npm install -g @anthropic-ai/claude-code

# Linux/WSL2 sandbox prerequisite (apt):
sudo apt install bubblewrap socat   # macOS: nothing needed, Seatbelt is built in

claude          # starts in default mode — keep it there
/sandbox        # enable sandboxing; pick a mode (see below)
/permissions    # inspect active rules and their source files
```

Project `.claude/settings.json` — commit this so the whole team inherits it:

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

(Glob spacing matters: `Bash(ls *)` matches `ls -la` but not `lsof`. The engine recognizes shell operators — `Bash(safe-cmd *)` will not auto-approve `safe-cmd && evil`.)

### Working posture

- **Unfamiliar codebase or design discussion → `plan` mode.** Structurally incapable of modifying anything; the cheapest control that exists.
- **Active coding → `default` or `acceptEdits` + sandbox in regular-permissions mode.** You still see prompts, but denied operations fail at the OS instead of asking.
- **Trusted repo, high iteration → sandbox auto-allow mode.** Note (per docs, current as of 2026): auto-allow operates independently of your permission mode — sandboxed Bash runs without prompting even in `default` mode. Destructive commands targeting `/`, `$HOME`, and critical paths still force a prompt, as do content-scoped ask rules like `Bash(git push *)`.
- **Grow the allow list reactively:** add a rule the *second* time a prompt annoys you, not the first. A speculative allow list is a policy you never reviewed.
- **Never** use `--dangerously-skip-permissions` on your daily-driver machine. It exists for Tier 3 environments.

**Executive translation:** at this tier your organization's exposure is a developer's workstation and whatever the developer can already access. The mandate should be: sandbox on, deny rules for secret files committed to every repo, bypass mode banned on endpoints via `managed-settings.json`.

**You've outgrown Tier 1 when:**
- The agent needs to touch anything off-box (SSH, prod/staging APIs, databases)
- You're handing it any credential you'd be upset to see on Pastebin
- You catch yourself wanting to leave it running unattended
- Approval fatigue: you're approving prompts without reading them (this is a *signal to change tiers*, not to hit Shift+Tab into bypass)

---

## Tier 2 — Remote Changes and Read-Only Credentials (800-53 Moderate)

**Who you are:** a systems administrator letting the agent SSH into managed hosts to make short, supervised changes; or a developer granting the agent a **read-only** production database account or **read-only** API keys for discovery, telemetry inspection, and dev support. The system boundary now extends past the laptop, and the data may include operational/production data — Moderate baseline.

**What changes:** the human is still approving each command, so you keep the Tier 1 posture — but a compromised or confused agent can now reach real systems, so credentials and network paths become the attack surface. The controls shift from "what can the process touch locally" to "what can the identity do remotely."

### Credential scoping (IA-5, AC-6(1))

This is 80% of Tier 2. The agent should hold the weakest credential that accomplishes the task:

- **Database:** a dedicated read-only role (`GRANT SELECT` on the specific schemas, `default_transaction_read_only = on` for Postgres), separate from any human account, with its own username so AU logs distinguish agent queries from yours (IA-2 individual accountability). Row limits / statement timeouts at the DB layer, not the prompt layer.
- **APIs:** read-only, scoped, short-lived keys. If the provider supports expiry, set hours not months. Store them in the environment the agent runs in — **never** in files inside the working directory, which the model reads by design.
- **SSH:** a dedicated agent keypair, `authorized_keys` restricted with `from=` (source IP) and, where feasible, `command=`/`ForceCommand` restrictions. Target accounts get sudoers entries for the specific commands the change window needs — not `ALL`. Remove after (AC-2(2) temporary account management is a reasonable pattern: provision, use, disable).

### Session auditing (AU-14, AU-2, AU-12) — staging *and* prod

You said auditing applies to both, and that's correct at Moderate: staging is where you *rehearse* the audit trail you need in prod. Route agent SSH through a jump host with session recording (native `ssh` session logging, `tlog`, or your PAM solution), or at minimum force `script`/`asciinema` capture on the target. The Claude Code transcript is useful but is **not** an audit record — it's the agent's account of itself. AU-9 wants the log outside the agent's write reach.

For prod changes, CM-3/CM-5 apply: the agent proposes, the change rides your existing change-control process (even a lightweight one), and prod-modifying credentials only exist during the window.

### Claude Code configuration for Tier 2

The sandbox network proxy is your friend here: SSH and API traffic from sandboxed Bash must pass the domain allowlist, giving you a per-destination approval gate (SC-7 at the session level). Add hooks for tool validation (SI-10):

```json
{
  "permissions": {
    "defaultMode": "default",
    "allow": ["Bash(ssh agent-ops@bastion.example.gov *)"],
    "deny": [
      "Bash(ssh root@*)", "Bash(scp:*)", "Bash(rsync:*)",
      "Read(~/.ssh/**)", "Read(./.env*)"
    ]
  },
  "hooks": {
    "PreToolUse": [
      { "matcher": "Bash",
        "command": "python3 ~/.claude/validate_remote_cmd.py",
        "timeout": 5000 }
    ]
  }
}
```

The hook script is where business rules live: reject `ssh` targets not on the approved host list, reject SQL containing DDL/DML keywords for the "read-only discovery" use case, reject parameter patterns your change ticket didn't cover. This is the Tool Validation layer from the classic prompt-injection defense lists, implemented in the harness rather than the prompt.

**Prompt-injection note specific to Tier 2:** the agent is now *reading remote content* — log files, database rows, API responses — any of which can contain adversarial instructions (indirect injection). Your protections are (a) the human approving each subsequent command, (b) read-only credentials making the worst case "reads more than intended," and (c) the egress allowlist making exfiltration require an approved domain. Do not weaken (a) at this tier: **`bypassPermissions` combined with live remote credentials is the specific combination this entire document exists to prevent.**

**You've outgrown Tier 2 when:**
- You want the agent to run long multi-step loops without you watching
- Approval volume makes real-time review a fiction
- The task calls for write access to anything you can't instantly revert

---

## Tier 3 — Full Autonomy ("YOLO Mode") on Dedicated On-Prem Hardware (800-53 Moderate, compensating controls)

**Who you are:** running unattended agent loops — overnight builds, eval harnesses, one-shot autonomous prompts — with Claude Code in `bypassPermissions` / `--dangerously-skip-permissions`, planning and coding against a foundation model reached through your **USAi** gateway (or equivalent authorized inference endpoint). The whole point is *no human in the loop during execution*.

**The design stance:** you are not preventing prompt injection; you are **assuming it succeeds** and engineering the environment so a fully compromised agent has nothing worth stealing, nowhere to send it, and no way to persist. Every control the absent human used to provide is replaced with a technical one:

| Human provided | Technical replacement | Control |
|---|---|---|
| Per-command judgment | Strict sandbox + deny rules (enforced even in bypass mode) | AC-3, AC-6 |
| "Should this touch the network?" | Egress allowlist at host firewall *and* sandbox proxy | SC-7, SC-7(5) deny-all/allow-by-exception |
| "Is this command destructive?" | Dedicated hardware, ephemeral snapshots | SC-39, CP-10 |
| Watching what happened | Full logging shipped off-box | AU-2, AU-3, AU-12, AU-9 |
| Approving the final result | **Mandatory post-hoc diff review before merge/deploy** | CM-3, SA-11 |

### The environment (do these before the first autonomous run)

1. **Dedicated machine or VM** — not your workstation, not shared infrastructure. On-prem box whose only role is agent execution. If a VM: snapshot before every run, diff and revert after (turns persistence attacks into no-ops). SC-39 at the hypervisor boundary in addition to the in-guest sandbox — layered isolation, per SC-7's defense-in-depth intent.
2. **Egress allowlist at the network layer**, independent of the agent's own sandbox (never let the thing being contained also be the thing enforcing containment). Firewall/proxy rules permitting exactly: your USAi/LiteLLM gateway endpoint, and your internal package mirrors if builds need them. Nothing else — no public PyPI/npm unless mirrored, no GitHub unless via an internal proxy with a scoped token. This is CM-7 least functionality applied to a network path, and it is the single control that breaks the exfiltration leg of the "lethal trifecta" (private data + untrusted content + egress).
3. **No credentials of value on the box.** The only secret present should be the gateway API key, which is (a) scoped to inference, (b) rotatable, (c) rate-limited and logged at the gateway — your LiteLLM SpendLogs already give you AU-12 event generation and AU-6 review material on the model-call side. No SSH keys to other systems, no cloud creds, no `.env` copies. If the run needs repo access, use a short-lived deploy token scoped to one repo/branch (the same pattern Anthropic used for Claude Code on the web's git proxy, Oct 2025: scoped credential in the sandbox, real token attached outside it).
4. **Code enters read-only, leaves as a diff.** Mount source read-only where the workflow permits; the agent writes to a work directory; output is reviewed as a diff, never auto-merged. The container pattern from the community is sound: `docker run --network <restricted> -v $(pwd):/workspace:ro -v $(pwd)/out:/out ... claude --dangerously-skip-permissions`.

### Claude Code configuration for Tier 3

```json
{
  "permissions": {
    "defaultMode": "bypassPermissions",
    "deny": [
      "Read(/etc/**)", "Read(~/.ssh/**)",
      "Bash(sudo:*)", "Bash(ssh:*)", "Bash(scp:*)",
      "Bash(curl:*)", "Bash(wget:*)"
    ]
  },
  "sandbox": {
    "allowUnsandboxedCommands": false,
    "failIfUnavailable": true
  }
}
```

Three details that matter and are easy to miss:

- **Deny rules still fire in `bypassPermissions`** (per docs, 2026) — they're the only in-harness policy left, so write them like policy. Given reported deny-rule bugs, back them with a PreToolUse hook and treat the *network firewall* as the control of record.
- **`"allowUnsandboxedCommands": false`** (Strict sandbox mode) — otherwise the sandbox escape hatch retries failed commands outside the sandbox, and in bypass mode there's no human at that prompt.
- **`"failIfUnavailable": true`** — by default a sandbox that can't start prints a warning and runs unsandboxed. In Tier 3 that default silently removes your primary control; make it a hard failure. Verify the resolved state in `/sandbox` → Config tab before every unattended campaign.

### Audit and review (the human returns, after the fact)

- Ship shell history, sandbox proxy logs, and firewall logs off-box in near-real-time (AU-9 protection of audit information — the agent must not be able to edit its own trail).
- Gateway-side, your LiteLLM SpendLogs + request logging give per-call accountability tied to the run (AU-3 content of records).
- Every artifact the loop produces gets human review before it merges or deploys. This is non-negotiable and is the only defense against poisoned output — no amount of isolation makes generated code trustworthy. Frame it to management as CM-3: the agent drafts the change; the human authorizes it; authorization just moved from per-command to per-deliverable.

**Executive translation:** Tier 3 is not "we turned off the safeties." It's "we moved the safeties from the operator to the facility." The audit question to ask any team requesting YOLO mode: *show me the egress allowlist, show me where the logs land, show me who reviews the diff.* If any of the three is missing, they're not at Tier 3 — they're at Tier 1 with the guardrails off.

---

## Appendix A — 800-53 Control Cross-Reference

| Control | Tier 1 | Tier 2 | Tier 3 |
|---|---|---|---|
| AC-3 Access Enforcement | Permission rules | + DB/API read-only roles | Deny rules + hooks |
| AC-6 Least Privilege | Prompts + allow list | AC-6(1) scoped creds per task | Minimal-secret host |
| CM-3/CM-5 Change Control | Human approves each edit | Change window + ticket for prod | Post-hoc diff review gate |
| CM-6 Config Settings | Project settings.json | managed-settings.json (org) | managed-settings.json + image baseline |
| CM-7 Least Functionality | Sandbox domain allowlist | + hook command filtering | Network-layer egress allowlist |
| IA-2/IA-5 Identity & Authenticators | n/a (local) | Dedicated agent accounts, short-lived keys | Gateway key only, rotated |
| SC-7 Boundary Protection | Sandbox network proxy | + per-destination approval | Firewall deny-all/allow-exception (SC-7(5)) |
| SC-39 Process Isolation | Seatbelt/bubblewrap | Same | Same + VM/hardware boundary |
| SI-10 Input Validation | — | PreToolUse hooks | PreToolUse hooks (mandatory) |
| AU-2/3/12/14 Audit | Shell history (informal) | Session recording, jump host | Off-box logs + gateway SpendLogs |
| AU-9 Audit Protection | — | Logs on jump host | Real-time off-box shipping |
| CP-10 Recovery | git | git + config mgmt | Snapshot/revert per run |

## Appendix B — Feature Timeline (verify anything older than ~3 months)

- **Feb 2025** — Claude Code research preview; permission-prompt model, `--dangerously-skip-permissions`
- **Mid-2025** — Hooks (PreToolUse/PostToolUse); managed enterprise settings; `plan` / `acceptEdits` modes established
- **Oct 20, 2025** — `/sandbox` (Seatbelt/bubblewrap filesystem + network isolation), open-source `sandbox-runtime`, Claude Code on the web (Anthropic-managed containers running skip-permissions internally)
- **2025–2026** — `dontAsk` mode; sandbox strict mode (`allowUnsandboxedCommands: false`), `failIfUnavailable`, escape-hatch behavior documented
- **Mar 2026** — Auto Mode (research preview): classifier-based auto-approval; convenience feature, not a control

**Primary references:**
- Sandboxing docs: https://code.claude.com/docs/en/sandboxing
- Engineering post (Oct 2025): https://www.anthropic.com/engineering/claude-code-sandboxing
- Sandbox runtime (Apache-2): https://github.com/anthropic-experimental/sandbox-runtime
- NIST SP 800-53 Rev. 5: https://csrc.nist.gov/pubs/sp/800/53/r5/upd1/final
