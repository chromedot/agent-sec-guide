# Tier 3 with Rootless Podman

The [Tier 3](tiers/tier3.md) container layer, implemented with
[Podman](https://podman.io/) — daemonless, **rootless by default**, Apache-2.0
licensed. **No Docker Desktop anywhere in this guide** (no licenses, and a
root-owned VM daemon is the wrong shape for this job anyway). Tiers 1–2
require zero container runtime; if you're reading this page, you're building
the Tier 3 environment.

The container is one layer of the Tier 3 stack, not the whole stack:

```text
permissions (deny rules, in-harness)      ← policy
  └─ /sandbox strict mode (Oct 2025)      ← OS enforcement, in-guest
      └─ rootless Podman container        ← this page
          └─ dedicated host + firewall    ← facility (the control of record)
```

## Install

=== "Linux"

    ```bash
    sudo apt-get install podman           # Debian/Ubuntu; dnf on Fedora
    podman info --format '{{.Host.Security.Rootless}}'   # → true
    ```

    Rootless means the container runs in *your* user namespace — a container
    escape lands as an unprivileged user, not root (SC-39).

=== "macOS"

    Containers are Linux; on macOS Podman runs them inside a lightweight VM
    via **`podman machine`** — on Apple silicon it uses the Apple
    Virtualization framework (`applehv`, the default since Podman 5.0,
    Mar 2024). The VM adds a hypervisor boundary on top of the container —
    welcome at Tier 3.

    ```bash
    brew install podman
    podman machine init --rootful=false
    podman machine start
    ```

=== "WSL2"

    Not for Tier 3 — [WSL2 is not an approved Tier 3
    substrate](wsl-security.md#tier-3-wsl2-is-not-an-approved-substrate).
    (Podman itself runs fine in WSL2 for *development* of these recipes.)

## The image

`examples/Containerfile.tier3` builds a minimal agent runner: Node + Claude
Code + git, a non-root `agent` user (required — 
`--dangerously-skip-permissions` refuses to run as root, per docs Jul 2026),
and the Tier 3 `settings.json` baked in read-only:

```bash
podman build -f examples/Containerfile.tier3 -t agent-tier3 .
```

Pin the base image digest and rebuild on your patch cadence — the image is
part of your CM-6 baseline.

## The run recipe

`examples/podman-run-tier3.sh` is the reference invocation. The shape:

```bash
podman run --rm \
  --network=agent-egress \                # restricted network (below)
  --cap-drop=ALL --security-opt=no-new-privileges \
  --read-only --tmpfs /tmp \
  -v "$SRC":/workspace/src:ro \           # code enters read-only
  -v "$OUT":/workspace/out:rw \           # output leaves as a diff
  -e ANTHROPIC_BASE_URL="$GATEWAY_URL" \
  -e ANTHROPIC_AUTH_TOKEN="$GATEWAY_KEY" \ # the ONLY secret on board (IA-5)
  agent-tier3 \
  claude -p "$PROMPT" --dangerously-skip-permissions
```

- **`:ro` source mount** — persistence attacks against the repo become
  no-ops; the agent copies into a work dir and produces `/workspace/out` for
  post-hoc diff review (CM-3).
- **`--read-only` root** — the container filesystem itself is immutable;
  only `/tmp` and `/workspace/out` are writable.
- **`--cap-drop=ALL`, `no-new-privileges`** — CM-7 inside the guest.

## Egress network { #egress-network }

The allowlist that matters is **outside** the container (never let the thing
being contained enforce its own containment — SC-7(5)). Two workable patterns,
in order of preference:

**1. Host firewall + dedicated container network.** Create an isolated Podman
network, then restrict its outbound traffic at the host firewall to the
gateway and mirrors. nftables sketch (adjust interface/subnet to
`podman network inspect agent-egress`):

```bash
podman network create --subnet 10.89.7.0/24 agent-egress
```

```nft
table inet agent_egress {
  chain forward {
    type filter hook forward priority 0;
    ip saddr 10.89.7.0/24 ip daddr <gateway-ip> tcp dport 443 accept
    ip saddr 10.89.7.0/24 ip daddr <mirror-ip>  tcp dport 443 accept
    ip saddr 10.89.7.0/24 udp dport 53 ip daddr <resolver-ip> accept
    ip saddr 10.89.7.0/24 drop
  }
}
```

**2. `--network=none` + explicit proxy.** No network namespace connectivity at
all; the only path out is an HTTP(S) proxy address injected via
`HTTPS_PROXY`, pointing at a host-side proxy that allowlists the gateway. This
is the strictest shape and the easiest to audit, but some tooling handles
proxies badly — budget debugging time.

!!! note "800-53"
    Network pattern 1 or 2 is your SC-7(5) deny-all/allow-by-exception
    implementation and the control of record for the exfiltration leg.
    The in-guest sandbox proxy (Oct 2025) stays on as defense in depth —
    strict mode (`allowUnsandboxedCommands: false`) so nothing runs outside
    it, `failIfUnavailable: true` so it can't silently vanish
    ([Tier 3 config](tiers/tier3.md#claude-code-configuration-for-tier-3)).

## Per-run hygiene

```bash
# snapshot-equivalent for containers: fresh container per run (--rm),
# pinned image, output dir emptied between runs
./examples/podman-run-tier3.sh /path/to/src /path/to/out "your prompt"
podman image prune -f       # on your cadence
```

Ship `$OUT`, shell history from the container log driver, host firewall logs,
and gateway SpendLogs off-box (AU-9/AU-12). Review the diff before anything
merges (CM-3, SA-11).

## Verify

```bash
./scripts/doctor.sh --tier 3    # run INSIDE the container/environment
```

The Tier 3 checks include an egress canary (a TCP connect to a non-allowlisted
address must fail), strict-sandbox settings, and a secrets sweep of the
environment.
