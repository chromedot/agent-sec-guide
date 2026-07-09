#!/usr/bin/env bash
# examples/podman-run-tier3.sh — reference Tier 3 invocation (docs/tier3-podman.md)
# Usage: podman-run-tier3.sh SRC_DIR OUT_DIR "prompt"
#
# Shape: code enters read-only, output leaves as a diff, the only secret on
# board is the inference-gateway key, and the network is a restricted Podman
# network whose egress the HOST firewall allowlists (SC-7(5)) — the container
# must not enforce its own containment.
set -euo pipefail

SRC=${1:?usage: podman-run-tier3.sh SRC_DIR OUT_DIR "prompt"}
OUT=${2:?usage: podman-run-tier3.sh SRC_DIR OUT_DIR "prompt"}
PROMPT=${3:?usage: podman-run-tier3.sh SRC_DIR OUT_DIR "prompt"}

: "${GATEWAY_URL:?set GATEWAY_URL to your USAi/LiteLLM endpoint}"
: "${GATEWAY_KEY:?set GATEWAY_KEY to the scoped inference key (the ONLY secret)}"

NETWORK=${AGENT_NETWORK:-agent-egress}
IMAGE=${AGENT_IMAGE:-agent-tier3}

SRC=$(cd "$SRC" && pwd)
mkdir -p "$OUT"
OUT=$(cd "$OUT" && pwd)

# Refuse to run on a substrate this guide bans for Tier 3.
if grep -qi microsoft /proc/version 2>/dev/null; then
  echo "ERROR: WSL2 is not an approved Tier 3 substrate (docs/wsl-security.md)" >&2
  exit 1
fi

# The restricted network must exist (host firewall rules attach to its subnet;
# see docs/tier3-podman.md#egress-network).
if ! podman network exists "$NETWORK"; then
  echo "ERROR: podman network '$NETWORK' not found." >&2
  echo "  create it and attach host-firewall egress rules first:" >&2
  echo "  podman network create --subnet 10.89.7.0/24 $NETWORK" >&2
  exit 1
fi

exec podman run --rm \
  --network="$NETWORK" \
  --cap-drop=ALL \
  --security-opt=no-new-privileges \
  --read-only \
  --tmpfs /tmp \
  --tmpfs /home/agent/.cache \
  -v "$SRC":/workspace/src:ro \
  -v "$OUT":/workspace/out:rw \
  -e ANTHROPIC_BASE_URL="$GATEWAY_URL" \
  -e ANTHROPIC_AUTH_TOKEN="$GATEWAY_KEY" \
  "$IMAGE" \
  -p "$PROMPT" --dangerously-skip-permissions
