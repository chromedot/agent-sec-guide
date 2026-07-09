# Graduation Triggers — "You've Outgrown This Tier When…"

Consolidated from the tier pages. The tiers are not ranks; they are risk
postures. Moving up means *adding controls*, never removing review. Watch for
your triggers and move **before** the incident, not after.

## Tier 1 → Tier 2

You've outgrown [Tier 1](tier1.md) when:

- The agent needs to touch anything off-box (SSH, prod/staging APIs, databases)
- You're handing it any credential you'd be upset to see on Pastebin
- You catch yourself wanting to leave it running unattended
- **Approval fatigue:** you're approving prompts without reading them — this is
  a signal to change *tiers*, not to hit Shift+Tab into bypass mode

What changes when you graduate: keep everything from Tier 1; add
[credential scoping](tier2.md#credential-scoping-ia-5-ac-61) (dedicated
read-only accounts, short-lived keys) and
[session recording](tier2.md#session-auditing-au-14-au-2-au-12-staging-and-prod)
on remote reach.

## Tier 2 → Tier 3

You've outgrown [Tier 2](tier2.md) when:

- You want the agent to run long multi-step loops without you watching
- Approval volume makes real-time review a fiction
- The task calls for write access to anything you can't instantly revert

What changes when you graduate: the human leaves the execution loop, so every
judgment call becomes a technical control —
[dedicated hardware, network-layer egress allowlist, strict sandbox, off-box
logs, and a mandatory post-hoc diff review](tier3.md#the-environment-do-these-before-the-first-autonomous-run).
There is nothing above Tier 3; "Tier 4" requests are Tier 3 requests with
missing controls.

## Anti-patterns (tier violations, not graduations)

!!! danger "These are the failure modes this guide exists to prevent"
    - **`bypassPermissions` + live remote credentials** on a workstation —
      the exact combination Tier 2 forbids. Graduating means building the
      Tier 3 environment, not flipping the mode flag where you sit.
    - **"Temporary" YOLO mode on your daily driver** to get through a noisy
      task. Fix the noise with allow rules or sandbox auto-allow mode
      (Oct 2025) instead.
    - **Tier 3 on WSL2** — the telemetry gap (only `wsl.exe` is visible to
      Windows EDR; Qualys, 2022) makes the audit leg unsatisfiable on a shared
      workstation. [Policy details](../wsl-security.md#tier-3-wsl2-is-not-an-approved-substrate).
    - **Skipping the diff review because "it's just Tier 1."** Output review
      is the only control against poisoned code at *every* tier.
