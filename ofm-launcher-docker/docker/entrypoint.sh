#!/usr/bin/env bash
# Container entrypoint — the Docker equivalent of the last section of
# start-our-free-model.sh (data dir, key file, `exec node packages/standalone/cli.mjs`).
#
# The standalone server hard-binds 127.0.0.1; socat publishes that loopback
# listener on 0.0.0.0:18900 so Docker can publish the port to the host.
set -euo pipefail

cd /app
export OFM_HOME="${OFM_HOME:-/data}"
DATA_DIR="${OFM_HOME}"
mkdir -p "$DATA_DIR"

# Stale service.lock left by a killed previous container (Linux reclaims
# confirmed-dead locks; this covers the kill -9 / OOM cases).
rm -f "$DATA_DIR/service.lock" 2>/dev/null || true
chmod 700 "$DATA_DIR" 2>/dev/null || true

ARGS=(--data-dir "$DATA_DIR" --port 18900)
[[ "${ENABLE_LAN:-1}" == "1" ]]  && ARGS+=(--lan --lan-port 18901)
[[ "${NO_REFRESH:-0}" == "1" ]] && ARGS+=(--no-refresh)

echo "[entrypoint] data dir: $DATA_DIR | local API: 127.0.0.1:18900 | lan relay: ${ENABLE_LAN:-1} (port 18901)"
echo "[entrypoint] socat forwarding 0.0.0.0:18900 -> 127.0.0.1:18900"

socat TCP-LISTEN:18900,fork,reuseaddr,bind=0.0.0.0 TCP:127.0.0.1:18900 &
SOCAT_PID=$!

NODE_PID=""
shutdown() {
  [[ -n "$NODE_PID" ]] && kill -TERM "$NODE_PID" 2>/dev/null || true
  wait "$NODE_PID" 2>/dev/null || true
  kill -TERM "$SOCAT_PID" 2>/dev/null || true
}
trap shutdown TERM INT

node packages/standalone/cli.mjs "${ARGS[@]}" &
NODE_PID=$!

wait "$NODE_PID"
STATUS=$?
kill "$SOCAT_PID" 2>/dev/null || true
exit "$STATUS"
