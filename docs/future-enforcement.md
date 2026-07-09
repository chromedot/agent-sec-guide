# Future Enforcement — managed-settings.json (stub)

**Current posture: "verify yourself."** This guide assumes **no config
management** — compliance is self-audited via
[`scripts/doctor.sh`](appendices/C-doctor.md) and `/permissions`. This page
exists so that flipping to enforced mode later is a one-page edit.

## The enforcement point that already exists

Claude Code resolves settings in a hierarchy: **managed → project → local →
user** (2025). A `managed-settings.json` deployed by MDM/GPO — or
server-managed settings delivered from Claude.ai (2026) — wins over anything a
developer sets, and developers cannot override it. That file is the CM-6
configuration-settings enforcement point, and it is the main thing **cloud
admins** own in this guide.

What the org would enforce, per tier, is already written and tested as
`examples/managed-settings.example.json`:

- **Managed rules are authoritative** — `allowManagedPermissionRulesOnly: true`
  (per docs, Jul 2026) makes only managed permission rules apply; user/project
  rules can no longer widen the policy. This is the confirmed lever.
- **Ban bypass modes on endpoints** — the example also carries
  `disableBypassPermissionsMode: "disable"` to forbid `bypassPermissions`
  outside Tier 3 environments (AC-6). **`(verify)`:** this exact key is not in
  the public settings reference as of Jul 2026 — confirm it against your
  deployed Claude Code version before relying on it; `allowManagedPermissionRulesOnly`
  above is the documented fallback that already prevents a developer from
  granting themselves bypass via project/user rules.
- **Secret-file deny rules** — `Read(./.env*)` etc., both directions
  ([the asymmetry](tiers/tier1.md)).
- **Sandbox on and unremovable** — `sandbox.enabled: true`,
  `failIfUnavailable: true`, `allowUnsandboxedCommands: false` for managed
  Tier 3 fleets (per docs, Jul 2026: boolean managed values are used and local
  values ignored; array keys merge, so keep managed lists authoritative with
  `allowManagedDomainsOnly` / `allowManagedReadPathsOnly`).
- **Credential protection** — `sandbox.credentials` entries for `~/.ssh`,
  `~/.aws` and secret env vars (v2.1.187, 2026).

## When the switch flips (the one-page edit)

1. Deploy `managed-settings.json` from `examples/managed-settings.example.json`
   via MDM (paths per docs, Jul 2026):
      - macOS: `/Library/Application Support/ClaudeCode/managed-settings.json`
      - Linux / WSL2: `/etc/claude-code/managed-settings.json`
      - Windows: `C:\Program Files\ClaudeCode\managed-settings.json`
        (the legacy `C:\ProgramData\ClaudeCode\` path is **no longer supported
        as of v2.1.75**, early 2026 — migrate any files there).
2. Change this page's status line from "verify yourself" to "enforced;
   doctor.sh confirms."
3. Update `doctor.sh` expectations: the managed-settings detection check
   (v0.2) flips from INFO to FAIL-if-absent.
4. Notify tier owners: nothing in the tier pages changes — the *content* of
   the policy is identical; only who holds the pen changes.

Until then: run the doctor, keep your settings committed to your repos, and
treat this page as the contract for what enforcement will look like.

## Placeholders to replace before you deploy

This guide ships with illustrative stand-ins. Before publishing to your real
GitLab (or any org instance), replace:

- `mkdocs.yml` → `site_url`, `repo_url`, `edit_uri` (currently
  `example.gitlab.io` / `gitlab.example.com`).
- Host/gateway names in the docs and examples: `example.gov`,
  `bastion.example.gov`, `usai-gateway.example.gov`, `mirror.example.gov`, and
  the `USAi` gateway references → your real endpoints. These are clearly-fake
  by design; grep for them (`grep -rn 'example.gov\|USAi\|gitlab.example' .`).
- Any `examples/settings.tier2.json` allow rule referencing
  `agent-ops@bastion.example.gov` → your approved bastion/user.
- `examples/settings.tier3.json` `network.allowedDomains` → your gateway and
  internal mirrors only.

The in-repo `cp examples/...` commands in the quickstarts are already
repo-relative (run them from your clone), so they need no editing.
