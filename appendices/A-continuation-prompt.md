# agentic-guide-continuation-v2.md
# Handoff: Maintain/extend the NIST Agentic Coding Security Guide Repo
# Style: one-shot loop prompt for an autonomous Claude Code session
# Supersedes: agentic-guide-kickstart-v1.md (v1 executed Jul 2026; repo built)

## MISSION (unchanged)

Maintain the GitLab repository `agentic-coding-guide`: an mkdocs-material
GitLab Pages site — a tiered security guide for agentic coding tools (Claude
Code as reference implementation) at a large, heterogeneous org (every OS,
developers AND scientists). Optimize for EASE OF IMPLEMENTATION and LOW
MAINTENANCE over completeness. Tiers 1–2 demand nothing beyond built-in
tooling; containers appear only at Tier 3 (rootless Podman, never Docker
Desktop).

## STATE AS OF v2 (Jul 2026)

v1 is fully built on branch `build/v1`: scaffold + CI, tiers/{1,2,3,graduation},
personas, 4 quickstarts, wsl-security (with empirical bwrap-interop results),
tier3-podman, future-enforcement stub, all examples (JSON validated, hook
self-tested), doctor.sh v0.2 (shellcheck-clean, live-tested on WSL2), and
appendices B/C/D. `mkdocs build --strict` passes. Claude Code observed at
v2.1.197; sandboxing docs verified Jul 2026.

## NON-NEGOTIABLE DESIGN DECISIONS (do not relitigate)

1. **Tiers scale controls inversely with human oversight.** Tier 1 = human in
   loop, built-in controls only (800-53 Low). Tier 2 = remote reach with scoped
   read-only creds, still human-approved (Moderate). Tier 3 = full autonomy,
   dedicated environment, compensating technical controls (Moderate).
2. **No Docker Desktop anywhere** (no licenses). Tier 3 containerization =
   rootless **Podman** (Apache-2.0). On macOS Tier 3, `podman machine` (Apple
   Virtualization framework, applehv default since Podman 5.0, Mar 2024).
   Tiers 1–2 require ZERO container runtime.
3. **Rootless-Docker note stays prominent in Tier 1** (docs/tiers/tier1.md):
   containers not required because (a) the operator is the control (AC-6/CM-3);
   (b) `/sandbox` (Oct 2025) covers the same threat with zero/near-zero setup;
   (c) an ignored mandate trains users to ignore all guidance.
4. **No config management assumed.** managed-settings.json is a FUTURE
   enforcement path (docs/future-enforcement.md is the one-page flip);
   current posture is "verify yourself" via doctor.sh and `/permissions`.
5. **Windows/WSL2 is a first-class, security-critical path** at EVERY tier.
   Native Windows: no sandbox support — Tier 1 only, caveat box, doctor WARN.
6. **Tool scope:** Claude Code is the reference implementation. Cline, VS Code
   / Copilot agent mode, Gemini CLI, Codex CLI live in appendices/B only —
   parallels + links out, community-maintained, no tutorials.
7. **Dates in parentheses** on every product-feature claim. Anything not
   dateable from primary docs stays marked `(verify)`.

## REPO STRUCTURE (as built)

Per kickstart v1, with one adjustment: `appendices/*.md` at repo root are the
single source and are published into the site via `pymdownx.snippets` include
stubs at `docs/appendices/*.md` (mkdocs requires nav files under docs_dir).
Relative links inside appendices are written for the docs/appendices/ include
context. Repo also carries `.claude/settings.json` (= examples/settings.tier1.json,
dog food) and a `.venv` (gitignored) for `mkdocs build --strict`.

## DEVIATIONS (v1 build vs kickstart spec)

1. **Appendices publishing** — root `appendices/` + snippet includes under
   `docs/appendices/` (above). Consequence: relative links in root files
   render correctly on the site, not in GitLab file view.
2. **Hook schema** — the seed doc's `hooks.PreToolUse` snippet used an
   obsolete flat shape; examples and docs/tiers/tier2.md use the current
   schema (`matcher` + `hooks: [{type: "command", command, timeout}]`,
   timeout in seconds; per hooks docs, Jul 2026).
3. **CI JSON validation** uses `python3 -m json.tool` (python:3.12-slim image
   has no jq); local acceptance used `jq .` per spec — both ran clean.
4. **Interop-inside-bwrap: TESTED, not open.** v1 spec assumed untestable on
   the build host; bubblewrap was installable, so it was tested (Jul 2026):
   plain bwrap (full root bind, even `--unshare-pid --unshare-ipc`) does NOT
   block WSL2 interop — `cmd.exe` launches; masking `/run` + unsetting
   `WSL_INTEROP` blocks it. Untested remainder: behavior under Claude Code's
   actual generated profile with/without the optional seccomp filter.
   Documented in docs/wsl-security.md (admonition) and probed by doctor.sh.
5. **"doctor.sh runs clean on this host"** — interpreted as: script executes
   correctly with correct exit-code semantics (verified, tier 1 and 3). The
   build host itself legitimately FAILS two checks (wsl.conf interop enabled,
   Windows PATH appended) because hardening /etc/wsl.conf would break the
   operator's interop-dependent tooling (their `claude`/`npm` inside WSL are
   Windows binaries). Left to the operator — see NEXT-SESSION.
6. **doctor.sh v0.2 scope** — includes items the kickstart listed as "future
   session" (--json, Cline/VS Code stubs, shellcheck CI) because the seed
   file's own v0.2 TODOs required them; egress canary rewritten as raw TCP
   connect (block-page-proxy-proof); jget fallback prints bare values.
7. **`Bash(cat *.env*)`-style managed denies** in
   examples/managed-settings.example.json use glob forms that should be
   re-verified against the permission-rule matcher before enforcement
   (marked here rather than inline to keep the example clean).

## SESSION-OBSERVED WSL WEAKNESSES (folded into v1.0.1, Jul 2026)

The build ran with the **Windows** Claude Code binary driving the Pengwin
distro via `wsl.exe … bash -lc`. Four things surfaced and are now in the guide:

1. **Windows-binary trap** — `command -v claude` → `/mnt/c/.../npm/claude`;
   `node` absent in-distro. Running the Windows build inside WSL bypasses all
   Linux-side sandbox/permission controls. Added: doctor FAIL when `claude`
   resolves under `/mnt/`; danger box in docs/quickstart/windows-wsl2.md;
   DrvFS-quirks section in docs/wsl-security.md.
2. **Interop escape framing sharpened** (still honest): plain bwrap does not
   contain interop, and `allowUnsandboxedCommands`/`failIfUnavailable` are the
   *wrong lever* (different code path) — a `danger` box now says so. The
   real-profile-under-seccomp case is **kept UNTESTED** per house rule #7; not
   over-claimed as "confirmed."
3. **Zone.Identifier ADS** — seed files arrived with `*:Zone.Identifier`
   provenance companions. Added to .gitignore; doctor WARNs; documented.
4. **Exec bits + line endings** — Windows-side writes with `core.filemode=false`
   recorded scripts as `100644` (would break `./doctor.sh` on a Linux clone);
   fixed with `git update-index --chmod=+x` and a `.gitattributes` (`eol=lf`).
   Note: line endings were already LF (no CRLF found) — `.gitattributes` is
   preventive for future cross-platform checkouts, not a fix for existing files.

Distro correction: build host is **Pengwin 13 / Debian trixie**, bubblewrap
0.11.0 — not Ubuntu. The AppArmor userns check reads the sysctl directly, so it
stays correct cross-distro (the key is absent here → no-warn).

## PRE-ROLLOUT HARDENING (v1.0.2, Jul 2026)

Assessment-driven pass (rollout-readiness) plus Gemini 3.1 Pro verification of
`(verify)` claims. Verified against primary docs where load-bearing:

1. **Managed-settings Windows path fixed** — was legacy
   `C:\ProgramData\ClaudeCode\`; correct path is
   `C:\Program Files\ClaudeCode\managed-settings.json` (legacy unsupported as
   of **v2.1.75**, early 2026; confirmed against docs). macOS/Linux unchanged.
2. **Bypass-ban key honesty** — `disableBypassPermissionsMode` is NOT in the
   public settings reference (Jul 2026). Kept in the example but marked
   `(verify)` in future-enforcement.md; added `allowManagedPermissionRulesOnly:
   true` (documented, confirmed) as the real lever. **NEXT: confirm the exact
   bypass-disable key for the deployed version.**
3. **Network default-deny preempt** — new tip box in tier1.md (+ scientist
   section): first `npm/pip/conda/cargo` run prompts once; how to pre-allow
   registries via `sandbox.network.allowedDomains`. Top expected support ticket.
4. **Scientist confidentiality gap** — personas.md now covers `denyRead` +
   `Read(...)` deny for sensitive datasets (default sandbox read = whole
   machine), not just `denyWrite` for integrity.
5. **SSH-through-sandbox** marked `(verify)` in tier2.md with the
   `excludedCommands: ["ssh"]` fallback — raw SSH through the HTTP/SOCKS proxy
   is unconfirmed.
6. **New governance.md** — ownership table, Tier 3 request checklist, exception
   process, tier self-triage. Contains `<TODO>` contacts to fill before publish.
7. **Placeholders** — `/path/to/…` copy commands made repo-relative; deploy-time
   placeholder checklist added to future-enforcement.md. `example.gov`/`USAi`/
   `mkdocs.yml` URLs remain intentional stand-ins (listed in the checklist).
8. **Appendix B** — Cline/Copilot/Gemini/Codex claims verified Jul 2026
   (secondary source). Notable: **Codex added native-Windows sandboxing (OS
   tokens + filesystem ACLs, May 2026)** — the one tool here with OS-enforced
   isolation on native Windows; Gemini uses `GEMINI_SANDBOX`/`GEMINI_YOLO_MODE`;
   Copilot uses `chat.tools.terminal.autoApprove` + Docker Sandboxes/Dev
   Containers; Cline is Plan/Act + YOLO Mode, no OS sandbox.
9. **Index masthead** — "verified against v2.1.197 / Jul 2026" abstract box.

## SPECS STILL IN FORCE

- WSL SECURITY CONTENT: six defaults + hardening block + per-tier frame, as
  now written in docs/wsl-security.md — keep citations (Ubuntu, Qualys ×2,
  WithSecure, SpecterOps Jan 2026) live.
- DOCTOR CONTRACT: bash 3.2, coreutils only (jq optional), --tier/--json,
  exit 0/1/2 (+64 usage), PASS/WARN/FAIL + one-line remediation + 800-53
  control per check. v0.3 TODOs at bottom of scripts/doctor.sh.
- APPENDIX D: keep aligned with https://code.claude.com/docs/en/sandboxing;
  re-verify quarterly.
- LOOP INSTRUCTIONS + self-verify: mkdocs build --strict for docs changes;
  jq/json.tool for JSON; bash -n + shellcheck + live --tier 1/3 for doctor;
  hook --self-test for examples/hooks. Conventional commits; never amend or
  force.

## NEXT-SESSION

0. **Continuing on macOS** (operator is moving off the WSL2 build host). On the
   Mac: clone the repo (exec bits now recorded correctly — verify with
   `git ls-files --stage scripts/`), `python3 -m venv` + install
   mkdocs-material/mermaid2, run `scripts/acceptance.sh`. macOS uses built-in
   Seatbelt, so `doctor.sh --tier 1` should PASS clean there (no WSL findings,
   `claude` not under `/mnt/`) — a good confirmation the guide's happy path
   works. The WSL2-specific pages need no macOS changes.
1. **Interop under the real sandbox** (still open, WSL2-only): on a WSL2 host,
   run a *sandboxed* Bash command invoking `cmd.exe` with and without
   `@anthropic-ai/sandbox-runtime` (seccomp helper); update the UNTESTED box in
   docs/wsl-security.md. The v1.0.1 danger box states the confirmed parts
   (plain bwrap doesn't contain interop; bypass settings don't help); this item
   closes the real-profile remainder.
2. **Operator action (WSL host):** decide whether to apply
   examples/wsl.conf.hardened on that host (breaks Windows-interop
   `claude`/`npm` inside the distro — install native Linux node first, which
   also clears the new Windows-binary FAIL), then re-run doctor for a clean
   tier 1.
3. **Placeholders (checklist now in future-enforcement.md):** fill `<TODO>`
   contacts in governance.md; set real `mkdocs.yml` `site_url`/`repo_url`; swap
   `example.gov`/`USAi` endpoints. Managed-settings paths are now verified/fixed
   (Windows → `C:\Program Files\ClaudeCode\`).
4. **Confirm the bypass-disable managed key** (`disableBypassPermissionsMode`
   or its current equivalent) against the deployed Claude Code version — it is
   the one shipped example key not in the public settings reference. Appendix B
   tool claims are verified Jul 2026 (secondary source); re-date if >3 months.
9. **Run `doctor.sh` on macOS and plain (non-WSL) Linux** before rollout — it
   has only executed on WSL2/Pengwin. Logic looks portable (bash 3.2 `/dev/tcp`,
   BSD-compatible `find`, `/proc` reads guarded), but it is unproven off-WSL;
   the macOS branch (`sandbox-exec` check) is untested. The operator's Mac move
   is the natural place (see item 0).
10. **Verify SSH-through-sandbox** at Tier 2 (item marked (verify) in tier2.md).
5. **doctor v0.3:** parse the CLI's actual resolved sandbox config; self-update
   via release tag; read Cline/Copilot auto-approve settings, not just
   presence; PowerShell port for native-Windows Tier 1 users.
6. **CI hardening:** pin pip package versions in .gitlab-ci.yml; consider a
   link-checker job.
7. **Auto Mode (research preview, Mar 2026):** watch for GA; if it ships as a
   default, tier pages need a "classifier is not a control" pass.

## ACCEPTANCE (for any future session's changes)

Strict build passes; doctor.sh script-clean (bash -n, shellcheck, live tier 1
and 3, --json parses); no page requires Docker Desktop anywhere; Tier 1 pages
contain zero container content except the rootless-docker note; every feature
claim carries a date or (verify); this file regenerated with a version bump,
DEVIATIONS, and NEXT-SESSION before the final commit.
