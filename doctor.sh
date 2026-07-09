#!/usr/bin/env bash
# doctor.sh v0.1 — agentic coding environment check & tier audit
# bash 3.2 compatible (macOS default). Deps: coreutils; jq optional.
# Usage: doctor.sh [--tier 1|2|3]
# Exit: 0 = all pass, 1 = warnings, 2 = failures
# Repo: agentic-coding-guide (see appendices/C-doctor.md for 800-53 mapping)

set -u
TIER=1
[ "${1:-}" = "--tier" ] && TIER="${2:-1}"

FAILS=0; WARNS=0
if [ -t 1 ]; then G=$'\033[32m'; Y=$'\033[33m'; R=$'\033[31m'; N=$'\033[0m'; else G=""; Y=""; R=""; N=""; fi
pass(){ printf '%s[PASS]%s %s\n' "$G" "$N" "$1"; }
warn(){ printf '%s[WARN]%s %s\n     -> %s\n' "$Y" "$N" "$1" "$2"; WARNS=$((WARNS+1)); }
fail(){ printf '%s[FAIL]%s %s\n     -> %s\n' "$R" "$N" "$1" "$2"; FAILS=$((FAILS+1)); }
have(){ command -v "$1" >/dev/null 2>&1; }

# --- json helper: jq if present, grep fallback -------------------------------
# jget FILE FILTER GREP_PATTERN  (prints match or nothing)
jget(){
  if have jq; then jq -r "$2 // empty" "$1" 2>/dev/null
  else grep -o "$3" "$1" 2>/dev/null; fi
}

echo "== doctor.sh v0.1 — tier $TIER audit =="

# --- 1. Platform detection (SC-39 substrate) ---------------------------------
OS="unknown"; WSL=0
case "$(uname -s)" in
  Darwin) OS=macos ;;
  Linux)
    OS=linux
    if grep -qi microsoft /proc/version 2>/dev/null; then
      WSL=1
      if grep -qi "WSL2\|microsoft-standard" /proc/version 2>/dev/null; then OS=wsl2
      else OS=wsl1; fi
    fi ;;
  MINGW*|MSYS*|CYGWIN*) OS=windows-native ;;
esac
echo "-- platform: $OS"

case "$OS" in
  macos)  pass "macOS: Seatbelt built in (sandbox-exec present: $(have sandbox-exec && echo yes || echo no))" ;;
  linux)
    have bwrap  && pass "bubblewrap installed" || fail "bubblewrap missing" "sudo apt install bubblewrap (apt) — required for /sandbox"
    have socat  && pass "socat installed (sandbox net proxy bridge)" || fail "socat missing" "sudo apt install socat (apt)"
    # Ubuntu 24.04+ AppArmor userns restriction can break unprivileged bwrap
    if [ -r /proc/sys/kernel/apparmor_restrict_unprivileged_userns ] && \
       [ "$(cat /proc/sys/kernel/apparmor_restrict_unprivileged_userns)" = "1" ]; then
      warn "AppArmor restricts unprivileged user namespaces (Ubuntu 24.04+)" \
           "sandbox may fail to start; see repo docs/quickstart/linux.md"
    fi ;;
  wsl2)
    have bwrap && pass "bubblewrap installed" || fail "bubblewrap missing" "sudo apt install bubblewrap"
    have socat && pass "socat installed" || fail "socat missing" "sudo apt install socat"
    # WSL hardening audit (docs/wsl-security.md) — AC-6 / SC-7
    WSLCONF=/etc/wsl.conf
    if [ -f "$WSLCONF" ] && grep -Eq '^\s*enabled\s*=\s*false' "$WSLCONF" && grep -q '\[interop\]' "$WSLCONF"; then
      pass "wsl.conf: interop disabled"
    else
      fail "wsl.conf: Windows interop enabled (default)" \
           "apply examples/wsl.conf.hardened; wsl.exe --shutdown to take effect"
    fi
    grep -Eq '^\s*appendWindowsPath\s*=\s*false' "$WSLCONF" 2>/dev/null \
      && pass "wsl.conf: Windows PATH not appended" \
      || fail "Windows PATH on agent PATH (default)" "set appendWindowsPath=false in [interop]"
    if [ -d /mnt/c ]; then
      T=/mnt/c/.doctor_write_test.$$
      if touch "$T" 2>/dev/null; then rm -f "$T"
        MSG="/mnt/c writable — agent can reach Windows profile"
        [ "$TIER" -ge 3 ] && fail "$MSG" "Tier 3 on WSL2 is not approved; use a Linux host" \
                          || warn "$MSG" "automount options=\"metadata,ro\" (or enabled=false)"
      else pass "/mnt/c not writable"; fi
    else pass "no Windows drives mounted"
    fi
    case "$PWD" in /mnt/*) warn "working dir on DrvFS (/mnt/*)" "keep repos on ext4 (~/src) — perf + boundary";; esac ;;
  wsl1)   fail "WSL1 detected" "sandbox unsupported (no userns); wsl --set-version <distro> 2" ;;
  windows-native)
    [ "$TIER" -gt 1 ] && fail "native Windows above Tier 1" "use WSL2 (hardened) — no sandbox support natively" \
                      || warn "native Windows: no OS sandbox available" "permission rules only; consider WSL2" ;;
  *) fail "unrecognized platform" "manual review" ;;
esac

# --- 2. Claude Code presence + config (AC-3, AC-6) ----------------------------
if have claude; then
  pass "claude installed ($(claude --version 2>/dev/null | head -1))"
else
  fail "claude not found" "npm install -g @anthropic-ai/claude-code (npm)"
fi

# settings resolution: project overrides local overrides user (managed not checked in v0.1)
SETTINGS=""
for f in ./.claude/settings.json ./.claude/settings.local.json "$HOME/.claude/settings.json"; do
  [ -f "$f" ] && SETTINGS="$f" && break
done
if [ -n "$SETTINGS" ]; then
  echo "-- auditing: $SETTINGS"
  if have jq && ! jq . "$SETTINGS" >/dev/null 2>&1; then fail "settings.json invalid JSON" "jq . $SETTINGS"; fi
  MODE=$(jget "$SETTINGS" '.permissions.defaultMode' '"defaultMode"[^,}]*')
  case "$TIER" in
    1|2)
      case "$MODE" in
        *bypassPermissions*|*dontAsk*) fail "defaultMode=$MODE at tier $TIER" "bypass modes are Tier 3-only (AC-6)";;
        *) pass "defaultMode ok for tier $TIER (${MODE:-default})";;
      esac ;;
    3)
      case "$MODE" in *bypassPermissions*) pass "defaultMode=bypassPermissions (tier 3 env)";; \
        *) warn "tier 3 but mode=${MODE:-default}" "expected bypassPermissions in the isolated env";; esac ;;
  esac
  if grep -q '\.env' "$SETTINGS" 2>/dev/null && grep -q '"deny"' "$SETTINGS" 2>/dev/null; then
    pass "deny rules reference .env secrets"
  else
    fail "no .env deny rules found" 'add "Read(./.env)", "Read(./.env.*)" to permissions.deny'
  fi
  grep -Eq 'Bash\((cat|curl|wget)' "$SETTINGS" 2>/dev/null \
    && pass "Bash read/egress deny patterns present" \
    || warn "Read denies not mirrored for Bash" "Read(.env) does not block Bash(cat .env) — deny both directions"
else
  fail "no settings.json found (project or user)" "copy examples/settings.tier${TIER}.json to .claude/settings.json"
fi

# --- 3. Tier 3 environment checks (SC-7, CM-7, IA-5, AU) ----------------------
if [ "$TIER" -ge 3 ]; then
  if [ -n "$SETTINGS" ]; then
    grep -q '"allowUnsandboxedCommands"[[:space:]]*:[[:space:]]*false' "$SETTINGS" \
      && pass "strict sandbox: escape hatch disabled" \
      || fail "allowUnsandboxedCommands not false" "sandbox escape hatch retries commands UNSANDBOXED — no human present to catch it"
    grep -q '"failIfUnavailable"[[:space:]]*:[[:space:]]*true' "$SETTINGS" \
      && pass "sandbox failIfUnavailable=true" \
      || fail "sandbox soft-fails to unsandboxed by default" 'set "failIfUnavailable": true'
  fi
  # egress canary: an allowlisted-only host should NOT reach arbitrary internet
  if have curl && curl -s -m 5 -o /dev/null https://example.com 2>/dev/null; then
    fail "egress canary REACHED example.com" "network-layer allowlist absent — SC-7(5) deny-all/allow-exception not in place"
  else
    pass "egress canary blocked (or curl absent — verify firewall independently)"
  fi
  [ -f "$HOME/.ssh/id_rsa" ] || [ -f "$HOME/.ssh/id_ed25519" ] \
    && fail "SSH private keys present on tier 3 host" "no credentials of value on the box (IA-5)" \
    || pass "no default SSH private keys in ~/.ssh"
  find "$HOME" -maxdepth 2 -name ".env*" 2>/dev/null | grep -q . \
    && warn ".env files under \$HOME" "tier 3 host should hold gateway key only" \
    || pass "no .env files under \$HOME"
fi

# --- summary ------------------------------------------------------------------
echo "== summary: $FAILS fail / $WARNS warn =="
[ "$FAILS" -gt 0 ] && exit 2
[ "$WARNS" -gt 0 ] && exit 1
exit 0
# TODO(v0.2, future session): --json output; managed-settings.json detection;
# /sandbox resolved-config parse; Cline/VS Code extension detection; shellcheck CI;
# empirical interop-inside-bwrap test on WSL2 (open item).
# TODO(v0.2): egress canary is fooled by proxies that answer blocked requests with
#   an HTTP block page — check response body/status, or test a raw TCP connect to a
#   non-proxied port instead.
# TODO(v0.2): grep-fallback jget prints raw key:value in messages (cosmetic); jq
#   path is clean.
