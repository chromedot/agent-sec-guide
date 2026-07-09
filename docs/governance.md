# Governance — Ownership, Exceptions, and How to Ask

This page answers the questions a technical guide usually forgets, and that a
large rollout generates on day one: *who owns this, who do I ask, and how do I
get an exception or a Tier 3 approval?* Fill in the **`<TODO>`** contacts before
you publish (see [placeholders to replace](future-enforcement.md#placeholders-to-replace-before-you-deploy)).

## Who owns what

| Area | Owner | What they decide |
|---|---|---|
| This guide's content | `<TODO: platform-sec team / repo maintainer>` | Tier definitions, doc accuracy, `doctor.sh` |
| Endpoint policy (`managed-settings.json`) | `<TODO: cloud admin / IT>` | Org-wide denies, sandbox enforcement ([future enforcement](future-enforcement.md)) |
| Tier 3 environment approval | `<TODO: security / infra>` | Dedicated hardware, egress allowlist, log sink |
| Credential issuance (Tier 2/3) | `<TODO: IAM / DBA / infra>` | Scoped read-only accounts, agent keys, gateway keys |
| Exceptions & risk acceptance | `<TODO: ISSO / AO>` | Anything that deviates from this guide |

## How to request Tier 3

Tier 3 is not self-serve. Bring the **audit question** answered (from the
[Tier 3 page](tiers/tier3.md#audit-and-review-the-human-returns-after-the-fact)) —
a request missing any of the three is not a Tier 3 request:

1. **Show the egress allowlist.** Which exact destinations (gateway, mirrors)
   the network layer permits, and where it's enforced (firewall/proxy, not the
   agent's own sandbox).
2. **Show where the logs land.** Off-box sink for shell history, sandbox proxy
   logs, firewall logs, gateway SpendLogs (AU-9).
3. **Show who reviews the diff.** The named human at the merge/deploy gate
   (CM-3, SA-11).

Submit to `<TODO: request channel / ticket queue>`. Expected turnaround:
`<TODO>`.

## How to request an exception

Use the exception process when a control in this guide genuinely doesn't fit —
e.g. native Windows with a real need for remote reach (see
[native Windows](quickstart/windows-native.md)), or a tool not covered here.
An exception records the deviation, the compensating control, and an expiry.
File at `<TODO: exception/risk-acceptance workflow>`; exceptions are
time-boxed and reviewed at `<TODO: cadence>`.

## How to report a problem or contribute a fix

- **Doc error or an out-of-date dated claim:** `<TODO: repo issues / MR>`. Dated
  claims older than ~3 months are expected to be re-verified — flag them.
- **`doctor.sh` false positive/negative:** include `doctor.sh --tier N --json`
  output and your platform.
- **Other-tool parallels** ([Appendix B](appendices/B-other-tools.md)): these
  are community-maintained — send date-verified corrections.

## Fast triage: which tier am I?

Four questions; the first "yes" going down sets your floor:

1. Will the agent run **unattended** (no human watching each step)? → **Tier 3**
   (and it needs an approved environment — see above).
2. Does the agent hold a **credential** to anything off-box (SSH, DB, API),
   even read-only? → **Tier 2**.
3. Are you on **native Windows** with no WSL2? → **Tier 1 ceiling**
   ([why](quickstart/windows-native.md)).
4. Otherwise → **Tier 1**. Run `./scripts/doctor.sh --tier 1` to confirm your
   setup matches.
