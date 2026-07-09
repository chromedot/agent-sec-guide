# Quickstart: Linux

!!! tip "One package install"
    The sandbox (Oct 20, 2025) needs two small packages: `bubblewrap`
    (filesystem isolation) and `socat` (network proxy relay) — per docs,
    Jul 2026.

```bash
sudo apt-get install bubblewrap socat    # Fedora: sudo dnf install bubblewrap socat
npm install -g @anthropic-ai/claude-code
cd your-project
claude          # starts in default (Manual) mode — keep it there
```

Inside the session:

```text
/sandbox        # Dependencies tab shows anything missing; pick a mode
/permissions    # inspect active rules and their source files
```

Copy the Tier 1 settings into your project and commit them:

```bash
mkdir -p .claude
cp /path/to/agentic-coding-guide/examples/settings.tier1.json .claude/settings.json
```

Verify:

```bash
./scripts/doctor.sh --tier 1
```

That's the whole quickstart. Details below the fold.

---

## Ubuntu 24.04+ AppArmor { #ubuntu-2404-apparmor }

Ubuntu 24.04 (Apr 2024) restricts unprivileged user namespaces by default,
which blocks bubblewrap. Check:

```bash
sysctl kernel.apparmor_restrict_unprivileged_userns
```

If it returns `1`, add the one-time AppArmor profile from the official docs
(per docs, Jul 2026):

```bash
sudo tee /etc/apparmor.d/bwrap > /dev/null <<'EOF'
abi <abi/4.0>,
include <tunables/global>

profile bwrap /usr/bin/bwrap flags=(unconfined) {
  userns,
  include if exists <local/bwrap>
}
EOF
sudo systemctl reload apparmor
```

The profile grants only `bwrap` the ability to create user namespaces — not
the commands it runs inside the sandbox. `doctor.sh` warns when the
restriction is active.

## Linux-specific notes

- **Optional seccomp filter:** the `/sandbox` Dependencies tab (per docs,
  Jul 2026) also lists a seccomp filter that adds Unix domain socket blocking.
  Install with `npm install -g @anthropic-ai/sandbox-runtime` if missing —
  recommended, since Unix sockets (Docker socket, D-Bus, `ssh-agent`) are
  classic sandbox-bypass channels.
- **Running inside a container already?** Unprivileged containers can't give
  bubblewrap a fresh `/proc`; the `enableWeakerNestedSandbox` setting exists
  but considerably weakens isolation (per docs, Jul 2026) — only use it when
  the outer container is the real boundary.

## Next steps

- Adopt the [Tier 1 working posture](../tiers/tier1.md#working-posture)
- Watch your [graduation triggers](../tiers/graduation.md)
