# Quickstart: Windows (WSL2)

!!! tip "Install path + mandatory hardening"
    WSL2 is a first-class platform for agentic work — but its *defaults*
    dissolve the Windows/Linux boundary in both directions. The hardening
    step below is **mandatory at every tier**, not optional polish.
    Why: [WSL2 security](../wsl-security.md).

!!! danger "Verify you're running the Linux-native CLI, not the Windows build"
    The single most common WSL2 setup mistake: `npm install -g` run from a
    **Windows** terminal installs the Windows build of Claude Code, which then
    appears on your WSL PATH (via `appendWindowsPath`). Launching it inside a
    WSL tab runs a *Windows* process that drives Linux over interop —
    **bypassing every Linux-side sandbox and permission control this guide
    relies on.** Before every session:

    ```bash
    which claude    # must NOT start with /mnt/
    ```

    If it prints a path under `/mnt/c/...`, exit and reinstall from inside WSL
    with a Linux Node.js: `npm install -g @anthropic-ai/claude-code`.
    `doctor.sh` FAILs this check. Keep repos on ext4 (`~/src`), never `/mnt/c`.

From PowerShell (skip what you already have):

```powershell
wsl --install -d Ubuntu     # or your approved distro
wsl -l -v                   # MUST say VERSION 2 — the sandbox does not run on WSL1
wsl --update                # WSL kernel has no livepatch; update explicitly
```

Inside the distro:

```bash
sudo apt-get install bubblewrap socat
npm install -g @anthropic-ai/claude-code

# MANDATORY hardening — copy the repo's hardened wsl.conf:
sudo cp /path/to/agentic-coding-guide/examples/wsl.conf.hardened /etc/wsl.conf
```

Back in PowerShell, restart WSL to apply, then verify inside the distro:

```powershell
wsl --shutdown
```

```bash
mkdir -p ~/src && cd ~/src/your-project    # repos live on ext4, NEVER /mnt/c
claude                                     # then: /sandbox, /permissions
./scripts/doctor.sh --tier 1               # audits the WSL hardening too
```

That's the whole quickstart. Details below the fold.

---

## What the hardening changes (and why)

`examples/wsl.conf.hardened` sets, per
[WSL2 security](../wsl-security.md#the-hardening-block):

- `[interop] enabled=false` — Linux processes can no longer execute Windows
  binaries (`cmd.exe`, `powershell.exe`), closing a sandbox-adjacent bypass
  channel ([Ubuntu WSL security overview](https://documentation.ubuntu.com/wsl/stable/explanation/security-overview/)).
- `appendWindowsPath=false` — Windows executables no longer silently on the
  agent's PATH.
- `[automount] options="metadata,ro"` — `/mnt/c` becomes **read-only**: an
  unsandboxed or escaped agent cannot write into your Windows profile.
  (Tier 3 would set `enabled=false`, but
  [WSL2 is not an approved Tier 3 substrate](../tiers/tier3.md).)
- `[boot] systemd=true` — required by some distros' packaging; harmless
  otherwise.

## WSL2-specific notes

- **Repos on ext4 (`~/src`), never `/mnt/c`** — performance *and* boundary:
  DrvFS files are Windows files, readable and writable by every Windows
  process with your token.
- **Windows can read your entire distro** via `\\wsl$` regardless of the
  hardening — treat Windows-side malware as in-scope for your Linux secrets
  ([WSL2 security](../wsl-security.md#the-reverse-direction-windows-reads-your-distro)).
- **Sandboxed commands can't launch Windows binaries** even with interop on:
  WSL hands them off over a Unix socket, which the sandbox blocks (per docs,
  Jul 2026). Don't rely on that alone — the socket blocking needs the optional
  seccomp filter (`npm install -g @anthropic-ai/sandbox-runtime`), and
  *unsandboxed* commands still get full interop. Disable interop anyway.
- **Update cadence:** `wsl --update` regularly — the WSL2 kernel has no
  livepatch (Ubuntu WSL docs).

## Next steps

- Read [WSL2 security](../wsl-security.md) once, in full — it's the one deep
  page this platform requires
- Adopt the [Tier 1 working posture](../tiers/tier1.md#working-posture)
