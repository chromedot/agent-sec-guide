# Tier 3 — Full Autonomy ("YOLO Mode") on Dedicated Hardware

**800-53 baseline: Moderate, with compensating controls.** &nbsp; Controls:
SC-7, SC-7(5), SC-39, CM-7, IA-5, AU-2/3/9/12, CM-3, CP-10.

**Who you are:** running unattended agent loops — overnight builds, eval
harnesses, one-shot autonomous prompts — with Claude Code in
`bypassPermissions` / `--dangerously-skip-permissions`, planning and coding
against a foundation model reached through your **USAi** gateway (or equivalent
authorized inference endpoint). The whole point is *no human in the loop during
execution*.

!!! info "Persona callouts"
    - **Developer** — you are here for overnight loops and eval harnesses.
      The environment below is a one-time setup; the
      [Podman recipes](../tier3-podman.md) make it repeatable.
    - **Sysadmin** — you likely *own* the Tier 3 box for your teams. The audit
      question at the bottom of this page is your checklist.
    - **Scientist** — long autonomous analysis runs belong here too, not on
      the shared cluster login node. Talk to your sysadmin before your first
      unattended campaign.

**The design stance:** you are not preventing prompt injection; you are
**assuming it succeeds** and engineering the environment so a fully compromised
agent has nothing worth stealing, nowhere to send it, and no way to persist.
Every control the absent human used to provide is replaced with a technical one:

| Human provided | Technical replacement | Control |
|---|---|---|
| Per-command judgment | Strict sandbox + deny rules (enforced even in bypass mode) | AC-3, AC-6 |
| "Should this touch the network?" | Egress allowlist at host firewall *and* sandbox proxy | SC-7, SC-7(5) deny-all/allow-by-exception |
| "Is this command destructive?" | Dedicated hardware, ephemeral snapshots | SC-39, CP-10 |
| Watching what happened | Full logging shipped off-box | AU-2, AU-3, AU-12, AU-9 |
| Approving the final result | **Mandatory post-hoc diff review before merge/deploy** | CM-3, SA-11 |

## The environment (do these before the first autonomous run)

1. **Dedicated machine or VM** — not your workstation, not shared
   infrastructure. On-prem box whose only role is agent execution. If a VM:
   snapshot before every run, diff and revert after (turns persistence attacks
   into no-ops). SC-39 at the hypervisor boundary in addition to the in-guest
   sandbox — layered isolation, per SC-7's defense-in-depth intent.
2. **Egress allowlist at the network layer**, independent of the agent's own
   sandbox (never let the thing being contained also be the thing enforcing
   containment). Firewall/proxy rules permitting exactly: your USAi/LiteLLM
   gateway endpoint, and your internal package mirrors if builds need them.
   Nothing else — no public PyPI/npm unless mirrored, no GitHub unless via an
   internal proxy with a scoped token. This is CM-7 least functionality applied
   to a network path, and it is the single control that breaks the exfiltration
   leg of the "lethal trifecta" (private data + untrusted content + egress).
3. **No credentials of value on the box.** The only secret present should be
   the gateway API key, which is (a) scoped to inference, (b) rotatable,
   (c) rate-limited and logged at the gateway — your LiteLLM SpendLogs already
   give you AU-12 event generation and AU-6 review material on the model-call
   side. No SSH keys to other systems, no cloud creds, no `.env` copies. If the
   run needs repo access, use a short-lived deploy token scoped to one
   repo/branch (the same pattern Anthropic used for Claude Code on the web's
   git proxy, Oct 2025: scoped credential in the sandbox, real token attached
   outside it).
4. **Code enters read-only, leaves as a diff.** Mount source read-only where
   the workflow permits; the agent writes to a work directory; output is
   reviewed as a diff, never auto-merged. The container recipe for this —
   rootless Podman, `:ro` source mount, restricted network — is
   [Tier 3 with Podman](../tier3-podman.md). **No Docker Desktop** (no
   licenses); Podman is Apache-2.0.

Where does the Tier 3 substrate live, per OS?

=== "macOS"

    A dedicated Mac (e.g., a lab Mac mini) works. Run the loop inside a
    rootless **`podman machine`** VM — on Apple silicon Podman uses the Apple
    Virtualization framework (`applehv`, default since Podman 5.0, Mar 2024) —
    so the guest boundary is your SC-39 layer. Recipes:
    [Tier 3 with Podman](../tier3-podman.md). Note `--dangerously-skip-permissions`
    refuses to run as root (per docs, Jul 2026); the container runs it as a
    non-root user.

=== "Linux"

    The reference substrate: a dedicated Linux host or VM, rootless Podman
    (native, no VM layer), host-firewall egress allowlist (nftables example in
    the [Podman page](../tier3-podman.md#egress-network)), logs shipped
    off-box. This is the cheapest correct Tier 3.

=== "WSL2"

    **WSL2 is NOT an approved Tier 3 substrate — use a real Linux host or VM.**
    This is policy, not preference: commands inside the WSL2 VM are largely
    invisible to Windows-side EDR/Sysmon — only `wsl.exe` is logged (Qualys,
    2022; SpecterOps, Jan 2026) — so the AU-2/AU-12 "full audit" leg of Tier 3
    cannot be satisfied on a developer's Windows box, and the host it shares is
    someone's daily driver, violating the dedicated-hardware requirement.
    Details and citations: [WSL2 security](../wsl-security.md#tier-3-wsl2-is-not-an-approved-substrate).

## Claude Code configuration for Tier 3

Copy from `examples/settings.tier3.json`:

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
    "enabled": true,
    "allowUnsandboxedCommands": false,
    "failIfUnavailable": true
  }
}
```

Three details that matter and are easy to miss:

- **Deny rules still fire in `bypassPermissions`** (per docs, verified
  Jul 2026) — they're the only in-harness policy left, so write them like
  policy. Given reported deny-rule bugs (GitHub issues, 2025–2026), back them
  with a PreToolUse hook and treat the *network firewall* as the control of
  record.
- **`"allowUnsandboxedCommands": false`** (*Strict sandbox mode* in the
  `/sandbox` Overrides tab, per docs Jul 2026) — otherwise the sandbox escape
  hatch retries failed commands outside the sandbox, and in bypass mode there's
  no human at that prompt. With strict mode set, the
  `dangerouslyDisableSandbox` parameter is completely ignored; only commands
  explicitly listed in `excludedCommands` run unsandboxed.
- **`"failIfUnavailable": true`** — by default a sandbox that can't start
  prints a warning and runs commands unsandboxed (per docs, Jul 2026). In
  Tier 3 that default silently removes your primary control; make it a hard
  failure. Verify the resolved state in `/sandbox` → Config tab before every
  unattended campaign — or run `scripts/doctor.sh --tier 3`.

## Audit and review (the human returns, after the fact)

- Ship shell history, sandbox proxy logs, and firewall logs off-box in
  near-real-time (AU-9 protection of audit information — the agent must not be
  able to edit its own trail).
- Gateway-side, your LiteLLM SpendLogs + request logging give per-call
  accountability tied to the run (AU-3 content of records).
- Every artifact the loop produces gets human review before it merges or
  deploys. This is non-negotiable and is the only defense against poisoned
  output — no amount of isolation makes generated code trustworthy. Frame it to
  management as CM-3: the agent drafts the change; the human authorizes it;
  authorization just moved from per-command to per-deliverable.

!!! danger "The audit question"
    **Executive translation:** Tier 3 is not "we turned off the safeties." It's
    "we moved the safeties from the operator to the facility." The audit
    question to ask any team requesting YOLO mode: *show me the egress
    allowlist, show me where the logs land, show me who reviews the diff.* If
    any of the three is missing, they're not at Tier 3 — they're at Tier 1 with
    the guardrails off.

→ Implementation recipes: [Tier 3 with Podman](../tier3-podman.md) ·
consolidated [graduation triggers](graduation.md)
