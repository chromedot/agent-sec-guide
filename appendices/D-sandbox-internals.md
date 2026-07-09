# Appendix D — Sandbox Internals: Seatbelt and bubblewrap

**Audience:** security reviewers who must approve this guide. This is the "how
do we know the boundary is real" page. Primary sources:
[Anthropic engineering post](https://www.anthropic.com/engineering/claude-code-sandboxing)
(Oct 2025), the open-sourced
[`sandbox-runtime`](https://github.com/anthropic-experimental/sandbox-runtime)
(Apache-2.0, Oct 2025), the
[sandboxing docs](https://code.claude.com/docs/en/sandboxing) (verified
Jul 2026), and the
[claudecodecamp teardown](https://www.claudecodecamp.com/p/claude-code-sandboxing-how-sandbox-works-and-what-it-doesn-t-protect)
(2025).

## The enforcement path

```mermaid
sequenceDiagram
    participant M as Model (proposes command)
    participant H as PreToolUse hooks (Jul 2025)
    participant P as Permission engine (rules + mode)
    participant S as Sandbox setup (Seatbelt / bwrap)
    participant K as OS kernel
    participant X as Network proxy (outside sandbox)

    M->>H: Bash tool call
    H-->>M: allow / deny / rewrite (SI-10)
    H->>P: proceed
    P-->>M: prompt user, auto-allow, or deny (AC-3/AC-6)
    P->>S: approved → wrap command
    S->>K: exec inside profile (SC-39)
    K-->>S: EPERM on out-of-policy file access
    S->>X: all sockets forced through proxy
    X-->>S: domain allowlist verdict (SC-7)
```

Two properties matter for review: the *hook and permission* layers evaluate
the **command string before it runs** — the model can be fooled about what a
string does; and the *sandbox* layer constrains the **running process** — it
holds "regardless of what the model chose to run and even if an allowed
command does more than its name suggests" (docs, Jul 2026). That asymmetry is
why this guide treats permissions as policy and the sandbox as enforcement.

## macOS: Seatbelt

Seatbelt is the userland face of the **TrustedBSD MAC framework** that ships
in macOS — the same mechanism Apple uses to confine Chrome renderers, iOS
apps, and most OS services. Profiles are Scheme-like policy files evaluated in
the kernel; `sandbox-exec(1)` still exists (deprecated but functional) and is
what the runtime drives. **Claude Code's profile derives from Chrome's
renderer sandbox policy** (claudecodecamp analysis, 2025; Anthropic
engineering post, Oct 2025) — a deliberately conservative lineage: Chrome's
renderer profile is among the most attacked and hardened Seatbelt policies in
existence.

Review-relevant Seatbelt properties:

- Denied paths are invisible/unopenable at the syscall level; `exec` outside
  allowed paths fails — no LD_PRELOAD-style userland trickery survives that.
- Seatbelt can filter **Unix domain sockets by path** — the network boundary
  ("only talk to the proxy's socket") is expressible directly
  (claudecodecamp, 2025).
- Apple Events are blocked by default; the `allowAppleEvents` opt-in
  (v2.1.181, 2026) removes code-execution isolation and is only honored from
  user/managed/CLI settings — project settings cannot enable it (docs,
  Jul 2026).

## Linux and WSL2: bubblewrap (+ optional seccomp)

[bubblewrap](https://github.com/containers/bubblewrap) is the unprivileged
sandboxing tool from the **Flatpak lineage** (its setuid-less core, split out
2016). The runtime composes:

- **User namespaces** — the sandboxed process gets an unprivileged mapping;
  no root, no setuid escalation (`--unshare-user`).
- **Mount namespaces** — a curated view of the filesystem: working directory
  and session temp writable, everything else read-only or absent.
- **Network isolation via proxy** — rather than `--unshare-net` with a veth,
  the runtime routes traffic through a **Unix socket bridged by `socat`** to
  a proxy running *outside* the sandbox, which enforces the domain allowlist.
- **seccomp filter (optional dependency)** — blocks Unix domain socket
  connections. Linux's seccomp cannot filter sockets *by path* the way
  Seatbelt can — it is all-or-nothing (claudecodecamp, 2025) — which is why
  it ships as a separate helper (`npm install -g
  @anthropic-ai/sandbox-runtime`, docs Jul 2026). **Without it, any Unix
  socket on the host is reachable** from sandboxed code: Docker socket,
  D-Bus, `ssh-agent` — and on WSL2 the interop socket
  ([empirically confirmed on this repo's build host, Jul 2026](../wsl-security.md#interop-inside-the-sandbox)).

**Ubuntu 24.04+ interaction:** the default AppArmor policy restricts
unprivileged user namespaces (`kernel.apparmor_restrict_unprivileged_userns=1`,
Apr 2024), which breaks bwrap. The fix is a tiny AppArmor profile granting
`userns` to `/usr/bin/bwrap` only — not to anything bwrap runs
([Linux quickstart](../quickstart/linux.md#ubuntu-2404-apparmor); docs,
Jul 2026). Inside unprivileged containers, bwrap cannot mount a fresh
`/proc`; the `enableWeakerNestedSandbox` escape exists but considerably
weakens isolation (docs, Jul 2026).

## The two sandbox modes (identical boundaries)

**Auto-allow** and **regular permissions** enforce *the same* filesystem and
network restrictions; the only difference is whether sandboxed commands are
auto-approved or still prompt (docs, Jul 2026). Even in auto-allow: explicit
deny rules always apply; `rm`/`rmdir` against `/`, `$HOME`, and critical
paths still prompt; content-scoped ask rules (`Bash(git push *)`) still
prompt; a bare `Bash(*)` ask rule is skipped for sandboxed commands but still
applies to fallback commands.

## The settings that matter (review checklist)

| Setting | Default | Review significance |
|---|---|---|
| `sandbox.enabled` | false | the whole layer; enforce via managed settings for fleets |
| `sandbox.allowUnsandboxedCommands` | true | **the escape hatch.** On failure the model may retry with `dangerouslyDisableSandbox` → regular prompt. `false` = *Strict sandbox mode*: the parameter is completely ignored; only `excludedCommands` entries run outside (docs, Jul 2026). Non-negotiable at Tier 3. |
| `sandbox.failIfUnavailable` | false | default = warn and run **unsandboxed** when deps are missing. `true` for any environment where the sandbox is a security gate. |
| `sandbox.filesystem.denyRead` | — | blocks **Bash subprocesses only**. The native Read tool is governed by permission rules, not the sandbox — deny both directions. |
| `sandbox.excludedCommands` | `[]` | each entry runs fully unsandboxed; no managed-only lockdown exists for this array (docs, Jul 2026) — keep it short and audited. |
| `sandbox.network.allowedDomains` / `deniedDomains` | none pre-allowed | proxy allowlists by client-supplied hostname; `allowManagedDomainsOnly` locks it to managed values. |
| `sandbox.credentials` (v2.1.187, 2026) | none | deny-reads credential files / unsets env vars for sandboxed commands; `mask` mode (v2.1.199, 2026) substitutes sentinels and injects real values at the proxy (requires `network.tlsTerminate`). |

## What the sandbox does NOT cover (verified against docs, Jul 2026)

- **Read/Edit/Write tools** — permission system only. A `denyRead` sandbox
  rule does not stop the model itself reading a secret; use `Read(...)` deny
  rules.
- **MCP tools and WebFetch** — not Bash subprocesses; governed by their own
  permission rules. An MCP server is *outside* the boundary entirely.
- **Environment variables** — sandboxed commands inherit the parent
  environment, credentials included, unless `sandbox.credentials` or
  `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB` strips them.
- **TLS contents** — the proxy allowlists by client-supplied hostname and by
  default does not terminate TLS, so **domain fronting** can potentially
  reach non-allowlisted hosts behind broad allows like `github.com` (docs
  warning, Jul 2026). Threat models needing more require a TLS-terminating
  custom proxy — or Tier 3's network-layer controls.
- **Computer use** — runs on the real desktop, different boundary.

Defensive details worth quoting in review: the sandbox denies writes to every
scope's `settings.json` and the managed-settings directory, so a sandboxed
command cannot rewrite its own policy; subagents share the parent session's
sandbox config (docs, Jul 2026).

## The layered model (what approves what)

| Layer | Mechanism | Tier | 800-53 |
|---|---|---|---|
| Policy | permission rules, modes, hooks | 1+ | AC-3, AC-6, SI-10 |
| OS | Seatbelt / bwrap(+seccomp) via `/sandbox` (Oct 2025) | 1+ | SC-39, CM-7 |
| Container | rootless [Podman](../tier3-podman.md), `:ro` mounts, cap-drop | 3 | SC-39, CM-6 |
| Facility | dedicated host, network egress allowlist, off-box logs | 3 | SC-7(5), AU-9 |

Each layer assumes the ones above it fail. That is the design stance the
reviewer is being asked to approve — not "the sandbox is unbreakable," but
"no single layer is load-bearing alone."
