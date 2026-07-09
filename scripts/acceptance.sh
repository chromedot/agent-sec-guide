#!/usr/bin/env bash
# scripts/acceptance.sh — the ACCEPTANCE battery from the continuation prompt
# (appendices/A-continuation-prompt.md). Run before any release commit.
# Exit 0 = acceptance passes (doctor HOST findings do not gate; script health does).
set -u
cd "$(dirname "$0")/.." || exit 1

MKDOCS=${MKDOCS:-./.venv/bin/mkdocs}
SHELLCHECK=${SHELLCHECK:-./.venv/bin/shellcheck}
command -v "$MKDOCS" >/dev/null 2>&1 || MKDOCS=mkdocs
command -v "$SHELLCHECK" >/dev/null 2>&1 || SHELLCHECK=shellcheck

overall=0
step() { echo; echo "===== $1 ====="; }
ok()   { echo "PASS: $1"; }
bad()  { echo "FAIL: $1"; overall=1; }

step "1. mkdocs build --strict"
if "$MKDOCS" build --strict >/dev/null 2>&1; then ok "strict build"; else bad "strict build"; fi

step "2. doctor.sh script health"
if bash -n scripts/doctor.sh 2>/dev/null; then ok "bash -n"; else bad "bash -n"; fi
if "$SHELLCHECK" scripts/doctor.sh; then ok "shellcheck doctor.sh"; else bad "shellcheck doctor.sh"; fi
bash scripts/doctor.sh --tier 1 >/dev/null 2>&1
rc=$?
if [ "$rc" -le 2 ]; then ok "live --tier 1 (rc=$rc; host findings do not gate)"; else bad "live --tier 1 (rc=$rc)"; fi
bash scripts/doctor.sh --tier 3 >/dev/null 2>&1
rc=$?
if [ "$rc" -le 2 ]; then ok "live --tier 3 (rc=$rc)"; else bad "live --tier 3 (rc=$rc)"; fi
if bash scripts/doctor.sh --tier 1 --json 2>/dev/null | python3 -m json.tool >/dev/null 2>&1; then
  ok "--json parses"
else
  bad "--json parses"
fi

step "3. examples valid"
jsonok=1
for f in examples/*.json; do
  python3 -m json.tool "$f" >/dev/null 2>&1 || { bad "invalid JSON: $f"; jsonok=0; }
done
[ "$jsonok" -eq 1 ] && ok "all examples/*.json valid"
if python3 examples/hooks/validate_remote_cmd.py --self-test >/dev/null 2>&1; then
  ok "hook --self-test"
else
  bad "hook --self-test"
fi
if "$SHELLCHECK" examples/podman-run-tier3.sh; then
  ok "shellcheck podman-run-tier3.sh"
else
  bad "shellcheck podman-run-tier3.sh"
fi

step "4. no page requires Docker Desktop"
# Every mention must be a negative ("no/not/never Docker Desktop", "no licenses").
# Flatten each file's whitespace first so a line-wrapped "no Docker Desktop"
# can't be mis-read as a positive. scripts/ is excluded (this file holds the
# patterns). Extract each mention with up to 5 preceding words for context.
dd_hits=""
while IFS= read -r f; do
  [ -n "$f" ] || continue
  dd_hits="$dd_hits
$(tr '\n\t' '  ' < "$f" | tr -s ' ' | grep -oiE "([a-z]+ ){0,5}docker desktop" | sed "s|^|$f: |")"
done <<EOF
$(grep -rilE "docker +desktop" README.md docs appendices examples 2>/dev/null)
EOF
dd_bad=$(printf '%s\n' "$dd_hits" \
  | grep -iE "docker desktop" \
  | grep -viE "no [a-z ]*docker desktop|not docker desktop|never docker desktop|no licenses?|no [a-z ]*docker desktop license|requires docker desktop anywhere")
if [ -n "$dd_bad" ]; then
  printf '%s\n' "$dd_bad"
  bad "positive Docker Desktop reference found (above)"
else
  ok "Docker Desktop appears only in negative statements"
fi

step "5. tier 1 container content confined to the rootless-docker note"
# outside the admonition block, tier1.md must not discuss containers
# (bubblewrap's upstream URL contains 'containers' — allowed)
if grep -in "docker\|podman\|container" docs/tiers/tier1.md \
   | grep -viE "github.com/containers|rootless-docker note|rootless docker|containers are NOT required|container adds isolation|container mandate|Containers earn their complexity|Docker Desktop"; then
  bad "container content outside the rootless-docker note (above)"
else
  ok "tier 1 container content confined to the note"
fi

echo
if [ "$overall" -eq 0 ]; then echo "== ACCEPTANCE: PASS =="; else echo "== ACCEPTANCE: FAIL =="; fi
exit "$overall"
