# WSL2 Security for Agentic Work — All Tiers

**Thesis, stated plainly: WSL2 is less secure *by default* than macOS for
agentic work.** Not because the VM is weak — it's a real Hyper-V VM with a real
Linux kernel — but because the default configuration deliberately dissolves the
Windows/Linux boundary **in both directions**. Convenience features for humans
are bypass channels for agents. Every one of them is configurable; almost
nobody configures them.

This page is the deep guide. The five-minute version is the
[WSL2 quickstart](quickstart/windows-wsl2.md); the copy-paste artifact is
`examples/wsl.conf.hardened`.

## The six defaults that matter

### 1. `/mnt/c` is mounted read-write with your Windows token

By default (DrvFS automount), the entire Windows system drive is writable from
Linux with the WSL user's Windows permissions. An agent that escapes its
sandbox — or simply runs unsandboxed — writes directly into the Windows
profile: startup folders, `%APPDATA%`, browser profiles, PowerShell profile
scripts. macOS has no equivalent "second OS writable by default."

### 2. Interop: Linux processes can execute Windows binaries

Enabled by default via binfmt: any Linux process can run `cmd.exe`,
`powershell.exe`, or any `.exe` under `/mnt/c` — a sandbox-adjacent bypass
channel from the agent's world into Windows. Disable via `/etc/wsl.conf`
`[interop] enabled=false`
([Ubuntu WSL security overview](https://documentation.ubuntu.com/wsl/stable/explanation/security-overview/)).

### 3. `appendWindowsPath=true`: Windows executables silently on the agent's PATH

The default puts the whole Windows PATH — including anything user-writable on
it — onto the Linux PATH. The agent's `where-is-this-tool` heuristics will
happily find and propose Windows binaries; on this very build host, `npm` and
`claude` resolve to `/mnt/c/...` Windows installs inside the distro.

### 4. The telemetry gap: Windows EDR cannot see inside the VM

Commands inside the WSL2 VM are largely invisible to Windows-side EDR/Sysmon —
classic telemetry records little more than a `wsl.exe` process launch while a
full Linux toolchain runs in the guest. References:
[Qualys part 1](https://blog.qualys.com/vulnerabilities-threat-research/2022/03/22/implications-of-windows-subsystem-for-linux-for-adversaries-defenders-part-1)
/ [part 2](https://blog.qualys.com/vulnerabilities-threat-research/2022/04/20/implications-of-windows-subsystem-for-linux-for-adversaries-defenders-part-2)
(2022), WithSecure (F-Secure),
["WSL2 — the other 'other' attack surface"](https://www.withsecure.com/en/expertise/blog-posts/wsl2-the-other-other-attack-surface)
(2021), and SpecterOps,
["One WSL BOF to Rule Them All"](https://specterops.io/blog/2026/01/16/one-wsl-bof-to-rule-them-all/)
(Jan 2026) on pivoting into WSL2 distros precisely *because* defenders can't
see there. This gap is why
[Tier 3 on WSL2 is banned](#tier-3-wsl2-is-not-an-approved-substrate), and it
weakens the AU-2/AU-12 story at every tier.

### 5. The reverse direction: Windows reads your distro { #the-reverse-direction-windows-reads-your-distro }

Any Windows process running as you can read and write the **entire distro
filesystem** via `\\wsl$` / `\\wsl.localhost`. Windows-side malware can tamper
with the agent's configuration: `~/.claude/settings.json`, hooks, shell rc
files — the very controls the tiers depend on. Contrast macOS, where TCC and
SIP gate cross-application file access. Mitigation is honesty, not config:
treat the distro as *inside* the Windows trust boundary, keep real secrets out
of both worlds ([Tier 2 rules](tiers/tier2.md)), and let `doctor.sh` re-audit
the settings the agent depends on.

### 6. `wsl.exe -u root` is free root

Any Windows process can start a shell as root in the distro — no sudo
password, by design. In-distro protections (file permissions, sudoers) protect
against in-distro accidents, not against the Windows side. This also means the
distro's "root barrier" adds no security against anything that can run
`wsl.exe`.

## The hardening block { #the-hardening-block }

Ship this at **every tier** on WSL2 — it is `examples/wsl.conf.hardened`:

```ini
[interop]
enabled = false
appendWindowsPath = false

[automount]
# Tier 1: options = "metadata,ro"  (read-only /mnt/c)
# Tier 3: enabled = false          (no Windows mounts at all — but see policy:
#                                   WSL2 is not an approved Tier 3 substrate)
options = "metadata,ro"

[boot]
systemd = true
```

Apply with `sudo cp examples/wsl.conf.hardened /etc/wsl.conf`, then
`wsl --shutdown` from PowerShell. `doctor.sh` audits every line of this
(AC-6 / SC-7 checks).

Plus the practices no config file can enforce:

- **Repos on ext4 (`~/src`), never `/mnt/c`** — boundary and performance.
- **Per-tier `.wslconfig`** (Windows side, `%UserProfile%\.wslconfig`): cap
  `memory=` so a runaway loop can't starve the host;
  `networkingMode=mirrored` (Sep 2023) makes WSL traffic egress with the
  host's identity — pick the mode your firewall team can actually filter.
- **`wsl --update` cadence** — the WSL2 kernel has no livepatch (Ubuntu WSL
  docs); updates only land when you ask.
- **WSL2, not WSL1** — bubblewrap needs kernel features WSL1 lacks; the
  sandbox refuses WSL1 (per docs, Jul 2026).

## Interop inside the sandbox: what we tested { #interop-inside-the-sandbox }

The official docs state that on WSL2, sandboxed commands cannot launch Windows
binaries: the interop handoff runs over a Unix socket, which the sandbox
blocks (per docs, Jul 2026) — noting that Unix-socket blocking comes from the
**optional** seccomp filter (`@anthropic-ai/sandbox-runtime`).

!!! danger "Interop is a code-execution channel out of the Linux sandbox (observed Jul 2026)"
    Two things are confirmed on this host, and both matter more than the
    sandbox settings people reach for first:

    - **Plain bubblewrap does not contain interop.** A hand-rolled `bwrap` with
      the interop socket exposed launched `cmd.exe` from inside the sandbox
      (evidence in the box below). Any sandboxed process that can reach
      `/run/WSL/*_interop` can cause code execution on the Windows host,
      *outside* every Linux namespace.
    - **`allowUnsandboxedCommands: false` and `failIfUnavailable: true` do not
      address this.** Those settings govern Claude Code's escape-hatch
      *fallback* (`dangerouslyDisableSandbox`); an interop exec never travels
      that path, so strict-sandbox mode does not close the channel. Containment
      depends solely on whether the interop socket is hidden or its `connect()`
      blocked — which on Linux is the job of the **optional** seccomp filter
      (`@anthropic-ai/sandbox-runtime`), not of bwrap alone.

    Corroborating observation: the agent that built this repository ran as the
    **Windows** Claude Code binary and executed every shell command via
    `wsl.exe -d <distro> bash -lc …` — the harness itself re-entered WSL from
    the Windows side, entirely outside any Linux sandbox. On WSL2 the
    Windows/Linux exec boundary is porous by construction.

    **Mitigation, regardless of sandbox state:** `[interop] enabled = false` in
    `/etc/wsl.conf`. The tradeoff is real — no `wsl.exe`, no Windows binaries on
    the Linux PATH — but the channel then exists for neither sandboxed nor
    unsandboxed commands. This is a structural reason WSL2 is not an approved
    [Tier 3 substrate](#tier-3-wsl2-is-not-an-approved-substrate).

!!! warning "What remains UNTESTED against the real sandbox"
    Tested Jul 2026 on this WSL2 host (kernel 6.6.87.2-microsoft-standard-WSL2,
    **Pengwin 13 / Debian trixie**, bubblewrap 0.11.0 from the distro repo),
    using hand-rolled `bwrap` invocations — **not** Claude Code's actual
    generated sandbox
    profile:

    1. **Plain bwrap does NOT block interop.** With a full root bind
       (`bwrap --ro-bind / / … cmd.exe`), `cmd.exe` launched successfully from
       inside the sandbox — even with `--unshare-pid --unshare-ipc`. Mount and
       process namespaces alone leave the interop socket reachable.
    2. **Masking the socket blocks it.** With `/run` masked (`--tmpfs /run`)
       and `WSL_INTEROP` unset, the Windows binary failed to launch (WSL
       cannot find an interop socket).

    Conclusion both ways: *if* the real sandbox hides `/run/WSL` /
    session-temp interop sockets or blocks `connect()` via the seccomp filter,
    interop is contained, consistent with the docs' claim; *if* a sandbox is
    built without the seccomp filter (it is optional on the Dependencies tab),
    bwrap alone should not be assumed to contain interop. **Untested:** the
    behavior under Claude Code's actual profile, with and without the seccomp
    filter installed. Until someone runs that test, defense in depth decides:
    **disable interop in `wsl.conf` regardless** — then the channel doesn't
    exist for sandboxed *or* unsandboxed commands.

## DrvFS quirks: files and tools that cross the Windows→Linux line { #drvfs-quirks }

Three artifacts we hit building this guide — none of them WSL *bugs*, all
consequences of Windows tools writing into the distro:

- **`filename:Zone.Identifier` companion files.** Files that transit from
  Windows to WSL2 via Explorer, VS Code, or drag-and-drop carry their NTFS
  alternate data stream ("mark of the web") materialized as a real file holding
  `HostUrl`/`ReferrerUrl` provenance. Harmless to run, but they leak *where you
  downloaded something from* if committed or shared. Add `*:Zone.Identifier` to
  `.gitignore`; `doctor.sh` WARNs if any sit in the working tree.
- **Executable bits do not survive Windows-side writes.** When a Windows
  process writes into the distro (an editor, or an agent running as the Windows
  binary), git often sees `core.filemode=false` and records scripts as
  `100644`; `./script.sh` then fails with *permission denied* on a fresh Linux
  clone. Restore with `git update-index --chmod=+x script.sh`, keep repos on
  ext4, and commit a `.gitattributes` with `eol=lf` so line endings survive the
  same trip.
- **The Windows-binary trap** (the big one). `npm install -g` from a Windows
  terminal installs the **Windows** build of a CLI, which then sits on the WSL
  PATH via `appendWindowsPath`. Running it inside WSL executes a Windows process
  that drives Linux over interop — bypassing every Linux-side sandbox and
  permission control. Always `which claude` before a session; if it starts with
  `/mnt/`, reinstall from a Linux shell. See the
  [WSL2 quickstart warning](quickstart/windows-wsl2.md); `doctor.sh` FAILs it.

## Frame per tier

| Tier | WSL2 posture |
|---|---|
| **1** | Apply `wsl.conf.hardened` + `/sandbox` (Oct 2025). Read-only `/mnt/c` (`metadata,ro`). Repos on ext4. |
| **2** | Same, **plus**: agent SSH keys live in ext4 only (`~/.ssh` in-distro), never DrvFS; remember Windows can still read them via `\\wsl$` — scope and expire keys accordingly (IA-5). |
| **3** | **WSL2 is NOT an approved Tier 3 substrate — use a real Linux host or VM.** See below. |

## Tier 3: WSL2 is not an approved substrate { #tier-3-wsl2-is-not-an-approved-substrate }

Policy, with rationale you can cite in review:

1. **The telemetry gap breaks the audit leg.** Tier 3 replaces the absent
   human with full audit (AU-2/AU-12) and off-box logs (AU-9). Windows-side
   EDR sees only `wsl.exe`
   ([Qualys, 2022](https://blog.qualys.com/vulnerabilities-threat-research/2022/03/22/implications-of-windows-subsystem-for-linux-for-adversaries-defenders-part-1);
   [SpecterOps, Jan 2026](https://specterops.io/blog/2026/01/16/one-wsl-bof-to-rule-them-all/))
   and in-guest logging can be tampered with by any Windows process via
   `\\wsl$` — the agent's trail is not protectable to the AU-9 standard on a
   workstation.
2. **The substrate is someone's daily driver.** Tier 3 requires dedicated
   hardware (SC-39); a WSL2 VM shares its host with the operator's browser,
   mail, and credentials.
3. **The boundary is bidirectional and soft** — items 1–6 above; several
   cannot be closed at all from inside the distro (`\\wsl$`, `wsl.exe -u
   root`).

The correct Tier 3 answer on a Windows-heavy team is a dedicated Linux box or
VM running [rootless Podman](tier3-podman.md).
