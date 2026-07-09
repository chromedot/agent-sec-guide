# Tier 2 — Remote Changes and Read-Only Credentials

**800-53 baseline: Moderate.** &nbsp; Controls: AC-6(1), IA-2, IA-5, AU-2,
AU-12, AU-14, SI-10, SC-7.

**Who you are:** a systems administrator letting the agent SSH into managed
hosts to make short, supervised changes; or a developer granting the agent a
**read-only** production database account or **read-only** API keys for
discovery, telemetry inspection, and dev support. The system boundary now
extends past the laptop, and the data may include operational/production data —
Moderate baseline.

!!! info "Persona callouts"
    - **Sysadmin** — this is your home tier. Credential scoping and session
      recording below are the whole job.
    - **Developer** — you land here the moment the agent holds a key to
      anything off-box, even "just staging." Keep your entire
      [Tier 1](tier1.md) posture; this page only *adds*.
    - **Scientist** — if the agent queries a shared database or fetches from an
      internal data API, that key puts you here too. The
      [read-only DB pattern](#credential-scoping-ia-5-ac-61) is written for you
      as much as for admins.

**What changes:** the human is still approving each command, so you keep the
Tier 1 posture — but a compromised or confused agent can now reach real
systems, so credentials and network paths become the attack surface. The
controls shift from "what can the process touch locally" to "what can the
identity do remotely."

## Credential scoping (IA-5, AC-6(1))

This is 80% of Tier 2. The agent should hold the weakest credential that
accomplishes the task:

- **Database:** a dedicated read-only role (`GRANT SELECT` on the specific
  schemas, `default_transaction_read_only = on` for Postgres), separate from
  any human account, with its own username so AU logs distinguish agent queries
  from yours (IA-2 individual accountability). Row limits / statement timeouts
  at the DB layer, not the prompt layer.
- **APIs:** read-only, scoped, short-lived keys. If the provider supports
  expiry, set hours not months. Store them in the environment the agent runs
  in — **never** in files inside the working directory, which the model reads
  by design.
- **SSH:** a dedicated agent keypair, `authorized_keys` restricted with `from=`
  (source IP) and, where feasible, `command=`/`ForceCommand` restrictions.
  Target accounts get sudoers entries for the specific commands the change
  window needs — not `ALL`. Remove after (AC-2(2) temporary account management
  is a reasonable pattern: provision, use, disable).

Where the agent's own host keeps those credentials matters per OS:

=== "macOS"

    Keys under `~/.ssh` are protected by POSIX permissions and, for anything in
    Keychain, by TCC consent prompts. Still: deny the agent read access —
    `"Read(~/.ssh/**)"` in permissions **and** `sandbox.credentials`
    (v2.1.187, 2026) to block sandboxed Bash reads and strip secret env vars.

=== "Linux"

    Same two-direction denies (`Read` rule + `sandbox.credentials`). Prefer an
    `ssh-agent` holding the dedicated agent key over key files on disk; the
    sandbox blocks Unix sockets when the seccomp filter is installed (per docs,
    Jul 2026), so agent-forwarding from *inside* sandboxed Bash fails closed —
    run `ssh` as an approved unsandboxed command instead.

=== "WSL2"

    **Agent SSH keys live on ext4 only (`~/.ssh`), never on `/mnt/c`
    (DrvFS).** Any Windows process can read the distro filesystem via `\\wsl$`,
    but keys on the Windows side are readable by *both* worlds and survive
    `wsl --unregister`. Apply the full
    [WSL2 hardening block](../wsl-security.md#the-hardening-block) before
    holding any Tier 2 credential; with interop left enabled (the default), a
    confused agent can invoke `powershell.exe` and reach Windows credential
    stores from Linux.

## Session auditing (AU-14, AU-2, AU-12) — staging *and* prod

Auditing applies to both, and that's correct at Moderate: staging is where you
*rehearse* the audit trail you need in prod. Route agent SSH through a jump
host with session recording (native `ssh` session logging, `tlog`, or your PAM
solution), or at minimum force `script`/`asciinema` capture on the target. The
Claude Code transcript is useful but is **not** an audit record — it's the
agent's account of itself. AU-9 wants the log outside the agent's write reach.

For prod changes, CM-3/CM-5 apply: the agent proposes, the change rides your
existing change-control process (even a lightweight one), and prod-modifying
credentials only exist during the window.

## Claude Code configuration for Tier 2

The sandbox network proxy is your friend here: SSH and API traffic from
sandboxed Bash must pass the domain allowlist, giving you a per-destination
approval gate (SC-7 at the session level). Add hooks for tool validation
(SI-10). Copy from `examples/settings.tier2.json`:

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
      {
        "matcher": "Bash",
        "hooks": [
          {
            "type": "command",
            "command": "python3 ~/.claude/hooks/validate_remote_cmd.py",
            "timeout": 10
          }
        ]
      }
    ]
  }
}
```

The hook script is where business rules live: reject `ssh` targets not on the
approved host list, reject SQL containing DDL/DML keywords for the "read-only
discovery" use case, reject parameter patterns your change ticket didn't cover.
This is the Tool Validation layer from the classic prompt-injection defense
lists, implemented in the harness rather than the prompt. A working reference
implementation ships in this repo: `examples/hooks/validate_remote_cmd.py`
(run `--self-test` to see what it enforces).

!!! warning "Does SSH actually work *through* the sandbox? Verify before you rely on it"
    The sandbox routes network traffic through an HTTP/SOCKS proxy with a
    domain allowlist. Whether a raw `ssh` TCP session on port 22 traverses that
    proxy cleanly is **`(verify)`** against your Claude Code version — several
    CLIs (`gh`, `gcloud`, `terraform`) are documented as needing
    `excludedCommands` under the sandbox (per docs, Jul 2026), and `ssh` may be
    the same. If sandboxed `ssh` fails, the supported fallback is to run it
    *outside* the sandbox via `sandbox.excludedCommands` (`["ssh"]`) — you keep
    the per-command **permission** prompt and the PreToolUse hook as your
    Tier 2 gate, you just don't get the sandbox proxy on that one command. Test
    a no-op `ssh agent-ops@bastion … true` before your first real change window.

!!! tip "Newer credential protections worth adopting (2026)"
    `sandbox.credentials` (v2.1.187, 2026) declares credential files and env
    vars to protect from sandboxed commands: file paths are read-denied and
    variables are unset before each sandboxed command. `"mode": "mask"`
    (v2.1.199, 2026) goes further — the command sees a sentinel and the sandbox
    proxy injects the real value only on requests to listed hosts (requires
    `network.tlsTerminate`). Masking keeps `gh`/`npm` working without ever
    exposing the token to the process. See the
    [sandboxing docs](https://code.claude.com/docs/en/sandboxing) — these
    settings are honored only from user/managed/CLI scopes, not repo settings.

!!! danger "Prompt injection at Tier 2"
    The agent is now *reading remote content* — log files, database rows, API
    responses — any of which can contain adversarial instructions (indirect
    injection). Your protections are (a) the human approving each subsequent
    command, (b) read-only credentials making the worst case "reads more than
    intended," and (c) the egress allowlist making exfiltration require an
    approved domain. Do not weaken (a) at this tier:
    **`bypassPermissions` combined with live remote credentials is the specific
    combination this entire guide exists to prevent.**

## You've outgrown Tier 2 when…

- You want the agent to run long multi-step loops without you watching
- Approval volume makes real-time review a fiction
- The task calls for write access to anything you can't instantly revert

→ Next: [Tier 3](tier3.md) · consolidated [graduation triggers](graduation.md)
