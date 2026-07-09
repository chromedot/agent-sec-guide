#!/usr/bin/env bash
# doctor.sh v0.2 — agentic coding environment check & tier audit
# bash 3.2 compatible (macOS default). Deps: coreutils; jq optional.
# Usage: doctor.sh [--tier 1|2|3] [--json]
# Exit: 0 = all pass, 1 = warnings, 2 = failures, 64 = usage error
# Repo: agentic-coding-guide (see appendices/C-doctor.md for 800-53 mapping)

set -u
VERSION="0.2"

usage() {
  cat <<'EOF'
usage: doctor.sh [--tier 1|2|3] [--json]
  --tier N   audit against tier N expectations (default 1)
  --json     machine-readable output (one JSON object on stdout)
exit codes: 0 all pass / 1 warnings / 2 failures / 64 usage error
EOF
}

TIER=1
JSON=0
while [ $# -gt 0 ]; do
  case "$1" in
    --tier)
      TIER="${2:-}"
      case "$TIER" in 1|2|3) ;; *) echo "doctor.sh: --tier must be 1, 2 or 3" >&2; exit 64;; esac
      shift 2 ;;
    --json) JSON=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "doctor.sh: unknown argument: $1" >&2; usage >&2; exit 64 ;;
  esac
done

FAILS=0; WARNS=0; RESULTS=""
if [ -t 1 ] && [ "$JSON" -eq 0 ]; then
  G=$'\033[32m'; Y=$'\033[33m'; R=$'\033[31m'; B=$'\033[36m'; N=$'\033[0m'
else
  G=""; Y=""; R=""; B=""; N=""
fi

say() { [ "$JSON" -eq 1 ] || echo "$@"; }
have() { command -v "$1" >/dev/null 2>&1; }
jesc() { printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'; }

# report STATUS message remediation control
report() {
  case "$1" in
    WARN) WARNS=$((WARNS+1)) ;;
    FAIL) FAILS=$((FAILS+1)) ;;
  esac
  if [ "$JSON" -eq 1 ]; then
    [ -n "$RESULTS" ] && RESULTS="$RESULTS,"
    RESULTS="$RESULTS{\"status\":\"$1\",\"check\":\"$(jesc "$2")\",\"remediation\":\"$(jesc "$3")\",\"control\":\"$(jesc "$4")\"}"
  else
    case "$1" in
      PASS) printf '%s[PASS]%s %s' "$G" "$N" "$2" ;;
      INFO) printf '%s[INFO]%s %s' "$B" "$N" "$2" ;;
      WARN) printf '%s[WARN]%s %s' "$Y" "$N" "$2" ;;
      FAIL) printf '%s[FAIL]%s %s' "$R" "$N" "$2" ;;
    esac
    [ -n "$4" ] && printf ' [%s]' "$4"
    printf '\n'
    [ -n "$3" ] && printf '     -> %s\n' "$3"
  fi
  return 0
}
pass() { report PASS "$1" "" "${2:-}"; }
warn() { report WARN "$1" "$2" "${3:-}"; }
fail() { report FAIL "$1" "$2" "${3:-}"; }
info() { report INFO "$1" "${2:-}" "${3:-}"; }

# --- json helper: jq if present, grep/sed fallback ---------------------------
# jget FILE JQ_FILTER GREP_PATTERN
# fallback extracts the raw match, then strips key, colon and quotes so both
# paths print a bare value (v0.1 fallback printed raw key:value — fixed v0.2)
jget() {
  if have jq; then
    jq -r "$2 // empty" "$1" 2>/dev/null
  else
    grep -o "$3" "$1" 2>/dev/null | sed -e 's/^"[^"]*"[[:space:]]*:[[:space:]]*//' -e 's/^"//' -e 's/"$//'
  fi
}

# tcp_probe HOST PORT TIMEOUT_SECONDS — raw TCP connect via /dev/tcp (bashism,
# fine: we require bash). Returns 0 if the connection succeeded, non-zero if
# refused/unreachable/timed out. Unlike the v0.1 HTTP canary, a filtering
# proxy that answers blocked requests with a block page cannot fool this.
tcp_probe() {
  ( exec 3<>"/dev/tcp/$1/$2" ) 2>/dev/null &
  _pid=$!
  _t=0
  while kill -0 "$_pid" 2>/dev/null; do
    _t=$((_t+1))
    if [ "$_t" -gt "$3" ]; then
      kill "$_pid" 2>/dev/null
      wait "$_pid" 2>/dev/null
      return 124
    fi
    sleep 1
  done
  wait "$_pid" 2>/dev/null
}

say "== doctor.sh v$VERSION — tier $TIER audit =="

# --- 1. Platform detection (SC-39 substrate) ---------------------------------
OS="unknown"
case "$(uname -s)" in
  Darwin) OS=macos ;;
  Linux)
    OS=linux
    if grep -qi microsoft /proc/version 2>/dev/null; then
      if grep -qi "WSL2\|microsoft-standard" /proc/version 2>/dev/null; then OS=wsl2
      else OS=wsl1; fi
    fi ;;
  MINGW*|MSYS*|CYGWIN*) OS=windows-native ;;
esac
say "-- platform: $OS"

case "$OS" in
  macos)
    if have sandbox-exec; then
      pass "macOS: Seatbelt built in (sandbox-exec present)" "SC-39"
    else
      warn "macOS: sandbox-exec not on PATH" "unusual macOS image; verify /sandbox works in-session" "SC-39"
    fi ;;
  linux)
    if have bwrap; then pass "bubblewrap installed" "SC-39"
    else fail "bubblewrap missing" "sudo apt install bubblewrap (apt) — required for /sandbox" "SC-39"; fi
    if have socat; then pass "socat installed (sandbox net proxy bridge)" "SC-7"
    else fail "socat missing" "sudo apt install socat (apt)" "SC-7"; fi
    # Ubuntu 24.04+ AppArmor userns restriction can break unprivileged bwrap
    if [ -r /proc/sys/kernel/apparmor_restrict_unprivileged_userns ] && \
       [ "$(cat /proc/sys/kernel/apparmor_restrict_unprivileged_userns)" = "1" ]; then
      warn "AppArmor restricts unprivileged user namespaces (Ubuntu 24.04+)" \
           "sandbox may fail to start; add the bwrap AppArmor profile — docs/quickstart/linux.md" "SC-39"
    fi ;;
  wsl2)
    if have bwrap; then pass "bubblewrap installed" "SC-39"
    else fail "bubblewrap missing" "sudo apt install bubblewrap" "SC-39"; fi
    if have socat; then pass "socat installed" "SC-7"
    else fail "socat missing" "sudo apt install socat" "SC-7"; fi
    if [ -r /proc/sys/kernel/apparmor_restrict_unprivileged_userns ] && \
       [ "$(cat /proc/sys/kernel/apparmor_restrict_unprivileged_userns)" = "1" ]; then
      warn "AppArmor restricts unprivileged user namespaces (Ubuntu 24.04+, applies in WSL2)" \
           "add the bwrap AppArmor profile — docs/quickstart/linux.md" "SC-39"
    fi
    # WSL hardening audit (docs/wsl-security.md) — AC-6 / SC-7
    WSLCONF=/etc/wsl.conf
    if [ -f "$WSLCONF" ] && grep -q '\[interop\]' "$WSLCONF" && \
       grep -Eq '^[[:space:]]*enabled[[:space:]]*=[[:space:]]*false' "$WSLCONF"; then
      pass "wsl.conf: interop disabled" "AC-6"
    else
      fail "wsl.conf: Windows interop enabled (default)" \
           "apply examples/wsl.conf.hardened; wsl.exe --shutdown to take effect" "AC-6"
    fi
    if grep -Eq '^[[:space:]]*appendWindowsPath[[:space:]]*=[[:space:]]*false' "$WSLCONF" 2>/dev/null; then
      pass "wsl.conf: Windows PATH not appended" "CM-7"
    else
      fail "Windows PATH on agent PATH (default)" "set appendWindowsPath=false in [interop]" "CM-7"
    fi
    if [ -d /mnt/c ]; then
      T="/mnt/c/.doctor_write_test.$$"
      if touch "$T" 2>/dev/null; then
        rm -f "$T"
        MSG="/mnt/c writable — agent can reach Windows profile"
        if [ "$TIER" -ge 3 ]; then
          fail "$MSG" "Tier 3 on WSL2 is not approved; use a Linux host" "SC-7"
        else
          warn "$MSG" "automount options=\"metadata,ro\" (or enabled=false)" "AC-6"
        fi
      else
        pass "/mnt/c not writable" "AC-6"
      fi
    else
      pass "no Windows drives mounted" "AC-6"
    fi
    case "$PWD" in
      /mnt/*) warn "working dir on DrvFS (/mnt/*)" "keep repos on ext4 (~/src) — perf + boundary" "AC-6" ;;
    esac
    # v0.2: empirical interop-inside-plain-bwrap probe (docs/wsl-security.md).
    # Plain bwrap does NOT block the interop socket (tested Jul 2026); Claude
    # Code's sandbox blocks it via the optional seccomp filter (per docs).
    if have bwrap && [ -x /mnt/c/Windows/System32/cmd.exe ]; then
      if /mnt/c/Windows/System32/cmd.exe /c exit >/dev/null 2>&1; then
        if bwrap --ro-bind / / --dev-bind /dev /dev --proc /proc \
             /mnt/c/Windows/System32/cmd.exe /c exit >/dev/null 2>&1; then
          warn "Windows interop reachable inside a plain bwrap sandbox (empirical)" \
               "disable interop in wsl.conf; install the seccomp filter: npm i -g @anthropic-ai/sandbox-runtime" "SC-39"
        else
          pass "Windows interop not reachable inside plain bwrap (empirical)" "SC-39"
        fi
      else
        pass "Windows interop disabled at runtime (cmd.exe launch refused)" "AC-6"
      fi
    fi
    # v0.2: NTFS alternate-data-stream artifacts from a Windows->WSL file
    # transfer (docs/wsl-security.md#drvfs-quirks). Carry HostUrl/ReferrerUrl
    # download provenance; harmless to run but leak sources if committed.
    if find . -maxdepth 3 -name '*:Zone.Identifier' 2>/dev/null | grep -q .; then
      warn "Zone.Identifier ADS files present in the working tree" \
           "delete them; add '*:Zone.Identifier' to .gitignore — they leak download provenance if committed" "SI-12"
    else
      pass "no Zone.Identifier ADS artifacts in the working tree" "SI-12"
    fi ;;
  wsl1)
    fail "WSL1 detected" "sandbox unsupported (no userns); wsl --set-version <distro> 2" "SC-39" ;;
  windows-native)
    if [ "$TIER" -gt 1 ]; then
      fail "native Windows above Tier 1" "use WSL2 (hardened) — no sandbox support natively" "SC-39"
    else
      warn "native Windows: no OS sandbox available" "permission rules only; consider WSL2" "SC-39"
    fi ;;
  *)
    fail "unrecognized platform" "manual review" "SC-39" ;;
esac

# --- 2. Claude Code presence + config (AC-3, AC-6) ----------------------------
if have claude; then
  CLAUDE_PATH=$(command -v claude 2>/dev/null)
  case "$CLAUDE_PATH" in
    /mnt/*)
      # The Windows build resolved via appendWindowsPath. It runs as a Windows
      # process driving Linux over interop — outside every Linux-side sandbox
      # and permission control. The single most common WSL2 setup mistake.
      fail "claude is the WINDOWS build ($CLAUDE_PATH)" \
           "install the Linux-native CLI from INSIDE WSL2 (npm install -g @anthropic-ai/claude-code with a Linux node); the Windows binary bypasses Linux sandbox/permission enforcement" "SC-39" ;;
    *)
      pass "claude installed, Linux-native ($(claude --version 2>/dev/null | head -1))" "CM-6" ;;
  esac
else
  fail "claude not found" "npm install -g @anthropic-ai/claude-code (npm)" "CM-6"
fi

# v0.2: managed settings detection (CM-6 enforcement point; docs/future-enforcement.md)
MANAGED=""
for m in "/Library/Application Support/ClaudeCode/managed-settings.json" \
         "/etc/claude-code/managed-settings.json"; do
  [ -f "$m" ] && MANAGED="$m" && break
done
if [ -n "$MANAGED" ]; then
  pass "managed-settings.json present ($MANAGED) — org policy enforced" "CM-6"
else
  info "no managed-settings.json — current posture is verify-yourself" \
       "expected until org enforcement flips on (docs/future-enforcement.md)" "CM-6"
fi

# settings resolution: project overrides local overrides user (managed audited above)
SETTINGS=""
for f in ./.claude/settings.json ./.claude/settings.local.json "$HOME/.claude/settings.json"; do
  [ -f "$f" ] && SETTINGS="$f" && break
done
if [ -n "$SETTINGS" ]; then
  say "-- auditing: $SETTINGS"
  if have jq && ! jq . "$SETTINGS" >/dev/null 2>&1; then
    fail "settings.json invalid JSON" "jq . $SETTINGS" "CM-6"
  fi
  MODE=$(jget "$SETTINGS" '.permissions.defaultMode' '"defaultMode"[^,}]*')
  case "$TIER" in
    1|2)
      case "$MODE" in
        *bypassPermissions*|*dontAsk*)
          fail "defaultMode=$MODE at tier $TIER" "bypass modes are Tier 3-only (AC-6)" "AC-6" ;;
        *)
          pass "defaultMode ok for tier $TIER (${MODE:-default})" "AC-6" ;;
      esac ;;
    3)
      case "$MODE" in
        *bypassPermissions*)
          pass "defaultMode=bypassPermissions (tier 3 env)" "AC-6" ;;
        *)
          warn "tier 3 but mode=${MODE:-default}" "expected bypassPermissions in the isolated env" "AC-6" ;;
      esac ;;
  esac
  if grep -q '\.env' "$SETTINGS" 2>/dev/null && grep -q '"deny"' "$SETTINGS" 2>/dev/null; then
    pass "deny rules reference .env secrets" "AC-3"
  else
    fail "no .env deny rules found" 'add "Read(./.env)", "Read(./.env.*)" to permissions.deny' "AC-3"
  fi
  if grep -Eq 'Bash\((cat|curl|wget)' "$SETTINGS" 2>/dev/null || \
     grep -q '"credentials"' "$SETTINGS" 2>/dev/null; then
    pass "Bash-side secret/egress denies present (deny patterns or sandbox.credentials)" "AC-3"
  else
    warn "Read denies not mirrored for Bash" \
         "Read(.env) does not block Bash(cat .env) — deny both directions, or use sandbox.credentials (v2.1.187, 2026)" "AC-3"
  fi
  # v0.2: best-effort resolved sandbox config parse (full resolution needs the
  # CLI: verify in /sandbox -> Config tab before unattended runs)
  if grep -q '"sandbox"' "$SETTINGS" 2>/dev/null; then
    if grep -q '"enabled"[[:space:]]*:[[:space:]]*true' "$SETTINGS" 2>/dev/null; then
      pass "sandbox enabled in $SETTINGS" "SC-39"
    else
      warn "sandbox block present but not enabled:true" "set \"sandbox\": {\"enabled\": true}" "SC-39"
    fi
  else
    warn "no sandbox block in $SETTINGS" "enable via /sandbox in-session or copy examples/settings.tier${TIER}.json" "SC-39"
  fi
else
  fail "no settings.json found (project or user)" \
       "copy examples/settings.tier${TIER}.json to .claude/settings.json" "CM-6"
fi

# --- 3. Tier 3 environment checks (SC-7, CM-7, IA-5, AU) ----------------------
if [ "$TIER" -ge 3 ]; then
  if [ -n "$SETTINGS" ]; then
    if grep -q '"allowUnsandboxedCommands"[[:space:]]*:[[:space:]]*false' "$SETTINGS"; then
      pass "strict sandbox: escape hatch disabled" "AC-3"
    else
      fail "allowUnsandboxedCommands not false" \
           "sandbox escape hatch retries commands UNSANDBOXED — no human present to catch it" "AC-3"
    fi
    if grep -q '"failIfUnavailable"[[:space:]]*:[[:space:]]*true' "$SETTINGS"; then
      pass "sandbox failIfUnavailable=true" "SC-39"
    else
      fail "sandbox soft-fails to unsandboxed by default" 'set "failIfUnavailable": true' "SC-39"
    fi
  fi
  # v0.2 egress canary: raw TCP connect to a non-allowlisted public IP:port.
  # The v0.1 HTTP canary was fooled by proxies answering with a block page;
  # a SYN to 1.1.1.1:443 either connects (egress open) or it doesn't.
  if tcp_probe 1.1.1.1 443 5; then
    fail "egress canary CONNECTED to 1.1.1.1:443" \
         "network-layer allowlist absent — SC-7(5) deny-all/allow-exception not in place" "SC-7"
  else
    pass "egress canary blocked (raw TCP to 1.1.1.1:443 failed/timed out)" "SC-7"
  fi
  if [ -f "$HOME/.ssh/id_rsa" ] || [ -f "$HOME/.ssh/id_ed25519" ]; then
    fail "SSH private keys present on tier 3 host" "no credentials of value on the box (IA-5)" "IA-5"
  else
    pass "no default SSH private keys in ~/.ssh" "IA-5"
  fi
  if find "$HOME" -maxdepth 2 -name ".env*" 2>/dev/null | grep -q .; then
    warn ".env files under \$HOME" "tier 3 host should hold gateway key only" "IA-5"
  else
    pass "no .env files under \$HOME" "IA-5"
  fi
fi

# --- 4. Ecosystem notes (other agents; appendix B) -----------------------------
# v0.2 detection stubs: this guide's rules are tool-portable; flag parallel
# installs so their configs get the same review (appendices/B-other-tools.md).
VSCODE_EXT_DIR="$HOME/.vscode/extensions"
if [ -d "$VSCODE_EXT_DIR" ]; then
  if find "$VSCODE_EXT_DIR" -maxdepth 1 -iname 'saoudrizwan.claude-dev*' 2>/dev/null | grep -q .; then
    info "Cline (VS Code) detected" "review its auto-approve settings against your tier — appendices/B-other-tools.md" "CM-6"
  fi
  if find "$VSCODE_EXT_DIR" -maxdepth 1 -iname 'github.copilot*' 2>/dev/null | grep -q .; then
    info "GitHub Copilot (VS Code) detected" "agent mode has its own approval model — appendices/B-other-tools.md" "CM-6"
  fi
fi
if have gemini; then
  info "Gemini CLI detected" "map its sandbox/approval flags to your tier — appendices/B-other-tools.md" "CM-6"
fi
if have codex; then
  info "Codex CLI detected" "map its sandbox/approval flags to your tier — appendices/B-other-tools.md" "CM-6"
fi
# v0.2 self-update stub: doctor.sh audits a moving target — check for updates.
if [ -d "$(dirname "$0")/../.git" ] && have git; then
  info "doctor.sh v$VERSION from a git checkout" "git -C $(dirname "$0")/.. pull to get updated checks" "CM-6"
fi

# --- summary ------------------------------------------------------------------
if [ "$JSON" -eq 1 ]; then
  printf '{"doctor_version":"%s","tier":%s,"platform":"%s","results":[%s],"summary":{"fail":%s,"warn":%s}}\n' \
    "$VERSION" "$TIER" "$OS" "$RESULTS" "$FAILS" "$WARNS"
else
  echo "== summary: $FAILS fail / $WARNS warn =="
fi
[ "$FAILS" -gt 0 ] && exit 2
[ "$WARNS" -gt 0 ] && exit 1
exit 0

# TODO(v0.3, future session): parse the CLI's actual resolved sandbox config
# (today: best-effort grep of the nearest settings file; /sandbox Config tab is
# authoritative); self-update via published release tag instead of git pull;
# Cline/VS Code checks beyond presence (read their settings for auto-approve);
# Windows-native PowerShell port.
